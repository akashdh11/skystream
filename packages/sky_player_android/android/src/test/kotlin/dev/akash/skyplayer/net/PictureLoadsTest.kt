package dev.akash.skyplayer.net

import android.os.SystemClock
import dev.akash.skyplayer.EPOCH_MS
import dev.akash.skyplayer.mp4Fragment
import dev.akash.skyplayer.mp4Front
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.timeText
import mockwebserver3.MockResponse
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * A film as DASH, in [periods] of [periodMs], whose picture and sound have segments of their own, or a channel that [isLive]
 * with a window of 30 s.
 */
internal class DashFilm(
    origin: Origin,
    private val periodMs: Long = 200_000,
    private val periods: Int = 1,
    private val isLive: Boolean = false,
) : HeardFilm(origin, MediaTypeMessage.DASH, "/film.mpd") {
    private val bornAtMs = SystemClock.elapsedRealtime() - 30_000

    init {
        origin.on(path) { MockResponse.Builder().body(manifest()).build() }
        origin.serve("/front.mp4", mp4Front(picture = "H263"))
        for (period in 0..<periods) for (kind in Rendition.entries) for (at in 0..<periodMs step EACH_MS) {
            serve("/$period-${kind.path}-${at / EACH_MS}.m4s", kind, period * periodMs + at) {
                mp4Fragment(at, track = if (kind == Rendition.SOUND) 1 else 2, pieces = 10)
            }
        }
    }

    private fun manifest(): String {
        val segments = { period: Int ->
            """<SegmentTemplate timescale="1000" duration="$EACH_MS" startNumber="0" initialization="/front.mp4"
                media="/$period-${'$'}RepresentationID${'$'}-${'$'}Number${'$'}.m4s"/>"""
        }
        val all = (0..<periods).joinToString("\n") {
            """
            <Period id="$it" start="PT${it * periodMs / 1000}S" ${if (isLive) "" else "duration=\"PT${periodMs / 1000}S\""}>
              <AdaptationSet contentType="video" mimeType="video/mp4" segmentAlignment="true">
                ${segments(it)}
                <Representation id="small" bandwidth="300000" codecs="avc1.4d401e" width="640" height="360"/>
                <Representation id="large" bandwidth="900000" codecs="avc1.4d401f" width="1280" height="720"/>
              </AdaptationSet>
              <AdaptationSet contentType="audio" mimeType="audio/mp4" codecs="mp4a.6B" segmentAlignment="true">
                ${segments(it)}
                <Representation id="sound" bandwidth="64000" audioSamplingRate="48000"/>
              </AdaptationSet>
            </Period>
            """
        }
        val kind = if (isLive) {
            """type="dynamic" availabilityStartTime="${timeText(EPOCH_MS)}" minimumUpdatePeriod="PT2S"
              timeShiftBufferDepth="PT30S" suggestedPresentationDelay="PT6S""""
        } else {
            """type="static" mediaPresentationDuration="PT${periods * periodMs / 1000}S""""
        }
        val now = timeText(EPOCH_MS + SystemClock.elapsedRealtime() - bornAtMs)
        return """
            <MPD xmlns="urn:mpeg:dash:schema:mpd:2011" $kind
              profiles="urn:mpeg:dash:profile:isoff-live:2011" minBufferTime="PT2S">
            $all
            <UTCTiming schemeIdUri="urn:mpeg:dash:utc:direct:2014" value="$now"/>
            </MPD>
        """.trimIndent()
    }
}

/** A film in DASH is only heard whose picture has segments of its own. */
@RunWith(RobolectricTestRunner::class)
internal class PictureLoadsTest : HeardFilmTest<DashFilm>() {
    @Test
    fun `nothing of the picture is loaded while it is heard, and then from there on`() {
        play(DashFilm(net.origin))
        playUntil(5_000)
        val from = bench.told.size
        listen()
        val asked = film.pictures.size
        playUntil(80_000)
        assertEquals(asked, film.pictures.size)
        assertTrue("what is told of the buffer: ${bench.now}", bench.now.bufferedMs > at + 1_000)
        comeBack()
        assertUntouched(from)
        assertFalse("nor of all between", film.pictures.any { it in 60_000L..76_000L })
    }

    /** By then the window has moved on from where the picture stopped. */
    @Test
    fun `a channel's picture goes on where the sound is`() {
        play(DashFilm(net.origin, periodMs = 600_000, isLive = true))
        assertGoesOnInChannel()
    }

    @Test
    fun `whoever is back before the buffer is over has nothing loaded twice`() {
        play(DashFilm(net.origin))
        val from = bench.told.size
        player.setOnScreen(false)
        playUntil(at + 32_000)
        player.setOnScreen(true)
        playUntil(at + 20_000)
        assertInOrder(film.pictures)
        assertUntouched(from)
    }

    @Test
    fun `on the way back the sound doesn't wait for the picture's first segment`() {
        play(DashFilm(net.origin))
        val from = bench.told.size
        assertSoundIsAskedForWithPicture()
        assertUntouched(from)
    }

    @Test
    fun `it ends while it is heard`() {
        play(DashFilm(net.origin, periodMs = 60_000))
        listen()
        bench.runUntil(ENDED)
        assertTrue("$at", at >= 59_900)
        assertEquals("each once, in order", (0..<60_000L step EACH_MS).toList(), film.sounds)
    }

    @Test
    fun `the next part of the film comes in time, and its picture isn't loaded either`() {
        play(DashFilm(net.origin, periodMs = 60_000, periods = 3))
        val from = bench.told.size
        listen()
        playUntil(58_000)
        assertTrue("${film.sounds.last()}", film.sounds.last() >= 60_000)
        playUntil(90_000)
        assertFalse(film.pictures.any { it in 60_000L..100_000L })
        comeBack()
        playUntil(125_000)
        assertUntouched(from)
    }

    /** The next part is what Media3 loads by then. */
    @Test
    fun `whoever is back at the end of one part has its picture`() {
        play(DashFilm(net.origin, periodMs = 60_000, periods = 2))
        val from = bench.told.size
        listen()
        bench.runUntil("the next part is loaded") { film.sounds.last() >= 60_000 }
        assertTrue("$at", at < 57_000)
        val given = taken
        player.setOnScreen(true)
        playUntil(at + 3_000)
        assertTrue("$taken", taken > given + 5)
        playUntil(70_000)
        assertUntouched(from)
    }

    /** One of it is asked for in vain as the rest begins. */
    @Test
    fun `a picture that can't be had is no matter for who listens, and is asked for anew when somebody looks`() {
        play(DashFilm(net.origin), maxBufferMs = 22_000, minBufferMs = 20_000)
        val from = bench.told.size
        player.setOnScreen(false)
        playUntil(at + 20_000)
        film.hasPicture = false
        playUntil(80_000)
        assertUntouched(from)
        val asked = film.pictures.size
        playUntil(90_000)
        assertEquals(asked, film.pictures.size)
        film.hasPicture = true
        comeBack()
        assertUntouched(from)
    }

    @Test
    fun `a jump while it is heard loads the sound there, and the picture when somebody looks`() {
        play(DashFilm(net.origin))
        listen()
        val asked = film.pictures.size
        player.seekTo(seekId = 1, positionMs = 120_000, keyframe = false)
        bench.runUntil("it plays there") { bench.now.seekId == 1L && bench.now.playing && at > 121_000 }
        playUntil(130_000)
        assertEquals(asked, film.pictures.size)
        comeBack()
        assertFalse(bench.events.any { it.kind == EventKindMessage.FAILED })
    }
}
