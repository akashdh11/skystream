package dev.akash.skyplayer.session

import androidx.media3.common.Player
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.FAILED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.IDLE
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.session.Button.NEXT
import dev.akash.skyplayer.session.Button.PLAY_PAUSE
import dev.akash.skyplayer.session.Button.PREVIOUS
import dev.akash.skyplayer.session.Button.REPLAY
import dev.akash.skyplayer.session.Button.SEEK
import dev.akash.skyplayer.session.Button.STOP
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

internal fun snapshot(
    state: PlaybackStateMessage,
    paused: Boolean = false,
    positionMs: Long = 0,
    durationMs: Long = 0,
    isSeekable: Boolean = false,
    isLive: Boolean = false,
    rate: Double = 1.0,
) = SnapshotMessage(
    openId = 7,
    seekId = 0,
    state = state,
    paused = paused,
    positionMs = positionMs,
    playing = state == READY && !paused,
    rate = rate,
    durationMs = durationMs,
    bufferedMs = positionMs,
    isSeekable = isSeekable,
    isLive = isLive,
    atLiveEdge = isLive,
    volume = 1.0,
    route = "media3",
)

class SystemViewTest {
    private val film = MediaMetadataMessage("A film", hasNext = false, hasPrevious = false, canSeek = true)
    private val episode = MediaMetadataMessage("A show", hasNext = true, hasPrevious = true, canSeek = true, subtitle = "S1 E2")

    @Test
    fun `it buffers while it opens and stalls, and never says that it plays then`() {
        val states = PlaybackStateMessage.entries.associateWith { systemViewOf(snapshot(it), film).state }
        assertEquals(
            mapOf(
                IDLE to Player.STATE_IDLE,
                OPENING to Player.STATE_BUFFERING,
                READY to Player.STATE_READY,
                BUFFERING to Player.STATE_BUFFERING,
                ENDED to Player.STATE_ENDED,
                FAILED to Player.STATE_IDLE,
            ),
            states,
        )
    }

    @Test
    fun `a button that does nothing isn't shown`() {
        fun buttons(state: PlaybackStateMessage, isSeekable: Boolean, metadata: MediaMetadataMessage? = film) =
            systemViewOf(snapshot(state, isSeekable = isSeekable), metadata).buttons
        assertEquals(emptySet<Button>(), buttons(IDLE, isSeekable = false, episode))
        assertEquals(setOf(STOP, PLAY_PAUSE), buttons(OPENING, isSeekable = false))
        assertEquals(setOf(STOP, PLAY_PAUSE, SEEK), buttons(READY, isSeekable = true))
        assertEquals(setOf(STOP, PLAY_PAUSE), buttons(READY, isSeekable = false))
        assertEquals(setOf(STOP, PLAY_PAUSE, SEEK), buttons(BUFFERING, isSeekable = true, metadata = null))
        assertEquals(setOf(STOP, PLAY_PAUSE, SEEK, NEXT, PREVIOUS), buttons(READY, isSeekable = true, episode))
        // Play begins again there, where that can be.
        assertEquals(setOf(STOP, PLAY_PAUSE, SEEK, REPLAY), buttons(ENDED, isSeekable = true))
        assertEquals(setOf(STOP), buttons(ENDED, isSeekable = false))
        // The app may still go to another episode, or to another source of this one.
        assertEquals(setOf(STOP, PLAY_PAUSE, NEXT, PREVIOUS), buttons(FAILED, isSeekable = false, episode))
    }

    @Test
    fun `a seek is offered only where the app allows it, too`() {
        val whole = film.copy(canSeek = false)
        fun buttons(state: PlaybackStateMessage) = systemViewOf(snapshot(state, isSeekable = true), whole).buttons
        assertEquals(setOf(STOP, PLAY_PAUSE), buttons(READY))
        assertEquals(setOf(STOP, PLAY_PAUSE), buttons(BUFFERING))
        // From its start such a film plays.
        assertEquals(setOf(STOP, PLAY_PAUSE, REPLAY), buttons(ENDED))
    }

    @Test
    fun `the length is the engine's, or else the app's, and a channel has none`() {
        val said = MediaMetadataMessage("A film", hasNext = false, hasPrevious = false, canSeek = true, durationMs = 90_000)
        fun length(now: SnapshotMessage) = systemViewOf(now, said).lengthMs
        assertEquals(60_000L, length(snapshot(READY, durationMs = 60_000)))
        assertEquals(90_000L, length(snapshot(OPENING)))
        assertNull(length(snapshot(READY, isLive = true, durationMs = 60_000)))
        assertNull(systemViewOf(snapshot(READY), film).lengthMs)
        // It has run on past it.
        assertNull(length(snapshot(READY, positionMs = 95_000)))
    }

    @Test
    fun `title, line, pause and speed are as Dart has them`() {
        systemViewOf(snapshot(READY, paused = true, rate = 1.5), episode).run {
            assertEquals(listOf("A show", "S1 E2"), listOf(title, line))
            assertEquals(false, plays)
            assertEquals(1.5f, rate)
            assertEquals(7L, openId)
        }
        systemViewOf(snapshot(READY), null).run { assertEquals(listOf(null, null), listOf(title, line)) }
    }

    @Test
    fun `after a failure Play and Pause on one button is Play, for Media3 takes it for the other of the two`() {
        val plays = PlaybackStateMessage.entries.filter { systemViewOf(snapshot(it), film).plays }
        assertEquals(PlaybackStateMessage.entries - FAILED, plays)
    }
}
