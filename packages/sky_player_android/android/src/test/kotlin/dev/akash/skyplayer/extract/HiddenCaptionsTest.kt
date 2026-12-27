package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.hls.playlist.DefaultHlsPlaylistParserFactory
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.BLACK_H264
import dev.akash.skyplayer.box
import dev.akash.skyplayer.ints
import dev.akash.skyplayer.transportStream
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val H264 = 0x1B

private val H264_SETUP = box("avcC", byteArrayOf(1, 0x42, 0xC0.toByte(), 10, -1, 0xE0.toByte(), 0))

/** What lies in a picture as captions, and which channels are found in it. */
@RunWith(RobolectricTestRunner::class)
class HiddenCaptionsTest {
    private val told = mutableListOf<Set<Int>>()
    private val hidden: HiddenCaptions = HiddenCaptions(::tell)

    private fun tell() {
        told += hidden.seen
    }

    /** As it is sent, with a bit that makes the ones odd. */
    private fun odd(byte: Int) = (if (Integer.bitCount(byte) % 2 == 0) byte or 0x80 else byte).toByte()

    private fun pair(field: Int, one: Int, two: Int) = byteArrayOf((0xFC or field - 1).toByte(), odd(one), odd(two))

    private fun words(field: Int, text: String) =
        text.chunked(2).map { pair(field, it[0].code, it.getOrElse(1) { '\u0000' }.code) }.reduce(ByteArray::plus)

    /** Begins two lines that roll up, in a [channel] of 1 to 4. */
    private fun begin(channel: Int, order: Int = 0x25) = pair((channel + 1) / 2, if (channel % 2 == 1) 0x14 else 0x1C, order)

    private val nothing = pair(1, 0, 0) + pair(2, 0, 0) + byteArrayOf(0xF9.toByte(), 0, 0)

    private fun channelsIn(vararg data: ByteArray): Set<Int> {
        val found = mutableSetOf<Int>()
        val reader = CaptionWords { found += it }
        for (part in data) reader.read(part, part.size)
        return found
    }

    @Test
    fun `a channel is found by its first word, and neither by silence nor by orders`() {
        assertEquals(emptySet<Int>(), channelsIn(nothing, nothing, begin(1), pair(1, 0x14, 0x2D), pair(1, 0x14, 0x70)))
        for (channel in 1..4) assertEquals(setOf(channel), channelsIn(begin(channel), words((channel + 1) / 2, "Hi")))
        assertEquals("a blank is no word", emptySet<Int>(), channelsIn(begin(1), words(1, "  ")))
        assertEquals("one with an accent is", setOf(1), channelsIn(begin(1), pair(1, 0x12, 0x21)))
        assertEquals("both fields, each in turn", setOf(1, 2, 3), channelsIn(begin(1), begin(3), words(2, "Si"), words(1, "Yes"), begin(2), words(1, "Oui")))
    }

    @Test
    fun `words that nobody knows a channel of, or that are none, find nothing`() {
        assertEquals("before the first order", emptySet<Int>(), channelsIn(words(1, "ello")))
        val station = pair(2, 0x05, 0x01) + words(2, "WXYZ") + pair(2, 0x0F, 0x40)
        assertEquals("the station's name", emptySet<Int>(), channelsIn(begin(3), station))
        assertEquals("captions go on behind it", setOf(3), channelsIn(begin(3), station, begin(3), words(2, "Si")))
        assertEquals("a page of text", emptySet<Int>(), channelsIn(begin(1, order = 0x2A), words(1, "Weather")))
        val broken = words(1, "Hi").also { it[1] = (it[1].toInt() xor 1).toByte() }
        assertEquals("what has come broken", emptySet<Int>(), channelsIn(begin(1), broken))
        val unused = words(1, "Hi").also { it[0] = 0xF8.toByte() }
        assertEquals("what is marked as unused", emptySet<Int>(), channelsIn(begin(1), unused))
    }

    /** The unit of H.264 or H.265 that captions come in, behind its [head]. */
    private fun message(data: ByteArray, vararg head: Int): ByteArray {
        val content = intArrayOf(0xB5, 0x00, 0x31, 0x47, 0x41, 0x39, 0x34, 0x03, 0x40 or data.size / 3, 0xFF)
            .map(Int::toByte).toByteArray() + data + byteArrayOf(-1)
        return head.map(Int::toByte).toByteArray() + byteArrayOf(4, content.size.toByte()) + content + byteArrayOf(0x80.toByte())
    }

    /** The black picture with [data] in front of what is seen of it. */
    private fun picture(data: ByteArray): ByteArray {
        val slice = BLACK_H264.size - 14
        return BLACK_H264.copyOf(slice) + byteArrayOf(0, 0, 1) + message(data, 6) + BLACK_H264.copyOfRange(slice, BLACK_H264.size)
    }

    private fun newOutput() = FakeExtractorOutput { _, type -> FakeTrackOutput(type, /* deduplicateConsecutiveFormats= */ true) }

    /** The queues of one player. They outlive a segment, and take no new track after the first one. */
    private var output = newOutput()

    private fun read(segment: ByteArray, declared: List<Format>? = null, codecs: String? = "avc1.42c00a,mp4a.40.2") {
        val input = FakeExtractorInput.Builder().setData(segment).build()
        val extractor = hidden.over(DefaultHlsExtractorFactory()).createExtractor(
            Uri.parse("https://live.example/1"),
            Format.Builder().setCodecs(codecs).build(),
            declared,
            TimestampAdjuster(0),
            emptyMap(),
            input,
            PlayerId.UNSET,
        )
        extractor.init(output)
        while (extractor.read(input)) Unit
    }

    private val texts get() = (0 until output.trackOutputs.size()).map(output.trackOutputs::valueAt)
        .filter { it.lastFormat?.sampleMimeType == MimeTypes.APPLICATION_CEA608 }

    private val samples get() = texts.associate { it.lastFormat!!.hiddenChannel to it.sampleCount }

    @Test
    fun `a transport stream has a track for each channel, and a channel gets its words once it is seen`() {
        // Twenty pictures each time: Media3 keeps up to 16 back, to hand on their captions in order.
        read(transportStream(0, 1_280, H264 to picture(nothing)))
        assertEquals(mapOf(1 to 0, 2 to 0, 3 to 0, 4 to 0), samples)
        assertEquals((1..4).toList(), texts.map { it.lastFormat!!.accessibilityChannel })
        assertEquals(emptyList<Set<Int>>(), told)
        read(transportStream(1_280, 1_280, H264 to picture(begin(3) + words(2, "Si"))))
        assertEquals(listOf(setOf(3)), told)
        assertEquals(setOf(3), samples.filterValues { it > 1 }.keys)
        val before = samples.getValue(3)
        read(transportStream(2_560, 1_280, H264 to picture(nothing)))
        assertEquals("the silence behind it too, so that a player finds it without a jump", true, samples.getValue(3) > before)
        assertEquals(listOf(setOf(3)), told)
        assertEquals(begin(3).toList() + words(2, "Si").toList(), texts[2].getSampleData(0).toList())
    }

    @Test
    fun `a channel that is seen gets what its caption began with, and nothing from before`() {
        val pictures = listOf(nothing, begin(1), nothing, begin(1, order = 0x20), pair(1, 0x14, 0x70), words(1, "Hi"), nothing)
        output = newOutput()
        read(mp4(H264_SETUP, *pictures.map { sample(message(it, 6)) }.toTypedArray()))
        assertEquals(mapOf(1 to 4, 2 to 0, 3 to 0, 4 to 0), samples)
        assertEquals(pictures.drop(3).map { it.toList() }, List(4) { texts[0].getSampleData(it).toList() })
        assertEquals(listOf(3L, 4L, 5L, 6L).map { it * 2_000_000 }, List(4) { texts[0].getSampleTimeUs(it) })
    }

    @Test
    fun `where the playlist names captions, or says that there are none, that holds`() {
        val said = transportStream(0, 1_280, H264 to picture(begin(1) + words(1, "Hi")))
        read(said, declared = emptyList())
        assertEquals(0, texts.size)
        output = newOutput()
        val declared = Format.Builder().setSampleMimeType(MimeTypes.APPLICATION_CEA608).setAccessibilityChannel(1).setLanguage("en")
        read(said, declared = listOf(declared.build()))
        assertEquals(mapOf(null to true), samples.mapValues { it.value > 1 })
        assertEquals(emptyList<Set<Int>>(), told)
    }

    /**
     * [pictures] of H.264, two seconds each, whose units have four bytes of length. Their setup doesn't say how far they are
     * out of turn, so as many as can be are held back. Behind them come that many with empty captions.
     */
    private fun mp4(setup: ByteArray, vararg pictures: ByteArray): ByteArray {
        val samples = arrayOf<ByteArray>(*pictures, *Array(16) { sample(message(nothing, 6)) })
        val size = ints(320 shl 16, 240 shl 16)
        val stsd = box("stsd", ints(0, 1), box("avc1", ByteArray(78), setup))
        val media = box(
            "mdia",
            box("mdhd", ints(0, 0, 0, 1000, 0, 0)),
            box("hdlr", ints(0, 0), "vide".toByteArray()),
            box("minf", box("stbl", stsd, box("stsz", ints(0, 0, 0)))),
        )
        val front = box("ftyp", "isom".toByteArray(), ints(0)) + box(
            "moov",
            box("mvhd", ints(0, 0, 0, 1000)),
            box("trak", box("tkhd", ints(1, 0, 0, 2, *IntArray(15)), size), media),
            box("mvex", box("trex", ints(0, 2, 1, 2000, 0, 0))),
        )
        val sizes = samples.map { it.size }.toIntArray()
        fun parts(at: Int) = box(
            "moof",
            box("traf", box("tfhd", ints(8, 2, 2000)), box("tfdt", ints(0, 0)), box("trun", ints(0x201, samples.size, at, *sizes))),
        )
        return front + parts(parts(0).size + 8) + box("mdat", *samples)
    }

    /** A picture of these units, and at its end [filling] bytes of units with nothing in them. */
    private fun sample(vararg units: ByteArray, filling: Int = 0): ByteArray {
        val slice = byteArrayOf(0x65) + ByteArray(8) { 1 }
        return (units.toList() + slice).map { ints(it.size) + it }.reduce(ByteArray::plus) + ByteArray(filling)
    }

    @Test
    fun `an MP4 has them too, and its picture stays as it is`() {
        val message = message(begin(1) + words(1, "Hi"), 6)
        read(mp4(H264_SETUP, sample(message, filling = 8)))
        assertEquals(mapOf(1 to 1, 2 to 0, 3 to 0, 4 to 0), samples)
        assertEquals(listOf(setOf(1)), told)
        assertEquals(C.TRACK_TYPE_TEXT, MimeTypes.getTrackType(texts[0].lastFormat!!.sampleMimeType))
        val picture = output.trackOutputs[0]
        output = newOutput()
        read(mp4(H264_SETUP, sample(message, filling = 8)), declared = emptyList())
        assertEquals("where nobody looks", output.trackOutputs[0].getSampleData(0).toList(), picture.getSampleData(0).toList())
        assertEquals(0, texts.size)
    }

    private fun mainPlaylist(more: String = ""): HlsMultivariantPlaylist {
        val text = "#EXTM3U\n$more#EXT-X-STREAM-INF:BANDWIDTH=1,CODECS=\"avc1.42c00a,mp4a.40.2\"\n1.m3u8\n"
        val parser = hidden.over(DefaultHlsPlaylistParserFactory()).createPlaylistParser()
        return parser.parse(Uri.parse("https://live.example/"), text.byteInputStream()) as HlsMultivariantPlaylist
    }

    @Test
    fun `a playlist that says nothing names all four, or a player would never hear of them`() {
        val names = mainPlaylist().muxedCaptionFormats!!
        assertEquals((1..4).toList(), names.map { it.hiddenChannel })
        read(transportStream(0, 1_280, H264 to picture(begin(3) + words(2, "Si"))), declared = names)
        assertEquals("the reader finds the same", names.map { it.accessibilityChannel }, texts.map { it.lastFormat!!.accessibilityChannel })
        assertEquals(listOf(setOf(3)), told)
    }

    @Test
    fun `one that names captions, or says that there are none, stays as it is`() {
        val named = "#EXT-X-MEDIA:TYPE=CLOSED-CAPTIONS,GROUP-ID=\"cc\",NAME=\"English\",LANGUAGE=\"en\",INSTREAM-ID=\"CC1\"\n"
        assertEquals(listOf("en"), mainPlaylist(named).muxedCaptionFormats!!.map { it.language })
    }
}
