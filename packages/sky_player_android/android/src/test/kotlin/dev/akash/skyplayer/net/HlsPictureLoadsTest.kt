package dev.akash.skyplayer.net

import android.os.Handler
import android.os.SystemClock
import dev.akash.skyplayer.BLACK_H264
import dev.akash.skyplayer.H264
import dev.akash.skyplayer.emptyPackets
import dev.akash.skyplayer.mp4Fragment
import dev.akash.skyplayer.mp4Front
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.transportStream
import mockwebserver3.MockResponse
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** From one picture of an [HlsFilm] to the next, in an MP4 and in a transport stream. */
private const val EVERY_MS = 200L
private const val EVERY_TS_MS = 64L

/** When the clock of a transport stream begins anew. It has 33 bits. */
private const val CLOCK_ENDS_MS = 95_443_717L

/** So much later than the sound the picture begins, in each segment. */
private const val LATER_MS = 80L

/**
 * A film as HLS whose picture and sound have segments of their own, or a channel that [isLive] with a window of 30 s. Its
 * clock says [clockMs] at the beginning, and at [breaksAtMs] it is another one: only by the sound's segments, or by the
 * picture's, does the player learn how that lies to the film's. [isInOne]: both are in the same segments.
 */
internal class HlsFilm(
    origin: Origin,
    private val lengthMs: Long = 200_000,
    private val isLive: Boolean = false,
    private val clockMs: Long = 100_000,
    private val breaksAtMs: Long = Long.MAX_VALUE,
    private val isInOne: Boolean = false,
    private val inTs: Boolean = false,
    /** From one picture to the next that can be shown without those before it. In a transport stream each can. */
    private val wholeEveryMs: Long = EACH_MS,
) : HeardFilm(origin, MediaTypeMessage.HLS, "/film.m3u8") {
    private val bornAtMs = SystemClock.elapsedRealtime() - WINDOW_MS
    override val sounds get() = if (isInOne) pictures else super.sounds

    init {
        origin.on(path) { MockResponse.Builder().body(if (isInOne) playlist(Rendition.LARGE) else all()).build() }
        origin.serve("/sound.mp4", mp4Front())
        origin.serve("/picture.mp4", mp4Front(picture = "H263", hasSound = isInOne))
        for (kind in Rendition.entries) {
            origin.on("/${kind.path}.m3u8") { MockResponse.Builder().body(playlist(kind)).build() }
            for (at in 0..<lengthMs step EACH_MS) serve(nameOf(kind, at), kind, at) { segment(kind, at) }
        }
    }

    override fun filling(size: Int) = if (inTs) emptyPackets(size / 188) else super.filling(size)

    private fun nameOf(kind: Rendition, at: Long) = "/${kind.path}-${at / EACH_MS}.${if (inTs) "ts" else "m4s"}"

    private fun segment(kind: Rendition, at: Long): ByteArray {
        val fromMs = if (at < breaksAtMs) clockMs + at else 7_000_000 + at - breaksAtMs
        if (inTs) {
            return if (kind == Rendition.SOUND) transportStream(fromMs, EACH_MS)
            else transportStream(fromMs + LATER_MS, EACH_MS, H264 to BLACK_H264, hasSound = false)
        }
        val sound = mp4Fragment(fromMs, pieces = 10)
        if (kind == Rendition.SOUND) return sound
        val pieces = (EACH_MS / EVERY_MS).toInt()
        val picture = mp4Fragment(fromMs + LATER_MS, track = 2, pieces, isWhole = at % wholeEveryMs == 0L)
        return if (isInOne) picture + sound else picture
    }

    private fun playlist(kind: Rendition): String {
        val ageMs = SystemClock.elapsedRealtime() - bornAtMs
        val endMs = if (isLive) minOf(ageMs / EACH_MS * EACH_MS, lengthMs) else lengthMs
        val fromMs = if (isLive) endMs - WINDOW_MS else 0
        val front = if (kind == Rendition.SOUND) "sound" else "picture"
        val lines = mutableListOf(
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "#EXT-X-TARGETDURATION:2",
            "#EXT-X-MEDIA-SEQUENCE:${fromMs / EACH_MS}",
            "#EXT-X-DISCONTINUITY-SEQUENCE:${if (fromMs > breaksAtMs) 1 else 0}",
        )
        if (!inTs) lines += "#EXT-X-MAP:URI=\"/$front.mp4\""
        for (at in fromMs..<endMs step EACH_MS) {
            if (at == breaksAtMs) lines += "#EXT-X-DISCONTINUITY"
            lines += "#EXTINF:2.0,"
            lines += nameOf(kind, at)
        }
        if (!isLive) lines += "#EXT-X-ENDLIST"
        return lines.joinToString("\n", postfix = "\n")
    }

    /** In a transport stream Media3 only looks for what these say. */
    private fun all(): String {
        val sound = if (inTs) "mp4a.40.2" else "mp4a.6B"
        return """
            #EXTM3U
            #EXT-X-INDEPENDENT-SEGMENTS
            #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="One",DEFAULT=YES,AUTOSELECT=YES,URI="/sound.m3u8"
            #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Two",DEFAULT=NO,AUTOSELECT=YES,URI="/sound.m3u8"
            #EXT-X-STREAM-INF:BANDWIDTH=364000,CODECS="avc1.4d401e,$sound",AUDIO="a"
            /small.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=964000,CODECS="avc1.4d401f,$sound",AUDIO="a"
            /large.m3u8
        """.trimIndent() + "\n"
    }

    private companion object {
        const val WINDOW_MS = 30_000L
    }
}

/** The same in HLS as [PictureLoadsTest] has it for DASH. There the picture shares a clock with the sound. */
@RunWith(RobolectricTestRunner::class)
internal class HlsPictureLoadsTest : HeardFilmTest<HlsFilm>() {
    /** How much later than its segment each picture began, from the [count]th on. */
    private fun shifts(count: Int = 0, everyMs: Long = EVERY_MS) =
        listOf(0L, LATER_MS).filter { shift -> times(count).all { (it - shift) % EACH_MS % everyMs == 0L } }

    @Test
    fun `nothing of the picture is loaded while it is heard, and then from there on`() {
        play(HlsFilm(net.origin))
        playUntil(5_000)
        val from = bench.told.size
        listen()
        val asked = film.pictures.size
        val before = taken
        playUntil(80_000)
        assertEquals(asked, film.pictures.size)
        assertTrue("what is told of the buffer: ${bench.now}", bench.now.bufferedMs > at + 1_000)
        comeBack()
        assertUntouched(from)
        assertFalse("nor of all between", film.pictures.any { it in 60_000L..76_000L })
        assertEquals(1, shifts().size)
        assertTrue(taken > before)
    }

    /** Media3 learns from the first segment behind a break how its clock lies to the film's, and that was the sound's. */
    @Test
    fun `behind a break in the clock the picture still fits the sound`() {
        play(HlsFilm(net.origin, breaksAtMs = 60_000))
        val from = bench.told.size
        listen()
        val before = times().size
        playUntil(80_000)
        comeBack()
        assertUntouched(from)
        assertEquals(listOf(LATER_MS), shifts(before))
        val first = times(before).first() % 1_000_000_000
        assertTrue("$first", first in 78_000L..86_000L)
    }

    @Test
    fun `and where the break is still to come`() {
        play(HlsFilm(net.origin, breaksAtMs = 90_000))
        val from = bench.told.size
        listen()
        playUntil(80_000)
        val before = times().size
        comeBack()
        playUntil(100_000)
        assertUntouched(from)
        val gaps = times(before).zipWithNext { a, b -> b - a }
        assertTrue("$gaps", gaps.all { it in EVERY_MS - LATER_MS..EVERY_MS + LATER_MS })
    }

    @Test
    fun `and in a transport stream whose clock begins anew`() {
        play(HlsFilm(net.origin, clockMs = CLOCK_ENDS_MS - 60_000, inTs = true))
        val from = bench.told.size
        listen()
        playUntil(80_000)
        val before = times().size
        comeBack()
        assertUntouched(from)
        assertEquals(1, shifts(everyMs = EVERY_TS_MS).size)
        val first = times(before).first() % 1_000_000_000
        assertTrue("$first", first in 78_000L..86_000L)
    }

    @Test
    fun `it is another quality on the way back`() {
        play(HlsFilm(net.origin), maxBufferMs = 20_000)
        val from = bench.told.size
        listen()
        assertEquals(Rendition.LARGE, film.asked.last { it.kind != Rendition.SOUND }.kind)
        val shift = shifts()
        film.speed.kilobits = 450.0
        playUntil(80_000)
        val before = film.asked.size
        comeBack()
        assertUntouched(from)
        assertEquals(setOf(Rendition.SMALL), film.asked.drop(before).map { it.kind }.toSet() - Rendition.SOUND)
        assertEquals(shift, shifts())
    }

    /** Media3 then has other loaders side by side, of which the picture's is the one that rested. */
    @Test
    fun `whoever is back for another sound has the picture where that is`() {
        play(HlsFilm(net.origin))
        val sounds = bench.events.last { it.tracks != null }.tracks!!.filter { it.type == TrackTypeMessage.AUDIO }
        listen()
        playUntil(80_000)
        val from = at
        val asked = film.pictures.size
        val both = bench.hold()
        Handler(bench.exo.playbackLooper).post(both::await)
        player.setOnScreen(true)
        player.selectTrack(TrackTypeMessage.AUDIO, sounds[1].id)
        both.countDown()
        playUntil(from + 6_000)
        val since = film.pictures.drop(asked)
        assertInOrder(since)
        assertTrue("$since from $from on", since.first() in from - EACH_MS..from + 1_500)
    }

    /** By then the window has moved on from where the picture stopped. */
    @Test
    fun `a channel's picture goes on where the sound is`() {
        play(HlsFilm(net.origin, lengthMs = 600_000, isLive = true, breaksAtMs = 90_000))
        assertGoesOnInChannel()
        assertEquals(listOf(LATER_MS), shifts(times().size - 20))
    }

    @Test
    fun `whoever is back before the buffer is over has nothing loaded twice`() {
        play(HlsFilm(net.origin))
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
        play(HlsFilm(net.origin))
        val from = bench.told.size
        assertSoundIsAskedForWithPicture()
        assertUntouched(from)
    }

    @Test
    fun `it ends while it is heard`() {
        play(HlsFilm(net.origin, lengthMs = 60_000))
        listen()
        bench.runUntil(ENDED)
        assertTrue("$at", at >= 59_900)
        assertEquals("each once, in order", (0..<60_000L step EACH_MS).toList(), film.sounds)
    }

    /** One of it is asked for in vain as the rest begins. */
    @Test
    fun `a picture that can't be had is no matter for who listens, and is asked for anew when somebody looks`() {
        play(HlsFilm(net.origin), maxBufferMs = 22_000, minBufferMs = 20_000)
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
        play(HlsFilm(net.origin))
        listen()
        val asked = film.pictures.size
        player.seekTo(seekId = 1, positionMs = 120_000, keyframe = false)
        bench.runUntil("it plays there") { bench.now.seekId == 1L && bench.now.playing && at > 121_000 }
        playUntil(130_000)
        assertEquals(asked, film.pictures.size)
        comeBack()
        assertFalse(bench.events.any { it.kind == EventKindMessage.FAILED })
    }

    /** The decoder stops there. It has to have all before that, or the sound would wait with it for ever. */
    @Test
    fun `the picture is loaded up to the next one that can be shown by itself`() {
        play(HlsFilm(net.origin, wholeEveryMs = 22_000))
        val from = bench.told.size
        player.setOnScreen(false)
        playUntil(at + 60_000)
        assertTrue("${film.pictures.last()}", film.pictures.last() in 44_000L..<60_000L)
        assertUntouched(from)
    }

    /** Then the sound can't come alone. Only the decoder rests. */
    @Test
    fun `a picture in the same segments as the sound goes on loading`() {
        play(HlsFilm(net.origin, isInOne = true))
        val from = bench.told.size
        listen()
        val before = taken
        playUntil(80_000)
        assertEquals(before, taken)
        player.setOnScreen(true)
        bench.runUntil("the picture is back") { taken > before + 5 }
        assertTrue("$at", at < 85_000)
        assertInOrder(film.pictures)
        assertUntouched(from)
    }
}
