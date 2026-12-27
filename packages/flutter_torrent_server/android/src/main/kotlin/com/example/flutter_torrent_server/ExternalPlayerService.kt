package com.example.flutter_torrent_server

import android.annotation.TargetApi
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import android.util.Log

/** The `<meta-data>` of the app's manifest that names its notifications' icon. */
private const val ICON_KEY = "dev.akash.skystream.notification_icon"

private const val CHANNEL_ID = "torrents"

/** 5200 to 5209 are this package's in the app. */
private const val NOTIFICATION_ID = 5200

/**
 * Keeps the app's process running while an external player plays a torrent
 * from the TorrServer in it: Android freezes a process soon after another app
 * has come to the front, unless a foreground service runs in it.
 *
 * Only the shell: [ExternalHold] says when it runs and when it ends. Swiping
 * the app out of the recent apps doesn't end it, as the other player plays on.
 */
internal class ExternalPlayerService : Service(), HoldPlace {
    private val hold get() = ExternalHold.instance

    private var lastStart = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStart = startId
        hold.started(this)
        return START_NOT_STICKY
    }

    /** Android 14's time limit. */
    override fun onTimeout(startId: Int) = hold.stop()

    /**
     * Android 15's: six hours a day for this type of service, and the app is
     * ended if it goes on for more than a few seconds after.
     */
    override fun onTimeout(startId: Int, fgsType: Int) = hold.stop()

    override fun onDestroy() {
        hold.gone(this)
        super.onDestroy()
    }

    override fun show(words: HoldWords?) {
        val notification = notification(words)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
            // An app's own limits let Android ignore the call without a word.
            check(foregroundServiceType != 0) { "Android has ignored it" }
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    override fun leave() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        // Only the start that is known: one still on its way needs the service
        // for its startForeground.
        stopSelf(lastStart)
    }

    override fun log(line: String) {
        val debuggable = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (debuggable) Log.d("ExternalHold", line)
    }

    private fun notification(words: HoldWords?): Notification {
        val appName = applicationInfo.loadLabel(packageManager)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            makeChannel(words?.channel, appName)
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        }
        builder
            .setSmallIcon(icon())
            .setContentTitle(words?.title ?: appName)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(false)
            .setOngoing(true)
        packageManager.getLaunchIntentForPackage(packageName)?.let { app ->
            builder.setContentIntent(
                PendingIntent.getActivity(this, 0, app, PendingIntent.FLAG_IMMUTABLE),
            )
        }
        if (words != null) {
            val stop = PendingIntent.getBroadcast(
                this,
                0,
                Intent(this, ExternalPlayerStop::class.java),
                PendingIntent.FLAG_IMMUTABLE,
            )
            builder
                .setContentText(words.text)
                // More than one line of it, once it is opened.
                .setStyle(Notification.BigTextStyle().bigText(words.text))
                .addAction(Notification.Action.Builder(null as Icon?, words.stop, stop).build())
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12 and later may wait 10 s with it else.
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder.build()
    }

    /**
     * The channel, silent and without a badge. One that is there takes [name],
     * as the app's language may be another by now, but never [appName].
     */
    @TargetApi(Build.VERSION_CODES.O)
    private fun makeChannel(name: String?, appName: CharSequence) {
        val manager = getSystemService(NotificationManager::class.java)
        if (name == null && manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            name ?: appName,
            NotificationManager.IMPORTANCE_LOW,
        )
        channel.setShowBadge(false)
        manager.createNotificationChannel(channel)
    }

    /** The app's own icon for notifications, or one of Android's. */
    private fun icon(): Int {
        // Without the flag Android leaves the meta-data out.
        val app = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
        val own = app.metaData?.getInt(ICON_KEY) ?: 0
        return if (own != 0) own else android.R.drawable.ic_media_play
    }

    companion object {
        /** Asks Android for the service. Throws when it refuses, as from the background. */
        fun start(context: Context) {
            val service = Intent(context, ExternalPlayerService::class.java)
            val found = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(service)
            } else {
                context.startService(service)
            }
            checkNotNull(found) { "The service isn't there" }
        }
    }
}

/** The notification's button. */
internal class ExternalPlayerStop : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = ExternalHold.instance.stop()
}
