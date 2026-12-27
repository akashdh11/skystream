package dev.akash.skyplayer.session

import android.annotation.SuppressLint
import android.content.Context
import android.net.wifi.WifiManager
import android.os.PowerManager

/**
 * Keeps the processor and the Wi-Fi going with the screen off. Ours and not ExoPlayer's (`setWakeMode`): that
 * one lets go whenever there is no ExoPlayer or it has an error, and just then the next try is waiting.
 */
@SuppressLint("WakelockTimeout") // It is let go of when playback stops, and all but playing has its end in [Work].
internal class KeepAwake(context: Context) : Hold {
    private val processor by lazy {
        context.getSystemService(PowerManager::class.java)
            ?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, NAME)
            ?.apply { setReferenceCounted(false) }
    }

    /** Null on a TV with a cable and nothing else. The mode is Media3's (`WifiLockManager.java:148`). */
    private val wifi by lazy {
        @Suppress("DEPRECATION") // The new one only works with the screen on.
        context.applicationContext.getSystemService(WifiManager::class.java)
            ?.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, NAME)
            ?.apply { setReferenceCounted(false) }
    }

    override fun take() {
        processor?.acquire()
        wifi?.acquire()
    }

    override fun letGo() {
        processor?.release()
        wifi?.release()
    }

    private companion object {
        const val NAME = "SkyPlayer:background"
    }
}
