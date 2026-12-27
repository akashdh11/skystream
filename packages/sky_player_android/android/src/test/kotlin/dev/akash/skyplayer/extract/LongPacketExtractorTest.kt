package dev.akash.skyplayer.extract

import android.content.Context
import android.net.Uri
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.extractor.DefaultExtractorInput
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.Dumper
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.TestExoPlayerBuilder
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.BLACK_H264
import dev.akash.skyplayer.transportStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

private const val PLAIN = 188
private const val PID_SOUND = 0x101
private const val H264 = 0x1B

/** One of nobody's: it only makes the film as large as a jump needs. */
private const val DATA = 0x06

@RunWith(RobolectricTestRunner::class)
class LongPacketExtractorTest {
    /**
     * 20 s and 1 MB of a film, with a time for each picture as a film in one file has it. Without one Media3 finds no length,
     * and nobody could jump.
     */
    private val plain = withClock(transportStream(0, 20_000, H264 to BLACK_H264, DATA to ByteArray(3_000) { (it * 7).toByte() }))
    private val disc = longer(plain)

    /** Puts a packet with the clock's time in front of each sound that [has] one. */
    private fun withClock(stream: ByteArray, has: (sound: Int) -> Boolean = { true }): ByteArray {
        val out = ByteArrayOutputStream()
        var sound = 0
        for (at in stream.indices step PLAIN) {
            if (stream[at + 1].toInt() == 0x40 or (PID_SOUND shr 8) && stream[at + 2].toInt() == PID_SOUND and 0xFF) {
                val time = 64L * 90 * sound
                val head = byteArrayOf(0x47, (PID_SOUND shr 8).toByte(), PID_SOUND.toByte(), 0x20, 183.toByte(), 0x10)
                val clock = listOf(time shr 25, time shr 17, time shr 9, time shr 1, time shl 7 or 0x7E, 0L).map { it.toByte() }
                if (has(sound++)) out.write((head + clock).copyOf(PLAIN))
            }
            out.write(stream, at, PLAIN)
        }
        return out.toByteArray()
    }

    /** The same with [front] in front of each packet, and what [size] leaves behind it. */
    private fun longer(stream: ByteArray, size: Int = 192, front: Int = 4, time: (packet: Int) -> Int = { it * 7_919 }): ByteArray {
        val out = ByteArrayOutputStream()
        for (at in stream.indices step PLAIN) {
            val gap = time(at / PLAIN)
            for (byte in 0..<size - PLAIN) {
                if (byte == front) out.write(stream, at, PLAIN)
                out.write(gap shr 8 * (3 - byte % 4))
            }
            if (front == size - PLAIN) out.write(stream, at, PLAIN)
        }
        return out.toByteArray()
    }

    /**
     * Reads [file] as Media3's loader does: with a new input for each place that is asked for, and for the one where a
     * connection broke, of which the extractor isn't told. Each of the [breaks] happens once.
     */
    private class Film(private val file: ByteArray, private val atOnce: Int = Int.MAX_VALUE, breaks: List<Int> = emptyList()) {
        private val breaks = breaks.toMutableSet()
        private var extractor: Extractor? = null
        private val output = FakeExtractorOutput()

        /** Where the file was opened, the first time and whenever [Extractor.RESULT_SEEK] came. */
        val asked = mutableListOf<Long>()

        val map get() = output.seekMap!!

        fun readFrom(timeUs: Long?): String {
            output.clearTrackOutputs()
            val place = PositionHolder()
            var at = if (timeUs == null) 0 else map.getSeekPoints(timeUs).first.position
            var isJump = timeUs != null
            asked += at
            repeat(10_000) {
                val input = DefaultExtractorInput(connection(at.toInt()), at, file.size.toLong())
                try {
                    val reader = extractor ?: SkyExtractors().createExtractors().first { its ->
                        (its is SkyTsExtractor || its is LongPacketExtractor) && its.sniff(input).also { input.resetPeekPosition() }
                    }.also {
                        it.init(output)
                        extractor = it
                    }
                    if (isJump) reader.seek(at, timeUs!!)
                    isJump = false
                    var result = Extractor.RESULT_CONTINUE
                    while (result == Extractor.RESULT_CONTINUE) result = reader.read(input, place)
                    if (result == Extractor.RESULT_END_OF_INPUT) return tracks()
                    at = place.position
                    asked += at
                } catch (_: Broken) {
                    at = input.position
                }
            }
            error("it never ends")
        }

        private fun connection(from: Int): DataReader {
            var at = from
            return DataReader { buffer, offset, length ->
                if (breaks.remove(at)) throw Broken()
                val until = breaks.filter { it > at }.minOrNull() ?: file.size
                val count = minOf(length, atOnce, until - at, file.size - at)
                if (count == 0 && length > 0) return@DataReader C.RESULT_END_OF_INPUT
                file.copyInto(buffer, offset, at, at + count)
                at += count
                count
            }
        }

        /** Every track with its format and all samples, with time, flags and content. */
        private fun tracks() = (0..<output.numberOfTracks).joinToString("\n") {
            Dumper().also(output.trackOutputs.valueAt(it)::dump).toString()
        }

        private class Broken : IOException()
    }

    private fun assertSame(what: String, plain: Film, long: Film) {
        assertEquals("$what, all of it", plain.readFrom(null), long.readFrom(null))
        assertEquals("$what, its length", plain.map.durationUs, long.map.durationUs)
        assertTrue(what, plain.map.isSeekable && long.map.isSeekable)
        val durationUs = plain.map.durationUs
        assertEquals(what, 19_900_000.0, durationUs.toDouble(), 100_000.0)
        for (timeUs in listOf(durationUs / 2, durationUs - 1_000_000, 0, durationUs / 3)) {
            val samples = plain.readFrom(timeUs)
            assertTrue("$what, there is something at $timeUs", "sample 1:" in samples)
            assertEquals("$what, from $timeUs", samples, long.readFrom(timeUs))
        }
        assertEquals("$what, as many jumps", plain.asked.size, long.asked.size)
    }

    @Test
    fun `longer packets give what the plain ones give, from every place`() {
        assertSame("192", Film(plain), Film(disc))
        assertSame("204", Film(plain), Film(longer(plain, size = 204, front = 0)))
        // Of the first one only the end is there, so the stream begins with the second.
        val nothing = byteArrayOf(0x47, 0x1F, -1, 0x10).copyOf(PLAIN)
        assertSame("begun in the middle of a packet", Film(plain), Film(longer(nothing + plain).copyOfRange(50, disc.size + 192)))
    }

    @Test
    fun `each place that is asked for is the same one in the longer file`() {
        val plain = Film(plain)
        val long = Film(disc)
        for (film in listOf(plain, long)) {
            film.readFrom(null)
            film.readFrom(7_000_000)
        }
        // The list of the tracks at the start, the end for the length, the start again, and the middle.
        assertEquals("${plain.asked}", listOf(false, true, false, true), plain.asked.map { it > 0 })
        // A disc is looked through from farther before its end.
        val places = listOf(0, this.plain.size.toLong() - DISC_SEARCH_BYTES, 0, plain.asked[3])
        assertEquals(places.map { if (it == 0L) 0 else it / PLAIN * 192 + 4 + it % PLAIN }, long.asked)
    }

    @Test
    fun `it comes in small pieces, and the connection breaks anywhere`() {
        val expected = Film(plain).run { listOf(readFrom(null), readFrom(9_000_000)) }
        // In the time, right behind it, in the packet and at its end, at the start, on the way and near the file's end.
        val packets = listOf(0, 7, 8, 9, 400, 401, 2_000, disc.size / 192 - 2)
        val breaks = packets.flatMap { packet -> listOf(1, 3, 4, 5, 100, 191, 192).map { packet * 192 + it } }
        for (atOnce in listOf(1, 3, 191, 5_000)) {
            val film = Film(disc, atOnce, breaks)
            assertEquals("$atOnce", expected, listOf(film.readFrom(null), film.readFrom(9_000_000)))
        }
    }

    @Test
    fun `an input that Media3 has for tests changes nothing either`() {
        val part = 40 * 192
        fun read(partial: Boolean, breaks: Boolean, knowsLength: Boolean): String {
            val input = FakeExtractorInput.Builder().setData(disc.copyOf(part)).setSimulatePartialReads(partial)
                .setSimulateIOErrors(breaks).setSimulateUnknownLength(!knowsLength).build()
            val extractor = LongPacketExtractor(SkyTsExtractor(0, SubtitleParser.Factory.UNSUPPORTED), 192, 4)
            val output = FakeExtractorOutput()
            extractor.init(output)
            val place = PositionHolder()
            repeat(100_000) {
                try {
                    when (extractor.read(input, place)) {
                        Extractor.RESULT_SEEK -> input.setPosition(place.position.toInt())
                        Extractor.RESULT_END_OF_INPUT -> return output.trackOutputs.valueAt(0).let { "${it.sampleCount} ${it.lastFormat}" }
                    }
                } catch (_: FakeExtractorInput.SimulatedIOException) {
                    input.resetPeekPosition()
                }
            }
            error("it never ends")
        }
        val whole = read(partial = false, breaks = false, knowsLength = true)
        assertFalse(whole, whole.startsWith("0 "))
        for (i in 1..7) assertEquals("$i", whole, read(i and 1 != 0, i and 2 != 0, i and 4 != 0))
    }

    @Test
    fun `a file cut in the middle of a packet ends as a plain one`() {
        val packets = 2_000
        for (left in listOf(0, 2, 4, 5, 100, 191)) {
            val expected = Film(plain.copyOf(packets * PLAIN + maxOf(left - 4, 0)))
            val cut = Film(disc.copyOf(packets * 192 + left))
            assertEquals("$left", expected.readFrom(null), cut.readFrom(null))
            assertEquals("$left", expected.map.durationUs, cut.map.durationUs)
            assertEquals("$left", expected.readFrom(3_000_000), cut.readFrom(3_000_000))
        }
    }

    @Test
    fun `a time that looks like the start of a packet isn't taken for one`() {
        val film = Film(longer(plain) { 0x47474747 })
        assertEquals(Film(plain).readFrom(null), film.readFrom(null))
    }

    @Test
    fun `what isn't such a stream is left to others`() {
        fun isTaken(bytes: ByteArray) = LongPacketExtractor(SkyTsExtractor(0, SubtitleParser.Factory.UNSUPPORTED), 192, 4)
            .sniff(FakeExtractorInput.Builder().setData(bytes).build())
        assertTrue(isTaken(disc))
        assertFalse("plain", isTaken(plain))
        assertFalse("204", isTaken(longer(plain, 204, 0)))
        assertFalse("one packet isn't", isTaken(disc.copyOf().also { it[3 * 192 + 4] = 0 }))
    }

    @Test
    fun `a disc that tells the time only every half megabyte has a length`() {
        // As far apart as 100 ms are at 40 Mbit/s. The last one is that far from the end.
        val sound = transportStream(0, 20_000, DATA to ByteArray(20_000) { (it * 7).toByte() })
        val film = Film(longer(withClock(sound) { it % 24 == 0 && it < 300 }))
        film.readFrom(null)
        assertEquals(18_432_000, film.map.durationUs)
        assertTrue("sample 1:" in film.readFrom(9_000_000))
    }

    @Test
    fun `what is told of a transport stream's picture is told here too`() {
        fun names(film: ByteArray): List<String?> {
            val output = FakeExtractorOutput()
            val extractor = LongPacketExtractor(SkyTsExtractor(0, SubtitleParser.Factory.UNSUPPORTED), 192, 4)
            extractor.init(output)
            val input = FakeExtractorInput.Builder().setData(film).build()
            val place = PositionHolder()
            repeat(10_000) {
                when (extractor.read(input, place)) {
                    Extractor.RESULT_SEEK -> input.setPosition(place.position.toInt())
                    Extractor.RESULT_END_OF_INPUT -> return (0..<output.numberOfTracks).map { output.trackOutputs.valueAt(it).lastFormat }
                        .filter { it?.sampleMimeType?.startsWith("video") == true }.map { it?.codecs ?: it?.sampleMimeType }
                }
            }
            error("it never ends")
        }
        assertEquals(listOf("VC-1"), names(longer(transportStream(0, 640, 0xEA to ByteArray(300) { it.toByte() }))))
        // Its first two bytes of pictures are a delimiter, and without it Media3 alone would wait for ever.
        val withoutDelimiter = BLACK_H264.copyOfRange(6, BLACK_H264.size)
        val h264 = names(longer(transportStream(0, 640, H264 to withoutDelimiter)))
        assertEquals("$h264", 1, h264.size)
        assertTrue("$h264", h264.single()!!.startsWith("avc1"))
    }

    @Test
    fun `it plays in the player, a jump lands, and it ends`() {
        val context: Context = ApplicationProvider.getApplicationContext()
        val player = TestExoPlayerBuilder(context).build()
        try {
            player.setMediaSource(
                ProgressiveMediaSource.Factory({ ByteArrayDataSource(disc) }, SkyExtractors())
                    .createMediaSource(MediaItem.fromUri(Uri.parse("memory:film.m2ts"))),
            )
            player.prepare()
            player.workUntil { playbackState == Player.STATE_READY }
            assertEquals(19_900.0, player.duration.toDouble(), 100.0)
            assertEquals(
                setOf(MimeTypes.VIDEO_H264, MimeTypes.AUDIO_AAC),
                player.currentTracks.groups.map { it.getTrackFormat(0).sampleMimeType }.toSet(),
            )
            player.seekTo(15_000)
            player.play()
            player.workUntil { playbackState == Player.STATE_READY && currentPosition > 15_500 }
            assertTrue("${player.currentPosition}", player.currentPosition < 20_000)
            player.workUntil { playbackState == Player.STATE_ENDED }
        } finally {
            player.release()
        }
    }

    /** Its clock runs by itself, but it tells on this thread. */
    private fun ExoPlayer.workUntil(done: ExoPlayer.() -> Boolean) {
        val deadline = System.nanoTime() + 30_000_000_000
        while (!done()) {
            playerError?.let { throw it }
            check(System.nanoTime() < deadline) { "it doesn't get there" }
            shadowOf(Looper.getMainLooper()).idle()
            Thread.yield()
        }
    }
}
