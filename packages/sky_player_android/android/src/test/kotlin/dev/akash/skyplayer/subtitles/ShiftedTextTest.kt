package dev.akash.skyplayer.subtitles

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.Clock
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.RendererConfiguration
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.text.TextOutput
import androidx.media3.exoplayer.text.TextRenderer
import dev.akash.skyplayer.PlayerBench
import java.io.IOException
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Around Media3's own renderer. The test is the player: it says what time it is, and what has been loaded. */
@RunWith(RobolectricTestRunner::class)
class ShiftedTextTest {
    /** The film's own text as a source has it: read from a place on, and only as far as it is loaded. */
    private class Track(private val format: Format, private val lines: List<Pair<Long, ByteArray>>) : SampleStream {
        var loadedMs = Long.MAX_VALUE
        var isDead = false
        private var next = 0
        private var isFormatKnown = false

        /** As Media3's queues do it: from the last line that begins at or before that place. */
        fun seek(toMs: Long) {
            next = lines.indexOfLast { it.first <= toMs }.coerceAtLeast(0)
        }

        override fun isReady() = true

        override fun maybeThrowError() {
            if (isDead) throw IOException("Its playlist can't be had")
        }

        override fun readData(formatHolder: FormatHolder, buffer: DecoderInputBuffer, readFlags: Int): Int {
            if (!isFormatKnown || readFlags and SampleStream.FLAG_REQUIRE_FORMAT != 0) {
                isFormatKnown = true
                formatHolder.format = format
                return C.RESULT_FORMAT_READ
            }
            val line = lines.getOrNull(next)
            if (line == null && loadedMs == Long.MAX_VALUE) {
                buffer.setFlags(C.BUFFER_FLAG_END_OF_STREAM)
                return C.RESULT_BUFFER_READ
            }
            if (line == null || line.first > loadedMs) return C.RESULT_NOTHING_READ
            buffer.setFlags(C.BUFFER_FLAG_KEY_FRAME)
            buffer.timeUs = line.first * 1_000
            if (readFlags and SampleStream.FLAG_OMIT_SAMPLE_DATA == 0) {
                buffer.ensureSpaceForWrite(line.second.size)
                buffer.data!!.put(line.second)
            }
            if (readFlags and SampleStream.FLAG_PEEK == 0) next++
            return C.RESULT_BUFFER_READ
        }

        override fun skipData(positionUs: Long) = 0
    }

    private var now = ""

    /** When what showed has changed, and to what, as whoever watches sees it: after each turn. */
    private val changes = mutableListOf<Pair<Long, String>>()
    private var seen = ""
    private val renderer = ShiftedText(TextRenderer(object : TextOutput {
        override fun onCues(cueGroup: CueGroup) {
            now = cueGroup.cues.joinToString("+") { "${it.text}".trim() }
        }
    }, null))
    private lateinit var track: Track
    private var atMs = 0L

    private fun open(vararg lines: OwnLine, format: Format = ownText(), delayMs: Long = 0, atMs: Long = 0) =
        open(Track(format, lines.map { it.fromMs to it.bytes }), format, delayMs, atMs)

    private fun open(track: Track, format: Format, delayMs: Long, atMs: Long) {
        this.track = track
        this.atMs = atMs
        renderer.init(0, PlayerId.UNSET, Clock.DEFAULT)
        val timeline = PlayerBench.film(lengthMs = LENGTH_MS)
        renderer.setTimeline(timeline)
        delay(delayMs)
        val id = MediaPeriodId(timeline.getUidOfPeriod(0))
        renderer.enable(RendererConfiguration.DEFAULT, arrayOf(format), track, us(atMs), false, true, us(0), us(0), id)
        renderer.start()
    }

    /** Renderers count from a large number on. */
    private fun us(ms: Long) = 1_000_000_000_000 + ms * 1_000

    private fun turn() {
        renderer.render(us(atMs), 0)
        if (now != seen) changes += atMs to now
        seen = now
    }

    private fun play(untilMs: Long) {
        while (atMs < untilMs) {
            atMs += 10
            turn()
        }
    }

    private fun seek(toMs: Long) {
        atMs = toMs
        track.seek(toMs)
        renderer.resetPosition(us(toMs), true)
    }

    /** As it is while the film plays: Media3 takes a turn after each message. */
    private fun delay(ms: Long) {
        renderer.handleMessage(ShiftedText.MSG_DELAY, ms)
        if (renderer.state != 0) turn()
    }

    /** What has shown, each to within two turns of the time it was due. */
    private fun assertShown(vararg wanted: Pair<Long, String>) {
        assertEquals("$changes", wanted.map { it.second }, changes.map { it.second })
        for ((had, want) in changes.zip(wanted)) assertTrue("$changes", abs(had.first - want.first) <= 20)
    }

    @Test
    fun `lines come later by the delay, or earlier where it is less than zero`() {
        for (delayMs in listOf(0L, 3_000L, -4_000L)) {
            val film = ShiftedTextTest()
            film.open(OwnLine(10_000, 12_000, "one"), OwnLine(20_000, 22_000, "two"), delayMs = delayMs)
            film.play(untilMs = 30_000)
            val due = listOf(10_000L to "one", 12_000L to "", 20_000L to "two", 22_000L to "")
            film.assertShown(*due.map { (at, words) -> at + delayMs to words }.toTypedArray())
        }
    }

    @Test
    fun `a new delay moves the line that shows, at once`() {
        open(OwnLine(10_000, 12_000, "one"), OwnLine(20_000, 22_000, "two"))
        play(11_000)
        delay(2_000)
        play(13_000)
        delay(5_000)
        play(16_000)
        delay(-5_000)
        play(20_000)
        assertShown(
            10_000L to "one", 11_000L to "", 12_000L to "one", 13_000L to "", 15_000L to "one",
            16_000L to "two", 17_000L to "",
        )
    }

    @Test
    fun `a longer delay brings back the lines that have gone by`() {
        open(*(0L..60).map { OwnLine(it * 2_000, it * 2_000 + 1_500, "$it") }.toTypedArray())
        play(100_500)
        assertEquals("50", now)
        delay(30_000)
        assertEquals("35", now)
        play(102_500)
        assertEquals("36", now)
        delay(0)
        assertEquals("51", now)
        play(104_500)
        assertEquals("52", now)
    }

    @Test
    fun `while the film is paused a new delay counts too`() {
        open(OwnLine(10_000, 12_000, "one"))
        play(11_000)
        renderer.stop()
        delay(2_000)
        assertEquals("", now)
        delay(1_000)
        assertEquals("one", now)
    }

    @Test
    fun `after a seek back the lines from before that place show too`() {
        open(*(0L..20).map { OwnLine(it * 2_000, it * 2_000 + 1_500, "$it") }.toTypedArray(), delayMs = 5_000)
        play(30_000)
        seek(20_000)
        turn()
        assertEquals("7", now)
        changes.clear()
        play(25_000)
        assertShown(20_500L to "", 21_000L to "8", 22_500L to "", 23_000L to "9", 24_500L to "", 25_000L to "10")
    }

    @Test
    fun `after a seek forward no old picture stays`() {
        val pictures = listOf(OwnLine(1_000, 2_000, "old"), OwnLine(30_000, 31_000, "next"))
        open(*pictures.toTypedArray(), format = ownText(haveEnds = false), delayMs = 3_000)
        play(4_500)
        seek(28_000)
        track.seek(29_999)
        play(33_500)
        assertEquals("next", now)
        assertTrue("$changes", changes.none { (at, words) -> at in 28_000..32_900 && words == "old" })
    }

    @Test
    fun `a line that is due before it is loaded shows when it comes, for as long as it is due`() {
        open(OwnLine(13_000, 17_000, "late"), OwnLine(18_000, 19_000, "missed"), delayMs = -5_000)
        track.loadedMs = 12_500
        play(10_000)
        assertEquals("", now)
        track.loadedMs = 17_500
        play(15_000)
        track.loadedMs = 60_000
        play(20_000)
        assertShown(10_000L to "late", 12_000L to "")
    }

    @Test
    fun `it never holds up the film`() {
        open(OwnLine(1_000, 2_000, "one"), OwnLine(LENGTH_MS - 1_500, LENGTH_MS, "last"), delayMs = 10_000)
        for (untilMs in listOf(500L, 11_500L, LENGTH_MS)) {
            play(untilMs)
            assertTrue(renderer.isReady && renderer.isEnded)
            // What comes after this part of the film waits for all of it to be read.
            assertTrue(renderer.hasReadStreamToEnd())
        }
        track.isDead = true
        turn()
        assertTrue(renderer.isReady)
    }

    @Test
    fun `without a delay the next part waits until all is read, as with Media3 alone`() {
        open(OwnLine(1_000, 2_000, "one"), OwnLine(LENGTH_MS - 1_500, LENGTH_MS, "last"))
        play(LENGTH_MS - 5_000)
        assertTrue(!renderer.hasReadStreamToEnd())
        play(LENGTH_MS - 100)
        assertEquals("last", now)
        assertTrue(renderer.hasReadStreamToEnd())
    }

    @Test
    fun `Media3 finds its own stream again`() {
        open(OwnLine(1_000, 2_000, "one"))
        assertSame(track, renderer.stream)
        renderer.stop()
        renderer.disable()
        assertNull(renderer.stream)
        assertEquals("", now)
    }

    @Test
    fun `thousands of lines at one time are read in pieces`() {
        open(*Array(3_000) { OwnLine(1_000, 2_000, "$it") })
        renderer.render(us(1_000), 0)
        val first = now.split("+").size
        assertTrue("$first lines in one turn", first in 1..100)
    }

    /** They are read on Media3's older way, and each builds on the one before. */
    @Test
    fun `television captions follow the delay too`() {
        fun odd(byte: Int) = (if (Integer.bitCount(byte) % 2 == 0) byte or 0x80 else byte).toByte()
        fun caption(a: Int, b: Int) = byteArrayOf(0xFC.toByte(), odd(a), odd(b))
        val format = Format.Builder().setSampleMimeType(MimeTypes.APPLICATION_CEA608).build()
        // Two lines that roll up; "Hi"; and all is wiped away.
        val captions = listOf(
            9_800L to caption(0x14, 0x25), 9_900L to caption(0x14, 0x2D),
            10_000L to caption('H'.code, 'i'.code), 12_000L to caption(0x14, 0x2C), 90_000L to caption(0x14, 0x2C),
        )
        open(Track(format, captions), format, delayMs = 3_000, atMs = 0)
        play(14_000)
        delay(5_000)
        play(16_000)
        assertEquals("Hi", now)
        assertEquals("$changes", listOf("Hi", "", "Hi"), changes.map { it.second })
        assertTrue("$changes", abs(changes[0].first - 13_000) <= 40 && abs(changes[2].first - 15_000) <= 40)
    }

    private companion object {
        const val LENGTH_MS = 120_000L
    }
}
