package com.azm.fit

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * WID1 (D-055 C46): `com.azm.fit/home_widget`, between Dart's `MethodChannelHomeWidgetBridge` and the widgets.
 *
 * - `write` stores the snapshot ([HomeWidgetSnapshot.fromMap] refuses anything else) and redraws the widgets;
 * - `clear` deletes it (sign-out) and redraws them empty;
 * - `takeLaunchTarget` hands Dart the widget tap that started the activity, once;
 * - a tap while the app runs reaches Dart as `launch` ([onNewIntent]).
 *
 * Nothing here touches the network.
 */
class HomeWidgetChannel(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val NAME = "com.azm.fit/home_widget"
        const val ACTION_OPEN = "com.azm.fit.widget.OPEN"
        const val EXTRA_TARGET = "com.azm.fit.widget_target"
        const val TARGET_HOME = "home"
        const val TARGET_STREAK = "streak"

        /** The tap's target, or null for any other intent (only the two known values pass). */
        fun targetOf(intent: Intent?): String? =
            intent?.getStringExtra(EXTRA_TARGET)?.takeIf { it == TARGET_HOME || it == TARGET_STREAK }
    }

    private val channel = MethodChannel(messenger, NAME)
    private var pendingTarget: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    /** The intent that started the activity; kept until Dart asks for it. */
    fun onLaunchIntent(intent: Intent?) {
        targetOf(intent)?.let { pendingTarget = it }
        intent?.removeExtra(EXTRA_TARGET)
    }

    /** A tap while the activity exists (`singleTop`). */
    fun onNewIntent(intent: Intent) {
        val target = targetOf(intent) ?: return
        intent.removeExtra(EXTRA_TARGET)
        channel.invokeMethod("launch", target)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "write" -> {
                @Suppress("UNCHECKED_CAST")
                val snapshot = (call.arguments as? Map<String, Any?>)?.let { HomeWidgetSnapshot.fromMap(it) }
                if (snapshot == null) {
                    result.error("invalid_snapshot", "The widget snapshot was refused.", null)
                } else {
                    HomeWidgetStore.write(context, snapshot)
                    HomeWidgetProvider.updateAll(context)
                    result.success(null)
                }
            }
            "clear" -> {
                HomeWidgetStore.clear(context)
                HomeWidgetProvider.updateAll(context)
                result.success(null)
            }
            "takeLaunchTarget" -> {
                result.success(pendingTarget)
                pendingTarget = null
            }
            else -> result.notImplemented()
        }
    }
}
