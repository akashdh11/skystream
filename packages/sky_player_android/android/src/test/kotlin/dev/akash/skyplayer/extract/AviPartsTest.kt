package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.extractor.DefaultExtractorInput
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.avi.AviExtractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.decode.OldSound
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Films of more than one part (OpenDML). Those here are small, and else like what ffmpeg and VirtualDub write. */
@RunWith(RobolectricTestRunner::class)
class AviPartsTest {
    private enum class Program { FFMPEG, VIRTUALDUB }

    /**
     * The [pieces] that lie beside each picture. [sampleSize] is 0 where the file counts them, and each is a frame. Else there are
     * [rate] by [scale] of such samples a second.
     */
    private class Sound(val format: ByteArray, val scale: Int, val rate: Int, val sampleSize: Int, val pieces: List<List<ByteArray>>) {
        fun lengthOf(pieces: List<ByteArray>) = if (sampleSize == 0) pieces.size else pieces.sumOf { it.size } / sampleSize
    }

    private class Piece(val stream: Int, val name: String, val bytes: ByteArray, val isKey: Boolean, var at: Long = 0)

    /** Each of the [indexes] by its place and its size. */
    private class Film(val bytes: ByteArray, val pieces: List<Piece>, val moviAt: Int, val indexes: List<Pair<Int, Int>>)

    private fun ints(vararg values: Int): ByteArray =
        ByteBuffer.allocate(4 * values.size).order(ByteOrder.LITTLE_ENDIAN).apply { values.forEach(::putInt) }.array()

    private fun long(value: Long) = ints(value.toInt(), (value shr 32).toInt())

    private fun chunk(name: String, body: ByteArray) = name.toByteArray() + ints(body.size) + body + ByteArray(body.size % 2)

    private fun list(name: String, vararg chunks: ByteArray) =
        chunk("LIST", name.toByteArray() + chunks.fold(byteArrayOf()) { all, next -> all + next })

    /** One of 128 kbit/s and 44.1 kHz. Each says its number. */
    private fun mpegFrame(number: Int) = ByteArray(if (number % 25 == 24) 417 else 418) { 1 }.also {
        val bits = if (number % 25 == 24) 0x90 else 0x92
        listOf(0xFF, 0xFB, bits, 0x44, number, number shr 8).map(Int::toByte).toByteArray().copyInto(it)
    }

    private fun format(number: Int, rate: Int, aSecond: Int, block: Int, bits: Int, vararg more: Byte) =
        ints(number or (2 shl 16), rate, aSecond, block or (bits shl 16)) + more

    /** As much as lies beside [pictures] of 40 ms, and the first of the sound lies half a second before its picture. */
    private fun ByteArray.beside(pictures: Int, aPicture: Int) =
        List(pictures) { listOf(copyOfRange(minOf(size, if (it == 0) 0 else (it + 12) * aPicture), minOf(size, (it + 13) * aPicture))) }

    private fun mp3InBytes(pictures: Int): Sound {
        val all = ByteArrayOutputStream().apply { repeat(pictures * 640 / 418) { write(mpegFrame(it)) } }.toByteArray()
        return Sound(format(0x55, 44_100, 16_000, 1, 0, 0, 0), 1, 16_000, 1, all.beside(pictures, 640))
    }

    /** Each frame lies beside the picture that it is heard with, or beside the one before. */
    private fun mp3InPieces(pictures: Int, isEarly: Boolean = false): Sound {
        fun before(picture: Int) = if (picture == 0) 0 else ((picture + if (isEarly) 1 else 0) * 40.0 / 1_152 * 44.1).toInt()
        val pieces = List(pictures) { (before(it)..<before(it + 1)).map(::mpegFrame) }
        return Sound(format(0x55, 44_100, 16_000, 1, 0, 0, 0), 1_152, 44_100, 0, pieces)
    }

    private fun pcm(pictures: Int): Sound {
        val all = ByteArray(pictures * 1_280) { (it / 4 * 31 shr it % 4 * 8).toByte() }
        return Sound(format(1, 8_000, 32_000, 4, 16), 1, 8_000, 4, all.beside(pictures, 1_280))
    }

    /** Of any bytes, for nothing in a block says where it begins. Its 500 samples last as long as a picture. */
    private fun adpcm(pictures: Int): Sound {
        val pieces = List(pictures) { i -> listOf(ByteArray(512) { at -> (31 * i + at).toByte() }) }
        return Sound(format(OldSound.ADPCM_MS.number, 12_500, 12_800, 512, 4, 4, 0, 1, 2, 3, 4), 512, 12_800, 512, pieces)
    }

    /**
     * [pictures] of 40 ms, each with a piece of every one of the [sounds] behind it. Another part begins at each of the [borders].
     * Every [keyEvery]th picture is a key frame, and each says its number and has so many bytes.
     *
     * ffmpeg writes the indexes of a part at its end, and VirtualDub all of them at the end of the file, for [block] pieces each.
     *
     * @param change of what a super index says, by the number of the stream.
     * @param firstOnly whether its header counts only what is in the first part. Then "dmlh" says [dmlh].
     */
    private fun film(
        pictures: Int,
        borders: List<Int>,
        sounds: List<Sound> = emptyList(),
        program: Program = Program.FFMPEG,
        keyEvery: Int = 100,
        pictureBytes: Int = 40,
        block: Int = 140,
        firstOnly: Boolean = false,
        dmlh: Int = pictures,
        hasIndex: Boolean = true,
        change: (stream: Int, superIndex: ByteArray) -> ByteArray? = { _, it -> it },
    ): Film {
        val ends = borders + pictures
        val parts = ends.mapIndexed { n, end ->
            ((if (n == 0) 0 else ends[n - 1])..<end).flatMap { i ->
                val said = ByteArray(pictureBytes).also { byteArrayOf(0, 0, 1, i.toByte(), (i shr 8).toByte()).copyInto(it) }
                listOf(Piece(0, "00dc", said, i % keyEvery == 0)) +
                    sounds.flatMapIndexed { s, sound -> sound.pieces[i].map { Piece(s + 1, "0${s + 1}wb", it, true) } }
            }
        }
        val streams = 0..sounds.size
        fun unitsOf(stream: Int, pieces: List<Piece>) =
            if (stream == 0) pieces.size else sounds[stream - 1].lengthOf(pieces.map { it.bytes })

        // Where each index lies, how long it is and what it counts. The header is as long before that is known.
        val entries = streams.associateWith { mutableListOf<Triple<Long, Int, Int>>() }
        fun header(): ByteArray {
            val counted = if (firstOnly) parts.first() else parts.flatten()
            fun stream(number: Int, kind: String, scale: Int, rate: Int, sample: Int, format: ByteArray): ByteArray {
                val length = unitsOf(number, counted.filter { it.stream == number })
                val all = entries.getValue(number)
                val superIndex = ints(4, all.size) + (if (number == 0) "00dc" else "0${number}wb").toByteArray() + ints(0, 0, 0) +
                    all.fold(byteArrayOf()) { bytes, (at, size, units) -> bytes + long(at) + ints(size, units) }
                val room = 24 + 16 * (2 * pictures / block + ends.size + 1)
                val said = change(number, superIndex)?.let { chunk("indx", it.copyOf(room)) } ?: chunk("JUNK", ByteArray(room))
                val words = kind.toByteArray() + ints(0, 0, 0, 0, scale, rate, 0, length, 20_000, -1, sample, 0, 0)
                return list("strl", chunk("strh", words), chunk("strf", format), said)
            }
            val picture = ints(40, 640, 352, 1 or (24 shl 16)) + "XVID".toByteArray() + ints(0, 0, 0, 0, 0)
            return list(
                "hdrl",
                chunk("avih", ints(40_000, 0, 0, if (hasIndex) 0x10 else 0, ends[0], 0, 1 + sounds.size, 0, 640, 352, 0, 0, 0, 0)),
                stream(0, "vids", 1, 25, 0, picture),
                *sounds.mapIndexed { s, it -> stream(s + 1, "auds", it.scale, it.rate, it.sampleSize, it.format) }.toTypedArray(),
                list("odml", chunk("dmlh", ints(dmlh))),
            )
        }

        val out = ByteArrayOutputStream()
        fun index(stream: Int, pieces: List<Piece>, base: Long) {
            val name = if (stream == 0) "00dc" else "0${stream}wb"
            val body = pieces.fold(ByteArrayOutputStream()) { bytes, it ->
                bytes.apply { write(ints((it.at + 8 - base).toInt(), it.bytes.size or if (it.isKey) 0 else Int.MIN_VALUE)) }
            }
            entries.getValue(stream) += Triple(out.size().toLong(), 32 + 8 * pieces.size, unitsOf(stream, pieces))
            val head = byteArrayOf(2, 0, 0, 1) + ints(pieces.size) + name.toByteArray() + long(base) + ints(0)
            out.write(chunk("ix0$stream", head + body.toByteArray()))
        }

        var moviAt = 0
        val sizes = mutableListOf<Pair<Int, Int>>()
        parts.forEachIndexed { n, pieces ->
            val riffAt = out.size()
            out.write("RIFF".toByteArray() + ints(0) + (if (n == 0) "AVI ".toByteArray() + header() else "AVIX".toByteArray()))
            val listAt = out.size()
            if (n == 0) moviAt = listAt
            out.write("LIST".toByteArray() + ints(0) + "movi".toByteArray())
            for (it in pieces) {
                it.at = out.size().toLong()
                out.write(chunk(it.name, it.bytes))
            }
            if (program == Program.FFMPEG) {
                for (stream in streams) index(stream, pieces.filter { it.stream == stream }, listAt + 8L)
            } else if (n == parts.size - 1) {
                for (stream in streams) {
                    for (some in parts.flatten().filter { it.stream == stream }.chunked(block)) index(stream, some, some[0].at + 8)
                }
            }
            sizes += listAt + 4 to out.size() - listAt - 8
            if (n == 0 && hasIndex) {
                val all = pieces.fold(ByteArrayOutputStream()) { bytes, it ->
                    bytes.apply { write(it.name.toByteArray() + ints(if (it.isKey) 16 else 0, (it.at - listAt - 8).toInt(), it.bytes.size)) }
                }
                out.write(chunk("idx1", all.toByteArray()))
                if (program == Program.VIRTUALDUB) out.write(list("INFO", chunk("ISFT", ByteArray(20) { 'x'.code.toByte() })))
            }
            sizes += riffAt + 4 to out.size() - riffAt - 8
        }
        val bytes = out.toByteArray()
        header().copyInto(bytes, 12)
        for ((at, size) in sizes) ints(size).copyInto(bytes, at)
        return Film(bytes, parts.flatten(), moviAt, entries.values.flatten().map { it.first.toInt() to it.second })
    }

    /** Reads a film as Media3's loader does. Each of [requests] is where the file is opened anew. */
    private inner class Reader(
        private val film: ByteArray,
        private val breaks: Boolean = false,
        private val isLong: Boolean = true,
        private val extractor: Extractor = SkyAviExtractor(AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED)),
    ) {
        val output = FakeExtractorOutput().also(extractor::init)
        val requests = mutableListOf<Long>()
        val picture get() = output.trackOutputs[0]!!
        fun sound(stream: Int = 1) = output.trackOutputs[stream]!!

        fun read(from: Long = 0, until: () -> Boolean = { false }): Reader = apply {
            val input = FakeExtractorInput.Builder().setData(film).setSimulatePartialReads(true).setSimulateIOErrors(breaks)
                .setSimulateUnknownLength(!isLong).build()
            input.setPosition(from.toInt())
            val seek = PositionHolder()
            while (!until()) {
                val result = try {
                    extractor.read(input, seek)
                } catch (_: FakeExtractorInput.SimulatedIOException) {
                    continue
                }
                if (result == Extractor.RESULT_END_OF_INPUT) return@apply
                if (result == Extractor.RESULT_SEEK) {
                    assertTrue("${seek.position} is behind the end", seek.position < film.size)
                    requests += seek.position
                    input.setPosition(seek.position.toInt())
                }
            }
        }

        fun open() = read { output.seekMap != null }

        fun jump(timeUs: Long, until: () -> Boolean = { false }): Reader = apply {
            val place = output.seekMap!!.getSeekPoints(timeUs).first.position
            output.clearTrackOutputs()
            requests.clear()
            requests += place
            extractor.seek(place, timeUs)
            read(place, until)
        }

        fun hasPicture() = picture.sampleCount > 0
    }

    private fun FakeTrackOutput.numberAt(i: Int) = getSampleData(i).let { (it[3].toInt() and 0xff) + 256 * (it[4].toInt() and 0xff) }

    private fun FakeTrackOutput.samples() = List(sampleCount) { Triple(sampleTimesUs[it], getSampleFlags(it), getSampleData(it).toList()) }

    private fun assertSame(name: String, expected: List<Triple<Long, Int, List<Byte>>>, came: FakeTrackOutput, offUs: Double = 200.0) {
        val samples = came.samples()
        assertEquals("$name: how many", expected.size, samples.size)
        for ((i, one) in expected.withIndex()) {
            assertEquals("$name, $i: its bytes", one.third, samples[i].third)
            assertEquals("$name, $i: its time", one.first.toDouble(), samples[i].first.toDouble(), offUs)
            assertEquals("$name, $i: whether it is a key frame", one.second, samples[i].second)
        }
    }

    private val kinds = mapOf("MP3 by its bytes" to ::mp3InBytes, "MP3 in pieces" to { n: Int -> mp3InPieces(n) }, "PCM" to ::pcm, "ADPCM" to ::adpcm)

    private val programs = Program.entries

    /** The borders: at a key frame, and in the middle between two. Of VirtualDub's indexes one is of the first part and the second. */
    private val borders = listOf(300, 550)

    @Test
    fun `a film in parts plays as if it were one, over a connection that breaks too`() {
        for ((name, sound) in kinds) for (program in programs) {
            val sounds = listOf(sound(700))
            val whole = Reader(film(700, emptyList(), sounds).bytes).read()
            for (breaks in listOf(false, true)) {
                val parts = Reader(film(700, borders, sounds, program).bytes, breaks).read()
                assertEquals(700, parts.picture.sampleCount)
                assertSame("$name of $program, the picture", whole.picture.samples(), parts.picture)
                assertSame("$name of $program, the sound", whole.sound().samples(), parts.sound())
                assertEquals(28_000_000L, parts.output.seekMap!!.durationUs)
                assertTrue(parts.output.seekMap!!.isSeekable)
            }
        }
    }

    /** Each by a new player, and all by one after the other, which knows more and more. */
    @Test
    fun `every place in it can be sought`() {
        for ((name, sound) in kinds) for (program in programs) {
            val sounds = listOf(sound(700))
            val film = film(700, borders, sounds, program).bytes
            val whole = Reader(film(700, emptyList(), sounds).bytes).read()
            val pictures = whole.picture.samples()
            val heard = whole.sound().samples()
            val one = Reader(film).open()
            for (timeUs in (0L..27_900_000L step 730_000L).toList() + listOf(12_000_000L, 22_000_000L, 24_000_000L, 1_000_000L)) {
                for (reader in listOf(one, Reader(film).open())) {
                    reader.jump(timeUs)
                    val what = "$name of $program at $timeUs"
                    val first = reader.picture.numberAt(0)
                    // The key frame before it, or one more where half a second of the sound lies before that.
                    val leastUs = timeUs - if (sounds[0].pieces[0][0].size > 5_000) 4_600_000 else 3_999_999
                    assertTrue("$what: $first", first % 100 == 0 && first * 40_000L in leastUs..timeUs)
                    assertSame("$what, the picture", pictures.drop(first), reader.picture)
                    val came = reader.sound()
                    val fromUs = came.sampleTimesUs.first()
                    assertTrue("$what: the sound begins at $fromUs", first == 0 || fromUs <= timeUs + 150_000)
                    // Media3 takes the counted piece in front of a jump for the one behind it. That is a frame.
                    val offUs = if (first < 300 && name == "MP3 in pieces") 27_000.0 else 200.0
                    assertSame("$what, the sound", heard.takeLast(came.sampleCount), came, offUs)
                }
            }
        }
    }

    /** So it is in ffmpeg's. For a hundredth of a second of sound nobody reads the four seconds before. */
    @Test
    fun `a jump to a key frame begins there, though a bit of its sound lies before it`() {
        for (program in programs) {
            val reader = Reader(film(700, borders, listOf(mp3InPieces(700, isEarly = true)), program).bytes).open()
            for (picture in listOf(200, 300, 500, 600)) {
                assertEquals("$program", picture, reader.jump(picture * 40_000L).picture.numberAt(0))
            }
        }
    }

    @Test
    fun `a jump over a connection that breaks ends at the same place`() {
        for (program in programs) {
            val film = film(700, borders, listOf(mp3InBytes(700)), program).bytes
            for (timeUs in listOf(9_000_000L, 13_000_000L, 23_000_000L, 27_000_000L)) {
                val expected = Reader(film).open().jump(timeUs)
                val came = Reader(film, breaks = true).open().jump(timeUs)
                assertSame("the picture", expected.picture.samples(), came.picture)
                assertSame("the sound", expected.sound().samples(), came.sound())
            }
        }
    }

    /** Each of its parts is far longer than what is skipped without a request, and so is what lies between two indexes. */
    @Test
    fun `it opens the file as rarely as it can`() {
        fun long(borders: List<Int>, program: Program) = film(700, borders, listOf(mp3InBytes(700)), program, pictureBytes = 3_000)
        for (program in programs) {
            // A film of one part goes to its index and back, as with Media3 alone. One of these may have a super index as well.
            val one = long(emptyList(), program).bytes
            val media3 = Reader(one, extractor = AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED)).read().requests
            assertEquals(2, media3.size)
            assertEquals(media3, Reader(one).read().requests)

            val parts = long(borders, program)
            val reader = Reader(parts.bytes).open()
            assertEquals("before it begins, $program", 1, reader.requests.size)
            reader.read(from = parts.moviAt.toLong())
            assertEquals("$program", 700, reader.picture.sampleCount)
            // For each border one to the index of what comes, and one back. VirtualDub's are all at one place, and read by the second.
            assertEquals("over two borders, $program: ${reader.requests}", if (program == Program.FFMPEG) 5 else 3, reader.requests.size)

            val jumping = Reader(parts.bytes).open()
            for ((timeUs, first) in listOf(26_000_000L to 2, 27_000_000L to 1, 1_000_000L to 1)) {
                jumping.jump(timeUs) { jumping.output.trackOutputs[0]!!.sampleCount > 0 }
                assertEquals("to $timeUs, $program: ${jumping.requests}", first, jumping.requests.size)
            }
        }
    }

    @Test
    fun `without a super index that makes sense all of it plays, and what is in its first part can be sought`() {
        val sounds = listOf(mp3InBytes(700))
        val whole = Reader(film(700, emptyList(), sounds).bytes).read()
        val broken = mapOf<String, (Int, ByteArray) -> ByteArray?>(
            "none" to { _, _ -> null },
            "of another kind" to { _, it -> it.also { all -> all[3] = 1 } },
            "without an entry" to { _, it -> it.also { all -> ints(0).copyInto(all, 4) } },
            "with more entries than there is room for" to { _, it -> it.also { all -> ints(Int.MAX_VALUE).copyInto(all, 4) } },
            "that counts something else" to { _, it -> it.also { all -> if (all.size >= 40) ints(900_000).copyInto(all, 36) } },
            "of zeros" to { _, it -> ByteArray(it.size) },
        )
        for ((name, change) in broken) for (program in programs) {
            val film = film(700, borders, sounds, program, change = change).bytes
            val reader = Reader(film).read()
            assertEquals("$name, $program", List(700) { it }, List(reader.picture.sampleCount) { reader.picture.numberAt(it) })
            assertSame("$name, $program, the sound", whole.sound().samples(), reader.sound())
            assertEquals(28_000_000L, reader.output.seekMap!!.durationUs)
            for (timeUs in listOf(9_000_000L, 20_000_000L)) {
                reader.jump(timeUs)
                assertEquals("$name, $program", 200, reader.picture.numberAt(0))
                assertEquals(500, reader.picture.sampleCount)
                assertEquals(8_000_000.0, reader.picture.sampleTimesUs[0].toDouble(), 2.0)
                assertSame("$name, $program, the sound", whole.sound().samples().takeLast(reader.sound().sampleCount), reader.sound())
            }
        }
    }

    /** One index of the picture or of the sound. A jump goes back as far as it has to then, and finds the right picture. */
    @Test
    fun `a broken index of one stretch makes nothing fail`() {
        val sounds = listOf(mp3InBytes(700))
        val whole = Reader(film(700, emptyList(), sounds).bytes).read()
        val damages = mapOf<String, (ByteArray, Int, Int) -> Unit>(
            "zeros" to { film, at, size -> film.fill(0, at, at + size) },
            "another kind" to { film, at, _ -> film[at + 11] = 0 },
            "no pieces" to { film, at, _ -> ints(0).copyInto(film, at + 12) },
            "a count that is too large" to { film, at, _ -> ints(-1).copyInto(film, at + 12) },
            "a base behind the end" to { film, at, _ -> long(1L shl 40).copyInto(film, at + 20) },
            "a base before the start" to { film, at, _ -> long(-5).copyInto(film, at + 20) },
            "places that are a bit off" to { film, at, _ -> film[at + 20] = (film[at + 20] + 6).toByte() },
        )
        for (program in programs) for ((name, damage) in damages) {
            val sane = film(700, borders, sounds, program)
            for (n in sane.indexes.indices) {
                val film = sane.bytes.copyOf()
                sane.indexes[n].let { (at, size) -> damage(film, at, size) }
                val what = "$name, index $n of $program"
                val straight = Reader(film).read()
                assertEquals(what, List(700) { it }, List(straight.picture.sampleCount) { straight.picture.numberAt(it) })
                assertSame("$what, the sound", whole.sound().samples(), straight.sound())
                for (timeUs in listOf(13_000_000L, 23_000_000L, 27_000_000L)) {
                    val reader = Reader(film).open().jump(timeUs)
                    val first = reader.picture.numberAt(0)
                    assertTrue("$what at $timeUs: $first", first * 40_000L <= timeUs)
                    assertEquals(what, first * 40_000L, reader.picture.sampleTimesUs[0])
                    assertEquals(what, 700 - first, reader.picture.sampleCount)
                    // Where nothing tells how much of the sound came before, it goes by its picture: here half a second off.
                    val heard = whole.sound().samples().takeLast(reader.sound().sampleCount)
                    assertEquals(what, heard.map { it.third }, reader.sound().samples().map { it.third })
                    val off = reader.sound().sampleTimesUs[0] - heard[0].first
                    assertTrue("$what at $timeUs: the sound is $off us off", abs(off) < 600_000)
                }
            }
        }
    }

    @Test
    fun `what is missing at its end, or is no part, ends it, and is no error`() {
        val sounds = listOf(mp3InBytes(700))
        for (program in programs) {
            val sane = film(700, borders, sounds, program)
            val last = sane.pieces.last { it.stream == 0 && it.at < sane.bytes.size * 0.9 }
            for (cut in listOf(0, 3, 9, 30)) {
                val film = sane.bytes.copyOf(last.at.toInt() + cut)
                val reader = Reader(film).read()
                val count = reader.picture.sampleCount
                assertEquals("$program", List(count) { it }, List(count) { reader.picture.numberAt(it) })
                assertEquals("$program", last.bytes.let { (it[3].toInt() and 0xff) + 256 * it[4] }, count)
                for (timeUs in listOf(9_000_000L, 13_000_000L, 27_000_000L)) {
                    val first = Reader(film).open().jump(timeUs).picture
                    assertTrue("$program at $timeUs", first.sampleCount > 0 && first.sampleTimesUs[0] == first.numberAt(0) * 40_000L)
                }
            }
        }
        val one = film(300, emptyList(), listOf(mp3InBytes(300))).bytes
        val expected = Reader(one).read()
        val part = "RIFF".toByteArray() + ints(9_000) + "AVIXLIST".toByteArray() + ints(8_000) + "movi".toByteArray()
        for ((name, more) in mapOf(
            "zeros" to ByteArray(3_000),
            "a tag" to "TAG".toByteArray() + ByteArray(125) { 'a'.code.toByte() },
            "a part without a list" to "RIFF".toByteArray() + ints(-1) + "AVIX".toByteArray() + ByteArray(40),
            "a part of noise" to part + ByteArray(8_000) { (it * 7).toByte() },
            "a piece without an end" to part + "00dc".toByteArray() + ints(-1, 5, 5),
        )) {
            val reader = Reader(one + more).read()
            assertSame(name, expected.picture.samples(), reader.picture)
            assertSame(name, expected.sound().samples(), reader.sound())
            assertEquals(name, expected.output.seekMap!!.durationUs, reader.output.seekMap!!.durationUs)
        }
    }

    /** ffmpeg writes no "idx1" where nobody can go back in what it writes to, and some programs leave it out. */
    @Test
    fun `without an index of the first part it plays through, and the next parts have key frames`() {
        val sounds = listOf(mp3InPieces(700))
        val whole = Reader(film(700, emptyList(), sounds).bytes).read()
        for (program in programs) {
            val reader = Reader(film(700, borders, sounds, program, hasIndex = false).bytes).read()
            assertFalse(reader.output.seekMap!!.isSeekable)
            assertEquals(28_000_000L, reader.output.seekMap!!.durationUs)
            assertEquals(whole.picture.sampleTimesUs, reader.picture.sampleTimesUs)
            val keys = reader.picture.samples().withIndex().filter { it.value.second == C.BUFFER_FLAG_KEY_FRAME }.map { it.index }
            assertEquals("$program", listOf(0, 300, 400, 500, 600), keys)
            assertSame("$program", whole.sound().samples(), reader.sound())
        }
    }

    /** Then no request may go anywhere, for there might be nothing. */
    @Test
    fun `a file of unknown length plays through all of its parts`() {
        for (program in programs) {
            val film = film(700, borders, listOf(mp3InBytes(700)), program, pictureBytes = 3_000)
            val reader = Reader(film.bytes, isLong = false).open()
            reader.requests.clear()
            reader.read(from = film.moviAt.toLong())
            assertEquals(List(700) { it }, List(reader.picture.sampleCount) { reader.picture.numberAt(it) })
            assertEquals(emptyList<Long>(), reader.requests)
        }
    }

    /** No list ends behind two gigabytes for Media3. Whoever wrote this one never came back to say where it ends. */
    @Test
    fun `a recording that was broken off goes on behind two gigabytes`() {
        val whole = film(100, emptyList(), listOf(mp3InPieces(100)))
        val end = whole.pieces.last().let { it.at + 8 + it.bytes.size + it.bytes.size % 2 }.toInt()
        val first = whole.bytes.copyOf(end).also { for (at in listOf(4, whole.moviAt + 4)) ints(0).copyInto(it, at) }
        val gap = 1_200_000_000
        val junk = "JUNK".toByteArray() + ints(gap)
        // What there is of the file, by its place. All else is zeros.
        val parts = listOf(
            0L to first + junk,
            end + 8L + gap to junk,
            end + 16L + 2L * gap to first.copyOfRange(whole.moviAt + 12, end),
        )
        val length = parts.last().run { this.first + second.size }

        val extractor = SkyAviExtractor(AviExtractor(0, SubtitleParser.Factory.UNSUPPORTED))
        val output = FakeExtractorOutput().also(extractor::init)
        val seek = PositionHolder()
        fun inputAt(place: Long): ExtractorInput {
            var at = place
            val reader = DataReader { buffer, offset, count ->
                val part = parts.firstOrNull { (from, bytes) -> at in from..<from + bytes.size }
                val size = minOf(count, part?.run { (this.first + second.size - at).toInt() } ?: count)
                if (part == null) buffer.fill(0, offset, offset + size)
                part?.run { second.copyInto(buffer, offset, (at - this.first).toInt(), (at - this.first).toInt() + size) }
                size.also { at += it }
            }
            return DefaultExtractorInput(reader, place, length)
        }
        var input = inputAt(0)
        while (input.position < length) {
            when (extractor.read(input, seek)) {
                Extractor.RESULT_END_OF_INPUT -> break
                Extractor.RESULT_SEEK -> input = inputAt(seek.position)
            }
        }
        assertFalse(output.seekMap!!.isSeekable)
        val picture = output.trackOutputs[0]!!
        assertEquals(List(200) { it % 100 }, List(picture.sampleCount) { picture.numberAt(it) })
        assertEquals(199 * 40_000.0, picture.sampleTimesUs.last().toDouble(), 200.0)
        val sound = output.trackOutputs[1]!!
        val frames = whole.pieces.count { it.stream == 1 }
        assertEquals(2 * frames, sound.sampleCount)
        assertEquals((2 * frames - 1) * 1_152 / 0.0441, sound.sampleTimesUs.last().toDouble(), 200.0)
    }

    /** ffmpeg counts the frames of an MP3 as pictures in "dmlh". So that says something only where nothing else does. */
    @Test
    fun `its length is that of all its parts, whoever says it`() {
        fun lengthOf(film: Film) = Reader(film.bytes).open().output.seekMap!!.durationUs
        for (program in programs) {
            assertEquals(28_000_000L, lengthOf(film(700, borders, program = program, dmlh = 5_000)))
            fun ofFirst(dmlh: Int, hasSuper: Boolean) = lengthOf(
                film(700, borders, program = program, firstOnly = true, dmlh = dmlh) { _, it -> it.takeIf { hasSuper } },
            )
            assertEquals("by the super index", 28_000_000L, ofFirst(dmlh = 0, hasSuper = true))
            assertEquals("by dmlh", 28_000_000L, ofFirst(dmlh = 700, hasSuper = false))
            assertEquals("nobody says more than the first part's", 12_000_000L, ofFirst(dmlh = 0, hasSuper = false))
        }
    }

    /** Files of that size are too large for a test, and four bytes too few for their places. */
    @Test
    fun `places behind four gigabytes are right`() {
        val far = 5L shl 32
        val superIndex = ints(4, 2) + "00dc".toByteArray() + ints(0, 0, 0) +
            long(4_000) + ints(56, 100) + long(far) + ints(56, 100)
        val index = superIndexIn(ByteArray(3) + superIndex, 3, 3 + superIndex.size)!!
        assertEquals(listOf(4_000L, far), index.places.toList())
        assertEquals(listOf(0L, 100L, 200L), index.before.toList())
        assertNull(superIndexIn(superIndex, 0, superIndex.size - 1))

        // The first is one of more than two gigabytes behind the base, and the last is no key frame.
        val base = far - (3L shl 30)
        fun ix(name: String, vararg entries: Pair<Long, Int>) = chunk(
            name,
            byteArrayOf(2, 0, 0, 1) + ints(entries.size) + "00dc".toByteArray() + long(base) + ints(0) +
                entries.fold(byteArrayOf()) { all, (place, size) -> all + ints((place + 8 - base).toInt(), size) },
        )
        val sound = SuperIndex(longArrayOf(4_100, far + 100), longArrayOf(56, 48), longArrayOf(0, 1_000, 3_000))
        val sounds = mapOf(1 to PartedSound(sound, 250.0, countsPieces = false))
        val stops = Stops(0, index, 40_000.0, sounds, from = 9_000, firstPictures = 100, length = far * 2)
        val unread = (stops.goalOf(7_999_999) as Goal.Unread).indexes
        assertEquals(listOf(far, far + 100), unread.all.map { it.place })
        unread.all[0].bytes = ix("ix00", far - 900 to 50, far - 500 to 50, far - 100 to (50 or Int.MIN_VALUE)).copyOf(56)
        unread.all[1].bytes = ix("ix01", far - 800 to 1_300, far - 400 to 700)
        stops.take(unread)
        val stop = (stops.goalOf(7_999_999) as Goal.At).stop
        assertEquals(listOf(far - 900, 100L, 4_000_000L), listOf(stop.place, stop.picture, stop.timeUs))
        assertEquals(mapOf(1 to 1_000L), stop.before)
        assertTrue(stops.isKeyFrame(far - 900) && !stops.isKeyFrame(far - 100))
        assertEquals(Goal.First, stops.goalOf(3_999_998))
    }

    /** Media3 divides by both. */
    @Test
    fun `a stream without a rate doesn't make a film fail`() {
        val sound = mp3InPieces(700)
        for ((scale, rate) in listOf(0 to 0, 1 to 0, 0 to 25)) {
            val film = film(700, emptyList(), listOf(Sound(sound.format, scale, rate, 0, sound.pieces))).bytes
            // The picture's, too.
            val at = String(film, Charsets.ISO_8859_1).indexOf("vids") + 20
            ints(scale, rate).copyInto(film, at)
            val reader = Reader(film).read()
            assertEquals(List(700) { it * 40_000L }, reader.picture.sampleTimesUs)
            assertEquals(28_000_000L, reader.output.seekMap!!.durationUs)
            reader.jump(21_000_000)
            assertEquals(500, reader.picture.numberAt(0))
        }
    }
}
