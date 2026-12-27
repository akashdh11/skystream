package dev.akash.skyplayer.session

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.media3.session.MediaSession
import dev.akash.skyplayer.MainClock
import dev.akash.skyplayer.net.DohServer
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage

/**
 * What the system has of one player: a media session, and the service that lets it play on behind other
 * apps. It is told what Dart is told, and hands on what the system asks for.
 *
 * There is a session while something is open that has a title, over every rebuild and from one open to the
 * next, and none for a player without metadata: a preview that runs beside a list leaves the headset's
 * buttons to whom they belong. So does a film that waits for the app to come back: Play would not start it, but
 * somebody may want to hear something else meanwhile. And so does a film without the service: Android 15 and later
 * give it no sound from behind other apps. With two players [place] says whose they are.
 *
 * For the main thread.
 */
internal class SkySession(
    private val context: Context,
    private val place: SessionPlace,
    private val commands: SystemCommands,
    private val time: MainClock,
    /** What plays behind other apps is over: it has ended, was stopped, or has waited too long. */
    private val onOver: () -> Unit,
) : SessionHolder {
    /** What the app says about the title. After a change of it [tell]. It outlives an open. */
    var metadata: MediaMetadataMessage? = null

    /** Whether the viewer wants it to play on in the background. After a change of it [tell]. */
    var playsInBackground = false

    /** Whether the app is on the screen. After a change of it [tell]. */
    var isOnScreen = true

    /**
     * Whether nobody listens any more until the app is on the screen: its small window was closed, or the TV switched
     * off. That is no pause that somebody may end from the lock screen. After a change of it [tell].
     */
    var isOver = false

    /** The resolver that the viewer has chosen, for the picture. */
    var doh: DohServer? = null

    private var now: SnapshotMessage? = null
    private var player: SystemPlayer? = null
    private var buttons = emptySet<Button>()

    /** Null while the system knows nothing of this player. */
    var media: MediaSession? = null
        private set

    private val artwork = Artwork(post = { time.later(0, it) }, onNews = ::show)
    private val service = PlaybackServiceHold(context, session = { media }, onSwipedAway = commands::stop)
    private val background = Background(time, service, KeepAwake(context), onTimeUp = ::tell)

    /** Whether something of it plays behind other apps, or did until just now. Nothing else can be over. */
    private var isHeard = false

    /** In a turn of its own: it leads to the next [tell]. */
    private val over = Runnable {
        if (isOnScreen || now?.let(::lasts) != false) return@Runnable
        isHeard = false
        onOver()
    }
    private val tellsAgain = Runnable(::tell)

    /** Dart was told [now]. */
    fun tell(now: SnapshotMessage) {
        val before = this.now
        this.now = now
        val isOpen = now.state != PlaybackStateMessage.IDLE
        val starts = !now.paused && (before == null || before.paused || before.openId != now.openId)
        val isWanted = isOpen && lasts(now)
        if (isWanted) place.enter(this, starts) else place.leave(this)
        show()
        time.cancel(over)
        isHeard = isWanted || isHeard && !isOnScreen
        if (isHeard && !isWanted) time.later(0, over)
    }

    /** Playing on needs a notification, and that a session, whatever there is to say in it. */
    private fun lasts(now: SnapshotMessage) =
        if (isOnScreen) playsInBackground || metadata != null else !isOver && background.lastsFor(workOf(now))

    private fun workOf(now: SnapshotMessage) =
        if (playsInBackground) workOf(now.state, now.paused, metadata?.hasNext == true) else Work.NONE

    /** Something that was set here is new. */
    fun tell() {
        now?.let(::tell)
    }

    /** Stop was pressed, or the notification wiped away. */
    fun dismissed() {
        background.end(isForGood = true)
        // The session may go with it, and this is one of its own calls.
        time.later(0, tellsAgain)
    }

    override fun holds() {
        val player = SystemPlayer(commands).also { this.player = it }
        show()
        media = MediaSession.Builder(context, player)
            .setId("sky-player-${++made}")
            .apply { opensTheApp()?.let(::setSessionActivity) }
            .build()
            .also(place::has)
        show()
    }

    override fun yields() {
        background.end(isForGood = isOnScreen)
        place.has(null)
        media?.release()
        media = null
        player = null
    }

    fun end() {
        place.leave(this)
        time.cancel(over)
        time.cancel(tellsAgain)
        artwork.end()
        now = null
    }

    private fun show() {
        val now = now ?: return
        val player = player ?: return
        // Without a service there is no notification to show it. It stays for the way back.
        artwork.show(metadata?.artworkUri?.takeIf { playsInBackground }, doh)
        val view = systemViewOf(now, metadata)
        player.show(view, now.positionMs, now.playing, artwork.picture)
        if (media == null) return
        // Media3 takes no notice when only they change.
        if (view.buttons != buttons) service.refresh()
        buttons = view.buttons
        background.does(workOf(now), isUnseen = !isOnScreen)
    }

    /** What a tap on the notification does. */
    private fun opensTheApp(): PendingIntent? {
        val packages = context.packageManager
        val intent = packages.getLaunchIntentForPackage(context.packageName)
            ?: packages.getLeanbackLaunchIntentForPackage(context.packageName) ?: return null
        // As from the launcher: the app as it was left, and no second one.
        intent.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getActivity(context, 0, intent, flags)
    }

    private companion object {
        /** Media3 wants no two of a process to have the same name, whichever Flutter engine they are in. */
        var made = 0
    }
}
