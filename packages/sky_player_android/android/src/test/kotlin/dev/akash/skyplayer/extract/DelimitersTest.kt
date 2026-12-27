package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorInput.SimulatedIOException
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.BLACK_H264
import dev.akash.skyplayer.emptyPackets
import dev.akash.skyplayer.transportStream
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val H264 = 0x1B

/** Media3 knows that a picture in H.264 is complete by the delimiter of the next one. Some streams have none. */
@RunWith(RobolectricTestRunner::class)
internal class DelimitersTest {
    private val delimiter = BLACK_H264.copyOf(6)

    /** The same picture once more, except that by its header it is another one. */
    private val next = "0000000165888202bc98a00029ef80".chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    private val with = BLACK_H264 + delimiter + next
    private val without = BLACK_H264.copyOfRange(delimiter.size, BLACK_H264.size) + next

    private fun FakeExtractorOutput.picture(): FakeTrackOutput =
        (0..<numberOfTracks).map { trackOutputs.valueAt(it) }.single { it.lastFormat?.sampleMimeType == MimeTypes.VIDEO_H264 }

    /**
     * How many samples hold a part of a picture. Where Media3 tells the pictures apart by themselves, what the decoder has to
     * know of them comes in samples of its own (`H264Reader.SampleReader.endNalUnit`).
     */
    private val FakeTrackOutput.pictures: Int
        get() = (0..<sampleCount).map(::getSampleData).count { data ->
            data.toList().windowed(4).any { it.take(3) == listOf<Byte>(0, 0, 1) && it[3].toInt() and 0x1F in 1..5 }
        }

    /** With [breaks] the connection breaks once at every place. Media3 goes on there with the same extractor. */
    private fun ofFile(film: ByteArray, breaks: Boolean = false): FakeTrackOutput {
        val extractor = SkyTsExtractor(0, SubtitleParser.Factory.UNSUPPORTED)
        val output = FakeExtractorOutput()
        val input = FakeExtractorInput.Builder().setData(film).setSimulateIOErrors(breaks).build()
        extractor.init(output)
        val place = PositionHolder()
        while (true) {
            val result = try {
                extractor.read(input, place)
            } catch (_: SimulatedIOException) {
                continue
            }
            when (result) {
                Extractor.RESULT_END_OF_INPUT -> return output.picture()
                Extractor.RESULT_SEEK -> input.setPosition(place.position.toInt())
            }
        }
    }

    /** One reader reads all of them, as it does where nothing breaks between two segments. */
    private fun ofSegments(vararg segments: ByteArray): FakeTrackOutput {
        val output = FakeExtractorOutput()
        val inputs = segments.map { FakeExtractorInput.Builder().setData(it).build() }
        val input = inputs.first()
        val reader = SkyHlsExtractors().createExtractor(
            Uri.parse("http://films.example/0.ts"),
            Format.Builder().build(),
            /* muxedCaptionFormats= */ null,
            TimestampAdjuster(0),
            emptyMap(),
            input,
            PlayerId.UNSET,
        )
        assertEquals("nothing is taken away", 0, input.position)
        reader.init(output)
        for (segment in inputs) while (reader.read(segment)) Unit
        return output.picture()
    }

    @Test
    fun `without them the pictures are told apart by themselves`() {
        val film = transportStream(0, 640, H264 to without)
        // Ten times two. The last one may stay behind.
        assertTrue("${ofFile(film).pictures}", ofFile(film).pictures in 19..20)
        // Of a segment the last two come with the next one.
        assertEquals(38, ofSegments(film, transportStream(640, 640, H264 to without)).pictures)
    }

    @Test
    fun `also when the connection breaks while somebody looks for them`() {
        val pictures = ofFile(transportStream(0, 640, H264 to without), breaks = true).pictures
        assertTrue("$pictures", pictures in 19..20)
    }

    /** What stands before the first picture, or the delimiter, is as long as it likes. */
    @Test
    fun `the mark that something begins may lie across two packets`() {
        for (size in 150..180) {
            val before = byteArrayOf(0, 0, 0, 1, 0x0C) + ByteArray(size) { -1 } + byteArrayOf(-128)
            assertTrue("$size", lacksThem(transportStream(0, 640, H264 to before + without)))
            assertFalse("$size", lacksThem(transportStream(0, 640, H264 to before + with)))
        }
    }

    @Test
    fun `with them each picture is read whole, as ever`() {
        val film = transportStream(0, 640, H264 to with)
        for (picture in listOf(ofFile(film), ofSegments(film))) {
            assertTrue("${picture.sampleCount}", picture.sampleCount in 19..20)
            assertArrayEquals(BLACK_H264, picture.getSampleData(0))
            assertArrayEquals(delimiter + next, picture.getSampleData(1))
        }
    }

    @Test
    fun `the first picture may be long in coming`() {
        val film = transportStream(0, 20_000, H264 to ByteArray(0)) + transportStream(20_032, 640, H264 to without)
        assertEquals(38, ofSegments(film, transportStream(20_672, 640, H264 to without)).pictures)
    }

    /** All that is looked through is held in memory, and a broken stream may never have what is looked for. */
    @Test
    fun `but nobody looks through the whole film for it`() {
        assertFalse(lacksThem(emptyPackets(3_000) + transportStream(0, 640, H264 to without)))
    }

    private fun lacksThem(film: ByteArray) = lacksDelimiters(FakeExtractorInput.Builder().setData(film).build())

    @Test
    fun `what has no such picture isn't looked through for one`() {
        val radio = transportStream(0, 640)
        assertFalse(lacksThem(radio + transportStream(640, 640, H264 to without)))
        assertFalse(lacksThem(ByteArray(0)))
        assertFalse(lacksThem(ByteArray(10_000) { it.toByte() }))
        assertFalse("broken behind its first packet", lacksThem(radio.copyOf(188) + ByteArray(10_000)))
    }
}
