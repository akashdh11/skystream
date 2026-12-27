package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.MimeTypes
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.avi.AviExtractor
import androidx.media3.extractor.mkv.MatroskaExtractor
import androidx.media3.extractor.mkv.SkyMatroskaExtractor
import androidx.media3.extractor.mp4.FragmentedMp4Extractor
import androidx.media3.extractor.mp4.Mp4Extractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.ts.PsExtractor
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.test.utils.FakeDataSet
import androidx.media3.test.utils.FakeDataSource
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.TestUtil
import java.lang.reflect.Method
import java.lang.reflect.Modifier
import java.nio.ByteBuffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class SkyExtractorsTest {
    private val device = Uri.parse("file:///storage/film.mp4")
    private val online = Uri.parse("https://host.test/film.mp4")

    /** What a server says that can begin in the middle of a film, and one that can't. */
    private val ranges = mapOf("Accept-Ranges" to listOf("bytes"))
    private val noRanges = mapOf("Content-Type" to listOf("video/mp4"))

    /** With ours around it, if there is one. */
    private fun Array<Extractor>.fragmentedMp4() = single { it.underlyingImplementation is FragmentedMp4Extractor }

    /** A photo isn't a film: ours has nothing that reads one. */
    private fun Array<Extractor>.withoutPhotos() = filter { it.javaClass.simpleName !in photos }.toTypedArray()

    private val photos = listOf("Avif", "Bmp", "Heif", "Jpeg", "Png", "Webp").map { "${it}Extractor" }

    private fun ExtractorsFactory.fragmentedMp4(address: Uri, answer: Map<String, List<String>>) =
        createExtractors(address, answer).fragmentedMp4()

    @Test
    fun `ours stands where Media3's stood, and the rest is Media3's`() {
        fun ours(extractors: Array<Extractor>) = extractors.map { it.javaClass }
        val replaced = mapOf(
            MatroskaExtractor::class.java to SkyMatroskaExtractor::class.java,
            AviExtractor::class.java to SkyAviExtractor::class.java,
            Mp4Extractor::class.java to SkyMp4Extractor::class.java,
            FragmentedMp4Extractor::class.java to SkyMp4Extractor::class.java,
            TsExtractor::class.java to SkyTsExtractor::class.java,
        )
        fun media3s(extractors: Array<Extractor>) = ours(extractors.withoutPhotos()).map { replaced[it] ?: it }
            .flatMap {
                when (it) {
                    PsExtractor::class.java -> listOf(it, Mpeg1Extractor::class.java)
                    // For packets of 192 bytes, and of 204.
                    SkyTsExtractor::class.java -> listOf(it, LongPacketExtractor::class.java, LongPacketExtractor::class.java)
                    else -> listOf(it)
                }
            }

        val media3 = DefaultExtractorsFactory()
        assertEquals(media3s(media3.createExtractors()), ours(SkyExtractors().createExtractors()))

        val headers = listOf(null, "video/x-matroska", "video/mp4", "application/octet-stream")
        for (path in listOf("film", "film.mkv", "film.webm", "film.ts", "film.mp4?name=a.mkv")) {
            for (type in headers) {
                val uri = Uri.parse("https://host.test/$path")
                val answer = type?.let { mapOf("Content-Type" to listOf(it)) } ?: emptyMap()
                assertEquals(
                    "$path as $type",
                    media3s(media3.createExtractors(uri, answer)),
                    ours(SkyExtractors().createExtractors(uri, answer)),
                )
            }
        }
    }

    /** Whatever Media3's interface has, except what makes the extractors, is a setting. */
    private val settings =
        ExtractorsFactory::class.java.methods.filter { it.name != "createExtractors" }

    /** What to set it to, by the type that it takes. */
    private fun values(setting: Method): List<Any> = when (setting.parameterTypes.singleOrNull()) {
        Boolean::class.java -> listOf(false, true)
        Int::class.java -> listOf(0, C.VIDEO_CODEC_FLAG_H265)
        SubtitleParser.Factory::class.java -> listOf(SubtitleParser.Factory.UNSUPPORTED)
        else -> throw AssertionError("New in Media3: $setting. SkyExtractors has to pass it on.")
    }

    /** Where Media3's own notes its way to the index. Ours goes there on another one. */
    private val replaced = setOf("seekForCues", "seekPositionAfterBuildingCues")

    /** What an extractor was made with: its numbers and switches, and the class of all else. */
    private fun makings(extractor: Extractor): Map<String, Any?> {
        // Ours is a copy of Media3's. What it has besides is its own business.
        val isOurs = extractor is SkyMatroskaExtractor
        val type = if (isOurs) MatroskaExtractor::class.java else extractor.javaClass
        val fields = type.declaredFields.filter { !Modifier.isStatic(it.modifiers) }
        return fields.filter { it.name !in replaced }.associate {
            // Ours for a transport stream asks Media3's for each reader.
            val value = field(extractor, it.name).let { value -> if (value is TsStreams) field(value, "media3") else value }
            it.name to if (value is Number || value is Boolean) value else value?.javaClass
        }
    }

    private fun field(of: Any, name: String) =
        of.javaClass.getDeclaredField(name).apply { isAccessible = true }.get(of)

    @Test
    fun `every setting reaches ours, and through it Media3's others`() {
        for ((address, answer) in seekable) {
            fun media3() = DefaultExtractorsFactory().apply {
                if (address != device) return@apply
                setFragmentedMp4ExtractorFlags(FragmentedMp4Extractor.FLAG_MERGE_FRAGMENTED_SIDX)
            }

            // Most of ours hold Media3's, and nothing sets up ours for MPEG-1.
            fun of(factory: ExtractorsFactory) = factory.createExtractors(address, answer).withoutPhotos()
                .filter { it !is Mpeg1Extractor && it !is LongPacketExtractor }
                .map { makings(it.underlyingImplementation) }

            val asItComes = of(media3())
            assertEquals("$address", asItComes, of(SkyExtractors()))
            for (setting in settings) {
                val made = values(setting).map { value ->
                    val expected = of(media3().also { setting(it, value) })
                    val sky = SkyExtractors().also { setting(it, value) }
                    assertEquals("$address: ${setting.name}($value)", expected, of(sky))
                    val streams = sky.createExtractors(address, answer).filter { it is SkyTsExtractor || it is LongPacketExtractor }
                        .map { makings(it.underlyingImplementation) - setOf("timestampSearchBytes", "durationReader") }
                    assertEquals("for each length of a packet", 1, streams.toSet().size)
                    expected
                }
                assertTrue("${setting.name} changes nothing here", made.any { it != asItComes })
            }
        }
    }

    @Test
    fun `a setter gives back ours, not the factory inside it`() {
        val ours = SkyExtractors()
        for (setting in settings) {
            for (value in values(setting)) assertSame(setting.name, ours, setting(ours, value))
        }
    }

    @Test
    fun `the subtitles in a film come out as from Media3`() {
        val file = MatroskaFile(info(), tracks(subtitles = true), *film(subtitles = true)).bytes
        for ((transcode, type) in mapOf(
            true to MimeTypes.APPLICATION_MEDIA3_CUES,
            false to MimeTypes.APPLICATION_SUBRIP,
        )) {
            fun read(factory: ExtractorsFactory): FakeExtractorOutput {
                @Suppress("DEPRECATION")
                factory.experimentalSetTextTrackTranscodingEnabled(transcode)
                val address = Uri.parse("https://host.test/film.mkv")
                val extractor = factory.createExtractors(address, emptyMap()).first()
                assertTrue(extractor.sniff(FakeExtractorInput.Builder().setData(file).build()))
                return TestUtil.extractAllSamplesFromByteArray(extractor, file)
            }

            val ours = read(SkyExtractors()).trackOutputs.valueAt(2)
            val media3 = read(DefaultExtractorsFactory()).trackOutputs.valueAt(2)
            assertEquals(type, ours.lastFormat!!.sampleMimeType)
            assertEquals(media3.lastFormat, ours.lastFormat)
            assertEquals(3, ours.sampleCount)
            for (line in 0 until 3) {
                assertEquals(media3.getSampleTimeUs(line), ours.getSampleTimeUs(line))
                assertEquals(media3.getSampleData(line).toList(), ours.getSampleData(line).toList())
            }
        }
    }

    @Test
    fun `a second SeekHead is looked for only where a source can begin in the middle`() {
        val file = filmWithTwoSeekHeads().bytes
        fun hasIndex(vararg headers: Pair<String, String>): Boolean {
            val answer = headers.associate { (name, value) -> name to listOf(value) }
            val address = Uri.parse("https://host.test/film.mkv")
            val extractor = SkyExtractors().createExtractors(address, answer).first()
            // Without the film's own index it can only be sought in by what has been read of it.
            return TestUtil.extractAllSamplesFromByteArray(extractor, file).seekMap.isOfTheFilm
        }
        assertTrue("a file on the device, or from the disk cache", hasIndex())
        assertTrue(hasIndex("Accept-Ranges" to "bytes"))
        assertTrue(hasIndex("accept-ranges" to "Bytes"))
        assertTrue("it has sent a part", hasIndex("content-range" to "bytes 0-99/100"))
        // A server that can't sends the whole film again, for each place asked for.
        assertFalse(hasIndex("Accept-Ranges" to "none"))
        assertFalse("it doesn't say", hasIndex("Content-Type" to "video/x-matroska"))
    }

    private fun box(name: String, vararg content: ByteArray): ByteArray {
        val size = 8 + content.sumOf { it.size }
        val box = ByteBuffer.allocate(size).putInt(size).put(name.toByteArray())
        for (part in content) box.put(part)
        return box.array()
    }

    private fun ints(vararg values: Int): ByteArray {
        val bytes = ByteBuffer.allocate(4 * values.size)
        for (value in values) bytes.putInt(value)
        return bytes.array()
    }

    /** What a fragmented MP4 with one sound begins with. A second has a thousand ticks. */
    private fun mp4Front(): ByteArray {
        val codec = box("stsd", ints(0, 1), box(".mp3", ByteArray(28)))
        val sound = box(
            "mdia",
            box("mdhd", ints(0, 0, 0, 1000, 0, 0)),
            box("hdlr", ints(0, 0), "soun".toByteArray()),
            box("minf", box("stbl", codec, box("stsz", ints(0, 0, 0)))),
        )
        return box(
            "moov",
            box("mvhd", ints(0, 0, 0, 1000)),
            box("trak", box("tkhd", ints(0, 0, 0, 1, *IntArray(17))), sound),
            // A sample lasts two seconds and has ten bytes.
            box("mvex", box("trex", ints(0, 1, 1, 2000, 10, 0))),
        )
    }

    /** One sample, behind an index of its own or without one. It may lie in more [bytes] than it has. */
    private fun fragment(startMs: Int, index: Boolean = true, bytes: Int = 10): ByteArray {
        val run = box("trun", ints(1, 1, 76)) // The sample lies 76 bytes behind the moof's start.
        val track = box("traf", box("tfhd", ints(0, 1)), box("tfdt", ints(0, startMs)), run)
        val media = box("moof", track) + box("mdat", ByteArray(bytes))
        if (!index) return media
        return box("sidx", ints(0, 1, 1000, startMs, 0, 1, media.size, 2000, 0)) + media
    }

    @Test
    fun `an MP4 on the device has its indexes gathered, an online one plays as it comes`() {
        val parts = listOf(mp4Front()) + listOf(0, 2000, 4000).map { fragment(it, bytes = 200_000) }
        val file = parts.reduce(ByteArray::plus)
        val (first, second, third) = parts.runningFold(0L) { end, part -> end + part.size }.drop(2).map { it - 199_990 }
        val end = file.size.toLong()

        /** For each sample, how far the file has been read when it comes, and the length known. */
        fun samples(extractors: Array<Extractor>): List<Pair<Long, Long>> {
            val extractor = extractors.fragmentedMp4()
            val output = FakeExtractorOutput()
            extractor.init(output)
            val input = FakeExtractorInput.Builder().setData(file).build()
            val next = PositionHolder()
            var readTo = 0L
            val samples = mutableListOf<Pair<Long, Long>>()
            do {
                val result = extractor.read(input, next)
                readTo = maxOf(readTo, input.position)
                if (result == Extractor.RESULT_SEEK) input.setPosition(next.position.toInt())
                if (output.trackOutputs[0].sampleCount > samples.size) {
                    samples += readTo to output.seekMap.durationUs
                }
            } while (result != Extractor.RESULT_END_OF_INPUT)
            return samples
        }

        val asItComes = listOf(first to 2_000_000L, second to 4_000_000L, third to 6_000_000L)
        // Nobody hears a length that is only what has come. On the device the film's end is looked at first.
        val gathered = listOf(first to C.TIME_UNSET, end to 6_000_000L, end to 6_000_000L)
        val lengthless = listOf(first to C.TIME_UNSET, second to C.TIME_UNSET, third to 6_000_000L)
        assertEquals(asItComes, samples(DefaultExtractorsFactory().createExtractors()))

        assertEquals("no address", gathered, samples(SkyExtractors().createExtractors()))
        for ((address, expected) in listOf(
            "https://host.test/film.mp4" to lengthless,
            "file:///storage/film.mp4" to gathered,
            // A torrent: its server is on the device, but its film has yet to come.
            "http://127.0.0.1:8090/film.mp4" to lengthless,
            "content://media/film/7" to gathered,
            "https://host.test/film.mp4" to lengthless,
            "/storage/film.mp4" to gathered,
        )) {
            val extractors = SkyExtractors().createExtractors(Uri.parse(address), ranges)
            assertEquals(address, expected, samples(extractors))
        }
        // From a server that sends films from their start only nobody can have the end.
        assertEquals(asItComes, samples(SkyExtractors().createExtractors(online, mapOf("Accept-Ranges" to listOf("none")))))
    }

    @Test
    fun `an MP4 on the device whose end has an index isn't read through for the others`() {
        val film = listOf(mp4Front()) + listOf(0, 2000, 4000).map { fragment(it, bytes = 200_000) }
        val places = film.runningFold(0) { end, part -> end + part.size }.drop(1)
        // Each fragment begins behind its own index.
        val (one, two, three) = places.map { it + 44 }
        val table = box("tfra", ints(0, 1, 0x3F, 3), ints(0, one, 1, 1, 1, 2000, two, 1, 1, 1, 4000, three, 1, 1, 1))
        val file = film.reduce(ByteArray::plus) + box("mfra", table, box("mfro", ints(0, 8 + table.size + 16)))

        val extractor = SkyExtractors().fragmentedMp4(device, emptyMap())
        val output = FakeExtractorOutput().also(extractor::init)
        val input = FakeExtractorInput.Builder().setData(file).build()
        val next = PositionHolder()
        val trips = mutableListOf<Int>()
        val lengths = mutableListOf<Long>()
        do {
            val result = extractor.read(input, next)
            if (result == Extractor.RESULT_SEEK) input.setPosition(next.position.toInt().also { trips += it })
            if (result == Extractor.RESULT_CONTINUE) lengths += output.seekMap.durationUs
        } while (result != Extractor.RESULT_END_OF_INPUT)
        // To the end, and back to where the first sample was over.
        assertEquals(listOf(file.size - (256 shl 10), places[1] - 199_990), trips)
        assertEquals(listOf(C.TIME_UNSET, 6_000_000L, 6_000_000L), lengths)
        assertEquals(three.toLong(), output.seekMap.getSeekPoints(4_500_000).first.position)
        val sound = output.trackOutputs[0]
        assertEquals(listOf(0L, 2_000_000L, 4_000_000L), List(sound.sampleCount) { sound.getSampleTimeUs(it) })
    }

    @Test
    fun `on the way to a place that nobody has read, an MP4 hands on nothing that lies long before it`() {
        val film = listOf(mp4Front()) + List(40) { fragment(it * 2000, bytes = 20_000) }
        val extractor = SkyExtractors().fragmentedMp4(online, ranges)
        val output = FakeExtractorOutput().also(extractor::init)
        // A connection breaks at each place once, in the middle of what is passed by as well.
        val input = FakeExtractorInput.Builder().setData(film.reduce(ByteArray::plus)).setSimulateIOErrors(true).build()
        val next = PositionHolder()
        fun reads(isEnough: () -> Boolean) {
            while (!isEnough()) {
                val result = try {
                    extractor.read(input, next)
                } catch (_: FakeExtractorInput.SimulatedIOException) {
                    continue
                }
                if (result == Extractor.RESULT_END_OF_INPUT) return
                if (result == Extractor.RESULT_SEEK) input.setPosition(next.position.toInt())
            }
        }
        // There is no table at its end.
        reads { output.trackOutputs[0]?.sampleCount == 8 }
        val place = output.seekMap.getSeekPoints(60_000_000).first.position
        extractor.seek(place, 60_000_000)
        input.setPosition(place.toInt())
        reads { false }
        val sound = output.trackOutputs[0]
        val timesS = List(sound.sampleCount) { sound.getSampleTimeUs(it) / 1_000_000 }
        assertEquals((0L..14L step 2) + (54L..78L step 2), timesS)
        // What has been passed by is known now.
        assertEquals(30_000_000, output.seekMap.getSeekPoints(30_000_000).first.timeUs)
    }

    private val parts =
        listOf(mp4Front()) + listOf(0, 2000, 4000).map { fragment(it, index = false) }

    /** Where each of the three fragments begins, and where the last one ends. */
    private val places = parts.runningFold(0) { end, part -> end + part.size }.drop(1)

    private val noIndex = parts.reduce(ByteArray::plus)

    /** The same film with an index behind it, as ffmpeg writes one. */
    private val indexAtEnd: ByteArray = run {
        val (first, second, third) = places
        val points = ints(0, first, 1, 1, 1, 2000, second, 1, 1, 1, 4000, third, 1, 1, 1)
        val table = box("tfra", ints(0, 1, 0x3F, 3), points)
        noIndex + box("mfra", table, box("mfro", ints(0, 8 + table.size + 16)))
    }

    /** Where a film is opened until it can play, and what has come of it by then. */
    private fun open(extractor: Extractor, film: ByteArray): Pair<List<Int>, FakeExtractorOutput> {
        val source = FakeDataSource(FakeDataSet().setData(device, film))
        val output = FakeExtractorOutput()
        TestUtil.extractSeekMap(extractor, output, source, device)
        return source.getAndClearOpenedDataSpecs().map { it.position.toInt() } to output
    }

    private fun assertPlays(extractor: Extractor, film: ByteArray) {
        val sound = TestUtil.extractAllSamplesFromByteArray(extractor, film).trackOutputs[0]
        val times = List(sound.sampleCount) { sound.getSampleTimeUs(it) }
        assertEquals(listOf(0L, 2_000_000L, 4_000_000L), times)
    }

    /** A film on the device, and one from a server that can begin anywhere. */
    private val seekable = listOf(device to emptyMap(), online to ranges)

    @Test
    fun `an MP4 can be sought in by an index at its end`() {
        for ((address, answer) in seekable) {
            val extractor = SkyExtractors().fragmentedMp4(address, answer)
            val (opened, output) = open(extractor, indexAtEnd)
            val trip = listOf(0, indexAtEnd.size - 16, places[3], places[0])
            assertEquals("$address", trip, opened)
            assertTrue(output.seekMap.isSeekable)
            val point = output.seekMap.getSeekPoints(4_500_000).first
            assertEquals(places[2].toLong(), point.position)

            val sound = output.trackOutputs[0]
            val source = ByteArrayDataSource(indexAtEnd)
            val sample =
                TestUtil.seekToTimeUs(extractor, output.seekMap, 4_500_000, source, sound, device)
            assertEquals(4_000_000L, sound.getSampleTimeUs(sample))
            assertPlays(SkyExtractors().fragmentedMp4(address, answer), indexAtEnd)
        }
    }

    @Test
    fun `an MP4 without any index plays`() {
        for ((address, answer) in seekable) {
            val (opened, output) = open(SkyExtractors().fragmentedMp4(address, answer), noIndex)
            assertEquals("$address", listOf(0, noIndex.size - 16, places[0]), opened)
            assertFalse(output.seekMap.isSeekable)
            assertPlays(SkyExtractors().fragmentedMp4(address, answer), noIndex)
        }
    }

    @Test
    fun `an MP4 is asked for nothing at its end where its server can't begin there`() {
        // Media3's own factory has every film asked for that.
        val (trip, _) = open(DefaultExtractorsFactory().fragmentedMp4(online, noRanges), indexAtEnd)
        assertEquals(listOf(0, indexAtEnd.size - 16, places[3], places[0]), trip)

        for (film in listOf(indexAtEnd, noIndex)) {
            val (opened, output) = open(SkyExtractors().fragmentedMp4(online, noRanges), film)
            assertEquals(listOf(0), opened)
            assertFalse(output.seekMap.isSeekable)
            assertPlays(SkyExtractors().fragmentedMp4(online, noRanges), film)
        }
    }
}
