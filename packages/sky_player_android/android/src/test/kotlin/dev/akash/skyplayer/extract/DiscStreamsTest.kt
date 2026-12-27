package dev.akash.skyplayer.extract

import android.content.Context
import android.media.AudioFormat.CHANNEL_OUT_BACK_CENTER
import android.media.AudioFormat.CHANNEL_OUT_BACK_LEFT
import android.media.AudioFormat.CHANNEL_OUT_BACK_RIGHT
import android.media.AudioFormat.CHANNEL_OUT_FRONT_CENTER
import android.media.AudioFormat.CHANNEL_OUT_FRONT_LEFT
import android.media.AudioFormat.CHANNEL_OUT_FRONT_RIGHT
import android.media.AudioFormat.CHANNEL_OUT_SIDE_LEFT
import android.media.AudioFormat.CHANNEL_OUT_SIDE_RIGHT
import android.net.Uri
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.Util
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.ts.Ac3Reader
import androidx.media3.extractor.ts.ElementaryStreamReader
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.extractor.ts.TsPayloadReader
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import androidx.media3.test.utils.TestExoPlayerBuilder
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.BLACK_H264
import dev.akash.skyplayer.transportStream
import java.nio.ByteBuffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

private const val PLAIN = 188
private const val PID_STREAMS = 0x100
private const val FIRST_OTHER = 0x102

@RunWith(RobolectricTestRunner::class)
class DiscStreamsTest {
    private fun bytes(vararg bytes: Int) = bytes.map(Int::toByte).toByteArray()

    /** Frames of nothing. Only what their heads say is true. */
    private val ac3 = bytes(0x0B, 0x77, 0, 0, 0x08, 0x40, 0x40).copyOf(256)
    private val eac3 = bytes(0x0B, 0x77, 0, 0x7F, 0x34, 0x80).copyOf(256)

    /** One that only adds to the sound in front of it. */
    private val added = bytes(0x0B, 0x77, 0x40, 0x7F, 0x34, 0x80).copyOf(256)
    private val dts = bytes(0x7F, 0xFE, 0x80, 0x01, 0xFC, 0x3C, 0x75, 0xB0, 0xB6, 0xC0, 0x01, 0x38, 0, 0x03, 0xEF, 0x7F, 0xE0, 0x06).copyOf(1884)

    /** A unit of TrueHD of 40 bytes in all, as FFmpeg writes a stereo one. Only one in eight says what it is. */
    private fun unit(number: Int): ByteArray {
        val head = if (number % 8 == 0) bytes(0xF8, 0x72, 0x6F, 0xBA, 0, 0x50, 0xA0, 0x01) else bytes()
        return (bytes(0xA0, 20, 0, number) + head).copyOf(40).also { it[39] = number.toByte() }
    }

    private val trueHd = (0..<32).map(::unit).reduce(ByteArray::plus)

    /** 48 kHz in 24 bits with six channels: each sample is its channel's number, and the moment's. */
    private fun lpcm(moments: Int) = bytes(0, 0, 0x91, 0xC0) +
        (0..<moments).flatMap { moment -> (0..<6).flatMap { listOf(0x10 + it, moment, 0x60 + it) } }.map(Int::toByte)

    /** Says that a programme was made for a disc, as FFmpeg and tsMuxeR do it. */
    private fun named(stream: ByteArray, vararg said: Int = intArrayOf(5, 4, 0x48, 0x44, 0x4D, 0x56, 0x88, 4, 0x0F, 0xFF, 0xFC, 0xFC)): ByteArray {
        val out = stream.copyOf()
        for (at in stream.indices step PLAIN) {
            if (stream[at + 1].toInt() != 0x40 or (PID_STREAMS shr 8) || stream[at + 2].toInt() != PID_STREAMS and 0xFF) continue
            val content = stream.copyOfRange(at + 5 + (stream[at + 4].toInt() and 0xFF), at + PLAIN)
            // A zero, 12 bytes, the streams and four of a check sum.
            val body = content.copyOfRange(1, 13) + bytes(*said) + content.copyOfRange(13, content.size - 4)
            body[2] = (body.size + 1).toByte()
            body[11] = said.size.toByte()
            val list = bytes(0) + body + ByteBuffer.allocate(4).putInt(Util.crc32(body, 0, body.size, -1)).array()
            val stuffing = PLAIN - 4 - list.size
            val head = stream.copyOfRange(at, at + 4) + bytes(stuffing - 1, 0)
            (head + ByteArray(stuffing - 2) { -1 } + list).copyInto(out, at)
        }
        return out
    }

    private fun disc(stream: ByteArray) = stream.toList().chunked(PLAIN).flatMap { listOf<Byte>(0, 1, 2, 3) + it }.toByteArray()

    private fun read(film: ByteArray, extractor: Extractor): FakeExtractorOutput {
        // As in the player, a format may take another one's place before there is a sample.
        val output = FakeExtractorOutput { _, type -> FakeTrackOutput(type, /* deduplicateConsecutiveFormats= */ true) }
        val input = FakeExtractorInput.Builder().setData(film).build()
        assertTrue(extractor.sniff(input))
        input.resetPeekPosition()
        extractor.init(output)
        val place = PositionHolder()
        repeat(100_000) {
            when (extractor.read(input, place)) {
                Extractor.RESULT_END_OF_INPUT -> return output
                Extractor.RESULT_SEEK -> input.setPosition(place.position.toInt())
            }
        }
        error("it never ends")
    }

    private fun ours() = SkyTsExtractor(0, SubtitleParser.Factory.UNSUPPORTED)

    private fun ofDisc() = SkyExtractors().createExtractors().filterIsInstance<LongPacketExtractor>().first()

    private fun media3() = TsExtractor(SubtitleParser.Factory.UNSUPPORTED)

    private fun FakeExtractorOutput.other(number: Int = 0): FakeTrackOutput? = trackOutputs[FIRST_OTHER + number]

    private fun FakeTrackOutput.samples() = (0..<sampleCount).map { getSampleTimeUs(it) to getSampleData(it).size }

    private fun Format?.told() = this?.run { "$sampleMimeType $channelCount $sampleRate" }

    private val sounds = listOf(
        Triple(0x80, lpcm(4), "audio/raw 6 48000"),
        Triple(0x82, dts, "audio/vnd.dts 2 48000"),
        Triple(0x83, trueHd, "audio/true-hd 2 48000"),
        Triple(0x84, eac3, "audio/eac3 2 48000"),
        Triple(0x85, dts, "audio/vnd.dts 2 48000"),
        Triple(0x86, dts, "audio/vnd.dts 2 48000"),
        Triple(0xA1, eac3, "audio/eac3 2 48000"),
        Triple(0xA2, dts, "audio/vnd.dts 2 48000"),
    )

    @Test
    fun `each sound of a disc has its reader, by its packets or by what its programme says`() {
        for ((type, sound, expected) in sounds) {
            val stream = transportStream(0, 640, type to sound)
            for ((how, output) in listOf(
                "packets of 192 bytes" to read(disc(stream), ofDisc()),
                "its programme" to read(named(stream), ours()),
                "both" to read(disc(named(stream)), ofDisc()),
                "behind something else" to read(named(stream, 9, 1, 0, 5, 4, 0x48, 0x44, 0x4D, 0x56), ours()),
            )) {
                val what = "%02x by $how".format(type)
                val track = output.other()!!
                assertEquals(what, expected, track.lastFormat.told())
                assertEquals(what, MimeTypes.VIDEO_MP2T, track.lastFormat!!.containerMimeType)
                assertEquals(what, FIRST_OTHER, track.lastFormat!!.id!!.substringAfter('/').toInt())
                assertTrue("$what: ${track.sampleCount}", track.sampleCount >= 10)
                assertEquals(what, listOf(0L, 64_000L), track.samples().map { it.first }.filter { it % 64_000 == 0L }.take(2))
            }
        }
    }

    @Test
    fun `without such a sign the same types are what they were for Media3`() {
        for ((type, sound, _) in sounds) {
            for (said in listOf(intArrayOf(), intArrayOf(5, 4, 0x43, 0x55, 0x45, 0x49), intArrayOf(9, 4, 0x48, 0x44, 0x4D, 0x56))) {
                val stream = transportStream(0, 640, type to sound).let { if (said.isEmpty()) it else named(it, *said) }
                val expected = read(stream, media3())
                val found = read(stream, ours())
                val what = "%02x after ${said.toList()}".format(type)
                assertEquals(what, expected.numberOfTracks, found.numberOfTracks)
                assertEquals(what, expected.other()?.lastFormat, found.other()?.lastFormat)
                assertEquals(what, expected.other()?.samples(), found.other()?.samples())
            }
        }
        // A channel's recording in packets as long as a disc's. Its subtitles aren't a sound that has yet to come.
        val channel = named(transportStream(0, 640, 0x82 to dts, 0x86 to dts), 5, 4, 0x43, 0x55, 0x45, 0x49)
        assertEquals(read(channel, media3()).numberOfTracks, read(disc(channel), ofDisc()).numberOfTracks)
        assertEquals("0x86 begins an advertisement", 2, read(transportStream(0, 640, 0x86 to dts), ours()).numberOfTracks)
        assertEquals("0x82 is nobody's", 1, read(transportStream(0, 640, 0x82 to dts), ours()).numberOfTracks)
    }

    @Test
    fun `the samples of LPCM are as Android wants them`() {
        val track = read(disc(transportStream(0, 640, 0x80 to lpcm(4))), ofDisc()).other()!!
        assertEquals(C.ENCODING_PCM_24BIT, track.lastFormat!!.pcmEncoding)
        assertEquals(10, track.sampleCount)
        // Left, right, middle, the low tones from the last place, and the two behind. Each sample's lowest byte first.
        val expected = (0..<4).flatMap { moment -> listOf(0, 1, 2, 5, 3, 4).flatMap { listOf(0x60 + it, moment, 0x10 + it) } }
        assertArrayEquals(expected.map(Int::toByte).toByteArray(), track.getSampleData(0))

        // One channel in 16 bits, and the empty one beside it.
        val one = bytes(0, 0, 0x11, 0x40, 1, 2, 0, 0, 3, 4, 0, 0)
        val mono = read(disc(transportStream(0, 640, 0x80 to one)), ofDisc()).other()!!
        assertEquals("audio/raw 1 48000", mono.lastFormat.told())
        assertEquals(C.ENCODING_PCM_16BIT, mono.lastFormat!!.pcmEncoding)
        assertArrayEquals(bytes(2, 1, 4, 3), mono.getSampleData(0))

        // Eight channels: the sides are Android's last ones.
        val eight = bytes(0, 0, 0xB1, 0x40) + (0..<8).flatMap { listOf(0, it) }.map(Int::toByte)
        val all = read(disc(transportStream(0, 640, 0x80 to eight)), ofDisc()).other()!!.getSampleData(0)
        assertEquals(listOf(0, 1, 2, 7, 4, 5, 3, 6), all.filterIndexed { i, _ -> i % 2 == 0 }.map { it.toInt() })
    }

    /** One moment of a sound with the disc's number [layout], whose samples say which place they have on the disc. */
    private fun moment(layout: Int, channels: Int) =
        bytes(0, 0, layout shl 4 or 1, 0x40) + (0..<(channels + 1) / 2 * 2).flatMap { listOf(0, it) }.map(Int::toByte)

    @Test
    fun `each channel of LPCM comes out of its own loudspeaker`() {
        // As Android has them, from its lowest bit on, by the place on the disc: left, right, middle, the sides, those behind.
        val left = CHANNEL_OUT_FRONT_LEFT to 0
        val right = CHANNEL_OUT_FRONT_RIGHT to 1
        val middle = CHANNEL_OUT_FRONT_CENTER to 2
        for ((layout, loudspeakers) in mapOf(
            4 to listOf(left, right, middle),
            5 to listOf(left, right, CHANNEL_OUT_BACK_CENTER to 2),
            6 to listOf(left, right, middle, CHANNEL_OUT_BACK_CENTER to 3),
            7 to listOf(left, right, CHANNEL_OUT_BACK_LEFT to 2, CHANNEL_OUT_BACK_RIGHT to 3),
            8 to listOf(left, right, middle, CHANNEL_OUT_BACK_LEFT to 3, CHANNEL_OUT_BACK_RIGHT to 4),
            10 to listOf(
                left, right, middle, CHANNEL_OUT_BACK_LEFT to 4, CHANNEL_OUT_BACK_RIGHT to 5,
                CHANNEL_OUT_SIDE_LEFT to 3, CHANNEL_OUT_SIDE_RIGHT to 6,
            ),
        )) {
            val track = read(disc(transportStream(0, 640, 0x80 to moment(layout, loudspeakers.size))), ofDisc()).other()!!
            // What Media3's output asks for the format.
            val plays = Util.getAudioTrackChannelConfig(track.lastFormat!!)
            assertEquals("$layout", loudspeakers.sumOf { it.first }, plays)
            val places = track.getSampleData(0).filterIndexed { i, _ -> i % 2 == 0 }.map { it.toInt() }
            assertEquals("$layout", loudspeakers.sortedBy { it.first }.map { it.second }, places)
        }
    }

    @Test
    fun `TrueHD comes whole, 16 units at a time, with or without AC-3 between them`() {
        val alone = read(disc(transportStream(0, 640, 0x83 to trueHd)), ofDisc()).other()!!
        assertEquals(20, alone.sampleCount)
        assertArrayEquals(trueHd.copyOf(16 * 40), alone.getSampleData(0))
        assertArrayEquals(trueHd.copyOfRange(16 * 40, 32 * 40), alone.getSampleData(1))
        // 16 units are 13.33 ms.
        for ((i, timeUs) in listOf(0.0, 13_333.0, 64_000.0).withIndex()) assertEquals(timeUs, alone.getSampleTimeUs(i).toDouble(), 20.0)

        // The same stream with packets of AC-3 in it: every second one, and their time isn't the sound's.
        val both = inOneStream(transportStream(0, 640, 0x83 to trueHd, 0x83 to ac3))
        val mixed = read(disc(both), ofDisc()).other()!!
        assertEquals(alone.samples(), mixed.samples())
        for (i in 0..<20) assertArrayEquals("$i", alone.getSampleData(i), mixed.getSampleData(i))
    }

    /** What [reader] makes of [content] when it gets it in parts of [size] bytes, in one packet a second. */
    private fun ElementaryStreamReader.of(vararg content: ByteArray, size: Int, before: (Int) -> Unit = {}): FakeTrackOutput {
        val output = FakeExtractorOutput { _, type -> FakeTrackOutput(type, /* deduplicateConsecutiveFormats= */ true) }
        createTracks(output, TsPayloadReader.TrackIdGenerator(1, 1))
        for ((i, packet) in content.withIndex()) {
            before(i)
            packetStarted(i * C.MICROS_PER_SECOND, TsPayloadReader.FLAG_DATA_ALIGNMENT_INDICATOR)
            for (at in packet.indices step size) consume(ParsableByteArray(packet.copyOfRange(at, minOf(at + size, packet.size))))
            packetFinished()
        }
        return output.trackOutputs.valueAt(0)
    }

    @Test
    fun `a jump in the middle of TrueHD takes nothing along, and a packet may begin inside a unit`() {
        fun reader() = TrueHdReader(null, 0, MimeTypes.VIDEO_MP2T)
        val cut = 24 * 40 + 13
        val rest = trueHd.copyOfRange(cut, trueHd.size)
        val whole = reader().of(trueHd.copyOf(cut), rest + trueHd, size = 7)
        assertArrayEquals(trueHd + trueHd, (0..<whole.sampleCount).map(whole::getSampleData).reduce(ByteArray::plus))
        // The second packet has the rest of a unit first. Its time is that of the next, and seven come before the third group.
        val expected = listOf(0.0, 16 * 833.3, 1_000_000 + 7 * 833.3, 1_000_000 + 23 * 833.3)
        assertEquals(expected.size, whole.sampleCount)
        for ((i, timeUs) in expected.withIndex()) assertEquals("$i", timeUs, whole.getSampleTimeUs(i).toDouble(), 20.0)

        // Half a group and a piece of a unit stand in front of the jump.
        val reader = reader()
        val sought = reader.of(trueHd.copyOf(cut), trueHd, size = 7) { if (it == 1) reader.seek() }
        assertEquals(3, sought.sampleCount)
        assertEquals(C.MICROS_PER_SECOND, sought.getSampleTimeUs(1))
        assertArrayEquals(trueHd.copyOf(16 * 40), sought.getSampleData(1))
    }

    @Test
    fun `Dolby Digital Plus of a disc is one sound, and what only adds to it is left out`() {
        val track = read(disc(transportStream(0, 640, 0x84 to ac3 + added + ac3 + added)), ofDisc()).other()!!
        assertEquals("audio/ac3 2 48000", track.lastFormat.told())
        assertEquals((0L..<640_000L step 32_000L).map { it to 256 }, track.samples())

        // Wherever it is cut, and with rubbish that looks like a frame between them.
        val packet = ac3 + added + bytes(0x0B, 0x0B, 0x77, 0, 0, 0xFF, 0x40) + ac3 + added
        for (size in listOf(1, 5, 7, 184, 1_000)) {
            val found = WholeSound(Ac3Reader(null, 0, MimeTypes.VIDEO_MP2T)).of(packet, packet, size = size)
            assertEquals("$size", listOf(0L, 32_000L, 1_000_000L, 1_032_000L).map { it to 256 }, found.samples())
            for (i in 0..<4) assertArrayEquals("$size", ac3, found.getSampleData(i))
        }
        val reader = WholeSound(Ac3Reader(null, 0, MimeTypes.VIDEO_MP2T))
        val sought = reader.of(ac3.copyOf(100), ac3, size = 50) { if (it == 1) reader.seek() }
        assertEquals("a jump in its middle", listOf(1_000_000L to 256), sought.samples())
    }

    /** Puts the packets of the second stream among those of the first, as a disc has them, with a counter for both. */
    private fun inOneStream(stream: ByteArray): ByteArray {
        val out = stream.copyOf()
        var counter = 0
        for (at in out.indices step PLAIN) {
            val pid = (out[at + 1].toInt() and 0x1F shl 8) or (out[at + 2].toInt() and 0xFF)
            if (pid != FIRST_OTHER && pid != FIRST_OTHER + 1) continue
            out[at + 2] = (FIRST_OTHER and 0xFF).toByte()
            out[at + 3] = (out[at + 3].toInt() and 0xF0 or (counter++ and 0xF)).toByte()
        }
        return out
    }

    @Test
    fun `TrueHD that is broken in the middle finds its way again`() {
        val stream = transportStream(0, 640, 0x83 to trueHd)
        // In the third group, the first packet: from there on each unit says something else than the next one's place.
        val starts = stream.indices.step(PLAIN).filter { stream[it + 1].toInt() == 0x41 && stream[it + 2].toInt() == FIRST_OTHER and 0xFF }
        val broken = stream.copyOf().also { for (i in 60..150) it[starts[2] + i] = 0x33 }
        val whole = read(disc(stream), ofDisc()).other()!!.samples()
        val track = read(disc(broken), ofDisc()).other()!!
        val found = track.samples()
        assertEquals("what was before it", whole.take(4), found.take(4))
        // Of 32 units in each of the ten packets few are lost, and what follows has its own time and is whole.
        val units = found.sumOf { it.second } / 40
        assertTrue("$units", units in 265..318)
        for (i in found.size - 10..<found.size) {
            val (timeUs, size) = found[i]
            val number = track.getSampleData(i)[3].toInt()
            assertEquals("$found", 0, size % 40)
            assertEquals("$i", number * 833.3, (timeUs % 64_000).toDouble(), 30.0)
        }
        assertEquals("the last unit", 31, track.getSampleData(found.size - 1).last().toInt())
    }

    /** A piece of a subtitle: its type, and [size] bytes of its number. */
    private fun piece(type: Int, size: Int, number: Int = 0) =
        bytes(type, size shr 8, size) + ByteArray(size) { number.toByte() }

    /** What a [PgsReader] makes of these packets, each with its time in ms. It gets them in pieces of 184 bytes. */
    private fun subtitles(vararg packets: Pair<Int, ByteArray>, before: (Int, PgsReader) -> Unit = { _, _ -> }): FakeTrackOutput {
        val output = FakeExtractorOutput()
        val reader = PgsReader("nl", MimeTypes.VIDEO_MP2T)
        reader.createTracks(output, TsPayloadReader.TrackIdGenerator(1, 1))
        for ((i, packet) in packets.withIndex()) {
            val (ms, content) = packet
            before(i, reader)
            reader.packetStarted(if (ms < 0) C.TIME_UNSET else ms * 1_000L, 0)
            for (part in content.toList().chunked(184)) reader.consume(ParsableByteArray(part.toByteArray()))
            reader.packetFinished()
        }
        return output.trackOutputs.valueAt(0)
    }

    private val begins = piece(0x16, 19)
    private val colours = piece(0x14, 7)
    private val picture = piece(0x15, 65_000, number = 9)
    private val ends = piece(0x80, 0)

    @Test
    fun `a subtitle is all its pieces, at the time of the first`() {
        val said = subtitles(2_000 to begins, 1_900 to colours, 1_800 to picture, 1_850 to picture, 2_000 to ends, 5_000 to begins, 5_000 to ends)
        assertEquals("application/pgs nl", said.lastFormat!!.run { "$sampleMimeType $language" })
        assertEquals(listOf(2_000_000L to 130_041, 5_000_000L to 25), said.samples())
        assertArrayEquals(begins + colours + picture + picture + ends, said.getSampleData(0))
        assertArrayEquals("which takes it away", begins + ends, said.getSampleData(1))
        val inOne = subtitles(2_000 to begins + colours + picture + ends)
        assertEquals("all in one packet", listOf(2_000_000L to 65_038), inOne.samples())
        val film = transportStream(0, 640, 0x90 to begins + colours + ends)
        assertEquals("a disc's", 10, read(disc(film), ofDisc()).other()!!.sampleCount)
        assertNull("anybody's", read(film, ours()).other())
    }

    @Test
    fun `a subtitle that is broken is left out, and the next one is whole`() {
        val next = arrayOf(5_000 to begins, 5_000 to ends)
        val whole = listOf(5_000_000L to 25)
        assertEquals("without its start", whole, subtitles(1_000 to colours, 1_000 to picture, 1_000 to ends, *next).samples())
        assertEquals("without its end", whole, subtitles(1_000 to begins, 1_000 to picture, *next).samples())
        assertEquals("without a time", whole, subtitles(-1 to begins, 1_000 to ends, *next).samples())
        assertEquals("a length that lies", whole, subtitles(1_000 to begins, 1_000 to bytes(0x15, 0xFF, 0xFF, 1), *next).samples())
        assertEquals("less than a head", whole, subtitles(1_000 to bytes(0x16), 1_000 to bytes(), *next).samples())
        val endless = Array(200) { 1_000 to picture }
        assertEquals("one that never ends", whole, subtitles(1_000 to begins, *endless, *next).samples())
        val sought = subtitles(1_000 to begins, 1_000 to picture, 1_000 to ends, *next) { i, reader -> if (i == 2) reader.seek() }
        assertEquals("a jump in its middle", whole, sought.samples())
    }

    @Test
    fun `a film begins although nobody speaks about it yet, in a small picture or without, and with TrueHD alone`() {
        val context: Context = ApplicationProvider.getApplicationContext()
        val nothing = ByteArray(0)
        val small = arrayOf(0x1B to nothing, 0x02 to nothing, 0x24 to nothing)
        val film = disc(transportStream(0, 2_000, 0x1B to BLACK_H264, *small, 0xA1 to nothing, 0xA2 to nothing, 0x83 to trueHd))
        val player = TestExoPlayerBuilder(context).build()
        try {
            player.setMediaSource(
                ProgressiveMediaSource.Factory({ ByteArrayDataSource(film) }, SkyExtractors())
                    .createMediaSource(MediaItem.fromUri(Uri.parse("memory:film.m2ts"))),
            )
            player.prepare()
            player.play()
            val deadline = System.nanoTime() + 30_000_000_000
            while (player.playbackState != Player.STATE_ENDED) {
                player.playerError?.let { throw it }
                check(System.nanoTime() < deadline) { "it doesn't get there" }
                shadowOf(Looper.getMainLooper()).idle()
                Thread.yield()
            }
            val formats = player.currentTracks.groups.map { it.getTrackFormat(0) }
            val commentaries = formats.filter { it.roleFlags == C.ROLE_FLAG_COMMENTARY }
            assertEquals(listOf(MimeTypes.AUDIO_E_AC3, MimeTypes.AUDIO_DTS_EXPRESS), commentaries.map { it.sampleMimeType })
            assertEquals("each with an id of its own", 5, formats.map { it.id }.toSet().size)
            assertEquals("the film", 1, formats.count { it.sampleMimeType == MimeTypes.VIDEO_H264 })
            assertFalse("the film's own sound plays", player.audioFormat!!.roleFlags == C.ROLE_FLAG_COMMENTARY)
        } finally {
            player.release()
        }
    }
}
