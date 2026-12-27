package dev.akash.skystream.downloads

import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log

/**
 * Keeps the process below Android 14 ([DownloadHosts]). The system starts it again after it has
 * ended the process. Swiping the app out of the recent apps doesn't end it.
 */
class TransferService : Service(), DownloadHost {
    /** The newest start, and 0 before the first. */
    private var lastStart = 0

    /** Always: a service that isn't seen in its first seconds brings the app down. */
    override val isShown = true

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStart = startId
        val system = AndroidSystem.of(this)
        system.hostComes()
        // Before all else, and whatever becomes of it: each start wants to be seen.
        if (!isInForeground(system.notice)) {
            stopSelf(startId)
            system.hosts.serviceIsRefused()
            return START_NOT_STICKY
        }
        system.hosts.arrived(this)
        // Also when it has just ended: a service that has stopped itself isn't started again.
        return START_STICKY
    }

    /**
     * From 12 on it can throw, though the service itself was allowed to start. And an app that the
     * person has restricted isn't told at all.
     */
    private fun isInForeground(notice: DownloadNotice): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(DownloadNotice.NOW, notice.ofNow(), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            foregroundServiceType != ServiceInfo.FOREGROUND_SERVICE_TYPE_NONE
        } else {
            startForeground(DownloadNotice.NOW, notice.ofNow())
            true
        }
    } catch (error: RuntimeException) {
        Log.w("Downloads", "The service may not stay (${error.javaClass.simpleName})")
        false
    }

    override fun show() = getSystemService(NotificationManager::class.java)
        .notify(DownloadNotice.NOW, AndroidSystem.of(this).notice.ofNow())

    override fun end(again: Boolean) {
        // Taken away and shown again it could be gone for good: the first of the two comes later.
        val stays = AndroidSystem.of(this).notice.staysAlone
        stopForeground(if (stays) STOP_FOREGROUND_DETACH else STOP_FOREGROUND_REMOVE)
        // Only the start that is known: one still on its way needs the service to be seen.
        stopSelf(lastStart)
    }

    /**
     * After our own [end] it isn't the host any more, and nobody hears of it. Android has taken the
     * notification away before it calls this, so "Paused" can be shown again from here.
     *
     * One without a start was begun again by the system, and taken back at once: Android 9 does that
     * when it has just ended the process for its memory.
     */
    override fun onDestroy() {
        super.onDestroy()
        val hosts = AndroidSystem.of(this).hosts
        if (lastStart == 0) hosts.serviceNeverCame() else hosts.ended(this)
    }

    companion object {
        /** Asks for it. False when Android refuses, as from 12 on while the app isn't on the screen. */
        fun start(app: Context): Boolean = try {
            val service = Intent(app, TransferService::class.java)
            // Null: Android has found none that it could start, and none comes.
            null != if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) app.startForegroundService(service)
            else app.startService(service)
        } catch (error: RuntimeException) {
            Log.w("Downloads", "No service (${error.javaClass.simpleName})")
            false
        }
    }
}
