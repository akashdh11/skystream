package dev.akash.skyplayer

import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration

/** Whether this device is a TV: Android runs in its TV mode, or has the interface of one. */
internal fun isTv(context: Context): Boolean {
    val uiMode = context.getSystemService(UiModeManager::class.java)?.currentModeType
    return uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
        context.packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
}

/**
 * Whether it is a phone or a tablet, as far as can be told. Some TV boxes say nowhere that they are one, but most of them
 * have no touch screen.
 */
internal fun isHandheld(context: Context): Boolean =
    !isTv(context) && context.packageManager.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN)
