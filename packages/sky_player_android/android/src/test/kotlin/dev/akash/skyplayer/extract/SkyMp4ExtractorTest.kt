package dev.akash.skyplayer.extract

import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.mp4.FragmentedMp4Extractor
import androidx.media3.extractor.mp4.Mp4Extractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorInput.SimulatedIOException
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.box
import dev.akash.skyplayer.ints
import dev.akash.skyplayer.mp4Fragment
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class SkyMp4ExtractorTest {
    private val sound = box(".mp3", ByteArray(28))

    private fun picture(name: String) = box(name, ByteArray(24), ints(320 shl 16 or 240), ByteArray(50))

    /** The same by the number that MPEG-4 has for a format: FFmpeg packs JPEG (0x6C) and PNG (0x6D) into an MP4 that way. */
    private fun picture(type: Int): ByteArray {
        val said = byteArrayOf(3, 22, 0, 1, 0, 4, 17, type.toByte(), 0x11, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 5, 0)
        return box("mp4v", ByteArray(24), ints(320 shl 16 or 240), ByteArray(50), box("esds", ints(0), said))
    }

    /** A track with [count] samples of ten bytes, or without a list of them. */
    private fun track(
        id: Int,
        kind: String,
        format: ByteArray,
        samplesAt: Int?,
        isOn: Boolean = true,
        count: Int = 3,
        seconds: Int = 3,
    ): ByteArray {
        val size = if (kind == "vide") intArrayOf(320 shl 16, 240 shl 16) else intArrayOf(0, 0)
        val samples = if (samplesAt == null) {
            box("stsz", ints(0, 0, 0))
        } else {
            box("stts", ints(0, 1, count, 1000)) + box("stsc", ints(0, 1, 1, count, 1)) + box("stsz", ints(0, 10, count)) + box("stco", ints(0, 1, samplesAt))
        }
        val media = box(
            "mdia",
            box("mdhd", ints(0, 0, 0, 1000, seconds * 1000, 0)),
            box("hdlr", ints(0, 0), kind.toByteArray()),
            box("minf", box("stbl", box("stsd", ints(0, 1), format), samples)),
        )
        return box("trak", box("tkhd", ints(if (isOn) 1 else 0, 0, 0, id, *IntArray(15), *size)), media)
    }

    private val brand = box("ftyp", "isom".toByteArray(), ints(0))

    /** More than Media3 reads through to get to what lies behind it. */
    private val data = box("mdat", ByteArray(300_000) { it.toByte() })

    private fun film(vararg pictures: String, isAtEnd: Boolean = false, isOn: Boolean = true, seconds: Int = 3): ByteArray =
        film(pictures.map { picture(it) }, isAtEnd, isOn, seconds = seconds)

    /** Each of [pictures] has [count] samples in so many [seconds], and the sound three. */
    private fun film(
        pictures: List<ByteArray>,
        isAtEnd: Boolean = false,
        isOn: Boolean = true,
        count: Int = 3,
        seconds: Int = 3,
    ): ByteArray {
        fun list(dataAt: Int): ByteArray {
            val tracks = pictures.mapIndexed { i, format ->
                track(i + 2, "vide", format, dataAt + 8 + 30 * (i + 1), isOn, count, seconds)
            }
            return box("moov", box("mvhd", ints(0, 0, 0, 1000)), track(1, "soun", sound, dataAt + 8), *tracks.toTypedArray())
        }
        return if (isAtEnd) brand + data + list(brand.size) else brand + list(brand.size + list(0).size) + data
    }

    /** In fragments of two seconds, with a picture in each of the [pieces] of the first and nothing but sound behind it. */
    private fun fragments(pictures: List<ByteArray>, pieces: Int, ms: Int = 2_000): ByteArray {
        val extends = box("mvex", *Array(pictures.size + 1) { box("trex", ints(0, it + 1, 1, 2000, 10, 0)) })
        val tracks = pictures.mapIndexed { i, format -> track(i + 2, "vide", format, null) }
        val list = box("moov", box("mvhd", ints(0, 0, 0, 1000)), track(1, "soun", sound, null), *tracks.toTypedArray(), extends)
        val shown = pictures.indices.map { mp4Fragment(0, track = it + 2, pieces = pieces, ms = ms) }
        return shown.fold(brand + list) { film, part -> film + part } + mp4Fragment(0) + mp4Fragment(2000)
    }

    private fun fragments(picture: String): ByteArray {
        val extends = box("mvex", box("trex", ints(0, 1, 1, 2000, 10, 0)), box("trex", ints(0, 2, 1, 2000, 10, 0)))
        val list = box("moov", box("mvhd", ints(0, 0, 0, 1000)), track(1, "soun", sound, null), track(2, "vide", picture(picture), null), extends)
        return brand + list + mp4Fragment(0) + mp4Fragment(2000)
    }

    private fun plain() = Mp4Extractor(SubtitleParser.Factory.UNSUPPORTED)
    private fun inFragments() = FragmentedMp4Extractor(SubtitleParser.Factory.UNSUPPORTED)

    /** What comes out of [film]. Where [breaks], every read fails once, and goes on there or, if it [startsAnew], at the start. */
    private fun read(extractor: Extractor, film: ByteArray, breaks: Boolean = false, startsAnew: Boolean = false): FakeExtractorOutput {
        val output = FakeExtractorOutput()
        val input = FakeExtractorInput.Builder().setData(film).setSimulateIOErrors(breaks).setSimulatePartialReads(breaks).build()
        extractor.init(output)
        val place = PositionHolder()
        while (true) {
            try {
                when (extractor.read(input, place)) {
                    Extractor.RESULT_END_OF_INPUT -> return output
                    Extractor.RESULT_SEEK -> input.setPosition(place.position.toInt())
                }
            } catch (_: SimulatedIOException) {
                if (!startsAnew || output.tracksEnded) continue
                input.setPosition(0)
                extractor.seek(0, 0)
            }
        }
    }

    private fun FakeExtractorOutput.tracks(): List<FakeTrackOutput> = (0..<numberOfTracks).map { trackOutputs.valueAt(it) }

    private fun FakeExtractorOutput.pictures() = tracks().mapNotNull { it.lastFormat }.filter { MimeTypes.isVideo(it.sampleMimeType) }
        .map { "${it.sampleMimeType} ${it.codecs} ${it.width}x${it.height}" }

    private fun FakeExtractorOutput.sound() = trackOutputs[0].let { track ->
        (0..<track.sampleCount).map { track.getSampleTimeUs(it) to track.getSampleData(it).toList() }
    }

    private val lost = listOf("video/x-unknown SVQ3 320x240")

    @Test
    fun `a picture that Media3 throws away gets a track with its name, and the sound is as without it`() {
        val films = listOf(
            Triple("in front", film("SVQ3"), ::plain),
            Triple("behind the samples", film("SVQ3", isAtEnd = true), ::plain),
            Triple("in fragments", fragments("SVQ3"), ::inFragments),
        )
        for ((where, film, media3) in films) {
            val expected = read(media3(), film)
            assertEquals("$where: what Media3 says of it", emptyList<String>(), expected.pictures())
            assertTrue(where, expected.sound().size > 1)
            for ((breaks, startsAnew) in listOf(false to false, true to false, true to true)) {
                val said = "$where, breaks: $breaks, starts anew: $startsAnew"
                val output = read(SkyMp4Extractor(media3()), film, breaks, startsAnew)
                assertTrue(said, output.tracksEnded)
                assertEquals(said, lost, output.pictures())
                assertEquals(said, expected.sound(), output.sound())
                assertEquals(said, expected.seekMap.durationUs, output.seekMap.durationUs)
                assertEquals(said, expected.seekMap.isSeekable, output.seekMap.isSeekable)
            }
        }
    }

    @Test
    fun `a film with a picture that Media3 knows plays as it does without ours`() {
        for (pictures in listOf(arrayOf("H263"), arrayOf("H263", "SVQ3"), arrayOf("SVQ3", "H263"))) {
            val film = film(*pictures)
            val media3 = read(plain(), film)
            assertEquals(listOf("video/3gpp null 320x240"), media3.pictures())
            val ours = read(SkyMp4Extractor(plain()), film)
            assertEquals(media3.pictures(), ours.pictures())
            assertEquals(media3.numberOfTracks, ours.numberOfTracks)
        }
    }

    @Test
    fun `the pictures to a book's chapters aren't missed`() {
        for (film in listOf(film(), film("jpeg", seconds = 600), film("SVQ3", isOn = false))) {
            val output = read(SkyMp4Extractor(plain()), film)
            assertEquals(emptyList<String>(), output.pictures())
            assertEquals(1, output.numberOfTracks)
        }
    }

    /** JPEG has a type of its own in Media3, that of an image, in a track of pictures. The player shows nothing of it. */
    @Test
    fun `a film in Motion JPEG is one, and a cover in the same format isn't`() {
        assertEquals("from an old camera", listOf("video/x-unknown jpeg 320x240"), read(SkyMp4Extractor(plain()), film("jpeg")).pictures())
        for (type in listOf(0x6C, 0x6D)) {
            val film = film(listOf(picture(type)))
            assertEquals("$type: what Media3 says", emptyList<String>(), read(plain(), film).pictures())
            assertEquals("$type", listOf("video/x-unknown mp4v 320x240"), read(SkyMp4Extractor(plain()), film).pictures())
            val music = film(listOf(picture(type)), count = 1)
            val output = read(SkyMp4Extractor(plain()), music)
            assertEquals("$type: a cover", emptyList<String>(), output.pictures())
            assertEquals("$type: a cover", read(plain(), music).numberOfTracks, output.numberOfTracks)
        }
        val both = film(listOf(picture(0x6C), picture("H263")))
        assertEquals("beside a film's", listOf("video/3gpp null 320x240"), read(SkyMp4Extractor(plain()), both).pictures())
    }

    /** There the list of tracks says nothing of how many pictures there are. */
    @Test
    fun `also in fragments, where only their times tell`() {
        fun ours(film: ByteArray) = read(SkyMp4Extractor(inFragments()), film)
        val jpeg = listOf(picture(0x6C))
        val film = fragments(jpeg, pieces = 20)
        val media3 = read(inFragments(), film)
        assertEquals("what Media3 says", listOf("image/jpeg"), media3.tracks().mapNotNull { it.lastFormat?.sampleMimeType }.filter(MimeTypes::isImage))
        val refused = assertThrows(ParserException::class.java) { ours(film) }
        assertFalse("nothing is wrong with the file", refused.contentIsMalformed)
        for ((what, pictures) in mapOf("a cover" to fragments(jpeg, 1), "to a book's chapters" to fragments(jpeg, 20, ms = 60_000))) {
            val output = ours(pictures)
            assertEquals(what, media3.sound(), output.sound())
            assertEquals(what, media3.numberOfTracks, output.numberOfTracks)
        }
        val both = ours(fragments(jpeg + picture("H263"), pieces = 20))
        assertEquals("beside a film's", listOf("video/3gpp null 320x240"), both.pictures())
        assertEquals(20, both.tracks().single { MimeTypes.isVideo(it.lastFormat?.sampleMimeType) }.sampleCount)
    }

    @Test
    fun `once the tracks are known, Media3 reads for itself`() {
        val inputs = mutableListOf<ExtractorInput>()
        var tracks: ExtractorOutput? = null
        val media3 = object : Extractor {
            override fun sniff(input: ExtractorInput) = true
            override fun init(output: ExtractorOutput) {
                tracks = output
            }

            override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int {
                inputs += input
                tracks!!.endTracks()
                return Extractor.RESULT_CONTINUE
            }

            override fun seek(position: Long, timeUs: Long) = Unit
            override fun release() = Unit
        }
        val ours = SkyMp4Extractor(media3).apply { init(FakeExtractorOutput()) }
        val input = FakeExtractorInput.Builder().setData(ByteArray(1)).build()
        repeat(2) { ours.read(input, PositionHolder()) }
        assertNotSame(input, inputs[0])
        assertSame(input, inputs[1])
        assertSame(media3, ours.underlyingImplementation)
    }
}
