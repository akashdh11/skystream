package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.avi.AviExtractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.decode.OldSound
import java.io.EOFException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class SkyAviExtractorTest {
    private fun ints(vararg values: Int): ByteArray =
        ByteBuffer.allocate(4 * values.size).order(ByteOrder.LITTLE_ENDIAN).apply { values.forEach(::putInt) }.array()

    private fun chunk(name: String, body: ByteArray): ByteArray =
        name.toByteArray() + ints(body.size) + body + ByteArray(body.size % 2)

    private fun list(name: String, vararg chunks: ByteArray): ByteArray =
        chunk("LIST", name.toByteArray() + chunks.fold(byteArrayOf()) { all, next -> all + next })

    /** [length] times [scale] by [rate] seconds. */
    private fun streamHeader(
        kind: String,
        handler: String,
        scale: Int = 1,
        rate: Int = 25,
        length: Int = 3,
        sampleSize: Int = 0,
        largest: Int = 100,
    ): ByteArray = chunk(
        "strh",
        kind.toByteArray() + handler.toByteArray() + ints(0, 0, 0, scale, rate, 0, length, largest, -1, sampleSize, 0, 0),
    )

    private fun picture(tag: String, extra: ByteArray = byteArrayOf(), handler: String = tag): ByteArray = list(
        "strl",
        streamHeader("vids", handler),
        chunk("strf", ints(40 + extra.size, 640, 352, 1 or (24 shl 16)) + tag.toByteArray() + ints(0, 0, 0, 0, 0) + extra),
    )

    private val sound = list(
        "strl",
        streamHeader("auds", "\u0000\u0000\u0000\u0000"),
        chunk("strf", ints(0x55 or (2 shl 16), 48_000, 16_000, 1) + ByteArray(2)),
    )

    private fun soundInBytes(length: Int, format: Int = 0x55, aSecond: Int = 16_000) = list(
        "strl",
        streamHeader("auds", "\u0000\u0000\u0000\u0000", rate = aSecond, length = length, sampleSize = 1, largest = 10_000),
        chunk("strf", ints(format or (2 shl 16), 44_100, aSecond, 1) + ByteArray(2)),
    )

    /** A sound whose pieces are frames of 1152 samples. */
    private fun soundInPieces(length: Int, format: Int = 0x55) = list(
        "strl",
        streamHeader("auds", "\u0000\u0000\u0000\u0000", scale = 1_152, rate = 44_100, length = length, largest = 10_000),
        chunk("strf", ints(format or (2 shl 16), 44_100, 16_000, 1) + ByteArray(2)),
    )

    /** How long a block of 512 bytes lasts. */
    private val blockUs = mapOf(
        OldSound.ADPCM_MS to 1e6 * 500 / 22_050,
        OldSound.ADPCM_IMA to 1e6 * 505 / 22_050,
        OldSound.WMA1 to 32_000.0,
        OldSound.WMA2 to 32_000.0,
    )

    private fun aSecond(sound: OldSound) = (512e6 / blockUs[sound]!!).roundToInt()

    /** Windows' words for one of two channels. */
    private fun oldWords(sound: OldSound, block: Int = 512, aSecond: Int = aSecond(sound)) =
        ints(sound.number or (2 shl 16), 22_050, aSecond, block or (4 shl 16)) + byteArrayOf(4, 0, 1, 2, 3, 4)

    /** An old sound of [length] blocks. Its file counts them, or else their bytes. */
    private fun oldSound(
        sound: OldSound,
        length: Int,
        inPieces: Boolean = false,
        words: ByteArray = oldWords(sound),
        scale: Int = 512,
        rate: Int = aSecond(sound),
    ) = list(
        "strl",
        streamHeader(
            "auds",
            "\u0000\u0000\u0000\u0000",
            scale,
            rate,
            length = length,
            sampleSize = if (inPieces) 0 else 512,
            largest = 10_000,
        ),
        chunk("strf", words),
    )

    /** Of any bytes: nothing in them says where they begin. */
    private fun block(number: Int) = ByteArray(512) { (31 * number + it).toByte() }

    /**
     * A picture and a piece of sound by turns, 25 of each a second, and a piece of a [second] sound, whose header is the
     * same or [secondSound]. Without [hasFirst] the first one has no pieces, and only its header says that there is one.
     * Each picture says its number, and every [keyEvery]th is a key frame. The places in its index count [fromStart] of the file, or not.
     * Its header says that there are so many [pictures], and what the film has before all streams says [firstSays].
     * There are [rate] pictures in [scale] seconds, and beside the first [shown] pieces only.
     * Its index is of the first [indexed] pieces, and the sound of number [broken] has two gigabytes there.
     */
    private fun filmWith(
        sound: ByteArray,
        pieces: List<ByteArray>,
        second: List<ByteArray>? = null,
        secondSound: ByteArray = sound,
        hasFirst: Boolean = true,
        keyEvery: Int = 1,
        fromStart: Boolean = false,
        pictures: Int = pieces.size,
        firstSays: Int = 0,
        scale: Int = 1,
        rate: Int = 25,
        shown: Int = pieces.size,
        hasIndex: Boolean = true,
        indexed: Int = pieces.size,
        broken: Int = -1,
    ): ByteArray {
        val header = chunk("avih", ints(40_000, 0, 0, if (hasIndex) 0x10 else 0, firstSays, 0, 2, 0, 640, 352, 0, 0, 0, 0))
        val picture = list(
            "strl",
            streamHeader("vids", "XVID", scale, rate, length = pictures),
            chunk("strf", ints(40, 640, 352, 1 or (24 shl 16)) + "XVID".toByteArray() + ints(0, 0, 0, 0, 0)),
        )
        val chunks = pieces.flatMapIndexed { i, piece ->
            val said = byteArrayOf(0, 0, 1, i.toByte(), (i shr 8).toByte())
            listOfNotNull(
                Triple("00dc", said, i).takeIf { i < shown },
                Triple("01wb", piece, i).takeIf { hasFirst },
                second?.let { Triple("02wb", it[i], i) },
            )
        }
        val sounds = if (second == null) arrayOf(sound) else arrayOf(sound, secondSound)
        val top = "AVI ".toByteArray() + list("hdrl", header, picture, *sounds)
        var place = if (fromStart) 8 + top.size + 8 + 4 else 4
        val index = chunks.takeWhile { (_, _, number) -> number < indexed }.map { (name, body, number) ->
            val isKey = name != "00dc" || ((body[3].toInt() and 0xff) + 256 * body[4]) % keyEvery == 0
            val isBroken = name == "01wb" && number == broken
            (name.toByteArray() + ints(if (isKey) 16 else 0, place, if (isBroken) Int.MAX_VALUE else body.size))
                .also { place += 8 + body.size + body.size % 2 }
        }
        val body = top +
            list("movi", *chunks.map { (name, body) -> chunk(name, body) }.toTypedArray()) +
            (if (hasIndex) chunk("idx1", index.reduce(ByteArray::plus)) else byteArrayOf())
        return "RIFF".toByteArray() + ints(body.size) + body
    }

    /**
     * One of 128 kbit/s and 44.1 kHz. All of them have other bytes. In their middle something looks like a head too, but
     * nothing does where a frame from there would end.
     */
    private fun mpegFrame(number: Int) = ByteArray(if (number % 25 == 24) 417 else 418) { (number + 1).toByte() }.also {
        val bits = if (number % 25 == 24) 0x90 else 0x92
        val head = byteArrayOf(0xFF.toByte(), 0xFB.toByte(), bits.toByte(), 0x44)
        head.copyInto(it)
        head.copyInto(it, 150 + number % 7 * 30)
    }

    /** The ways in which a frame of DTS may lie in a file. In [isShort] words two of the sixteen bits say nothing. */
    private enum class Dts(val isShort: Boolean, val isLittle: Boolean) {
        BIG(false, false),
        LITTLE(false, true),
        SHORT_BIG(true, false),
        SHORT_LITTLE(true, true),
        ;

        /** 1008 bytes, or 1152 in short words. */
        val size = if (isShort) 1_152 else 1_008
    }

    /** One of 756 kbit/s and 48 kHz, with 512 samples. Its middle has a head too, as [mpegFrame]'s. */
    private fun dtsFrame(number: Int, way: Dts): ByteArray {
        // Its sync word, a whole frame of 32 samples a block, no checksum, 16 blocks, its size, five channels, 48 kHz.
        val fields = listOf(0x7FFE8001 to 32, 1 to 1, 31 to 5, 0 to 1, 15 to 7, 1_007 to 14, 9 to 6, 13 to 4, 24 to 5, 0 to 37)
        val bits = fields.joinToString("") { (value, count) -> value.toString(2).padStart(count, '0') }
        val words = bits.chunked(if (way.isShort) 14 else 16).map {
            // The first of fourteen bits stands in the two others as well.
            val word = it.padEnd(if (way.isShort) 14 else 16, '0').padStart(16, it[0]).toInt(2)
            if (way.isLittle) byteArrayOf(word.toByte(), (word shr 8).toByte()) else byteArrayOf((word shr 8).toByte(), word.toByte())
        }
        val head = words.reduce(ByteArray::plus)
        return ByteArray(way.size) { (number + 1).toByte() }.also {
            head.copyInto(it)
            head.copyInto(it, 300 + number % 7 * 30)
        }
    }

    private fun List<ByteArray>.joined() = reduce(ByteArray::plus)

    /** These bytes in pieces of such [sizes], again and again. */
    private fun ByteArray.cut(vararg sizes: Int): List<ByteArray> {
        var at = 0
        return generateSequence(0) { it + 1 }.takeWhile { at < size }
            .map { copyOfRange(at, minOf(size, at + sizes[it % sizes.size])).also { piece -> at += piece.size } }.toList()
    }

    private fun FakeExtractorOutput.sound(track: Int = 1) = trackOutputs[track]!!

    /** The number that the first picture says, and the one that its time stands for. */
    private fun FakeExtractorOutput.firstPicture(): Pair<Int, Int> {
        val data = trackOutputs[0]!!.getSampleData(0)
        val said = (data[3].toInt() and 0xff) + 256 * data[4]
        return said to ((trackOutputs[0]!!.sampleTimesUs[0] + 1_000) / 40_000).toInt()
    }

    private fun assertFrames(expected: List<ByteArray>, output: FakeExtractorOutput) {
        assertEquals(expected.size, output.sound().sampleCount)
        for ((i, frame) in expected.withIndex()) assertArrayEquals("frame $i", frame, output.sound().getSampleData(i))
    }

    private fun film(vararg streams: ByteArray): ByteArray {
        val header = chunk("avih", ints(40_000, 0, 0, 0x10, 3, 0, streams.size, 0, 640, 352, 0, 0, 0, 0))
        val pictures = (0..2).map { chunk("00dc", byteArrayOf(0, 0, 1, it.toByte())) }.toTypedArray()
        val moved = list("movi", *pictures)
        val index = chunk("idx1", (0..2).map { "00dc".toByteArray() + ints(if (it == 0) 16 else 0, 4 + 12 * it, 4) }.reduce(ByteArray::plus))
        val body = "AVI ".toByteArray() + list("hdrl", header, *streams) + moved + index
        return "RIFF".toByteArray() + ints(body.size) + body
    }

    private fun ours(): Extractor = SkyAviExtractor(AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED))

    private fun read(film: ByteArray, extractor: Extractor = ours()): FakeExtractorOutput {
        val output = FakeExtractorOutput()
        extractor.init(output)
        extractor.readOn(film, from = 0)
        return output
    }

    /** What comes behind a jump to [timeUs]. */
    private fun Extractor.jump(
        film: ByteArray,
        output: FakeExtractorOutput,
        timeUs: Long,
        until: () -> Boolean = { false },
    ) {
        val place = output.seekMap!!.getSeekPoints(timeUs).first.position
        output.clearTrackOutputs()
        seek(place, timeUs)
        readOn(film, place, until = until)
    }

    /** Where it [breaks] each byte costs a connection first. */
    private fun Extractor.readOn(film: ByteArray, from: Long, breaks: Boolean = false, until: () -> Boolean = { false }) {
        // It gives what it has, and that is never as much as was asked for.
        val input = FakeExtractorInput.Builder().setData(film).setSimulatePartialReads(true).setSimulateIOErrors(breaks).build()
        input.setPosition(from.toInt())
        val seek = PositionHolder()
        while (!until()) {
            val result = try {
                read(input, seek)
            } catch (_: FakeExtractorInput.SimulatedIOException) {
                continue
            }
            when (result) {
                Extractor.RESULT_END_OF_INPUT -> return
                Extractor.RESULT_SEEK -> input.setPosition(seek.position.toInt())
            }
        }
    }

    private fun FakeExtractorOutput.format(stream: Int): Format? =
        if (stream in 0..<numberOfTracks) trackOutputs[stream]!!.lastFormat else null

    @Test
    fun `a picture of a name that Media3 throws away comes out`() {
        val types = mapOf(
            "DIV3" to "video/mp43", "div5" to "video/mp43", "MP42" to "video/mp42", "WMV1" to "video/x-wmv1", "XVID" to "video/mp4v-es",
            "3IV2" to "video/mp4v-es", "WVC1" to "video/wvc1", "MPG4" to "video/x-mp41",
        )
        for ((tag, type) in types) {
            val output = read(film(picture(tag), sound))
            val format = output.format(0)!!
            assertEquals(tag, type, format.sampleMimeType)
            assertEquals("for the decoder, and for a message", tag, format.codecs)
            assertEquals("its times count the packets", MimeTypes.VIDEO_AVI, format.containerMimeType)
            assertEquals(tag, "640x352", "${format.width}x${format.height}")
            assertEquals(tag, 3, output.trackOutputs[0]!!.sampleCount)
            assertEquals(tag, listOf(0L, 40_000L, 80_000L), output.trackOutputs[0]!!.sampleTimesUs)
            assertEquals(tag, C.BUFFER_FLAG_KEY_FRAME, output.trackOutputs[0]!!.getSampleFlags(0))
            assertEquals(tag, MimeTypes.AUDIO_MPEG, output.format(1)!!.sampleMimeType)
        }
    }

    @Test
    fun `a picture that nobody knows is there too, so that somebody says so`() {
        val format = read(film(picture("IV50"), sound)).format(0)!!
        assertEquals(MimeTypes.VIDEO_UNKNOWN, format.sampleMimeType)
        assertEquals("IV50", format.codecs)
        val raw = read(film(picture("\u0000\u0000\u0000\u0000"), sound)).format(0)!!
        assertEquals(MimeTypes.VIDEO_UNKNOWN, raw.sampleMimeType)
        assertNull("no name at all", raw.codecs)
    }

    /** Windows Media's decoders can't begin without it. */
    @Test
    fun `what stands behind the header goes along`() {
        val extra = byteArrayOf(0x4f, 0xf1.toByte(), 0x0a, 0x01)
        assertArrayEquals(extra, read(film(picture("WMV3", extra), sound)).format(0)!!.initializationData.single())
        assertTrue(read(film(picture("WMV3"), sound)).format(0)!!.initializationData.isEmpty())
    }

    @Test
    fun `the other formats come out as from Media3`() {
        for (tag in listOf("H264", "avc1", "MJPG")) {
            val film = film(sound, picture(tag))
            val media3 = read(film, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED))
            val ours = read(film)
            // But there is room for a whole frame of the sound, which may be larger than the file's largest piece.
            assertEquals(tag, media3.format(0)!!.buildUpon().setMaxInputSize(4_096).build(), ours.format(0))
            assertEquals(tag, media3.format(1), ours.format(1))
        }
    }

    @Test
    fun `each stream keeps its own name`() {
        val output = read(film(sound, picture("DIV3"), picture("XVID")))
        assertEquals(listOf(MimeTypes.AUDIO_MPEG, "video/mp43", "video/mp4v-es"), (0..2).map { output.format(it)!!.sampleMimeType })
    }

    @Test
    fun `a sound that is cut anywhere goes out in whole frames`() {
        val frames = List(100, ::mpegFrame)
        // As a film from the Internet Archive has it: nothing for the time of a frame, and then pieces of any size. Its
        // header says how many pieces there are where it should say how many bytes.
        val pieces = (ByteArray(417) + frames.joined()).cut(417, 213, 202, 291, 418, 640)
        val film = filmWith(soundInBytes(length = pieces.size), pieces)
        val media3 = read(film, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED))
        assertEquals("Media3 hands on the pieces", pieces.size, media3.sound().sampleCount)
        assertTrue("within a blink", media3.sound().sampleTimesUs.last() < 10_000)

        val ours = read(film)
        assertFrames(frames, ours)
        val lastsUs = 1e6 * 1_152 / 44_100
        for ((i, timeUs) in ours.sound().sampleTimesUs.withIndex()) {
            assertEquals("frame $i, behind the nothing", lastsUs * (i + 1), timeUs.toDouble(), 100.0)
        }
        assertEquals(List(100) { C.BUFFER_FLAG_KEY_FRAME }, List(100, ours.sound()::getSampleFlags))
    }

    /** The first piece holds half a second, as VirtualDub writes it, and Media3 takes all of them for equally long. */
    @Test
    fun `behind a jump the sound has the time of its bytes`() {
        val all = List(400, ::mpegFrame).joined()
        val pieces = listOf(all.copyOf(8_000)) + all.copyOfRange(8_000, all.size).cut(640)
        val header = soundInBytes(length = all.size)
        val films = listOf(
            filmWith(header, pieces),
            filmWith(header, pieces, fromStart = true),
            filmWith(header, pieces.map { ByteArray(640) }, second = pieces),
        )
        for ((n, film) in films.withIndex()) {
            val track = if (n == 2) 2 else 1
            val straight = read(film).sound(track).sampleTimesUs
            assertEquals("film $n", 400, straight.size)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            // In the middle of a piece, and with half a frame that has come and isn't handed on.
            extractor.readOn(film, from = 0) { output.trackOutputs[track]?.let { it.sampleCount >= 50 } == true }
            extractor.jump(film, output, 2_000_000)
            val sound = output.sound(track)
            val first = 400 - sound.sampleCount
            assertTrue("film $n: $first", first in 80..100)
            for (i in 0..<sound.sampleCount) {
                assertArrayEquals("film $n, frame $i", mpegFrame(first + i), sound.getSampleData(i))
                val off = sound.sampleTimesUs[i] - straight[first + i]
                assertTrue("film $n, frame $i is $off us off", off in -200..200)
            }
        }
    }

    /** Media3 begins where the sound for a time lies, and takes the next picture for the last key frame before that. */
    @Test
    fun `behind a jump the picture is the one of its time`() {
        val all = List(1_500, ::mpegFrame).joined()
        val pieces = listOf(all.copyOf(8_000)) + all.copyOfRange(8_000, all.size).cut(640)
        val film = filmWith(soundInBytes(length = all.size), pieces, keyEvery = 100)
        fun wrongJumps(extractor: Extractor): Int {
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0) { output.seekMap != null }
            return (0L..38_000_000L step 190_000L).count { timeUs ->
                extractor.jump(film, output, timeUs) { output.trackOutputs[0]!!.sampleCount > 0 }
                val (said, byTime) = output.firstPicture()
                said != byTime || said % 100 != 0
            }
        }
        assertTrue("it is worth a mend", wrongJumps(AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED)) > 5)
        assertEquals(0, wrongJumps(ours()))
    }

    /** ffmpeg writes them where a sound begins late or has a hole, a piece for each frame that isn't there. */
    @Test
    fun `pieces of nothing last as long as their frames would`() {
        val nothing = ByteArray(0)
        val frames = List(60, ::mpegFrame)
        val pieces = frames.take(1) + List(77) { nothing } + frames.subList(1, 30) + List(190) { nothing } +
            frames.drop(30)
        val film = filmWith(soundInPieces(length = pieces.size), pieces)
        val media3 = read(film, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED)).sound()
        val ours = read(film)
        assertFrames(frames, ours)
        for ((i, timeUs) in ours.sound().sampleTimesUs.withIndex()) {
            assertEquals("frame $i", media3.sampleTimesUs[i].toDouble(), timeUs.toDouble(), 100.0)
        }
    }

    /** VirtualDub cuts it by its bytes too. No decoder minds, but Media3 has the second piece at once. */
    @Test
    fun `PCM has the times of its bytes`() {
        val pieces = listOf(ByteArray(8_000)) + List(100) { ByteArray(640) }
        val film = filmWith(soundInBytes(length = 72_000, format = 1), pieces)
        val expected = listOf(0L) + List(100) { 500_000 + 40_000L * it }
        assertEquals(expected, read(film).sound().sampleTimesUs)
        val media3 = read(film, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED)).sound()
        assertTrue("half a second too early", media3.sampleTimesUs[1] < 50_000)
    }

    /**
     * They say 38 bytes a second here, and 44100 of a sound that has 24000. Behind a jump the sound would come an hour
     * later, or in half the time.
     */
    @Test
    fun `numbers of a header that don't fit are not believed`() {
        val frames = List(400, ::mpegFrame)
        // The last two say no length either, of nothing in the film.
        for ((sampleSize, bytesPerSecond, length) in listOf(
            Triple(1, 16_000, 400),
            Triple(1_152, 24_000, 400),
            Triple(1, 16_000, 0),
            Triple(1_152, 24_000, 0),
        )) {
            val mixed = list(
                "strl",
                streamHeader("auds", "\u0000\u0000\u0000\u0000", 1_152, 44_100, length, sampleSize, largest = 500),
                chunk("strf", ints(0x55 or (2 shl 16), 44_100, bytesPerSecond, 1) + ByteArray(2)),
            )
            val film = filmWith(mixed, frames, pictures = length)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0)
            extractor.jump(film, output, 5_000_000)
            // The pictures last longer than the sound here, so the jump goes to where the picture of 5 s lies.
            val first = frames.size - output.sound().sampleCount
            assertArrayEquals(frames[first], output.sound().getSampleData(0))
            assertTrue("$first", first in 120..130)
            // Media3 takes the piece before the place for the next one.
            assertEquals("$sampleSize bytes, length $length", 26_122.0 * first, output.sound().sampleTimesUs[0].toDouble(), 30_000.0)
        }
    }

    /** So does a recording that was broken off, or a program that never came back to its header. Media3 divides by it. */
    @Test
    fun `a stream whose header gives no length plays as with one`() {
        val frames = List(400, ::mpegFrame)
        val cut = frames.joined().cut(640)
        val pcm = List(250) { number -> ByteArray(640) { number.toByte() } }
        fun films(pictures: Int, sound: Int): List<ByteArray> = listOf(
            filmWith(soundInBytes(length = if (sound == 0) 0 else frames.joined().size), cut, pictures = if (pictures == 0) 0 else cut.size),
            filmWith(soundInPieces(length = if (sound == 0) 0 else 400), frames, pictures = if (pictures == 0) 0 else 400),
            filmWith(soundInBytes(length = if (sound == 0) 0 else 160_000, format = 1), pcm, pictures = if (pictures == 0) 0 else 250),
        )
        val right = films(pictures = 1, sound = 1)
        for ((pictures, sound) in listOf(1 to 0, 0 to 1, 0 to 0)) {
            for ((n, film) in films(pictures, sound).withIndex()) {
                val name = "film $n, pictures $pictures, sound $sound"
                val expected = play(right[n])
                val came = play(film)
                assertEquals(name, expected.lengthUs.toDouble(), came.lengthUs.toDouble(), 100_000.0)
                for (stream in 0..1) {
                    assertSamples("$name, stream $stream", expected.straight[stream], came.straight[stream], within = 100)
                    val behind = came.behindJump[stream]
                    // Media3 may take the piece before the place for the next one.
                    val rest = expected.straight[stream].takeLast(behind.size)
                    assertSamples("$name, stream $stream, behind the jump", rest, behind, within = 30_000)
                }
                assertTrue("$name: ${came.behindJump[0][0]}", came.behindJump[0][0].first in 4_500_000L..5_000_000)
            }
        }
    }

    private fun assertSamples(name: String, expected: List<Pair<Long, Int>>, came: List<Pair<Long, Int>>, within: Int) {
        assertEquals(name, expected.map { it.second }, came.map { it.second })
        for ((i, sample) in expected.withIndex()) {
            assertEquals("$name, $i", sample.first.toDouble(), came[i].first.toDouble(), within.toDouble())
        }
    }

    /** When each sample of a film's two streams comes and what it holds, and what comes behind a jump to 5 s. */
    private class Played(
        val lengthUs: Long,
        val straight: List<List<Pair<Long, Int>>>,
        val behindJump: List<List<Pair<Long, Int>>>,
    )

    private fun play(film: ByteArray): Played {
        val extractor = ours()
        val output = FakeExtractorOutput()
        fun samples() = (0..1).map { stream ->
            val track = output.trackOutputs[stream]!!
            List(track.sampleCount) { track.sampleTimesUs[it] to track.getSampleData(it).contentHashCode() }
        }
        extractor.init(output)
        extractor.readOn(film, from = 0)
        val straight = samples()
        extractor.jump(film, output, 5_000_000)
        return Played(output.seekMap!!.durationUs, straight, samples())
    }

    /** Media3 rounds a length to a microsecond, and a film of 24 pictures a second would be off by two thirds of one with each. */
    @Test
    fun `without a length no picture comes early, and no sound`() {
        val frames = List(1_000, ::mpegFrame)
        for ((scale, rate) in listOf(1 to 24, 1_001 to 30_000, 333_667 to 10_000_000)) {
            val film = filmWith(soundInPieces(length = 0), frames, pictures = 0, scale = scale, rate = rate)
            val output = read(film)
            val last = frames.size - 1
            assertEquals("$rate", 1e6 * last * scale / rate, output.trackOutputs[0]!!.sampleTimesUs.last().toDouble(), 2.0)
            assertEquals("$rate", 1e6 * last * 1_152 / 44_100, output.sound().sampleTimesUs.last().toDouble(), 2.0)
            assertEquals("$rate", 1e6 * frames.size * scale / rate, output.seekMap!!.durationUs.toDouble(), 2.0)
        }
    }

    /** Some programs count a few pictures there at the start, and never come back. */
    @Test
    fun `the index knows better how long a film is than its first header`() {
        // With so many pieces and one picture said, each piece of sound would last nothing.
        for ((said, count) in listOf(0 to 2_000, 1 to 41_000, 100 to 2_000)) {
            val pcm = List(count) { ByteArray(4) }
            val film = filmWith(soundInBytes(length = 0, format = 1, aSecond = 100), pcm, pictures = 0, firstSays = said)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0) { output.seekMap != null }
            assertEquals("$said", 40_000L * count, output.seekMap!!.durationUs)
            extractor.jump(film, output, 20_000L * count) { output.trackOutputs[0]!!.sampleCount > 0 }
            assertEquals("$said", count / 2, output.firstPicture().first)
        }
    }

    /** Nobody knows how long it is, and Media3 would believe the length that it was given. */
    @Test
    fun `without a length and without an index the film has none`() {
        val pieces = List(50, ::mpegFrame).joined().cut(640)
        val whole = filmWith(soundInBytes(length = 0), pieces, pictures = 0)
        // The mark that there is an index: the first header's fourth number.
        val at = String(whole, Charsets.ISO_8859_1).indexOf("avih") + 8 + 12
        val output = read(whole.copyOf().also { it[at] = 0 })
        assertEquals(C.TIME_UNSET, output.seekMap!!.durationUs)
        assertTrue(!output.seekMap!!.isSeekable)
        assertEquals(50, output.sound().sampleCount)
        assertEquals(40_000L * (pieces.size - 1), output.trackOutputs[0]!!.sampleTimesUs.last())
    }

    /** [film] as its program has left it when it died: without its index, with these sizes, and in the middle of its last piece. */
    private fun brokenOff(film: ByteArray, size: Int, ofFile: Int = size, lacks: Int = 5): ByteArray {
        val text = String(film, Charsets.ISO_8859_1)
        return film.copyOf(text.lastIndexOf("idx1") - lacks).also {
            ints(ofFile).copyInto(it, 4)
            ints(size).copyInto(it, text.indexOf("movi") - 4)
        }
    }

    /** When each piece is heard or seen, and what is in it. */
    private fun FakeTrackOutput.samples() = List(sampleCount) { sampleTimesUs[it] to getSampleData(it).toList() }

    private fun assertSame(name: String, expected: List<Pair<Long, List<Byte>>>, came: FakeTrackOutput) {
        assertEquals(name, expected.map { it.second }, came.samples().map { it.second })
        for ((i, one) in expected.withIndex()) assertEquals("$name $i", one.first.toDouble(), came.sampleTimesUs[i].toDouble(), 2.0)
    }

    /** A film for each sound: in pieces, by its bytes, and one that is only bytes. And how its header looks while it is recorded. */
    private val recorded = mapOf(
        "MP3 in pieces" to List(25, ::mpegFrame).let { it to { length: Int -> soundInPieces(minOf(length, 25)) } },
        "MP3 by its bytes" to List(50, ::mpegFrame).joined().cut(640).let { it to { length: Int -> soundInBytes(length) } },
        "PCM" to List(25) { i -> ByteArray(640) { i.toByte() } }.let { it to { length: Int -> soundInBytes(length, format = 1) } },
        "ADPCM" to List(25, ::block).let { it to { length: Int -> oldSound(OldSound.ADPCM_MS, minOf(length, 25)) } },
    ).mapValues { (_, film) ->
        val (pieces, sound) = film
        filmWith(sound(pieces.sumOf { it.size }), pieces) to filmWith(sound(0), pieces, pictures = 0)
    }

    @Test
    fun `a recording that was broken off plays up to its last whole piece`() {
        for ((name, films) in recorded) {
            val whole = read(films.first)
            // Its header says nothing yet, or what somebody has written there before.
            for (film in films.toList()) for ((size, ofFile) in listOf(0 to 0, -1 to -1, 0 to 77, -1 to film.size - 8)) {
                val output = read(brokenOff(film, size, ofFile))
                assertTrue(name, !output.seekMap!!.isSeekable)
                assertEquals(name, C.TIME_UNSET, output.seekMap!!.durationUs)
                assertSame("$name, picture", whole.trackOutputs[0]!!.samples(), output.trackOutputs[0]!!)
                val sound = output.sound()
                assertTrue("$name: ${sound.sampleCount}", sound.sampleCount in whole.sound().sampleCount - 3..<whole.sound().sampleCount)
                assertSame("$name, sound", whole.sound().samples().take(sound.sampleCount), sound)
            }
        }
    }

    @Test
    fun `what comes behind its last whole piece isn't played, and nothing of it is an error`() {
        val broken = brokenOff(recorded.getValue("PCM").second, size = -1, lacks = 0)
        val whole = read(broken)
        for ((name, more) in mapOf(
            "zeros" to ByteArray(3_000),
            "a name" to "00d".toByteArray(),
            "a piece that has no end" to "00dc".toByteArray() + ints(-1, 5),
            "one that nobody knows" to "zzzz".toByteArray() + ints(300_000, 5, 5),
            "a size that leads back" to "zzzz".toByteArray() + ints(-400, 5, 5),
        )) {
            val output = read(broken + more)
            for (stream in 0..1) assertSame(name, whole.trackOutputs[stream]!!.samples(), output.trackOutputs[stream]!!)
        }
    }

    /** That is no film, and another source may have one. */
    @Test
    fun `one without a whole piece is an error, and no end`() {
        val film = recorded.getValue("PCM").second
        val pieces = String(film, Charsets.ISO_8859_1).indexOf("movi") + 4
        for (size in listOf(pieces, pieces + 10)) {
            assertThrows(EOFException::class.java) { read(brokenOff(film, size = 0).copyOf(size)) }
        }
    }

    /** What a program puts between the header and the pieces: room for what it may have to say later. */
    @Test
    fun `it is known behind whatever stands in front of the pieces, and over a connection that breaks`() {
        val broken = brokenOff(recorded.getValue("PCM").second, size = 0)
        val expected = read(broken)
        val at = String(broken, Charsets.ISO_8859_1).indexOf("movi") - 8
        val more = list("INFO", chunk("ISFT", ByteArray(14))) + chunk("JUNK", ByteArray(4_000))
        val film = broken.copyOf(at) + more + broken.copyOfRange(at, broken.size)
        val output = FakeExtractorOutput()
        ours().apply { init(output) }.readOn(film, from = 0, breaks = true)
        for (stream in 0..1) assertSame("$stream", expected.trackOutputs[stream]!!.samples(), output.trackOutputs[stream]!!)
        assertTrue(!output.seekMap!!.isSeekable)
    }

    /** More than a gigabyte of it, that is. [AviPartsTest] has those that also say where everything lies. */
    @Test
    fun `a whole film of two parts isn't broken off, and plays to its end`() {
        val (film) = recorded.getValue("PCM")
        val pieces = film.copyOfRange(String(film, Charsets.ISO_8859_1).indexOf("movi") + 4, film.size)
        val movi = pieces.copyOf(String(pieces, Charsets.ISO_8859_1).lastIndexOf("idx1"))
        val both = film + chunk("RIFF", "AVIX".toByteArray() + list("movi", movi))
        val media3 = read(both, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED))
        val output = read(both)
        assertTrue(output.seekMap!!.isSeekable && media3.seekMap!!.isSeekable)
        // Its header has only the first part's.
        assertEquals(media3.seekMap!!.durationUs, output.seekMap!!.durationUs)
        fun twice(track: FakeTrackOutput) = track.samples().let { all -> all + all.map { (timeUs, bytes) -> timeUs + 1_000_000 to bytes } }
        assertSame("the picture", twice(media3.trackOutputs[0]!!), output.trackOutputs[0]!!)
        assertSame("the sound", twice(read(film).sound()), output.sound())
    }

    /**
     * Behind a gigabyte a recording goes on in another part (OpenDML). Some programs come back to the sizes of the first one
     * then and write its index, and others to nothing before the end.
     */
    @Test
    fun `it goes on in its next part, which has no sizes either`() {
        for ((name, films) in recorded) {
            val (film, untold) = films
            val first = read(film)
            val pieces = film.copyOfRange(String(film, Charsets.ISO_8859_1).indexOf("movi") + 4, film.size)
            for (size in listOf(0, -1)) {
                val next = "RIFF".toByteArray() + ints(size) + "AVIXLIST".toByteArray() + ints(size) + "movi".toByteArray() + pieces
                // The third is cut off in its index, which nobody needs.
                val second = next + next.copyOf(next.size - 5)
                for (all in listOf(film + second, untold.also { ints(size).copyInto(it, it.size - pieces.size - 8) } + second)) {
                    val output = FakeExtractorOutput()
                    ours().apply { init(output) }.readOn(all, from = 0, breaks = true)
                    assertTrue(name, !output.seekMap!!.isSeekable)
                    assertEquals(name, C.TIME_UNSET, output.seekMap!!.durationUs)
                    val pictures = output.trackOutputs[0]!!
                    val each = first.trackOutputs[0]!!.sampleCount
                    assertEquals(name, List(3 * each) { it % each }, List(pictures.sampleCount) { pictures.getSampleData(it)[3].toInt() })
                    assertEquals(name, 40_000.0 * (3 * each - 1), pictures.sampleTimesUs.last().toDouble(), 2.0)
                    val sound = output.sound()
                    val count = first.sound().sampleCount
                    assertTrue("$name: ${sound.sampleCount} of $count", sound.sampleCount in 3 * count - 3..3 * count)
                    val lastsUs = first.sound().sampleTimesUs[1]
                    for (i in 1..<sound.sampleCount) {
                        assertEquals("$name, sound $i", lastsUs.toDouble(), sound.sampleTimesUs[i].toDouble() - sound.sampleTimesUs[i - 1], 3.0)
                    }
                }
            }
        }
    }

    @Test
    fun `a frame that is broken costs its own time and no more`() {
        val frames = List(20, ::mpegFrame)
        val spoiled = frames.mapIndexed { i, frame -> if (i == 5) ByteArray(frame.size) else frame }.joined()
        val output = read(filmWith(soundInBytes(length = spoiled.size), spoiled.cut(640)))
        assertFrames(frames.filterIndexed { i, _ -> i != 5 }, output)
        assertEquals(1e6 * 1_152 / 44_100 * 19, output.sound().sampleTimesUs.last().toDouble(), 200.0)
    }

    @Test
    fun `so does a sound in AC-3`() {
        // 192 kbit/s at 48 kHz: 768 bytes for 32 ms.
        val frames = List(30) { number ->
            ByteArray(768) { (number + 1).toByte() }.also { byteArrayOf(0x0B, 0x77, 0, 0, 20, 0x40).copyInto(it) }
        }
        val output = read(filmWith(soundInBytes(length = 23_040, format = 0x2000), frames.joined().cut(960, 1_000)))
        assertEquals(MimeTypes.AUDIO_AC3, output.format(1)!!.sampleMimeType)
        assertFrames(frames, output)
        assertEquals(List(30) { 32_000L * it }, output.sound().sampleTimesUs)

        // Some are E-AC-3 behind this number, whose frames may be larger, and larger than any piece.
        val short = streamHeader("auds", "\u0000\u0000\u0000\u0000", rate = 24_000, sampleSize = 1, largest = 960)
        val format = read(film(list("strl", short, chunk("strf", ints(0x2000 or (2 shl 16), 48_000, 24_000, 1) + ByteArray(2))))).format(0)
        assertEquals(4_096, format!!.maxInputSize)
    }

    @Test
    fun `so does a sound in DTS, however its words lie`() {
        for (way in Dts.entries) {
            val frames = List(200) { dtsFrame(it, way) }
            val all = frames.joined()
            val aSecond = way.size * 48_000 / 512
            val film = filmWith(soundInBytes(all.size, format = 0x2001, aSecond), all.cut(960, 1_000, 2_600))
            val output = read(film)
            assertEquals(MimeTypes.AUDIO_DTS, output.format(1)!!.sampleMimeType)
            assertTrue("$way", output.format(1)!!.maxInputSize >= 16_384)
            assertFrames(frames, output)
            for ((i, timeUs) in output.sound().sampleTimesUs.withIndex()) {
                assertEquals("$way, frame $i", 1e6 * 512 / 48_000 * i, timeUs.toDouble(), 1.0)
            }

            // Behind a jump the first piece begins in the middle of a frame, and the sound has the time of its bytes.
            val extractor = ours()
            val jumped = FakeExtractorOutput()
            extractor.init(jumped)
            extractor.readOn(film, from = 0)
            extractor.jump(film, jumped, 1_000_000)
            val first = frames.size - jumped.sound().sampleCount
            assertTrue("$way: $first", first in 20..150)
            for (i in first..<frames.size) assertArrayEquals("$way, $i", frames[i], jumped.sound().getSampleData(i - first))
            assertEquals("$way", 1e6 * first * 512 / 48_000, jumped.sound().sampleTimesUs[0].toDouble(), 200.0)
        }
    }

    /** The head has room for 64 ways in which its channels may lie, and Media3 breaks off where it is none of the sixteen. */
    @Test
    fun `a frame of DTS with channels that nobody has costs its own time and no more`() {
        val frames = List(100) { dtsFrame(it, Dts.BIG) }
        val bytes = frames.joined()
        // The first two of the six bits.
        bytes[50 * 1_008 + 7] = (bytes[50 * 1_008 + 7].toInt() or 0x0C).toByte()
        assertNull(dtsFrame(bytes, 50 * 1_008))
        val output = read(filmWith(soundInBytes(bytes.size, format = 0x2001, aSecond = 94_500), bytes.cut(1_008)))
        assertFrames(frames - frames[50], output)
        assertEquals(1e6 * 512 / 48_000 * 99, output.sound().sampleTimesUs.last().toDouble(), 1.0)
    }

    /** DTS-HD has another part behind each frame, and some programs fill each up with zeros. */
    @Test
    fun `a sound in DTS with something else behind each frame comes as the file has cut it`() {
        val more = byteArrayOf(0x64, 0x58, 0x20, 0x25) + ByteArray(1_996) { 9 }
        for (rest in listOf(more, ByteArray(16))) {
            val pieces = List(60) { dtsFrame(it, Dts.BIG) + rest }
            val aSecond = pieces[0].size * 48_000 / 512
            val film = filmWith(soundInBytes(length = pieces.joined().size, format = 0x2001, aSecond), pieces)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0)
            assertFrames(pieces, output)
            for ((i, timeUs) in output.sound().sampleTimesUs.withIndex()) {
                assertEquals("${rest.size}, piece $i", 1e6 * 512 / 48_000 * i, timeUs.toDouble(), 1.0)
            }
            extractor.jump(film, output, 200_000)
            val first = pieces.size - output.sound().sampleCount
            assertTrue("$first", first in 3..30)
            for (i in first..<pieces.size) assertArrayEquals("$i", pieces[i], output.sound().getSampleData(i - first))
            assertEquals("$first", 1e6 * 512 / 48_000 * first, output.sound().sampleTimesUs[0].toDouble(), 1.0)
        }
    }

    /** Media3 leaves it out, and the film would be silent without a word. */
    @Test
    fun `so does one of MPEG's layer 2, by its own name`() {
        val head = byteArrayOf(0xFF.toByte(), 0xFD.toByte(), 0x80.toByte(), 0x44)
        val frames = List(30) { number -> ByteArray(417) { (number + 1).toByte() }.also { head.copyInto(it) } }
        val film = filmWith(soundInBytes(length = 12_510, format = 0x50), frames.joined().cut(640))
        assertNull(read(film, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED)).trackOutputs[1])
        val output = read(film)
        assertEquals(MimeTypes.AUDIO_MPEG_L2, output.format(1)!!.sampleMimeType)
        assertFrames(frames, output)
    }

    /** Their decoders take a block at a time, and the file cuts them anywhere. */
    @Test
    fun `so does an old sound, block by block and by its own name`() {
        val blocks = List(60, ::block)
        for ((sound, lastsUs) in blockUs) {
            for (inPieces in listOf(false, true)) {
                val name = "$sound, in pieces $inPieces"
                val film = filmWith(oldSound(sound, 60, inPieces), if (inPieces) blocks else blocks.joined().cut(417, 1_300, 95))
                assertNull(name, read(film, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED)).trackOutputs[1])
                val output = read(film)
                val format = output.format(1)!!
                assertEquals(name, sound.mimeType, format.sampleMimeType)
                assertArrayEquals(name, oldWords(sound), format.initializationData.single())
                assertEquals(name, 512, format.maxInputSize)
                assertEquals(name, "2 22050", "${format.channelCount} ${format.sampleRate}")
                assertFrames(blocks, output)
                for ((i, timeUs) in output.sound().sampleTimesUs.withIndex()) {
                    assertEquals("$name, $i", lastsUs * i, timeUs.toDouble(), 200.0)
                }
            }
        }
    }

    @Test
    fun `behind a jump an old sound goes on with a whole block`() {
        val all = List(400, ::block)
        for (cuts in listOf(intArrayOf(417, 1_300, 95), intArrayOf(100))) {
            for (sound in OldSound.entries) {
                val film = filmWith(oldSound(sound, 400), all.joined().cut(*cuts))
                val extractor = ours()
                val output = FakeExtractorOutput()
                extractor.init(output)
                extractor.readOn(film, from = 0) { output.trackOutputs[1]?.let { it.sampleCount >= 7 } == true }
                for (timeUs in listOf(1_000_000L, 1_510_000L, 40_000L, 3_333_333L)) {
                    val name = "$sound, cut to ${cuts.toList()}, at $timeUs"
                    extractor.jump(film, output, timeUs)
                    val track = output.sound()
                    val first = 400 - track.sampleCount
                    assertTrue(name, first in 1..<400)
                    for (i in 0..<track.sampleCount) {
                        assertArrayEquals("$name, block $i", block(first + i), track.getSampleData(i))
                        assertEquals("$name, block $i", blockUs[sound]!! * (first + i), track.sampleTimesUs[i].toDouble(), 100.0)
                    }
                }
            }
        }
    }

    /** Each block of [came], which is one of [all] or not, and when it comes. The first is number [from]. */
    private fun assertBlocks(name: String, all: List<ByteArray>, sound: OldSound, came: FakeTrackOutput, from: Int, gone: Int = -1) {
        val numbers = (from..<all.size) - gone
        assertEquals(name, numbers.size, came.sampleCount)
        for ((i, number) in numbers.withIndex()) {
            assertArrayEquals("$name, block $number", all[number], came.getSampleData(i))
            assertEquals("$name, block $number", blockUs[sound]!! * number, came.sampleTimesUs[i].toDouble(), 200.0)
        }
    }

    /**
     * Of a film that was joined, or is damaged. By the count of its bytes every block behind that would be noise, as loud as
     * can be.
     */
    @Test
    fun `an old sound with one short piece loses a block, and goes on in its time`() {
        val all = List(400, ::block)
        for (sound in OldSound.entries) for (short in listOf(100, 512 + 100)) {
            val pieces = all.joined().cut(1_024).toMutableList()
            // Of blocks 20 and 21 the last bytes are gone.
            pieces[10] = pieces[10].copyOf(1_024 - short)
            val film = filmWith(oldSound(sound, 400), pieces)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0)
            if (short < 512) assertBlocks("$sound", all, sound, output.sound(), from = 0, gone = 21)
            extractor.jump(film, output, 2_000_000)
            val first = 400 - output.sound().sampleCount
            // Nobody knows of two blocks whether both are gone.
            val late = if (short < 512) 0 else 1
            val behind = output.sound()
            assertTrue("$sound: $first", first in 60..120)
            for (i in 0..<behind.sampleCount) {
                assertArrayEquals("$sound, $short, $i", block(first + i), behind.getSampleData(i))
                assertEquals("$sound, $short, $i", blockUs[sound]!! * (first + i - late), behind.sampleTimesUs[i].toDouble(), 200.0)
            }
        }
    }

    /** There a piece of whole blocks begins in the middle of one. */
    @Test
    fun `where an old sound isn't cut between its blocks the size of a piece says nothing`() {
        val all = List(400, ::block)
        val bytes = all.joined()
        val films = mapOf(
            "the first piece has more" to listOf(bytes.copyOf(700)) + bytes.copyOfRange(700, bytes.size).cut(1_024),
            "some are whole by chance" to bytes.cut(1_024, 100, 700, 512, 95),
            "joined of two, and only the first one is cut between its blocks" to bytes.copyOf(240 * 512).cut(1_024) +
                bytes.copyOfRange(240 * 512, bytes.size).cut(700, 1_100, 900, 1_300, 1_000, 1_024, 1_111, 987, 1_200, 1_050),
        )
        for ((name, pieces) in films) for (hasIndex in listOf(true, false)) {
            val film = filmWith(oldSound(OldSound.ADPCM_IMA, 400), pieces, hasIndex = hasIndex)
            assertBlocks("$name, index $hasIndex", all, OldSound.ADPCM_IMA, read(film).sound(), from = 0)
        }
    }

    /** The numbers of the blocks that came, each with its time. One that isn't whole is none. */
    private fun heard(track: FakeTrackOutput): List<Pair<Int?, Long>> {
        var last = -1
        return List(track.sampleCount) { i ->
            val data = track.getSampleData(i)
            // After 256 of them their bytes are the same again.
            val number = (last + 1..<last + 256).firstOrNull { block(it).contentEquals(data) }
            if (number != null) last = number
            number to track.sampleTimesUs[i]
        }
    }

    /** Of a film that is damaged. Behind the index only the count of the bytes tells where a block begins. */
    @Test
    fun `behind a jump an old sound goes on over the end of its index`() {
        val all = List(400, ::block)
        val bytes = all.joined()
        val films = listOf(
            OldSound.ADPCM_IMA to bytes.cut(895),
            OldSound.ADPCM_MS to bytes.cut(1_300),
            OldSound.WMA2 to bytes.cut(1_024),
            // The first piece behind a jump is of whole blocks, and begins in the middle of one.
            OldSound.WMA2 to listOf(bytes.copyOf(700)) + bytes.copyOfRange(700, bytes.size).cut(1_024),
        )
        for ((sound, pieces) in films) {
            val film = filmWith(oldSound(sound, 400), pieces, indexed = pieces.size / 3)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0)
            assertBlocks("$sound", all, sound, output.sound(), from = 0)
            for (timeUs in 200_000L..1_400_000L step 200_000) {
                extractor.jump(film, output, timeUs)
                val first = 400 - output.sound().sampleCount
                assertTrue("$sound at $timeUs: $first", first in 1..133)
                assertBlocks("$sound at $timeUs", all, sound, output.sound(), first)
            }
        }
    }

    /** Such a piece ends where the next one begins. */
    @Test
    fun `a broken size in the index changes nothing`() {
        val sound = OldSound.WMA2
        val all = List(400, ::block)
        for (size in listOf(1_024, 1_300)) {
            val pieces = all.joined().cut(size)
            for (broken in listOf(0, 50, pieces.lastIndex)) {
                val film = filmWith(oldSound(sound, 400), pieces, broken = broken)
                val extractor = ours()
                val output = FakeExtractorOutput()
                extractor.init(output)
                extractor.readOn(film, from = 0)
                assertEquals("$size, $broken", 400 * blockUs[sound]!!, output.seekMap!!.durationUs.toDouble(), 2_000.0)
                assertBlocks("$size, $broken", all, sound, output.sound(), from = 0)
                extractor.jump(film, output, 6_000_000)
                assertBlocks("$size, $broken, behind a jump", all, sound, output.sound(), from = 400 - output.sound().sampleCount)
            }
        }
    }

    /** As in a film whose sound doesn't lie beside its pictures. */
    @Test
    fun `behind a piece of a minute an old sound comes in its time`() {
        val sound = OldSound.ADPCM_MS
        val all = List(3_400, ::block)
        val bytes = all.joined()
        val large = 10_240 + 1_536_000
        val pieces = bytes.copyOf(10_240).cut(1_024) + bytes.copyOfRange(10_240, large) + bytes.copyOfRange(large, bytes.size).cut(1_024)
        val film = filmWith(oldSound(sound, all.size), pieces)
        val extractor = ours()
        val output = FakeExtractorOutput()
        extractor.init(output)
        extractor.readOn(film, from = 0) { output.seekMap != null }
        assertEquals(all.size * blockUs[sound]!!, output.seekMap!!.durationUs.toDouble(), 2_000.0)
        extractor.jump(film, output, output.seekMap!!.durationUs * 9 / 10)
        val first = all.size - output.sound().sampleCount
        assertTrue("$first", first in large / 512..<all.size)
        assertBlocks("behind it", all, sound, output.sound(), first)
    }

    /** What has a short piece, or some in a row, and how many blocks behind them may be noise: where that isn't an accident. */
    @Test
    fun `an old sound gets over short pieces, with an index and without one`() {
        val sound = OldSound.ADPCM_IMA
        // By the piece, how many bytes are left of 1024. And the first block of those behind, all of which are right.
        val films = listOf(
            mapOf(10 to 924) to 22,
            mapOf(10 to 612, 11 to 200) to 24,
            // From the fourth whole piece in a row on it is sure.
            mapOf(10 to 100, 11 to 700, 12 to 300) to 32,
        )
        for ((short, first) in films) for (hasIndex in listOf(true, false)) {
            val pieces = List(400, ::block).joined().cut(1_024).mapIndexed { i, it -> it.copyOf(short[i] ?: it.size) }
            val came = heard(read(filmWith(oldSound(sound, 400), pieces, hasIndex = hasIndex)).sound())
            val what = "$short, index $hasIndex: $came"
            assertEquals(what, (0..20 - if (short.size == 3) 1 else 0).toList(), came.map { it.first }.takeWhile { it != null && it <= 20 })
            assertEquals(what, (first..<400).toList(), came.map { it.first }.takeLast(400 - first))
            // What is gone counts as one block, or two.
            val (last, timeUs) = came.last()
            val slots = (timeUs / blockUs[sound]!!).roundToInt()
            assertTrue("$what: $slots", slots in last!! - 4..last)
        }
    }

    /** It has fewer bytes than the block still lacks that the one before it has left open. */
    @Test
    fun `behind a jump to the second of two short pieces no block is noise`() {
        val sound = OldSound.ADPCM_IMA
        val short = mapOf(99 to 612, 100 to 200)
        val pieces = List(400, ::block).joined().cut(1_024).mapIndexed { i, it -> it.copyOf(short[i] ?: it.size) }
        val film = filmWith(oldSound(sound, 400), pieces)
        val extractor = ours()
        val output = FakeExtractorOutput()
        extractor.init(output)
        extractor.readOn(film, from = 0)
        for (timeUs in 4_400_000L..4_800_000L step 20_000) {
            extractor.jump(film, output, timeUs)
            for ((number, atUs) in heard(output.sound())) {
                assertTrue("at $timeUs", number != null)
                // Blocks 199 to 201 are gone, and count as one.
                val slot = if (number!! < 199) number else number - 2
                assertEquals("at $timeUs, block $number", blockUs[sound]!! * slot, atUs.toDouble(), 200.0)
            }
        }
    }

    /** A song with one picture, say. The picture is no longer than its header says, and the film is as long as the song. */
    @Test
    fun `a film is as long as its old sound, however short its picture`() {
        val all = List(400, ::block)
        val sound = OldSound.WMA2
        // The last one shows for a thousandth of a second, and the sound has two thousand pieces.
        for ((shown, rate, size) in listOf(Triple(60, 25, 1_024), Triple(1, 25, 1_024), Triple(1, 1_000, 100))) {
            val film = filmWith(oldSound(sound, 400), all.joined().cut(size), pictures = shown, shown = shown, rate = rate)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0)
            assertEquals("$shown, $size", 400 * blockUs[sound]!!, output.seekMap!!.durationUs.toDouble(), 2_000.0)
            assertBlocks("$shown, $size", all, sound, output.sound(), from = 0)
            extractor.jump(film, output, 11_000_000)
            assertBlocks("$shown, $size, behind a jump", all, sound, output.sound(), from = 400 - output.sound().sampleCount)
        }
    }

    /**
     * Media3 reckons with them, and it threw such a stream away before. Some programs write nothing there, and some the count
     * of the bytes for that of the blocks.
     */
    @Test
    fun `nothing in an old sound's stream header can harm the film`() {
        val all = List(400, ::block)
        val sound = OldSound.ADPCM_MS
        val headers = mapOf(
            "scale 0" to oldSound(sound, 400, scale = 0),
            "rate 0" to oldSound(sound, 400, rate = 0),
            "no numbers" to oldSound(sound, 0, inPieces = true, scale = 0, rate = 0),
            "no length" to oldSound(sound, 0),
            "its bytes for a length" to oldSound(sound, 400 * 512),
            "pieces that are counted" to oldSound(sound, 200, inPieces = true, scale = 1_024),
            "more than fits" to oldSound(sound, -1, scale = -1, rate = 1),
        )
        val pieces = all.joined().cut(1_024)
        for ((name, header) in headers) {
            // Beside an MP3 it must not harm that one.
            val frames = List(200, ::mpegFrame)
            val film = filmWith(header, pieces, second = frames, secondSound = soundInPieces(200))
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0)
            // The sound of this film is longer than its picture.
            assertEquals(name, 400 * blockUs[sound]!!, output.seekMap!!.durationUs.toDouble(), 2_000.0)
            assertBlocks(name, all, sound, output.sound(), from = 0)
            assertEquals(name, 200, output.sound(2).sampleCount)
            extractor.jump(film, output, 4_000_000)
            val first = 400 - output.sound().sampleCount
            assertTrue("$name: $first", first in 150..201)
            assertBlocks(name, all, sound, output.sound(), from = first)
            assertEquals(name, output.firstPicture().second, output.firstPicture().first)
        }
    }

    /** Media3 names a place before the file for it, and waits for its first piece until all of the film has come. */
    @Test
    fun `a sound that is only in the header breaks no jump, and an old one stays out`() {
        val frames = List(200, ::mpegFrame)
        for (empty in listOf(oldSound(OldSound.WMA2, 400), soundInBytes(100_000), soundInPieces(200))) {
            val film = filmWith(empty, frames, second = frames, secondSound = soundInPieces(200), hasFirst = false, keyEvery = 10)
            val extractor = ours()
            val output = FakeExtractorOutput()
            extractor.init(output)
            extractor.readOn(film, from = 0)
            assertEquals(200, output.sound(2).sampleCount)
            for (timeUs in listOf(0L, 2_050_000L, 3_999_000L)) {
                extractor.jump(film, output, timeUs)
                val key = (timeUs / 400_000 * 10).toInt()
                assertEquals("at $timeUs", key to key, output.firstPicture())
                assertTrue("at $timeUs", output.sound(2).sampleCount in 1..200 - key + 1)
            }
        }
        val film = filmWith(oldSound(OldSound.WMA2, 400), frames, second = frames, secondSound = soundInPieces(200), hasFirst = false)
        val types = read(film).let { output -> (0..2).map { MimeTypes.getTrackType(output.format(it)!!.sampleMimeType) } }
        assertEquals(listOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_UNKNOWN, C.TRACK_TYPE_AUDIO), types)
    }

    /** They say how many bytes a second has, but not to the byte: after an hour that is seconds. */
    @Test
    fun `how long a block of WMA lasts the stream's header says better than its format, unless that is nonsense`() {
        val blocks = List(200, ::block)
        for (inPieces in listOf(false, true)) {
            for ((aSecond, lastsUs) in listOf(16_100 to 32_000.0, 15_900 to 32_000.0, 20_000 to 25_600.0)) {
                val sound = oldSound(OldSound.WMA2, 200, inPieces, oldWords(OldSound.WMA2, aSecond = aSecond))
                val times = read(filmWith(sound, blocks)).sound().sampleTimesUs
                assertEquals("$aSecond, in pieces $inPieces", lastsUs * 199, times.last().toDouble(), 200.0)
            }
        }
    }

    @Test
    fun `an old sound whose numbers make no sense stays out, as every one that nobody knows`() {
        for (block in listOf(0, 13)) {
            val film = filmWith(oldSound(OldSound.ADPCM_MS, 5, words = oldWords(OldSound.ADPCM_MS, block)), List(5, ::block))
            val output = read(film)
            assertNull("$block", output.trackOutputs[1])
            assertEquals("the film plays", 5, output.trackOutputs[0]!!.sampleCount)
        }
    }

    @Test
    fun `where each piece is a frame, and in a sound without frames, nothing changes`() {
        val frames = List(50, ::mpegFrame)
        val whole = read(filmWith(soundInPieces(length = 50), frames))
        assertFrames(frames, whole)
        for ((i, timeUs) in whole.sound().sampleTimesUs.withIndex()) {
            assertEquals(1e6 * 1_152 / 44_100 * i, timeUs.toDouble(), 100.0)
        }

        val pcm = List(5) { number -> ByteArray(640) { number.toByte() } }
        val film = filmWith(soundInBytes(length = 3_200, format = 1), pcm)
        val media3 = read(film, AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED))
        assertFrames(pcm, read(film))
        assertEquals(media3.sound().sampleTimesUs, read(film).sound().sampleTimesUs)
    }

    @Test
    fun `a sound that isn't what the file says comes as it lies there after some seconds`() {
        val pieces = List(200) { ByteArray(640) { 7 } }
        val film = filmWith(soundInBytes(length = 128_000), pieces)
        val extractor = ours()
        val output = FakeExtractorOutput()
        extractor.init(output)
        extractor.readOn(film, from = 0) { output.trackOutputs[1]?.let { it.sampleCount == 97 } == true }
        // The first 64 KB are looked through, 103 pieces.
        for (i in 0..<97) assertArrayEquals("piece $i", pieces.last(), output.sound().getSampleData(i))
        // Behind a jump nothing is lost.
        extractor.jump(film, output, 5_000_000)
        assertTrue("${output.sound().sampleCount}", output.sound().sampleCount in 74..76)
        for (i in 0..<output.sound().sampleCount) assertArrayEquals("$i", pieces.last(), output.sound().getSampleData(i))
    }

    @Test
    fun `a sound may begin with any time of nothing`() {
        val frames = List(50, ::mpegFrame)
        val output = read(filmWith(soundInBytes(length = 180_000), (ByteArray(160_000) + frames.joined()).cut(640)))
        assertFrames(frames, output)
        assertEquals("ten seconds of it", 1e7, output.sound().sampleTimesUs[0].toDouble(), 100_000.0)
    }

    @Test
    fun `a header that breaks off breaks nothing here`() {
        val counted = soundInBytes(length = 0)
        val old = oldSound(OldSound.WMA2, 0)
        val whole = list("hdrl", chunk("avih", ByteArray(56)), picture("DIV3"), counted, old).drop(12).toByteArray()
        assertEquals(listOf(0), oldPicturesIn(whole.copyOf()).keys.toList())
        assertEquals(listOf(1, 2), soundsIn(whole).keys.toList())
        assertEquals(listOf(2), oldSoundsIn(whole).keys.toList())
        val index = List(5) { "0${it % 2}wb".toByteArray() + ints(16, 4 + 100 * it, 92) }.joined() + ByteArray(16) { -1 }
        for (size in 0..index.size) readIndex(index.copyOf(size), size, moviAt = 0, indexAt = 0, soundsIn(whole), 0, KeyFrames())
        for (size in whole.indices) {
            oldPicturesIn(whole.copyOf(size))
            soundsIn(whole.copyOf(size))
            layerTwoIn(whole.copyOf(size))
            oldSoundsIn(whole.copyOf(size))
            giveLengths(whole.copyOf(size))
        }
        // Sizes that nobody has: beyond the end, and below zero.
        for (at in whole.indices.step(4)) {
            for (size in listOf(Int.MAX_VALUE, -1, Int.MIN_VALUE, 0, 1)) {
                val broken = whole.copyOf()
                ints(size).copyInto(broken, at, 0, minOf(4, broken.size - at))
                oldPicturesIn(broken)
                soundsIn(broken)
                layerTwoIn(broken)
                oldSoundsIn(broken)
                giveLengths(broken)
            }
        }
    }
}
