package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.MimeTypes
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.transportStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class SkyTsExtractorTest {
    private val noise = ByteArray(700) { (it * 7).toByte() }

    private fun read(film: ByteArray): FakeExtractorOutput {
        val extractor = SkyTsExtractor(0, SubtitleParser.Factory.UNSUPPORTED)
        val output = FakeExtractorOutput()
        val input = FakeExtractorInput.Builder().setData(film).build()
        extractor.init(output)
        val place = PositionHolder()
        while (true) {
            when (extractor.read(input, place)) {
                Extractor.RESULT_END_OF_INPUT -> return output
                Extractor.RESULT_SEEK -> input.setPosition(place.position.toInt())
            }
        }
    }

    private fun FakeExtractorOutput.tracks(): List<FakeTrackOutput> = (0..<numberOfTracks).map { trackOutputs.valueAt(it) }

    private fun FakeExtractorOutput.names() = tracks().mapNotNull { it.lastFormat }
        .filter { it.sampleMimeType == MimeTypes.VIDEO_UNKNOWN }.map { it.codecs }

    private fun FakeExtractorOutput.sound() = tracks().first { it.lastFormat?.sampleMimeType == MimeTypes.AUDIO_AAC }
        .let { track -> (0..<track.sampleCount).map { track.getSampleTimeUs(it) to track.getSampleData(it).toList() } }

    @Test
    fun `a picture that Media3 has no reader for gets a track with its name, and the sound is as without it`() {
        val alone = read(transportStream(0, 640))
        assertEquals("sound alone stays that", 1, alone.numberOfTracks)
        val names = mapOf(
            0x20 to "MVC", 0x21 to "JPEG 2000", 0x32 to "JPEG XS", 0x33 to "VVC", 0x36 to "LCEVC", 0x42 to "AVS",
            0xD1 to "Dirac", 0xD2 to "AVS2", 0xD4 to "AVS3", 0xEA to "VC-1",
        )
        for ((type, name) in names) {
            val output = read(transportStream(0, 640, type to noise))
            assertTrue(name, output.tracksEnded)
            assertEquals(name, 2, output.numberOfTracks)
            assertEquals(listOf(name), output.names())
            assertEquals(name, alone.sound(), output.sound())
        }
    }

    @Test
    fun `beside a picture that has a reader it isn't missed`() {
        val output = read(transportStream(0, 640, 0xEA to noise, 0x1B to noise))
        assertEquals(2, output.numberOfTracks)
        assertEquals(emptyList<String>(), output.names())
    }

    @Test
    fun `what isn't a picture is not told of`() {
        // Subtitles of a Blu-ray, sound of one, and data of somebody's own.
        val output = read(transportStream(0, 640, 0x90 to noise, 0x80 + 0x05 to noise, 0x06 to noise))
        assertEquals(1, output.numberOfTracks)
    }

    @Test
    fun `however often the streams are listed, and whatever is listed later, there is one track for it`() {
        val film = transportStream(0, 640, 0xEA to noise) + transportStream(640, 640, 0xEA to noise) +
            transportStream(1280, 640, 0x33 to noise, 0xEA to noise)
        val output = read(film)
        assertEquals(2, output.numberOfTracks)
        assertEquals(listOf("VC-1"), output.names())
    }

    @Test
    fun `MPEG-1 has the reader for MPEG-2`() {
        val picture = intArrayOf(
            0, 0, 1, 0xB3, 0x16, 0x01, 0x20, 0x83, 0x02, 0xCE, 0x20, 0xA0, 0, 0, 1, 0xB8, 0x80, 0x08, 0, 0x40,
            0, 0, 1, 0, 0, 0x0F, 0xFF, 0xF8, 0, 0, 1, 1, 0x55, 0x55, 0x55, 0x55,
        ).map(Int::toByte).toByteArray()
        val track = read(transportStream(0, 640, 0x01 to picture)).tracks().first { it.lastFormat?.width == 352 }
        assertEquals(288, track.lastFormat!!.height)
        assertTrue("${track.sampleCount}", track.sampleCount > 5)
        assertEquals(C.BUFFER_FLAG_KEY_FRAME, track.getSampleFlags(0) and C.BUFFER_FLAG_KEY_FRAME)
    }
}
