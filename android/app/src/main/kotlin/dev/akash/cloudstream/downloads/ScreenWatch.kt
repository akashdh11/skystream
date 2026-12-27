package dev.akash.skystream.downloads

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.PowerManager
import androidx.annotation.MainThread
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner

/**
 * What the person has before them. The app counts while a screen of it is the one that is used: in
 * the small window over another app it says nothing of the downloads, and there Android plans no job
 * for it either.
 *
 * @param screens the app's own.
 */
@MainThread
class ScreenWatch(
    private val app: Context,
    private val screens: Set<LifecycleOwner>,
    private val changed: (Look) -> Unit,
) : BroadcastReceiver() {
    /** Whether the screen itself is watched. The app's own screens always tell of a change. */
    var isOn = false
        set(now) {
            if (now == field) return
            field = now
            if (now) {
                // Only the system can send these two, so nobody else reaches it.
                app.registerReceiver(
                    this,
                    IntentFilter(Intent.ACTION_SCREEN_OFF).apply { addAction(Intent.ACTION_SCREEN_ON) },
                )
                look()
            } else {
                app.unregisterReceiver(this)
            }
        }

    fun look() = changed(
        when {
            screens.any { it.lifecycle.currentState == Lifecycle.State.RESUMED } -> Look.app
            app.getSystemService(PowerManager::class.java).isInteractive -> Look.elsewhere
            else -> Look.off
        }
    )

    override fun onReceive(context: Context, intent: Intent) = look()
}
