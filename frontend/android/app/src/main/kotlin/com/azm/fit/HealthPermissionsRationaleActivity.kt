package com.azm.fit

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * HC1 (RFC-0006 §C.2, TM-38): the privacy-policy entry Health Connect's permission screen opens (Android 13 and
 * lower through `ACTION_SHOW_PERMISSIONS_RATIONALE`, Android 14+ through the `VIEW_PERMISSION_USAGE` alias).
 *
 * It opens the hosted privacy policy, the same URL as in Play Console, and finishes. It never reads the incoming
 * intent's data or extras and never starts Flutter. Without an https:// URL (`azm_privacy_policy_url` is empty
 * until S21 provides one) it opens nothing; the Health Connect flag is then off in release builds anyway.
 */
class HealthPermissionsRationaleActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val url = getString(R.string.azm_privacy_policy_url)
        if (url.startsWith("https://")) {
            try {
                startActivity(
                    Intent(Intent.ACTION_VIEW, Uri.parse(url))
                        .addCategory(Intent.CATEGORY_BROWSABLE)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            } catch (_: ActivityNotFoundException) {
                // No browser on the device: nothing to open.
            }
        }
        finish()
    }
}
