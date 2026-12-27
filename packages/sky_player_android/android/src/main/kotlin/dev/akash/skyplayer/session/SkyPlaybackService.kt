package dev.akash.skyplayer.session

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Binder
import android.os.IBinder
import android.util.Log
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService

private const val TAG = "SkyPlayer"

/**
 * Tells Android that a film plays on behind other apps, and shows it: with a notification that has its title,
 * its picture and its buttons. Without that Android cuts the app's network after seconds and ends it soon.
 *
 * It lives only as long as [PlaybackServiceHold] wants it. Media3 makes it a foreground service, and shows
 * the notification, as soon as it has a session that plays. Without the permission to show notifications it
 * runs all the same.
 */
internal class SkyPlaybackService : MediaSessionService() {
    /** What the engine asks for it with. Nobody else can: it isn't exported. */
    inner class Local : Binder() {
        val service get() = this@SkyPlaybackService
    }

    /** Called when the viewer wipes the app away. */
    private var onSwipedAway: (() -> Unit)? = null

    override fun onCreate() {
        super.onCreate()
        setListener(object : Listener {
            /** It plays on for as long as Android lets it. */
            override fun onForegroundServiceStartNotAllowedException() {
                Log.w(TAG, "Android doesn't allow playback in the background to start now")
            }
        })
    }

    override fun onBind(intent: Intent?): IBinder? =
        if (intent?.action == LOCAL) Local() else super.onBind(intent)

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = sessions.firstOrNull()

    fun show(session: MediaSession, onSwipedAway: () -> Unit) {
        this.onSwipedAway = onSwipedAway
        addSession(session)
    }

    /** Takes the notification away, and ends. The session stays: it is the player's. */
    fun end() {
        onSwipedAway = null
        // The notification goes with the last of them.
        sessions.forEach(::removeSession)
        stopSelf()
    }

    /**
     * Not Media3's START_STICKY: when Android has ended the process there is no player any more, and a
     * service that comes back would be an empty one.
     */
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        if (sessions.isEmpty()) stopSelf()
        return START_NOT_STICKY
    }

    /** Media3 would let it play on. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        onSwipedAway?.invoke()
        end()
    }

    override fun onDestroy() {
        clearListener()
        super.onDestroy()
    }

    companion object {
        const val LOCAL = "dev.akash.skyplayer.session.LOCAL"
    }
}

/**
 * Has the service there for [session] while it is taken.
 *
 * It is bound, not started: that is allowed at any time, and it isn't tied to a moment in which it has to
 * be in the foreground. Media3 starts it, and has it there in the same breath.
 */
internal class PlaybackServiceHold(
    private val context: Context,
    private val session: () -> MediaSession?,
    private val onSwipedAway: () -> Unit,
) : Hold {
    private var connection: Connection? = null

    override fun take() {
        if (connection != null) return
        val next = Connection()
        connection = next
        val intent = Intent(context, SkyPlaybackService::class.java).setAction(SkyPlaybackService.LOCAL)
        val isThere = try {
            context.bindService(intent, next, Context.BIND_AUTO_CREATE)
        } catch (_: SecurityException) {
            false
        }
        if (!isThere) Log.w(TAG, "The service for playback in the background doesn't come")
    }

    /** Draws the notification once more, if there is one. */
    fun refresh() {
        connection?.service?.triggerNotificationUpdate()
    }

    override fun letGo() {
        val old = connection ?: return
        connection = null
        old.service?.end()
        context.unbindService(old)
    }

    private inner class Connection : ServiceConnection {
        var service: SkyPlaybackService? = null
            private set

        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            // It may have been let go of meanwhile.
            if (connection !== this) return
            // Null where a test has no service. The film plays on all the same.
            val service = (binder as? SkyPlaybackService.Local)?.service ?: return
            this.service = service
            session()?.let { service.show(it, onSwipedAway) }
        }

        /** Only when the process ends, and this with it. */
        override fun onServiceDisconnected(name: ComponentName?) {
            service = null
        }
    }
}
