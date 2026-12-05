package com.azm.fit

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.RemoteException
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.records.metadata.Device
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * HC1 (RFC-0006, D-047) and HC2 (RFC-0006 A1, D-057): `com.azm.fit/health_connect`, AZM's own channel over Jetpack Health Connect (§J option A).
 * Dart's `MethodChannelHealthConnectPort` is its only caller.
 *
 * Errors reach Dart as codes: `permission` (SecurityException), `unavailable` (SDK missing or outdated), `invalid`
 * (an entry that cannot be written) and `transient` (everything else, retried at the next drain trigger, §E.2).
 *
 * The permission screen is started with the contract's intent and `startActivityForResult`, because MainActivity
 * is a plain FlutterActivity (§C.3 step 4); MainActivity forwards the result to [onActivityResult].
 */
class HealthConnectChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val NAME = "com.azm.fit/health_connect"
        const val PROVIDER_PACKAGE = "com.google.android.apps.healthdata"
        const val REQUEST_PERMISSIONS = 0x4843 // "HC"
    }

    private val channel = MethodChannel(messenger, NAME)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val permissionContract = PermissionController.createRequestPermissionResultContract()
    private var pendingPermissionResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pendingPermissionResult?.error("transient", "activity destroyed", null)
        pendingPermissionResult = null
        scope.cancel()
    }

    private fun sdkStatus(): Int = HealthConnectClient.getSdkStatus(activity, PROVIDER_PACKAGE)

    private fun gateway(): HealthConnectGateway? {
        if (sdkStatus() != HealthConnectClient.SDK_AVAILABLE) return null
        return HealthConnectGateway(
            client = HealthConnectClient.getOrCreate(activity),
            device = Device(type = Device.TYPE_PHONE, manufacturer = Build.MANUFACTURER, model = Build.MODEL),
            ownPackage = activity.packageName,
        )
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sdkStatus" -> result.success(sdkStatus())
            "grantedPermissions" -> run(result) { it.grantedPermissions().toList() }
            "requestPermissions" -> requestPermissions(call.argument<List<*>>("permissions"), result)
            "write" -> {
                val workout = (call.arguments as? Map<*, *>)?.let(HealthConnectWorkout::fromArguments)
                if (workout == null || !workout.isValid) {
                    result.error("invalid", "the entry cannot be written", null)
                } else {
                    run(result) { it.write(workout) }
                }
            }
            "deleteAllRecords" -> {
                val includeBody = call.argument<Boolean>("includeBody") ?: true
                run(result) { it.deleteAllRecords(includeBody) }
            }
            "readBody" -> {
                val type = HealthConnectBodyType.fromWire(call.argument<String>("type"))
                val since = call.argument<Number>("sinceEpochMillis")?.toLong()
                if (type == null || since == null) {
                    result.error("invalid", "the read cannot be made", null)
                } else {
                    run(result) { it.readBody(type, Instant.ofEpochMilli(since)) }
                }
            }
            "getChangesToken" -> {
                val type = HealthConnectBodyType.fromWire(call.argument<String>("type"))
                if (type == null) result.error("invalid", "unknown type", null) else run(result) { it.changesToken(type) }
            }
            "getChanges" -> {
                val token = call.argument<String>("token")
                if (token.isNullOrEmpty()) result.error("invalid", "no token", null) else run(result) { it.changes(token) }
            }
            "insertBody" -> {
                val write = (call.arguments as? Map<*, *>)?.let(HealthConnectBodyWrite::fromArguments)
                if (write == null || !write.isValid) {
                    result.error("invalid", "the entry cannot be written", null)
                } else {
                    run(result) { it.insertBody(write) }
                }
            }
            "deleteBodyByClientId" -> {
                val type = HealthConnectBodyType.fromWire(call.argument<String>("type"))
                val id = call.argument<String>("clientRecordId")
                if (type == null || id.isNullOrEmpty()) {
                    result.error("invalid", "the deletion cannot be made", null)
                } else {
                    run(result) { it.deleteBodyByClientId(type, id) }
                }
            }
            "revokeAllPermissions" -> run(result) { it.revokeAllPermissions() }
            "openHealthConnect" -> {
                openHealthConnect()
                result.success(null)
            }
            "openPlayStore" -> {
                openPlayStore()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Runs [call] on a fresh gateway and answers once, with the §E.2 error codes. */
    private fun run(result: MethodChannel.Result, call: suspend (HealthConnectGateway) -> Any?) {
        val gateway = gateway()
        if (gateway == null) {
            result.error("unavailable", "Health Connect is not available", null)
            return
        }
        scope.launch {
            try {
                val value = call(gateway)
                result.success(if (value is Unit) null else value)
            } catch (error: SecurityException) {
                result.error("permission", error.javaClass.simpleName, null)
            } catch (error: IllegalStateException) {
                result.error("transient", error.javaClass.simpleName, null)
            } catch (error: IOException) {
                result.error("transient", error.javaClass.simpleName, null)
            } catch (error: RemoteException) {
                result.error("transient", error.javaClass.simpleName, null)
            } catch (error: IllegalArgumentException) {
                result.error("invalid", error.javaClass.simpleName, null)
            }
        }
    }

    /** [asked] narrows the request (A1 §C.2, the one-time card asks for the four body permissions only). */
    private fun requestPermissions(asked: List<*>?, result: MethodChannel.Result) {
        if (gateway() == null) {
            result.error("unavailable", "Health Connect is not available", null)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("transient", "a permission request is already open", null)
            return
        }
        pendingPermissionResult = result
        try {
            val wanted = asked?.filterIsInstance<String>()?.toSet()?.intersect(HealthConnectGateway.PERMISSIONS)
            val intent = permissionContract.createIntent(
                activity,
                if (wanted.isNullOrEmpty()) HealthConnectGateway.PERMISSIONS else wanted,
            )
            activity.startActivityForResult(intent, REQUEST_PERMISSIONS)
        } catch (error: ActivityNotFoundException) {
            pendingPermissionResult = null
            result.error("unavailable", error.javaClass.simpleName, null)
        }
    }

    /** MainActivity forwards every result here; true when it was the permission request's. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PERMISSIONS) return false
        val result = pendingPermissionResult ?: return true
        pendingPermissionResult = null
        val granted = permissionContract.parseResult(resultCode, data).intersect(HealthConnectGateway.PERMISSIONS)
        result.success(granted.toList())
        return true
    }

    /** §C.3 step 5: Health Connect's own screen for AZM's data and permissions. */
    private fun openHealthConnect() {
        val manage = HealthConnectClient.getHealthConnectManageDataIntent(activity, PROVIDER_PACKAGE)
        try {
            activity.startActivity(manage)
        } catch (_: ActivityNotFoundException) {
            try {
                activity.startActivity(Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS))
            } catch (_: ActivityNotFoundException) {
                // Health Connect is gone; the row's next refresh hides it.
            }
        }
    }

    /** §C.3 step 3, test case 02-01: the Health Connect page in the Play Store. */
    private fun openPlayStore() {
        val market = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("market://details?id=$PROVIDER_PACKAGE&url=healthconnect%3A%2F%2Fonboarding"),
        ).setPackage("com.android.vending")
        try {
            activity.startActivity(market)
        } catch (_: ActivityNotFoundException) {
            try {
                activity.startActivity(
                    Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$PROVIDER_PACKAGE")),
                )
            } catch (_: ActivityNotFoundException) {
                // No store and no browser: nothing to open.
            }
        }
    }
}
