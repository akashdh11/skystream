package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.Black
import dev.akash.skyplayer.Black.Companion.HANGING
import dev.akash.skyplayer.Black.Companion.SMALL
import dev.akash.skyplayer.H264
import dev.akash.skyplayer.emptyPackets
import dev.akash.skyplayer.filmPart
import dev.akash.skyplayer.mp4Fragment
import dev.akash.skyplayer.mp4Front
import dev.akash.skyplayer.transportStream
import dev.akash.skyplayer.withoutLengths
import java.io.IOException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val PACKET = TsExtractor.TS_PACKET_SIZE

/** Where [transportStream] puts the first of its other streams. */
private const val PID_PICTURE = 0x102

/** A part of a film whose pictures come without their setup, and what is made of it. */
@RunWith(RobolectricTestRunner::class)
internal class MissingSetupTest {
    private var asked = 0

    /** What comes of a part's picture: the times, the flags and the bytes of each, and the format. */
    private data class Pictures(val size: Int?, val samples: List<Triple<Long, Int, List<Byte>>>)

    private fun pictures(output: FakeExtractorOutput): Pictures {
        val track = (0 until output.numberOfTracks).map { output.trackOutputs.valueAt(it) }
            .firstOrNull { it.lastFormat?.sampleMimeType?.startsWith("video/") == true } ?: return Pictures(null, emptyList())
        return Pictures(track.lastFormat?.width, samples(track))
    }

    private fun samples(track: FakeTrackOutput) = (0 until track.sampleCount).map {
        Triple(track.getSampleTimeUs(it), track.getSampleFlags(it), track.getSampleData(it).toList())
    }

    private fun HlsExtractorFactory.reader(part: ByteArray) = createExtractor(
        Uri.parse("http://films.test/4.ts"),
        Format.Builder().build(),
        /* muxedCaptionFormats= */ null,
        TimestampAdjuster(0),
        emptyMap(),
        FakeExtractorInput.Builder().setData(part).build(),
        PlayerId.UNSET,
    )

    private fun read(vararg parts: ByteArray, isShaky: Boolean = false, elsewhere: () -> ByteArray?): Pictures {
        val factory = MissingSetup(SkyHlsExtractors()) { asked++.let { elsewhere() } }
        return pictures(read(factory.reader(parts[0]), parts.toList(), isShaky))
    }

    private fun read(reader: HlsMediaChunkExtractor, parts: List<ByteArray>, isShaky: Boolean = false): FakeExtractorOutput {
        val output = FakeExtractorOutput()
        reader.init(output)
        for (part in parts) {
            val input = FakeExtractorInput.Builder().setData(part).setSimulateIOErrors(isShaky)
                .setSimulatePartialReads(isShaky).setSimulateUnknownLength(isShaky).build()
            var goesOn = true
            while (goesOn) {
                try {
                    goesOn = reader.read(input)
                } catch (_: FakeExtractorInput.SimulatedIOException) {
                    // As where a load is tried again: what was only looked at comes again.
                    input.resetPeekPosition()
                }
            }
        }
        return output
    }

    /** The same part as it is where its first picture brings the setup along. */
    private fun whole(picture: Black = SMALL) =
        read(filmPart(0, 64, picture.whole) + filmPart(64, 576, picture.bare)) { error("It is there") }

    private val bare = filmPart(0, 640, SMALL.bare)

    @Test
    fun `a part without its setup is read as if its first picture had brought it`() {
        val pictures = read(bare) { SMALL.setup }
        assertEquals(whole(), pictures)
        assertEquals("the first one of them has it", (Black.DELIMITER + SMALL.setup).toList(), pictures.samples[0].third.take(41))
        assertEquals(SMALL.size, pictures.size)
        assertEquals("it is asked for once", 1, asked)
    }

    @Test
    fun `also where it doesn't say how long its pictures are, as most don't`() {
        assertEquals(whole(), read(withoutLengths(bare)) { SMALL.setup })
        assertArrayEquals(SMALL.setup, setupIn(withoutLengths(filmPart(0, 640, SMALL.whole))))
        assertNull(setupIn(withoutLengths(bare)))
    }

    /** The last one is still open where a part ends, as in Media3 alone. */
    @Test
    fun `no picture of it is missing`() {
        assertEquals(10, read(bare, filmPart(640, 64, SMALL.bare)) { SMALL.setup }.samples.size)
    }

    @Test
    fun `however its bytes come`() {
        assertEquals(whole(), read(bare, isShaky = true) { SMALL.setup })
    }

    @Test
    fun `a part that has its setup is left as it is, and nothing is asked for`() {
        val part = filmPart(0, 640, SMALL.whole)
        val untouched = pictures(read(SkyHlsExtractors().reader(part), listOf(part)))
        assertEquals(untouched, read(part) { error("It is there") })
        assertEquals(untouched, read(part, isShaky = true) { error("It is there") })
        assertEquals("and what comes behind it", 19, read(part, bare) { error("It is there") }.samples.size)
    }

    /** Whoever cuts a film elsewhere than at its key pictures. Nobody can show those before the first one anyway. */
    @Test
    fun `nothing is asked for where the setup comes with the first picture that can be shown`() {
        read(filmPart(0, 320, HANGING) + filmPart(320, 320, SMALL.whole)) { error("It comes") }
        assertEquals(0, asked)
        val split = filmPart(0, 64, HANGING) + transportStream(64, 64, H264 to Black.DELIMITER + SMALL.setup)
        assertEquals(SMALL.size, read(split + filmPart(128, 320, SMALL.bare)) { error("It has come") }.size)
    }

    @Test
    fun `it is asked for at the first picture that can be shown, wherever that is`() {
        val far = filmPart(0, 6_400, HANGING)
        val pictures = read(far, filmPart(6_400, 640, SMALL.bare)) { SMALL.setup }
        assertEquals(1, asked)
        assertEquals(9, pictures.samples.count { (_, flags, _) -> flags and C.BUFFER_FLAG_KEY_FRAME != 0 })
    }

    @Test
    fun `also one that the stream only marks as such`() {
        val marked = filmPart(0, 640, HANGING).also { part ->
            // A picture is short here, so its packet has a field of stuffing with the flags in front.
            part[(part.indices step PACKET).filter { part.pidAt(it) == PID_PICTURE }[2] + 5] = 0x40
        }
        val pictures = read(marked) { SMALL.setup }
        assertEquals(1, asked)
        assertEquals("the third of them", listOf(C.BUFFER_FLAG_KEY_FRAME, 0, 0, 0, 0, 0, 0), pictures.samples.map { it.second })
    }

    @Test
    fun `pictures without delimiters get it as well`() {
        // Their numbers do: here each has another one than the last.
        val other = SMALL.bareAlone.also { it[6] = 0x8C.toByte() }
        fun part(first: ByteArray) = filmPart(0, 64, first) +
            (1L..9L).map { filmPart(it * 64, 64, if (it % 2 == 0L) SMALL.bareAlone else other) }.reduce(ByteArray::plus)
        val pictures = read(part(SMALL.bareAlone)) { SMALL.setup }
        assertEquals(SMALL.size, pictures.size)
        assertTrue("${pictures.samples.size}", pictures.samples.size >= 8)
        assertEquals(1, asked)
        assertEquals("as where the first one brings it", read(part(SMALL.setup + SMALL.bareAlone)) { error("It is there") }, pictures)
    }

    @Test
    fun `all units of a setup go with the picture`() {
        val two = SMALL.setup + byteArrayOf(0, 0, 0, 1, 0x68, 0x5A, 0x3C, 0x20) + ByteArray(400) { 0x11 }
        val first = read(bare) { two }.samples[0].third
        assertEquals((Black.DELIMITER + two + SMALL.bareAlone).toList(), first)
    }

    @Test
    fun `without an answer all is as it was, and the next picture asks again`() {
        val untouched = pictures(read(SkyHlsExtractors().reader(bare), listOf(bare)))
        assertEquals(untouched, read(bare) { null })
        assertEquals(10, asked)
        asked = 0
        assertEquals("from the third one on", 7, read(bare) { if (asked < 3) null else SMALL.setup }.samples.size)
        assertEquals(3, asked)
    }

    @Test
    fun `where the asking breaks off nothing is lost`() {
        val factory = MissingSetup(SkyHlsExtractors()) { if (asked++ == 0) throw IOException("Gone") else SMALL.setup }
        val reader = factory.reader(bare)
        val output = FakeExtractorOutput().also(reader::init)
        val input = FakeExtractorInput.Builder().setData(bare).build()
        assertThrows(IOException::class.java) { while (reader.read(input)) Unit }
        // Media3 opens the part again where the last input had come to.
        val rest = FakeExtractorInput.Builder().setData(bare.copyOfRange(input.position.toInt(), bare.size)).build()
        while (reader.read(rest)) Unit
        assertEquals(whole(), pictures(output))
    }

    /** What Media3 gets to read of [parts], and with how many bytes it asks. */
    private inner class Media3 : HlsMediaChunkExtractor {
        val inputs = mutableListOf<ExtractorInput>()

        override fun init(extractorOutput: ExtractorOutput) = Unit

        override fun read(extractorInput: ExtractorInput): Boolean {
            inputs += extractorInput
            return extractorInput.read(ByteArray(50 * PACKET), 0, 50 * PACKET) != C.RESULT_END_OF_INPUT
        }

        override fun isPackedAudioExtractor() = false

        override fun isReusable() = true

        override fun recreate() = this

        override fun onTruncatedSegmentParsed() = Unit
    }

    /** Looking costs little, but a film is long. */
    @Test
    fun `once it is clear, and where there is no such picture, Media3 reads for itself`() {
        val h265 = 0x24
        val parts = mapOf(
            "a setup" to filmPart(0, 1_920, SMALL.whole),
            "one from elsewhere" to filmPart(0, 1_920, SMALL.bare),
            "sound" to transportStream(0, 1_920),
            "another picture" to transportStream(0, 1_920, h265 to SMALL.bare),
            "an MP4" to mp4Front("H263") + mp4Fragment(0, track = 2),
        )
        for ((what, part) in parts) {
            val media3 = Media3()
            asked = 0
            val reader = MissingSetup(HlsExtractorFactory { _, _, _, _, _, _, _ -> media3 }) { asked++.let { SMALL.setup } }.reader(part)
            val input = FakeExtractorInput.Builder().setData(part).build()
            while (reader.read(input)) Unit
            assertTrue("$what: ${media3.inputs.indexOf(input)}", media3.inputs.indexOf(input) in 0..6)
            assertEquals("$what: from then on", 1, media3.inputs.dropWhile { it !== input }.distinct().size)
            assertEquals(what, if (what == "one from elsewhere") 1 else 0, asked)
        }
    }

    // The packets that a setup takes.

    private fun ByteArray.pidAt(at: Int) = (this[at + 1].toInt() and 0x1F shl 8) or (this[at + 2].toInt() and 0xFF)

    private fun ByteArray.packets() = toList().chunked(PACKET).map { it.toByteArray() }

    private val firstOfPicture get() = bare.packets().first { it.pidAt(0) == PID_PICTURE }

    private fun content(packet: ByteArray): ByteArray {
        val hasField = packet[3].toInt() and 0x20 != 0
        return packet.copyOfRange(4 + if (hasField) 1 + (packet[4].toInt() and 0xFF) else 0, PACKET)
    }

    private fun lengthOf(content: ByteArray) = (content[4].toInt() and 0xFF shl 8) or (content[5].toInt() and 0xFF)

    @Test
    fun `a packet with a setup says by how much longer the picture is`() {
        val before = content(firstOfPicture)
        for (length in listOf(1, 183, 184, 185, 1_000)) {
            val setup = ByteArray(length) { (it % 200 + 2).toByte() }
            val packets = checkNotNull(withSetup(firstOfPicture, setup)).packets()
            assertTrue(packets.all { it.size == PACKET && it[0].toInt() == 0x47 && it.pidAt(0) == PID_PICTURE })
            assertEquals("one picture begins", listOf(0), packets.indices.filter { packets[it][1].toInt() and 0x40 != 0 })
            val after = packets.map(::content).reduce(ByteArray::plus)
            assertEquals(before.size + length, after.size)
            assertEquals(lengthOf(before) + length, lengthOf(after))
            val head = 14 + Black.DELIMITER.size
            assertArrayEquals(setup, after.copyOfRange(head, head + length))
            assertArrayEquals(before.copyOfRange(head, before.size), after.copyOfRange(head + length, after.size))
        }
    }

    @Test
    fun `one that says no length goes on saying none, and one that would be too long says none`() {
        for (said in listOf(0x0000, 0xFFF0)) {
            val packet = firstOfPicture
            val at = PACKET - content(packet).size
            packet[at + 4] = (said shr 8).toByte()
            packet[at + 5] = said.toByte()
            val packets = checkNotNull(withSetup(packet, SMALL.setup)).packets()
            assertEquals(0, lengthOf(content(packets[0])))
        }
    }

    /** The clock of the programme stands there, and that a picture can be shown by itself. */
    @Test
    fun `what else the packet says stays`() {
        val packet = firstOfPicture
        val field = byteArrayOf(0x50, 1, 2, 3, 4, 5, 6)
        field.copyInto(packet, 5)
        val first = checkNotNull(withSetup(packet, SMALL.setup)).packets()[0]
        assertArrayEquals(field, first.copyOfRange(5, 12))
    }

    @Test
    fun `where a picture doesn't begin in its packet nothing is put there`() {
        val packet = firstOfPicture
        packet[PACKET - content(packet).size + 8] = 0xFF.toByte()
        assertNull(withSetup(packet, SMALL.setup))
    }

    // The head of a first part.

    @Test
    fun `the setup is found in the head of a part, wherever it begins to be one`() {
        val part = filmPart(0, 640, SMALL.whole)
        assertArrayEquals(SMALL.setup, setupIn(part))
        assertArrayEquals("behind other pictures", SMALL.setup, setupIn(filmPart(0, 640, HANGING) + part))
        assertArrayEquals("behind bytes that are none of it", SMALL.setup, setupIn(ByteArray(100) { 9 } + part))
        assertArrayEquals("behind empty packets", SMALL.setup, setupIn(emptyPackets(100) + part))
        assertArrayEquals("in a head that is cut", SMALL.setup, setupIn(part.copyOf(5 * PACKET + 77)))
    }

    @Test
    fun `and no half one`() {
        val part = transportStream(0, 64, H264 to Black.DELIMITER + SMALL.setup)
        assertNull("nobody knows whether it goes on", setupIn(part.copyOf(3 * PACKET)))
        assertNull(setupIn(bare))
        assertNull(setupIn(transportStream(0, 640, H264 to Black.DELIMITER + SMALL.setup.copyOf(27) + SMALL.bareAlone)))
    }

    @Test
    fun `none in what is no part of a film`() {
        assertNull(setupIn(ByteArray(0)))
        assertNull(setupIn(ByteArray(5_000) { (it * 31).toByte() }))
        assertNull(setupIn("<!DOCTYPE html><html></html>".repeat(100).encodeToByteArray()))
        assertNull(setupIn(transportStream(0, 640, 0x24 to SMALL.whole)))
        assertNull(setupIn(mp4Front("H263")))
        // Its list of streams says that it is longer than it is.
        val broken = filmPart(0, 640, SMALL.whole).also { it[PACKET + 4 + 184 - 30] = -1 }
        for (at in PACKET until 2 * PACKET) broken.copyOf().also { it[at] = -1 }.let(::setupIn)
    }
}
