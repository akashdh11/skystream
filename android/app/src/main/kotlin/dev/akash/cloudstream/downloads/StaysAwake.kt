package dev.akash.skystream.downloads

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager
import androidx.annotation.MainThread

/** Keeps the processor and the Wi-Fi awake, for as long as the [Keeper] says. */
@MainThread
class StaysAwake(private val app: Context) {
    private var processor: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null

    fun keep(processor: Boolean, wifi: Boolean) {
        if (processor != (this.processor != null)) {
            this.processor?.release()
            this.processor = if (processor) processorLock() else null
        }
        if (wifi != (this.wifi != null)) {
            this.wifi?.release()
            this.wifi = if (wifi) wifiLock() else null
        }
    }

    // It has no time limit: the Keeper gives it back, and the system does when the process ends.
    @Suppress("WakelockTimeout")
    private fun processorLock() = app.getSystemService(PowerManager::class.java)
        .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, TAG)
        .apply {
            setReferenceCounted(false)
            acquire()
        }

    /**
     * From Android 14 on there is none: this lock has become the one for games there, which only
     * counts while its app is on the screen (WifiManager.WIFI_MODE_FULL_HIGH_PERF).
     */
    private fun wifiLock(): WifiManager.WifiLock? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return null
        @Suppress("DEPRECATION")
        return app.getSystemService(WifiManager::class.java)
            ?.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, TAG)
            ?.apply {
                setReferenceCounted(false)
                acquire()
            }
    }

    private companion object {
        const val TAG = "skystream:downloads"
    }
}
