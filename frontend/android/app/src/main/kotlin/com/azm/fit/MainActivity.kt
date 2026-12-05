package com.azm.fit

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    // HC1 (RFC-0006): AZM's Health Connect channel, bound to this activity for the permission screen.
    private var healthConnect: HealthConnectChannel? = null
    // PF6 (D-056 Q6): the feedback, store and TTS-settings intents.
    private var deviceSettings: DeviceSettingsChannel? = null
    // WID1 (D-055 C46): the home-screen widgets' snapshot and taps.
    private var homeWidget: HomeWidgetChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        healthConnect = HealthConnectChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        deviceSettings = DeviceSettingsChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        homeWidget = HomeWidgetChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger).also {
            it.onLaunchIntent(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        homeWidget?.onNewIntent(intent)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        healthConnect?.dispose()
        healthConnect = null
        deviceSettings?.dispose()
        deviceSettings = null
        homeWidget?.dispose()
        homeWidget = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Health Connect's permission contract is started with startActivityForResult (RFC-0006 §C.3).")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (healthConnect?.onActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }
}
