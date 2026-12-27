package dev.akash.skystream

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * A Wi-Fi that first wants a sign-in on a page, as a hotel's does
 * (lib/common/net/sign_in_probe.dart).
 *
 * - `isWanted`: whether Android has found such a page in front of the network in use. While the
 *   device has another way to the internet, that one is in use, and nothing is wanted.
 * - `open`: opens the system's Wi-Fi settings, where a tap on the network leads to its page, and
 *   answers whether it could. Which page that is Android tells only its own apps
 *   (`LinkProperties.getCaptivePortalData` is hidden, and null without NETWORK_SETTINGS).
 */
object SignIn {
    const val CHANNEL = "skystream/sign_in"

    fun register(messenger: BinaryMessenger, activity: Activity) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isWanted" -> result.success(isWanted(activity.getSystemService(ConnectivityManager::class.java)))
                "open" -> result.success(open(activity))
                else -> result.notImplemented()
            }
        }
    }

    fun isWanted(connectivity: ConnectivityManager?): Boolean = try {
        connectivity?.activeNetwork
            ?.let(connectivity::getNetworkCapabilities)
            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_CAPTIVE_PORTAL) == true
    } catch (_: RuntimeException) {
        // Some devices throw here without a reason.
        false
    }

    fun open(activity: Activity): Boolean {
        val settings = Intent(Settings.ACTION_WIFI_SETTINGS)
        // A TV's stand-in for a window it doesn't have only says so.
        val opensAt = settings.resolveActivity(activity.packageManager)?.packageName
        if (opensAt?.endsWith(DeviceStorage.STAND_INS) == true) return false
        return try {
            activity.startActivity(settings)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }
}
