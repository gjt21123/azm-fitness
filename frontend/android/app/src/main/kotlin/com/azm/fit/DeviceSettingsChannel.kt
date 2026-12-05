package com.azm.fit

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * PF6 (D-056 Q6, p117/p126): `com.azm.fit/device_settings`, the Android intents behind Settings' Feedback, Suggest
 * and Rate rows and Voice Options' engine rows. Dart's `MethodChannelDeviceSettings` is its only caller.
 *
 * Every call only starts a system or store screen, or reads the installed TTS engines; nothing is sent anywhere by
 * AZM. A call that finds no activity to start answers `false` so Dart can show its fallback.
 */
class DeviceSettingsChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val NAME = "com.azm.fit/device_settings"

        /** The phone's "Text-to-speech output" page (not a public constant, but stable since Android 4). */
        const val ACTION_TTS_SETTINGS = "com.android.settings.TTS_SETTINGS"
    }

    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ttsEngines" -> result.success(ttsEngines())
            "defaultTtsEngine" -> result.success(defaultTtsEngine())
            "openTtsSettings" -> result.success(start(Intent(ACTION_TTS_SETTINGS)))
            "installTtsData" -> {
                val intent = Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)
                (call.argument<String>("engine"))?.let { intent.setPackage(it) }
                result.success(start(intent))
            }
            "findTtsEngines" -> result.success(
                startStore(
                    "market://search?q=text%20to%20speech&c=apps",
                    "https://play.google.com/store/search?q=text%20to%20speech&c=apps",
                ),
            )
            "sendEmail" -> {
                val address = call.argument<String>("address")
                val subject = call.argument<String>("subject") ?: ""
                if (address.isNullOrEmpty()) {
                    result.success(false)
                } else {
                    val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")).apply {
                        putExtra(Intent.EXTRA_EMAIL, arrayOf(address))
                        putExtra(Intent.EXTRA_SUBJECT, subject)
                    }
                    result.success(start(intent))
                }
            }
            "openStoreListing" -> {
                val id = activity.packageName
                result.success(startStore("market://details?id=$id", "https://play.google.com/store/apps/details?id=$id"))
            }
            else -> result.notImplemented()
        }
    }

    /** The engine the phone's text-to-speech settings name as preferred, or null. */
    private fun defaultTtsEngine(): String? =
        Settings.Secure.getString(activity.contentResolver, Settings.Secure.TTS_DEFAULT_SYNTH)

    /** The installed engines (the services that answer `TTS_SERVICE`, visible through the manifest's query). */
    private fun ttsEngines(): List<Map<String, String>> {
        val pm = activity.packageManager
        @Suppress("DEPRECATION")
        val services = pm.queryIntentServices(Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE), 0)
        return services.mapNotNull { info ->
            val service = info.serviceInfo ?: return@mapNotNull null
            mapOf("name" to service.packageName, "label" to info.loadLabel(pm).toString())
        }.distinctBy { it["name"] }
    }

    private fun start(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    /** The Play Store app first, then the browser. */
    private fun startStore(market: String, web: String): Boolean =
        start(Intent(Intent.ACTION_VIEW, Uri.parse(market)).setPackage("com.android.vending")) ||
            start(Intent(Intent.ACTION_VIEW, Uri.parse(web)).addCategory(Intent.CATEGORY_BROWSABLE))
}
