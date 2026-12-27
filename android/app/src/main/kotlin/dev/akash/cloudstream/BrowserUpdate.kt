package dev.akash.skystream

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.webkit.WebView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The store's page of the browser engine that sites' checks run in: what "Update" opens where that
 * engine is too old (lib/core/network/clearance/browser_update.dart).
 *
 * The engine is the one in use, not always Android System WebView: Android 8 and 9 take Chrome where
 * it is installed. Only Google's own come from its store. The one that a box's maker built in
 * (`com.android.webview`, Amazon's) comes with the system, and Android 7 gets no newer one at all:
 * there is no page for those, and the app then says that the browser is too old.
 */
object BrowserUpdate {
    private const val STORE = "com.android.vending"
    private val FROM_THE_STORE = listOf("com.google.android.webview", "com.android.chrome", "com.chrome.")

    fun register(messenger: BinaryMessenger, activity: Activity) {
        MethodChannel(messenger, "skystream/browser_update").setMethodCallHandler { call, result ->
            when (call.method) {
                "isPossible" -> result.success(page(activity.packageManager) != null)
                "open" -> result.success(open(activity))
                else -> result.notImplemented()
            }
        }
    }

    private fun page(packages: PackageManager): Intent? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        return pageOf(WebView.getCurrentWebViewPackage()?.packageName, packages)
    }

    private fun open(activity: Activity): Boolean {
        val page = page(activity.packageManager) ?: return false
        return try {
            activity.startActivity(page)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    /** The store's page of [engine], or null where the store isn't there or doesn't have it. */
    fun pageOf(engine: String?, packages: PackageManager): Intent? {
        if (engine == null || FROM_THE_STORE.none(engine::startsWith)) return null
        val page = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$engine")).setPackage(STORE)
        return page.takeIf { it.resolveActivity(packages) != null }
    }
}
