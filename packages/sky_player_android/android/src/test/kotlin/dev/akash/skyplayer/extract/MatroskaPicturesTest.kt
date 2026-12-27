package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.mkv.SkyMatroskaExtractor
import androidx.media3.extractor.text.DefaultSubtitleParserFactory
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorInput.SimulatedIOException
import androidx.media3.test.utils.FakeExtractorOutput
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A Matroska film's picture, whatever made it: one that nobody can decode must be known as one, or the film plays as sound. */
@RunWith(RobolectricTestRunner::class)
class MatroskaPicturesTest {
    private fun track(number: Int, type: Int, codec: String, private: ByteArray? = null, isDefault: Boolean = true) = element(
        0xAE,
        element(0xD7, byteArrayOf(number.toByte())),
        element(0x83, byteArrayOf(type.toByte())),
        element(0x86, codec.toByteArray()),
        if (isDefault) byteArrayOf() else element(0x88, byteArrayOf(0)),
        private?.let { element(0x63A2, it) } ?: byteArrayOf(),
        if (type == 1) element(0xE0, element(0xB0, byteArrayOf(2, 0)), element(0xBA, byteArrayOf(1, 0))) else byteArrayOf(),
    )

    private fun picture(codec: String, private: ByteArray? = null) = read(track(1, 1, codec, private)).single()

    private fun read(vararg tracks: ByteArray): List<Format> {
        val file = MatroskaFile(info(), Part("tracks") { element(TRACKS, *tracks) }, *film())
        val input = FakeExtractorInput.Builder().setData(file.bytes).build()
        val output = FakeExtractorOutput()
        val extractor = SkyMatroskaExtractor(DefaultSubtitleParserFactory(), 0)
        extractor.init(output)
        while (!output.tracksEnded) extractor.read(input, PositionHolder())
        return (0 until output.numberOfTracks).map { output.trackOutputs.valueAt(it).lastFormat!! }
    }

    /** What Windows says of a picture, as it lies in the file. */
    private fun windows(tag: String, vararg extra: Byte): ByteArray =
        ByteBuffer.allocate(40 + extra.size).order(ByteOrder.LITTLE_ENDIAN)
            .putInt(40 + extra.size).putInt(512).putInt(256).putShort(1).putShort(24).put(tag.toByteArray(Charsets.ISO_8859_1))
            .put(ByteArray(20)).put(extra).array()

    private fun byWindows(tag: String, vararg extra: Byte) = picture("V_MS/VFW/FOURCC", windows(tag, *extra))

    @Test
    fun `a film that was an AVI before keeps its format, the encoder and what the decoder needs`() {
        val types = mapOf(
            "DIV3" to "video/mp43",
            "div3" to "video/mp43",
            "MP42" to "video/mp42",
            "XVID" to MimeTypes.VIDEO_MP4V,
            "DX50" to MimeTypes.VIDEO_MP4V,
            "WMV2" to "video/x-wmv2",
            "WMV3" to "video/x-wmv3",
        )
        for ((tag, type) in types) {
            val format = byWindows(tag, 7, 8, 9)
            assertEquals(tag, type, format.sampleMimeType)
            assertEquals(tag, tag, format.codecs)
            assertEquals("512x256", "${format.width}x${format.height}")
            assertArrayEquals(byteArrayOf(7, 8, 9), format.initializationData.single())
        }
    }

    @Test
    fun `VC-1's data begins with its first start code`() {
        val format = byWindows("WVC1", 0x24, 0, 0, 1, 0x0F, 1, 2)
        assertEquals("video/wvc1", format.sampleMimeType)
        assertArrayEquals(byteArrayOf(0, 0, 1, 0x0F, 1, 2), format.initializationData.single())
    }

    @Test
    fun `MPEG-1 and DivX 3 have names of their own too`() {
        assertEquals(MimeTypes.VIDEO_MPEG, picture("V_MPEG1").sampleMimeType)
        assertEquals("video/mp43", picture("V_MPEG4/MS/V3").sampleMimeType)
        assertEquals(MimeTypes.VIDEO_MPEG2, picture("V_MPEG2").sampleMimeType)
    }

    @Test
    fun `a picture that nobody knows is still a picture`() {
        val unknown = listOf(
            picture("V_REAL/RV40"),
            picture("V_FROM_TOMORROW"),
            byWindows("CVID"),
            picture("V_MS/VFW/FOURCC", windows("DIV3").copyOf(20)),
        )
        for (format in unknown) assertEquals(MimeTypes.VIDEO_UNKNOWN, format.sampleMimeType)
        assertEquals("for whoever reads the error", "CVID", unknown[2].codecs)
        assertEquals(C.TRACK_TYPE_VIDEO, MimeTypes.getTrackType(unknown[0].sampleMimeType))
    }

    @Test
    fun `a sound that nobody knows stays away, and the picture stays`() {
        val formats = read(track(1, 1, "V_VP8", null), track(2, 2, "A_FROM_TOMORROW", null))
        assertEquals(listOf(MimeTypes.VIDEO_VP8), formats.map { it.sampleMimeType })
    }

    // More than one picture

    /** Reads a film as Media3 does, wherever it wants to go. Where [breaks], every read fails once and goes on there. */
    private class Reading(file: MatroskaFile, breaks: Boolean = false) {
        val output = FakeExtractorOutput()
        private val input = FakeExtractorInput.Builder().setData(file.bytes).setSimulateIOErrors(breaks).setSimulatePartialReads(breaks).build()
        private val extractor = SkyMatroskaExtractor(DefaultSubtitleParserFactory(), 0).apply { init(output) }

        fun toItsTracks() = apply { while (!output.tracksEnded) extractor.read(input, PositionHolder()) }

        fun toTheEnd() = apply {
            val place = PositionHolder()
            while (true) {
                try {
                    when (extractor.read(input, place)) {
                        Extractor.RESULT_END_OF_INPUT -> return@apply
                        Extractor.RESULT_SEEK -> input.setPosition(place.position.toInt())
                    }
                } catch (_: SimulatedIOException) {
                    continue
                }
            }
        }

        fun from(position: Long, timeUs: Long) = apply {
            extractor.seek(position, timeUs)
            input.setPosition(position.toInt())
        }

        fun types(): List<String?> = (0 until output.numberOfTracks).map { output.trackOutputs.valueAt(it).lastFormat!!.sampleMimeType }
    }

    private fun withIndex(cuesFor: Int, vararg tracks: ByteArray) =
        MatroskaFile(seekHead("front", CUES at "cues"), info(), Part("tracks") { element(TRACKS, *tracks) }, *film(), cues(cuesFor))

    @Test
    fun `beside a picture that is known, one that nobody knows changes nothing, its index neither`() {
        val films = mapOf(
            "behind it" to withIndex(1, track(1, 1, "V_VP8"), track(2, 1, "V_FROM_TOMORROW")),
            "in front, and the one that the file prefers" to
                withIndex(2, track(1, 1, "V_REAL/RV40"), track(2, 1, "V_VP8", isDefault = false)),
            "by Windows' name" to withIndex(1, track(1, 1, "V_VP8"), track(2, 1, "V_MS/VFW/FOURCC", windows("CVID"))),
        )
        for ((what, film) in films) {
            val read = Reading(film).toTheEnd()
            assertEquals(what, listOf(MimeTypes.VIDEO_VP8), read.types())
            assertTrue(what, read.output.seekMap.isOfTheFilm)
            assertEquals(what, 4_000_000L, read.output.seekMap.getSeekPoints(4_500_000).first.timeUs)
        }
    }

    @Test
    fun `of pictures that are all unknown one is there, and the sound beside it`() {
        val formats = read(track(1, 1, "V_REAL/RV40"), track(2, 2, "A_AC3"), track(3, 1, "V_FROM_TOMORROW"))
        assertEquals(setOf(MimeTypes.VIDEO_UNKNOWN, MimeTypes.AUDIO_AC3), formats.map { it.sampleMimeType }.toSet())
        assertEquals("V_REAL/RV40", formats.single { it.sampleMimeType == MimeTypes.VIDEO_UNKNOWN }.codecs)
        assertEquals(2, formats.size)
    }

    // Motion JPEG, and covers

    private val jpeg = track(1, 1, "V_MJPEG")
    private val ac3 = track(2, 2, "A_AC3")

    /** Sound with pictures at these places in each two seconds of it. */
    private fun music(picture: ByteArray, vararg picturesMs: List<Int>, inGroups: Boolean = false) = MatroskaFile(
        info(),
        Part("tracks") { element(TRACKS, picture, ac3) },
        *Array(picturesMs.size) { cluster(it, picturesMs[it], inGroups) },
    )

    @Test
    fun `music with its cover as a track is music, however often it begins anew`() {
        val covers = mapOf("JPEG" to jpeg, "PNG, by Windows' name" to track(1, 1, "V_MS/VFW/FOURCC", windows("MPNG")))
        for ((what, cover) in covers) {
            for (breaks in listOf(false, true)) {
                val film = music(cover, listOf(0), listOf(), listOf())
                val read = Reading(film, breaks).toTheEnd()
                assertEquals(what, listOf(MimeTypes.AUDIO_AC3), read.types())
                assertEquals(what, 6, read.output.trackOutputs[2].sampleCount)
                repeat(6) { read.from(film["cluster0"], 0).toTheEnd() }
                assertEquals(what, 7 * 6, read.output.trackOutputs[2].sampleCount)
            }
        }
        Reading(music(jpeg, listOf(0), listOf(1000), listOf(), listOf(1500))).toTheEnd()
    }

    @Test
    fun `a film in Motion JPEG doesn't play as sound alone, wherever it begins`() {
        for (inGroups in listOf(false, true)) {
            for (breaks in listOf(false, true)) {
                val each = listOf(0, 1000)
                val film = music(jpeg, each, each, each, inGroups = inGroups)
                val error = assertThrows(ParserException::class.java) { Reading(film, breaks).toTheEnd() }
                assertEquals(C.DATA_TYPE_MEDIA, error.dataType)
                assertFalse("the file is fine", error.contentIsMalformed)
            }
        }
        // The viewer left off further on. Of its beginning only the tracks have been read.
        val film = music(jpeg, listOf(0, 1000), listOf(0, 1000), listOf(0, 1000))
        val resumed = Reading(film).toItsTracks().from(film["cluster1"], 2_000_000)
        assertThrows(ParserException::class.java) { resumed.toTheEnd() }
    }

    @Test
    fun `where there is no sound either, a cover's format is a picture that nobody can decode`() {
        val format = read(jpeg).single()
        assertEquals("${MimeTypes.VIDEO_UNKNOWN} V_MJPEG", "${format.sampleMimeType} ${format.codecs}")
    }
}
