package dev.akash.skyplayer.session

import android.os.Looper
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.SimpleBasePlayer
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import kotlin.math.abs

/** What the system asks for. Each is one press of a button, or one drag along the bar. */
internal interface SystemCommands {
    fun play()
    fun pause()

    /** Also when the notification is wiped away. */
    fun stop()
    fun seekTo(positionMs: Long)

    /** A skip that leads to [positionMs]. */
    fun skipTo(positionMs: Long, isForward: Boolean)
    fun next()
    fun previous()
}

/**
 * The player that the system sees. It plays nothing: it says what the engine says about itself, and hands
 * on what the system asks for. So it knows of no ExoPlayer, and outlives each.
 */
internal class SystemPlayer(private val commands: SystemCommands) : SimpleBasePlayer(Looper.getMainLooper()) {
    private var view: SystemView? = null
    private var picture: ByteArray? = null
    private var item: MediaItemData? = null

    private var place = Place(positionMs = 0, moves = false, rate = 1f, lengthMs = null)

    /**
     * Where it stands, and goes on from by itself, as Dart's clock does. A new one for each change: Media3
     * asks the last one where it was, and tells the system of a jump by that.
     */
    private class Place(
        private val positionMs: Long,
        val moves: Boolean,
        private val rate: Float,
        private val lengthMs: Long?,
    ) : PositionSupplier {
        private val sinceMs = SystemClock.elapsedRealtime()

        override fun get(): Long {
            if (!moves) return positionMs
            val onMs = ((SystemClock.elapsedRealtime() - sinceMs) * rate).toLong()
            return (positionMs + onMs).coerceAtMost(lengthMs ?: Long.MAX_VALUE)
        }
    }

    /** It stands at [positionMs], and [moves] on from there. */
    fun show(view: SystemView, positionMs: Long, moves: Boolean, picture: ByteArray?) {
        val isOther = view != this.view || picture !== this.picture
        if (!isOther && moves == place.moves && abs(place.get() - positionMs) < DRIFT_MS) return
        if (isOther) item = itemOf(view, picture)
        this.view = view
        this.picture = picture
        place = Place(positionMs, moves, view.rate, view.lengthMs)
        invalidateState()
    }

    private fun itemOf(view: SystemView, picture: ByteArray?): MediaItemData {
        val metadata = MediaMetadata.Builder()
            .setTitle(view.title)
            // The phone's controls and most watches read the one, a TV's card the other.
            .setArtist(view.line)
            .setSubtitle(view.line)
            .setArtworkData(picture, if (picture == null) null else MediaMetadata.PICTURE_TYPE_FRONT_COVER)
            .build()
        return MediaItemData.Builder(view.openId)
            .setMediaItem(MediaItem.Builder().setMediaMetadata(metadata).build())
            .setDurationUs(view.lengthMs?.times(1_000) ?: C.TIME_UNSET)
            .setIsSeekable(Button.SEEK in view.buttons)
            .setIsDynamic(view.isLive)
            .setLiveConfiguration(if (view.isLive) MediaItem.LiveConfiguration.UNSET else null)
            .build()
    }

    override fun getState(): State {
        val view = view ?: return State.Builder().build()
        return State.Builder()
            .setAvailableCommands(commandsOf(view.buttons))
            .setPlaybackState(view.state)
            .setPlayWhenReady(view.plays, PLAY_WHEN_READY_CHANGE_REASON_USER_REQUEST)
            .setPlaybackParameters(PlaybackParameters(view.rate))
            .setPlaylist(listOfNotNull(item))
            .setContentPositionMs(place)
            .setSeekBackIncrementMs(SKIP_MS)
            .setSeekForwardIncrementMs(SKIP_MS)
            .build()
    }

    private fun commandsOf(buttons: Set<Button>): Player.Commands {
        val all = Player.Commands.Builder()
            .addAll(COMMAND_GET_CURRENT_MEDIA_ITEM, COMMAND_GET_TIMELINE, COMMAND_GET_METADATA)
        for (button in buttons) {
            when (button) {
                Button.PLAY_PAUSE -> all.add(COMMAND_PLAY_PAUSE)
                Button.REPLAY -> all.add(COMMAND_SEEK_TO_DEFAULT_POSITION)
                Button.SEEK -> all.addAll(COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM, COMMAND_SEEK_BACK, COMMAND_SEEK_FORWARD)
                Button.NEXT -> all.addAll(COMMAND_SEEK_TO_NEXT, COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)
                Button.PREVIOUS -> all.addAll(COMMAND_SEEK_TO_PREVIOUS, COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM)
                Button.STOP -> all.add(COMMAND_STOP)
            }
        }
        return all.build()
    }

    override fun handleSetPlayWhenReady(playWhenReady: Boolean) = done {
        if (playWhenReady) commands.play() else commands.pause()
    }

    override fun handleStop() = done(commands::stop)

    /**
     * Next and Previous come this way too, whatever is in the playlist (`BasePlayer.ignoreSeek`). A
     * [positionMs] that isn't set is where it starts by itself.
     */
    override fun handleSeek(mediaItemIndex: Int, positionMs: Long, seekCommand: Int) = done {
        when (seekCommand) {
            COMMAND_SEEK_TO_NEXT, COMMAND_SEEK_TO_NEXT_MEDIA_ITEM -> commands.next()
            COMMAND_SEEK_TO_PREVIOUS, COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM -> commands.previous()
            COMMAND_SEEK_FORWARD, COMMAND_SEEK_BACK ->
                commands.skipTo(positionMs, isForward = seekCommand == COMMAND_SEEK_FORWARD)
            else -> commands.seekTo(positionMs.coerceAtLeast(0))
        }
    }

    private inline fun done(work: () -> Unit): ListenableFuture<*> {
        work()
        return Futures.immediateVoidFuture()
    }

    private companion object {
        /** So far the system's clock may be off. A bar on a lock screen shows no less. */
        const val DRIFT_MS = 500L
    }
}
