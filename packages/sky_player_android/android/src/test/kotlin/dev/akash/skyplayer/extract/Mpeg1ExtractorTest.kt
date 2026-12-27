package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.MimeTypes
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.extract.Mpeg1File.bytes
import dev.akash.skyplayer.extract.Mpeg1File.group
import dev.akash.skyplayer.extract.Mpeg1File.pack
import dev.akash.skyplayer.extract.Mpeg1File.packet
import dev.akash.skyplayer.extract.Mpeg1File.picture
import dev.akash.skyplayer.extract.Mpeg1File.sequence
import java.io.ByteArrayOutputStream
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The film of a Video CD, made by hand: its clock, its packets, and pictures that hold nothing but their headers. */
@RunWith(RobolectricTestRunner::class)
class Mpeg1ExtractorTest {
    /** In the order of the file: the third is shown first of all behind the first. */
    private val pictures = listOf(sequence + group + picture(0, 1), picture(2, 2), picture(1, 3))
    private val shownMs = listOf(0L, 80L, 40L)

    private fun extractor(output: FakeExtractorOutput = FakeExtractorOutput()) = Mpeg1Extractor().apply { init(output) }

    private fun input(film: ByteArray) = FakeExtractorInput.Builder().setData(film).build()

    private fun Mpeg1Extractor.readAll(input: FakeExtractorInput) {
        val place = PositionHolder()
        while (true) {
            when (read(input, place)) {
                C.RESULT_END_OF_INPUT -> return
                1 -> input.setPosition(place.position.toInt())
            }
        }
    }

    private fun read(film: ByteArray): FakeExtractorOutput {
        val output = FakeExtractorOutput()
        extractor(output).readAll(input(film))
        assertTrue(output.tracksEnded)
        return output
    }

    private fun FakeTrackOutput.times() = (0 until sampleCount).map { getSampleTimeUs(it) / 1000 }

    private fun FakeExtractorOutput.picture() = trackOutputs[0xE0]

    @Test
    fun `it knows its own films, and leaves those of MPEG-2 to Media3`() {
        val film = pack(0) + packet(0xE0, pictures[0], 0)
        assertTrue(extractor().sniff(input(film)))
        val mpeg2 = film.copyOf().also { it[4] = 0x44 }
        assertFalse(extractor().sniff(input(mpeg2)))
        assertFalse(extractor().sniff(input(ByteArray(100))))
    }

    @Test
    fun `each picture is a sample with what stands in front of it, and shown at its time`() {
        // The sound begins later, and the first picture is decoded a little before it is shown.
        val film = pack(500) + packet(0xE0, pictures[0], 1040, 1000) + packet(0xE0, pictures[1], 1120, 1040) +
            pack(550) + packet(0xE0, pictures[2], 1080) + bytes(0, 0, 1, 0xB9)
        val track = read(film).picture()
        assertEquals(shownMs.map { it + 40 }, track.times())
        for (i in pictures.indices) assertArrayEquals("$i", pictures[i], track.getSampleData(i))
        assertEquals(listOf(true, false, false), (0..2).map { track.getSampleFlags(it) and C.BUFFER_FLAG_KEY_FRAME != 0 })
        val format = track.lastFormat!!
        assertEquals("${MimeTypes.VIDEO_MPEG} 352x288 25.0", "${format.sampleMimeType} ${format.width}x${format.height} ${format.frameRate}")
        assertArrayEquals(sequence, format.initializationData.single())
    }

    @Test
    fun `wherever the packets cut the pictures, they come out the same`() {
        val more = listOf(sequence + group + picture(1, 1), picture(0, 3), picture(2, 2, size = 300))
        val stream = (pictures + more).reduce(ByteArray::plus)
        // Only the first packet names a time. The second group goes on where the first one ends.
        val expected = shownMs + listOf(160L, 120L, 200L)
        for (size in listOf(1, 2, 3, 5, 7, 8, 13, 40, 64, 1000)) {
            val film = ByteArrayOutputStream()
            film.write(pack(0))
            for ((i, at) in (stream.indices step size).withIndex()) {
                val part = stream.copyOfRange(at, minOf(at + size, stream.size))
                film.write(packet(0xE0, part, if (i == 0) 0 else null))
            }
            val track = read(film.toByteArray()).picture()
            assertEquals("$size", expected, track.times())
            for (i in expected.indices) assertArrayEquals("$size: $i", (pictures + more)[i], track.getSampleData(i))
        }
    }

    @Test
    fun `a time belongs to the picture that begins in its packet, not to the one that ends there`() {
        val cut = pictures[1].size / 2
        val film = pack(0) + packet(0xE0, pictures[0] + pictures[1].copyOf(cut), 0) +
            packet(0xE0, pictures[1].copyOfRange(cut, pictures[1].size) + pictures[2], 47)
        assertEquals("the second by its number, the third by its packet", listOf(0L, 80L, 47L), read(film).picture().times())
    }

    @Test
    fun `it knows the rates that FFmpeg knows, and a film that names none has 25 pictures a second`() {
        val rates = mapOf(
            1 to 23.976, 2 to 24.0, 3 to 25.0, 4 to 29.97, 5 to 30.0, 6 to 50.0, 7 to 59.94, 8 to 60.0,
            9 to 15.0, 10 to 5.0, 11 to 10.0, 12 to 12.0, 13 to 15.0, 0 to 25.0, 14 to 25.0, 15 to 25.0,
        )
        for ((code, rate) in rates) {
            val stream = sequence(code) + group + picture(0, 1) + pictures[1] + pictures[2]
            val track = read(pack(0) + packet(0xE0, stream, 0)).picture()
            assertEquals("$code", rate, track.lastFormat!!.frameRate.toDouble(), 0.01)
            for ((i, number) in listOf(0, 2, 1).withIndex()) {
                assertEquals("$code: $i", number * 1_000_000 / rate, track.getSampleTimeUs(i).toDouble(), 50.0)
            }
        }
    }

    @Test
    fun `a picture in far too many pieces is left out, and packets with nothing in them are none`() {
        fun film(between: ByteArray): FakeTrackOutput {
            val film = ByteArrayOutputStream()
            film.write(pack(0))
            film.write(packet(0xE0, sequence + group + picture(0, 1), 0))
            repeat(20_000) { film.write(packet(0xE0, between, 0)) }
            film.write(pack(1000))
            film.write(packet(0xE0, sequence + group + picture(0, 1), 1000))
            return read(film.toByteArray()).picture()
        }
        assertEquals(listOf(1000L), film(bytes(0x55)).times())
        assertEquals(listOf(0L, 1000L), film(bytes()).times())
    }

    /** Two groups a second for ten seconds, each with a clock in front of it. */
    private fun longFilm(): ByteArray {
        val film = ByteArrayOutputStream()
        for (i in 0L..19L) {
            film.write(pack(i * 500))
            film.write(packet(0xE0, sequence + group + picture(0, 1, size = 20_000), i * 500))
        }
        film.write(pack(10_000))
        return film.toByteArray()
    }

    @Test
    fun `it is as long as its clock says, and can be jumped in`() {
        val film = longFilm()
        val output = FakeExtractorOutput()
        val extractor = extractor(output)
        val input = input(film)
        extractor.readAll(input)
        val map: SeekMap = output.seekMap!!
        assertEquals(10_000_000L, map.durationUs)
        assertEquals(20, output.picture().sampleCount)
        output.picture().clear()

        val point = map.getSeekPoints(6_000_000).first
        assertTrue("${point.timeUs}", point.timeUs in 4_000_000..6_000_000)
        extractor.seek(point.position, point.timeUs)
        input.setPosition(point.position.toInt())
        extractor.readAll(input)
        val times = output.picture().times()
        assertTrue("$times", times.first() in 4_000..6_000)
        assertEquals("every one from there on, at the times as before", (times.first()..9_500L step 500).toList(), times)
        assertEquals(0L, map.getSeekPoints(0).first.position)
    }

    @Test
    fun `a film without a known length plays, and can't be jumped in`() {
        val film = longFilm()
        val output = FakeExtractorOutput()
        val unknown = FakeExtractorInput.Builder().setData(film).setSimulateUnknownLength(true).build()
        extractor(output).readAll(unknown)
        assertFalse(output.seekMap!!.isSeekable)
        assertEquals(20, output.picture().sampleCount)
    }

    @Test
    fun `a film that breaks off plays to there`() {
        val film = longFilm()
        for (missing in listOf(13, 14, 5_000, 30_000)) {
            val count = read(film.copyOf(film.size - missing)).picture().sampleCount
            assertTrue("$missing: $count", count in 18..20)
        }
    }

    @Test
    fun `its sound has a track of its own`() {
        // Layer II with 192 kbit/s at 48 kHz: 576 bytes for 24 ms.
        val sound = bytes(0xFF, 0xFD, 0xA4, 0x00) + ByteArray(572)
        val film = pack(0) + packet(0xC0, sound + sound, 0) + packet(0xE0, pictures[0], 0) + packet(0xC0, sound) +
            packet(0xBE, ByteArray(100)) + packet(0xE0, pictures[1])
        val output = read(film)
        assertEquals(2, output.numberOfTracks)
        assertEquals(MimeTypes.AUDIO_MPEG_L2, output.trackOutputs[0xC0].lastFormat!!.sampleMimeType)
        assertEquals("a packet without a time goes on", listOf(0L, 24L, 48L), output.trackOutputs[0xC0].times())
        assertEquals(2, output.picture().sampleCount)
    }
}
