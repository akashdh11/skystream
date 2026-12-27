package dev.akash.skyplayer

import androidx.media3.common.Player.PLAYBACK_SUPPRESSION_REASON_NONE
import androidx.media3.common.Player.PLAYBACK_SUPPRESSION_REASON_SCRUBBING
import androidx.media3.common.Player.PLAYBACK_SUPPRESSION_REASON_TRANSIENT_AUDIO_FOCUS_LOSS
import androidx.media3.common.Player.PLAYBACK_SUPPRESSION_REASON_UNSUITABLE_AUDIO_OUTPUT
import androidx.media3.common.Player.STATE_BUFFERING
import androidx.media3.common.Player.STATE_ENDED
import androidx.media3.common.Player.STATE_IDLE
import androidx.media3.common.Player.STATE_READY
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.FAILED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import org.junit.Assert.assertEquals
import org.junit.Test

class StateRulesTest {
    /** [before] is the state until the first `ready` of an open, [after] the one from then on. */
    private fun assertState(
        what: String,
        media3: Int?,
        before: PlaybackStateMessage,
        after: PlaybackStateMessage = before,
        waitsForPicture: Boolean = false,
        isEnd: Boolean? = null,
        hasFailed: Boolean = false,
    ) {
        for ((hasBeenReady, expected) in listOf(false to before, true to after)) {
            assertEquals(
                "$what, has been ready: $hasBeenReady",
                expected,
                stateOf(hasFailed, isEnd, media3, waitsForPicture, hasBeenReady),
            )
        }
    }

    @Test
    fun `the state follows Media3 and the picture`() {
        assertState("no ExoPlayer yet, or none for the moment", null, OPENING, BUFFERING)
        assertState("it is prepared again after an error", STATE_IDLE, OPENING, BUFFERING)
        assertState("it waits for data", STATE_BUFFERING, OPENING, BUFFERING)
        assertState("it waits for data and for a picture", STATE_BUFFERING, OPENING, BUFFERING, waitsForPicture = true)
        assertState("it could play, but shows nothing", STATE_READY, OPENING, BUFFERING, waitsForPicture = true)
        assertState("the picture is up", STATE_READY, READY)
        assertState("it is through", STATE_ENDED, ENDED)
        assertState("it is through without a picture", STATE_ENDED, ENDED, waitsForPicture = true)
    }

    @Test
    fun `who knows better than Media3 has the last word on the end`() {
        assertState("a connection that broke off looks like the end", STATE_ENDED, OPENING, BUFFERING, isEnd = false)
        assertState("the end came as an error", STATE_IDLE, ENDED, isEnd = true)
        assertState("no end, and it plays", STATE_READY, READY, isEnd = false)
    }

    @Test
    fun `what was given up has failed, whatever else is known`() {
        for (media3 in listOf(null, STATE_IDLE, STATE_BUFFERING, STATE_READY, STATE_ENDED)) {
            assertState("Media3 says $media3", media3, FAILED, hasFailed = true)
            assertState("Media3 says $media3, at the end", media3, FAILED, hasFailed = true, isEnd = true)
        }
    }

    @Test
    fun `a picture is waited for where one can come and be seen`() {
        fun waits(
            isDrawn: Boolean = false,
            hasPictureTrack: Boolean = true,
            hasView: Boolean = true,
            isInBackground: Boolean = false,
            waitedMs: Long = 0,
        ) = waitsForPicture(isDrawn, hasPictureTrack, hasView, isInBackground, waitedMs)

        assertEquals("none has come yet", true, waits())
        assertEquals("it is there", false, waits(isDrawn = true))
        assertEquals("only sound", false, waits(hasPictureTrack = false))
        assertEquals("nothing to show it on", false, waits(hasView = false))
        assertEquals("off the screen", false, waits(isInBackground = true))
        assertEquals("nearly two seconds", true, waits(waitedMs = 1_999))
        assertEquals("two seconds: nobody will tell of it any more", false, waits(waitedMs = 2_000))
    }

    @Test
    fun `it is paused by the viewer and by what holds the sound back, not by a drag along the bar`() {
        for ((what, suppression, whileWanted) in listOf(
            Triple("nothing holds it back", PLAYBACK_SUPPRESSION_REASON_NONE, false),
            Triple("a call", PLAYBACK_SUPPRESSION_REASON_TRANSIENT_AUDIO_FOCUS_LOSS, true),
            Triple("a watch without headphones", PLAYBACK_SUPPRESSION_REASON_UNSUITABLE_AUDIO_OUTPUT, true),
            Triple("a drag along the bar", PLAYBACK_SUPPRESSION_REASON_SCRUBBING, false),
        )) {
            assertEquals(what, whileWanted, isPaused(isWanted = true, suppression))
            assertEquals("$what, paused by the viewer", true, isPaused(isWanted = false, suppression))
        }
    }

    @Test
    fun `it plays while its position moves`() {
        assertEquals(true, isPlaying(READY, media3Plays = true, hasMoved = true))
        assertEquals("paused", false, isPlaying(READY, media3Plays = false, hasMoved = true))
        assertEquals("the sound has yet to start", false, isPlaying(READY, media3Plays = true, hasMoved = false))
        for (state in listOf(OPENING, BUFFERING, ENDED, FAILED)) {
            assertEquals("$state", false, isPlaying(state, media3Plays = true, hasMoved = true))
        }
    }

    // How long it is.

    private val online = Length(isOnline = true)
    private val onDevice = Length(isOnline = false)

    @Test
    fun `a length holds up to the end, and a little beyond`() {
        for (length in listOf(online, onDevice)) {
            assertEquals("not known yet", 0, length.of(null, 0))
            assertEquals(60_000, length.of(60_000, 0))
            assertEquals("not known for a moment", 0, length.of(null, 30_000))
            assertEquals(60_000, length.of(60_000, 59_999))
            assertEquals("sound that goes on behind the picture", 60_000, length.of(60_000, 65_000))
        }
    }

    @Test
    fun `a length that the position has passed is none, for good`() {
        for (length in listOf(online, onDevice)) {
            assertEquals(60_000, length.of(60_000, 65_000))
            assertEquals(0, length.of(60_000, 65_001))
            assertEquals("back before it", 0, length.of(60_000, 1_000))
        }
    }

    @Test
    fun `a length that grows while an online file plays is none, for good`() {
        // An MP4 with an index per fragment: each tells of what has come so far.
        assertEquals(2_000, online.of(2_000, 0))
        assertEquals(0, online.of(4_000, 0))
        assertEquals(0, online.of(6_000, 100))
        assertEquals("all of it has come", 0, online.of(6_000, 200))

        assertEquals(2_000, onDevice.of(2_000, 0))
        assertEquals("on the device it is there at once", 4_000, onDevice.of(4_000, 0))
    }

    @Test
    fun `a length that grows in small steps is none either`() {
        assertEquals(500, online.of(500, 0))
        val told = listOf(1_000L, 1_500L, 2_000L, 2_500L).map { online.of(it, 0) }
        assertEquals("a second more, and it is clear", listOf(1_000L, 1_500L, 0L, 0L), told)
    }

    @Test
    fun `a length that is only corrected stays`() {
        // As by an index that is read after the header.
        assertEquals(240_000, online.of(240_000, 0))
        assertEquals(240_900, online.of(240_900, 1_000))
        assertEquals(239_000, online.of(239_000, 2_000))
        assertEquals("the same source, built again", 239_000, online.of(239_000, 2_000))
    }
}
