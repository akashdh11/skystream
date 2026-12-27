package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaLibraryInfo
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.mkv.MatroskaExtractor
import androidx.media3.extractor.mkv.SkyMatroskaExtractor
import androidx.media3.extractor.text.DefaultSubtitleParserFactory
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorInput.SimulatedIOException
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** An extractor that jumps this often is going round in circles. */
private const val MANY_JUMPS = 20
private const val IN_CIRCLES = "goes round in circles"
private const val SECOND_US = 1_000_000L

private const val NO_RATE = Format.NO_VALUE.toFloat()

@RunWith(RobolectricTestRunner::class)
class SkyMatroskaExtractorTest {
    private val subtitles = DefaultSubtitleParserFactory()

    private fun media3s() = MatroskaExtractor(subtitles)

    /** How a film without an index comes out: Media3's own, told not to go and look for one. */
    private fun withoutIndex() =
        MatroskaExtractor(subtitles, MatroskaExtractor.FLAG_DISABLE_SEEK_FOR_CUES)

    private fun ours(flags: Int = 0) = SkyMatroskaExtractor(subtitles, flags)

    private val twoSeekHeads = filmWithTwoSeekHeads()

    /** The same film with its index named in front, which Media3 can read. */
    private val oneSeekHead = MatroskaFile(
        seekHead("front", CUES at "cues"),
        info(),
        tracks(),
        *film(),
        cues(),
    )

    /** What the first cluster holds begins here. */
    private val MatroskaFile.start get() = this["cluster0"] + PART_HEADER

    /** What came out of a file, and the places the extractor asked for on the way. */
    private class Reading(val input: FakeExtractorInput, val output: FakeExtractorOutput) {
        val jumps = mutableListOf<Long>()

        /** Where it stood each time it asked. */
        val stops = mutableListOf<Long>()

        /** What stopped it before the file's end. */
        var failure: String? = null

        val seekMap get() = output.seekMap
        private val tracks get() = List(output.numberOfTracks) { output.trackOutputs.valueAt(it) }
        val formats get() = tracks.map { it.lastFormat }
        val samples
            get() = tracks.map { track ->
                List(track.sampleCount) {
                    val bytes = track.getSampleData(it).toList()
                    Triple(track.getSampleTimeUs(it), track.getSampleFlags(it), bytes)
                }
            }
    }

    /** The fake takes a format once. Media3's own says it twice where the index is in front. */
    private fun outputOf(extractor: Extractor) = if (extractor is MatroskaExtractor) {
        FakeExtractorOutput { _, type -> FakeTrackOutput(type, true) }
    } else {
        FakeExtractorOutput()
    }

    /**
     * Reads a file to its end as Media3's loader does: with a new connection for each jump, and on
     * at the old place where the new one can't be opened. [refuses] says so of the nth jump.
     */
    private fun read(
        extractor: Extractor,
        bytes: ByteArray,
        input: FakeExtractorInput.Builder = FakeExtractorInput.Builder(),
        refuses: (jump: Int) -> Boolean = { false },
    ) = Reading(input.setData(bytes).build(), outputOf(extractor)).also {
        extractor.init(it.output)
        readOn(extractor, it, refuses)
    }

    private fun readOn(
        extractor: Extractor,
        reading: Reading,
        refuses: (jump: Int) -> Boolean = { false },
    ) {
        val next = PositionHolder()
        while (true) {
            val result = try {
                extractor.read(reading.input, next)
            } catch (broken: SimulatedIOException) {
                continue
            } catch (e: Exception) {
                reading.failure = e.toString()
                return
            }
            if (result == Extractor.RESULT_END_OF_INPUT) return
            if (result == Extractor.RESULT_CONTINUE) continue
            reading.stops += reading.input.position
            reading.jumps += next.position
            if (reading.jumps.size == MANY_JUMPS) {
                // Media3's own does so in one case. Ours never may.
                assertTrue("in circles: ${reading.jumps}", extractor is MatroskaExtractor)
                reading.failure = IN_CIRCLES
                return
            }
            // The fake doesn't take a place outside the file.
            if (!refuses(reading.jumps.size)) reading.input.setPosition(next.position.toInt())
        }
    }

    /** That a file is read without its index, and that everything else of it is there. */
    private fun assertPlainFilm(what: String, bytes: ByteArray, reading: Reading) {
        val media3 = read(withoutIndex(), bytes)
        assertTrue(what, reading.seekMap is ReadIndex)
        assertEquals(what, media3.seekMap.durationUs, reading.seekMap.durationUs)
        assertEquals(what, media3.formats, reading.formats)
        assertEquals(what, media3.samples, reading.samples)
        assertEquals(what, media3.failure, reading.failure)
        assertTrue(what, reading.output.tracksEnded)
    }

    @Test
    fun `Media3 can't seek where only a second SeekHead names the index`() {
        val reading = read(media3s(), twoSeekHeads.bytes)
        assertFalse(reading.seekMap.isSeekable)
        assertEquals(emptyList<Long>(), reading.jumps)
    }

    @Test
    fun `ours can, and reads the film as if the index were named in front`() {
        val reading = read(ours(), twoSeekHeads.bytes)
        assertTrue(reading.seekMap.isOfTheFilm)

        val named = read(media3s(), oneSeekHead.bytes)
        assertEquals(FILM_US, reading.seekMap.durationUs)
        for (timeUs in 0..FILM_US step 500_000) {
            assertEquals(named.seekMap.getSeekPoints(timeUs), reading.seekMap.getSeekPoints(timeUs))
        }
        assertEquals(named.formats, reading.formats)
        assertEquals(named.samples, reading.samples)
        assertTrue(reading.output.tracksEnded)
        assertNull(reading.failure)
    }

    @Test
    fun `it takes one trip, from the first cluster and back`() {
        val file = twoSeekHeads
        val reading = read(ours(), file.bytes)
        assertEquals(listOf(file["second"], file["cues"], file.start), reading.jumps)
    }

    @Test
    fun `on the way it reads the SeekHead and the index, and nothing behind them`() {
        fun attachments(name: String) = Part(name) { element(0x1941A469, ByteArray(5000)) }
        val file = MatroskaFile(
            seekHead("front", SEEK_HEAD at "second"),
            info(),
            tracks(),
            *film(),
            seekHead("second", CUES at "cues"),
            attachments("fonts"),
            cues(),
            attachments("covers"),
        )
        val reading = read(ours(), file.bytes)
        assertEquals(listOf(file["second"], file["cues"], file.start), reading.jumps)
        assertEquals(listOf(file.start, file["fonts"], file["covers"]), reading.stops)
    }

    @Test
    fun `a trip in small bites, and with a connection that breaks at each, ends the same`() {
        for (file in listOf(twoSeekHeads, oneSeekHead)) {
            val whole = read(ours(), file.bytes)
            assertTrue(whole.seekMap.isOfTheFilm)
            for (breaks in listOf(false, true)) {
                val input = FakeExtractorInput.Builder()
                    .setSimulatePartialReads(true)
                    .setSimulateIOErrors(breaks)
                val reading = read(ours(), file.bytes, input)
                assertTrue(reading.seekMap.isOfTheFilm)
                assertEquals(whole.jumps, reading.jumps)
                assertEquals(whole.formats, reading.formats)
                assertEquals(whole.samples, reading.samples)
            }
        }
    }

    @Test
    fun `after the trip a seek finds its place`() {
        val extractor = ours()
        val reading = read(extractor, twoSeekHeads.bytes)
        val point = reading.seekMap.getSeekPoints(CLUSTER_MS * 1500).first
        assertEquals(CLUSTER_MS * 1000, point.timeUs)
        assertEquals(twoSeekHeads["cluster1"], point.position)

        val before = reading.samples.first().size
        extractor.seek(point.position, point.timeUs)
        reading.input.setPosition(point.position.toInt())
        readOn(extractor, reading)
        val pictures = reading.samples.first().drop(before).map { it.first }
        assertEquals(listOf(2_000_000L, 3_000_000L, 4_000_000L, 5_000_000L), pictures)
        assertEquals("no second trip", 3, reading.jumps.size)
    }

    @Test
    fun `a seek before the way back is made goes where it wants to`() {
        val extractor = ours()
        val input = FakeExtractorInput.Builder().setData(twoSeekHeads.bytes).build()
        val reading = Reading(input, FakeExtractorOutput())
        extractor.init(reading.output)
        val next = PositionHolder()
        for (place in listOf("second", "cues")) {
            while (extractor.read(input, next) != Extractor.RESULT_SEEK) continue
            assertEquals(twoSeekHeads[place], next.position)
            input.setPosition(next.position.toInt())
        }
        assertEquals(Extractor.RESULT_SEEK, extractor.read(input, next))
        // The index is out, and the player goes to where the film was left the last time.
        val point = reading.seekMap.getSeekPoints(CLUSTER_MS * 1000).first
        extractor.seek(point.position, point.timeUs)
        input.setPosition(point.position.toInt())
        readOn(extractor, reading)
        assertEquals(emptyList<Long>(), reading.jumps)
        val pictures = reading.samples.first().map { it.first }
        assertEquals(listOf(2_000_000L, 3_000_000L, 4_000_000L, 5_000_000L), pictures)
    }

    @Test
    fun `a trip that a seek cuts short is made anew, and its breaks are counted anew`() {
        val file = twoSeekHeads
        val breaking = FakeExtractorInput.Builder().setData(file.bytes).setSimulateIOErrors(true)
        val extractor = ours()
        val output = FakeExtractorOutput()
        extractor.init(output)
        val input = breaking.build()
        val next = PositionHolder()
        // The fake breaks twice at one place: when it is looked at, and when it is read.
        var breaks = 0
        while (breaks < 2) {
            val result = try {
                extractor.read(input, next)
            } catch (broken: SimulatedIOException) {
                if (input.position == file["second"]) breaks++
                continue
            }
            assertNotEquals("it has read on", Extractor.RESULT_END_OF_INPUT, result)
            if (result == Extractor.RESULT_SEEK) input.setPosition(next.position.toInt())
        }
        extractor.seek(0, 0)
        val reading = Reading(breaking.build(), output)
        readOn(extractor, reading)
        assertEquals(listOf(file["second"], file["cues"], file.start), reading.jumps)
        assertTrue(reading.seekMap.isOfTheFilm)
        assertEquals(read(media3s(), file.bytes).samples, reading.samples)
    }

    @Test
    fun `an index named where there is none is looked for once`() {
        val runsOn = Part("runs on") { element(CUES, cuePoint(0, it), cluster(1).write(it)) }
        val parts = arrayOf(info(), tracks(), *film(), cues(), runsOn)
        for (place in listOf("cluster1", "runs on")) {
            val file = MatroskaFile(seekHead("front", CUES at place), *parts)
            // Media3 comes to a cluster there, and goes to look for the index: there again.
            assertEquals(place, IN_CIRCLES, read(media3s(), file.bytes).failure)

            val reading = read(ours(), file.bytes)
            assertEquals(place, listOf(file[place], file.start), reading.jumps)
            assertPlainFilm(place, file.bytes, reading)
        }
    }

    @Test
    fun `tracks named where there are none end in an error`() {
        for (place in listOf("front", "cluster1")) {
            val file = MatroskaFile(seekHead("front", TRACKS at place), info(), *film())
            assertEquals(place, IN_CIRCLES, read(media3s(), file.bytes).failure)

            val reading = read(ours(), file.bytes)
            assertEquals(place, List(3) { file[place] }, reading.jumps)
            assertTrue("$place: ${reading.failure}", "No Tracks" in reading.failure.orEmpty())
        }
    }

    @Test
    fun `a film that the loader begins anew may go to its tracks again`() {
        val file = MatroskaFile(seekHead("front", TRACKS at "tracks"), info(), *film(), tracks())
        val whole = read(ours(), file.bytes)
        val extractor = ours()
        val reading = Reading(FakeExtractorInput.Builder().setData(file.bytes).build(), outputOf(extractor))
        extractor.init(reading.output)
        val next = PositionHolder()
        repeat(5) {
            while (extractor.read(reading.input, next) != Extractor.RESULT_SEEK) Unit
            assertEquals(file["tracks"], next.position)
            // The connection breaks there. Without a length the loader starts from the beginning.
            extractor.seek(0, 0)
            reading.input.setPosition(0)
        }
        readOn(extractor, reading)
        assertNull(reading.failure)
        assertEquals(whole.formats, reading.formats)
        assertEquals(whole.samples, reading.samples)
    }

    @Test
    fun `where nothing lies at the place named for the index, the film plays without one`() {
        val file = MatroskaFile(
            seekHead("front", CUES at "zeros"),
            info(),
            tracks(),
            *film(),
            raw("zeros", 0, 0, 0, 0, 0, 0, 0, 0),
            cues(),
        )
        val failure = read(media3s(), file.bytes).failure
        assertTrue("Media3's own ends there: $failure", "No valid varint" in failure.orEmpty())

        val reading = read(ours(), file.bytes)
        assertEquals(listOf(file["zeros"], file.start), reading.jumps)
        assertPlainFilm("zeros", file.bytes, reading)
    }

    @Test
    fun `a film that Media3 reads right is read the same way`() {
        /** A film whose SeekHead names a place in front of the index, where [other] lies. */
        fun nameTooEarly(other: Part) = MatroskaFile(
            seekHead("front", CUES at other.name),
            info(),
            tracks(),
            *film(),
            other,
            cues(),
        )
        val files = mapOf(
            "the index named in front" to oneSeekHead,
            "an empty element in front of it" to
                nameTooEarly(Part("other") { element(0xEC, ByteArray(300)) }),
            "a SeekHead in front of it" to nameTooEarly(seekHead("other", INFO at "info")),
            "the index named by both" to MatroskaFile(
                seekHead("front", CUES at "cues", SEEK_HEAD at "second"),
                info(),
                tracks(),
                *film(),
                cues(),
                seekHead("second", CUES at "cues"),
            ),
            "both SeekHeads in front" to MatroskaFile(
                seekHead("front", SEEK_HEAD at "second"),
                seekHead("second", CUES at "cues"),
                info(),
                tracks(),
                *film(),
                cues(),
            ),
            "both SeekHeads in front, and no index" to MatroskaFile(
                seekHead("front", SEEK_HEAD at "second"),
                seekHead("second", INFO at "info"),
                info(),
                tracks(),
                *film(),
            ),
            "the index in front of the pictures" to MatroskaFile(
                seekHead("front", SEEK_HEAD at "second"),
                info(),
                tracks(),
                cues(),
                *film(),
                seekHead("second", CUES at "cues"),
            ),
            "the tracks at the end, and nobody says so" to MatroskaFile(
                seekHead("front", SEEK_HEAD at "second"),
                info(),
                *film(),
                tracks(),
                cues(),
                seekHead("second", CUES at "cues"),
            ),
            "no SeekHead" to MatroskaFile(info(), tracks(), *film(), cues()),
        )
        for ((what, file) in files) {
            val media3 = read(media3s(), file.bytes)
            val reading = read(ours(), file.bytes)
            assertEquals(what, media3.jumps, reading.jumps)
            assertEquals(what, media3.seekMap.isSeekable, reading.seekMap.isOfTheFilm)
            if (media3.seekMap.isSeekable) for (timeUs in 0..FILM_US step 500_000) {
                val points = media3.seekMap.getSeekPoints(timeUs)
                assertEquals(what, points, reading.seekMap.getSeekPoints(timeUs))
            }
            assertEquals(what, media3.formats, reading.formats)
            assertEquals(what, media3.samples, reading.samples)
            assertNull(what, reading.failure)
        }
    }

    @Test
    fun `tracks at the end are fetched first, and then the index`() {
        val trips = mapOf(
            (CUES at "cues") to listOf("cues"),
            (SEEK_HEAD at "second") to listOf("second", "cues"),
        )
        for ((named, trip) in trips) {
            val file = MatroskaFile(
                seekHead("front", TRACKS at "tracks", named),
                info(),
                *film(),
                tracks(),
                cues(),
                seekHead("second", CUES at "cues"),
            )
            val reading = read(ours(), file.bytes)
            assertTrue(reading.seekMap.isOfTheFilm)
            val places = trip.map(file::get)
            assertEquals(listOf(file["tracks"], file.start) + places + file.start, reading.jumps)
            assertEquals(read(media3s(), file.bytes).samples, reading.samples)
        }
    }

    @Test
    fun `what can't be where the first SeekHead says is not asked for`() {
        // The front is at 0. A program that is stopped too early may leave that for a place.
        val places = mapOf<String, (Int) -> Entry>(
            "past the end" to { it at 1_000_000L },
            "right at the end" to { it at "end" },
            "past all numbers" to { it at Long.MAX_VALUE },
            "in front of the file" to { it at -1_000L },
            "at the first SeekHead" to { it at "front" },
            "in front of the pictures" to { it at "tracks" },
        )
        for ((id, name) in mapOf(SEEK_HEAD to "a second SeekHead", CUES to "the index")) {
            for ((where, entry) in places) {
                val file = MatroskaFile(
                    seekHead("front", entry(id)),
                    info(),
                    tracks(),
                    *film(),
                    cues(),
                    raw("end"),
                )
                val reading = read(ours(), file.bytes)
                assertPlainFilm("$name $where", file.bytes, reading)
                assertEquals("$name $where", emptyList<Long>(), reading.jumps)
            }
        }
    }

    @Test
    fun `a film cut off in its index, or before it, plays`() {
        val file = oneSeekHead
        for (length in file["cluster1"].toInt() until file.bytes.size) {
            val cut = file.bytes.copyOf(length)
            assertPlainFilm("$length", cut, read(ours(), cut))
        }
    }

    @Test
    fun `a second SeekHead that leads nowhere is visited once`() {
        val heads = mapOf(
            "names no index" to seekHead("second", INFO at "info", TRACKS at "tracks"),
            "names nothing" to seekHead("second"),
            "names the first one and itself" to
                seekHead("second", SEEK_HEAD at "front", SEEK_HEAD at "second"),
            "names a third one" to seekHead("second", SEEK_HEAD at "third"),
            "names an index past the end" to seekHead("second", CUES at 1_000_000L),
            "names an index right at the end" to seekHead("second", CUES at "end"),
            "names an index in front of the file" to seekHead("second", CUES at -1_000L),
            "is another element" to Part("second", cues().write),
            "is no element" to raw("second", 0, 0, 0, 0, 0, 0, 0, 0),
            "names something but not where" to Part("second") {
                element(SEEK_HEAD, element(0x4DBB, element(0x53AB, byteArrayOf(1, 2, 3, 4))))
            },
            "names something by too long an id" to Part("second") {
                element(SEEK_HEAD, element(0x4DBB, element(0x53AB, ByteArray(5))))
            },
            "holds what is no element" to Part("second") { element(SEEK_HEAD, ByteArray(20)) },
        )
        for ((what, second) in heads) {
            val file = MatroskaFile(
                seekHead("front", SEEK_HEAD at "second"),
                info(),
                tracks(),
                *film(),
                cues(),
                second,
                seekHead("third", CUES at "cues"),
                raw("end"),
            )
            val reading = read(ours(), file.bytes)
            assertPlainFilm(what, file.bytes, reading)
            assertEquals(what, listOf(file["second"], file.start), reading.jumps)
        }
    }

    @Test
    fun `an index that is none is visited once`() {
        val indexes = mapOf(
            "another element" to seekHead("index", INFO at "info"),
            "a cluster" to Part("index", cluster(1).write),
            "no element" to raw("index", 0, 0, 0, 0, 0, 0, 0, 0),
            "nothing in it" to Part("index") { element(CUES) },
            "a point that is no element" to Part("index") { places ->
                element(CUES, cuePoint(0, places), ByteArray(20))
            },
            "a point with a number of nine bytes" to Part("index") { places ->
                element(CUES, cuePoint(0, places), element(0xBB, element(0xB3, ByteArray(9))))
            },
            "one that runs on into pictures" to Part("index") { places ->
                element(CUES, cuePoint(0, places), cluster(1).write(places))
            },
            "broken off in a point" to Part("index") { cues().write(it).copyOf(40) },
            "broken off behind a point" to Part("index") { places ->
                val point = cuePoint(0, places)
                element(CUES, point, point).copyOf(PART_HEADER + point.size)
            },
        )
        val trips = mapOf(
            (CUES at "index") to listOf("index"),
            (SEEK_HEAD at "second") to listOf("second", "index"),
        )
        for ((what, index) in indexes) {
            for ((named, trip) in trips) {
                val file = MatroskaFile(
                    seekHead("front", named),
                    info(),
                    tracks(),
                    *film(),
                    seekHead("second", CUES at "index"),
                    index,
                )
                val reading = read(ours(), file.bytes)
                assertPlainFilm("$what, $trip", file.bytes, reading)
                assertEquals("$what, $trip", trip.map(file::get) + file.start, reading.jumps)
            }
        }
    }

    @Test
    fun `what lies in the place of either is looked at, but not read`() {
        // To read on from there could mean to go through all the pictures behind it.
        val zeros = raw("other", 0, 0, 0, 0, 0, 0, 0, 0)
        for (other in listOf(Part("other", info().write), zeros)) {
            val noSeekHead = MatroskaFile(
                seekHead("front", SEEK_HEAD at "other"),
                info(),
                tracks(),
                *film(),
                other,
                seekHead("second", CUES at "cues"),
                cues(),
            )
            assertEquals(
                listOf(noSeekHead.start, noSeekHead["other"]),
                read(ours(), noSeekHead.bytes).stops,
            )
            val noIndex = MatroskaFile(
                seekHead("front", SEEK_HEAD at "second"),
                info(),
                tracks(),
                *film(),
                seekHead("second", CUES at "other"),
                other,
                cues(),
            )
            assertEquals(
                listOf(noIndex.start, noIndex["other"], noIndex["other"]),
                read(ours(), noIndex.bytes).stops,
            )
        }
    }

    @Test
    fun `a file cut off anywhere in its second SeekHead plays`() {
        val file = MatroskaFile(
            seekHead("front", SEEK_HEAD at "second"),
            info(),
            tracks(),
            *film(),
            cues(),
            seekHead("second", CUES at "cues", INFO at "info"),
        )
        val second = file["second"].toInt()
        val named = second + seekHead("", CUES at 0L).write(emptyMap()).size
        for (length in second until file.bytes.size) {
            val cut = file.bytes.copyOf(length)
            val reading = read(ours(), cut)
            // What it says before the cut counts.
            assertEquals("$length", length >= named, reading.seekMap.isOfTheFilm)
            val media3 = read(media3s(), cut)
            assertEquals("$length", media3.samples, reading.samples)
            assertEquals("$length", media3.failure, reading.failure)
        }
    }

    @Test
    fun `an index is of no use without the film's length, as in Media3`() {
        val file = MatroskaFile(
            seekHead("front", SEEK_HEAD at "second"),
            info(durationMs = null),
            tracks(),
            *film(),
            cues(),
            seekHead("second", CUES at "cues"),
        )
        val reading = read(ours(), file.bytes)
        assertFalse(reading.seekMap.isSeekable)
        assertEquals(C.TIME_UNSET, reading.seekMap.durationUs)
        assertEquals(read(media3s(), file.bytes).samples, reading.samples)
    }

    @Test
    fun `where the server names no length, the end of the file isn't asked for`() {
        val input = FakeExtractorInput.Builder().setSimulateUnknownLength(true)
        val reading = read(ours(), twoSeekHeads.bytes, input)
        assertPlainFilm("no length", twoSeekHeads.bytes, reading)
        assertEquals(emptyList<Long>(), reading.jumps)
    }

    @Test
    fun `whoever wants no trips gets none`() {
        val allTrips = SkyMatroskaExtractor.FLAG_DISABLE_SEEK_FOR_CUES
        val ourTrip = SkyMatroskaExtractor.FLAG_DISABLE_SECOND_SEEK_HEAD
        for (flag in listOf(allTrips, ourTrip)) {
            val reading = read(ours(flag), twoSeekHeads.bytes)
            assertPlainFilm("flag $flag", twoSeekHeads.bytes, reading)
            assertEquals("flag $flag", emptyList<Long>(), reading.jumps)
        }
        // To an index named in front Media3 goes by itself.
        assertFalse(read(ours(ourTrip), oneSeekHead.bytes).seekMap is ReadIndex)
    }

    @Test
    fun `a server that won't open the second SeekHead still plays the film`() {
        val file = twoSeekHeads
        val reading = read(ours(), file.bytes, refuses = { true })
        assertPlainFilm("refused", file.bytes, reading)
        assertEquals(listOf(file["second"]), reading.jumps)
    }

    @Test
    fun `a server that won't open the index still plays the film`() {
        val file = twoSeekHeads
        val reading = read(ours(), file.bytes, refuses = { it == 2 })
        assertPlainFilm("refused", file.bytes, reading)
        assertEquals(listOf(file["second"], file["cues"], file.start), reading.jumps)

        val named = oneSeekHead
        val other = read(ours(), named.bytes, refuses = { true })
        assertPlainFilm("refused", named.bytes, other)
        assertEquals(listOf(named["cues"]), other.jumps)
    }

    @Test
    fun `the way back is asked for until it is open`() {
        val whole = read(media3s(), oneSeekHead.bytes).samples
        // Media3 forgets it, reads on behind the index, and comes to the end without a picture.
        val lost = read(media3s(), oneSeekHead.bytes, refuses = { it == 2 })
        assertEquals(whole.map { emptyList<Any>() }, lost.samples)

        val trips = mapOf(oneSeekHead to listOf("cues"), twoSeekHeads to listOf("second", "cues"))
        for ((file, trip) in trips) {
            val back = trip.size + 1
            val reading = read(ours(), file.bytes, refuses = { it == back || it == back + 1 })
            assertTrue(reading.seekMap.isOfTheFilm)
            assertEquals(whole, reading.samples)
            assertEquals(trip.map(file::get) + List(3) { file.start }, reading.jumps)
        }
    }

    // A film without an index: ours of what has been read.

    /** Forty seconds with a key frame each four, which is not where each cluster begins: at 1, 5, 9 and so on. */
    private val isKey = { second: Int -> second % 4 == 1 || second == 0 }

    private fun withCues(parts: Array<Part>, seconds: Int = 40) =
        MatroskaFile(seekHead("front", CUES at "cues"), info(seconds * 1_000.0), tracks(), *parts, cuesOf(0 until seconds, isKey))

    private fun withoutCues(parts: Array<Part>, seconds: Int = 40) = MatroskaFile(info(seconds * 1_000.0), tracks(), *parts)

    private fun breaking() = FakeExtractorInput.Builder().setSimulateIOErrors(true).setSimulatePartialReads(true)

    /** Reads a film up to a second, as far as a player has loaded it. */
    private fun begin(film: MatroskaFile, second: Int, input: FakeExtractorInput.Builder = FakeExtractorInput.Builder()): Pair<Extractor, Reading> {
        val extractor = ours()
        val reading = Reading(input.setData(film.bytes).build(), FakeExtractorOutput())
        extractor.init(reading.output)
        val next = PositionHolder()
        while (reading.output.numberOfTracks == 0 || reading.samples.first().none { it.first >= second * SECOND_US }) {
            val result = try {
                extractor.read(reading.input, next)
            } catch (broken: SimulatedIOException) {
                continue
            }
            if (result == Extractor.RESULT_SEEK) reading.input.setPosition(next.position.toInt())
        }
        return extractor to reading
    }

    /** Goes to a second as Media3 does, reads on to the end, and gives what came out of it, track by track, and from where. */
    private fun jump(extractor: Extractor, reading: Reading, second: Int): Pair<List<List<Triple<Long, Int, List<Byte>>>>, Long> {
        val before = reading.samples.map { it.size }
        val from = reading.seekMap.getSeekPoints(second * SECOND_US).first.position
        extractor.seek(from, second * SECOND_US)
        reading.input.setPosition(from.toInt())
        readOn(extractor, reading)
        return reading.samples.mapIndexed { track, samples -> samples.drop(before[track]) } to from
    }

    /** What Media3 plays of it: from the last key frame before that second. */
    private fun List<List<Triple<Long, Int, List<Byte>>>>.from(second: Int): List<List<Triple<Long, Int, List<Byte>>>> {
        val keyUs = (second downTo 0).first(isKey) * SECOND_US
        return map { samples -> samples.filter { it.first >= keyUs } }
    }

    private val ways = mapOf(
        "as usual" to seconds(0 until 40, isKey = isKey),
        "sizes of one byte" to seconds(0 until 40, Size.ONE, isKey = isKey),
        "sizes of eight" to seconds(0 until 40, Size.EIGHT, isKey = isKey),
        "sizes that nobody knew" to seconds(0 until 40, Size.UNKNOWN, isKey = isKey),
        "gaps between the clusters" to seconds(0 until 40, gap = 20, isKey = isKey),
        "pictures in groups" to seconds(0 until 40, groups = true, isKey = isKey),
        "all of it" to seconds(0 until 40, Size.UNKNOWN, groups = true, gap = 20, isKey = isKey),
    )

    @Test
    fun `behind a jump comes what the same film with an index gives`() {
        for ((what, parts) in ways) for (read in listOf(1, 20)) for (second in listOf(0, 2, 7, 13, 19, 20, 27, 39)) {
            val case = "$what, $read s read, to $second"
            val (theirs, told) = begin(withCues(parts), read)
            val expected = jump(theirs, told, second).first.from(second)
            assertTrue(case, expected.all { it.isNotEmpty() })
            val (extractor, reading) = begin(withoutCues(parts), read)
            val (all, _) = jump(extractor, reading, second)
            assertEquals(case, expected, all.from(second))
            assertNull(case, reading.failure)
        }
    }

    @Test
    fun `on the way nothing comes out that nobody will see`() {
        for ((what, parts) in ways) {
            val (extractor, reading) = begin(withoutCues(parts), 1)
            val (all, _) = jump(extractor, reading, 30)
            // The longest step is four seconds: so six before the place.
            for (samples in all) assertEquals(what, 24 * SECOND_US, samples.first().first)
        }
    }

    @Test
    fun `on the way it looks up at each block, so that it can be stopped`() {
        val film = withoutCues(seconds(0 until 40, isKey = isKey))
        val (extractor, reading) = begin(film, 1)
        extractor.seek(film["second0"], 39 * SECOND_US)
        reading.input.setPosition(film["second0"].toInt())
        val places = List(20) { extractor.read(reading.input, PositionHolder()).let { reading.input.position } }
        assertTrue("$places", places.zipWithNext().all { (one, next) -> next - one in 1..60 })
    }

    @Test
    fun `a jump inside what is known begins in the right cluster, and one beyond in the last known`() {
        for ((what, parts) in ways) {
            val film = withoutCues(parts)
            /** What lies in front of a cluster belongs to it: the reader passes it in one go. */
            fun at(second: Int) = film["gap$second"]
            val (extractor, reading) = begin(film, 20)
            assertEquals("$what, back", at(4), jump(extractor, reading, 7).second)
            // By then all of it has been read.
            for ((second, cluster) in listOf(0 to 0, 1 to 0, 4 to 0, 5 to 4, 30 to 28, 39 to 36)) {
                assertEquals("$what, to $second", at(cluster), reading.seekMap.getSeekPoints(second * SECOND_US).first.position)
            }
            val (again, other) = begin(film, 11)
            assertEquals("$what, ahead", at(8), jump(again, other, 30).second)
        }
    }

    @Test
    fun `a connection that breaks at each bite changes nothing of all that`() {
        for ((what, parts) in ways) for (second in listOf(3, 30)) {
            val film = withoutCues(parts)
            val (extractor, reading) = begin(film, 9)
            val whole = jump(extractor, reading, second)
            val (other, broken) = begin(film, 9, breaking())
            assertEquals("$what, to $second", whole, jump(other, broken, second))
            for (at in 0L until 40) {
                assertEquals(what, reading.seekMap.getSeekPoints(at * SECOND_US), broken.seekMap.getSeekPoints(at * SECOND_US))
            }
        }
    }

    @Test
    fun `clusters that it meets on its trips are no part of the film for it`() {
        val parts = seconds(0 until 40, isKey = isKey)
        val length = info(40_000.0)
        val films = mapOf(
            // The place named for the index is a cluster in the middle.
            "to the index" to MatroskaFile(seekHead("front", CUES at "second20"), length, tracks(), *parts),
            "to the tracks" to MatroskaFile(seekHead("front", TRACKS at "tracks"), length, *parts, tracks()),
            "to both" to MatroskaFile(seekHead("front", TRACKS at "tracks", CUES at "second20"), length, *parts, tracks()),
            "to a second SeekHead" to MatroskaFile(seekHead("front", SEEK_HEAD at "second20"), length, tracks(), *parts),
        )
        for ((what, film) in films) for (input in listOf(FakeExtractorInput.Builder(), breaking())) {
            val (extractor, reading) = begin(film, 3, input)
            assertEquals("$what, the start", film["second0"], reading.seekMap.getSeekPoints(SECOND_US).first.position)
            assertEquals("$what, ahead", film["second0"], jump(extractor, reading, 30).second)
            assertEquals("$what, back", film["second8"], reading.seekMap.getSeekPoints(10 * SECOND_US).first.position)
        }
    }

    @Test
    fun `a length that is wrong ends the way at the film's end`() {
        val film = withoutCues(seconds(0 until 40, isKey = isKey), seconds = 400)
        val (extractor, reading) = begin(film, 1)
        val (all, _) = jump(extractor, reading, 390)
        assertNull(reading.failure)
        assertEquals(listOf(0, 0), all.map { it.size })
        assertEquals(film["second36"], reading.seekMap.getSeekPoints(390 * SECOND_US).first.position)
    }

    @Test
    fun `the next extractor of an open goes on with what is known`() {
        val film = withoutCues(seconds(0 until 40, isKey = isKey))
        val index = ReadIndex()
        read(SkyMatroskaExtractor(subtitles, 0, index), film.bytes)
        val next = Reading(FakeExtractorInput.Builder().setData(film.bytes).build(), FakeExtractorOutput())
        val extractor = SkyMatroskaExtractor(subtitles, 0, index).apply { init(next.output) }
        while (next.output.seekMap == null) extractor.read(next.input, PositionHolder())
        assertEquals(film["second28"], jump(extractor, next, 30).second)
        assertEquals("nothing is thrown away", 28 * SECOND_US, next.samples.last().first().first)
    }

    @Test
    fun `it says how much lies before a place, once, and not for one that is known`() {
        val film = withoutCues(seconds(0 until 40, isKey = isKey))
        val said = mutableListOf<Long>()
        val index = ReadIndex { said += it }
        val reading = Reading(FakeExtractorInput.Builder().setData(film.bytes).build(), FakeExtractorOutput())
        val extractor = SkyMatroskaExtractor(subtitles, 0, index).apply { init(reading.output) }
        while (reading.output.seekMap == null) extractor.read(reading.input, PositionHolder())
        jump(extractor, reading, 20)
        assertEquals((film.bytes.size - film["second0"]) / 2, said.single())
        jump(extractor, reading, 10)
        jump(extractor, reading, 0)
        assertEquals(1, said.size)
    }

    @Test
    fun `what lies beside a picture that isn't taken is no picture itself`() {
        val film = MatroskaFile(info(6_000.0), tracks(pictures = false), *seconds(0 until 6, groups = true, isKey = isKey))
        val reading = read(ours(), film.bytes)
        assertNull(reading.failure)
        assertEquals(List(6) { it * SECOND_US }, reading.samples.single().map { it.first })
        assertNotEquals("Media3's own reads on in the middle of it", reading.samples, read(media3s(), film.bytes).samples)
    }

    private fun formats(extractor: Extractor, pictureNs: Long?) =
        read(extractor, MatroskaFile(info(), tracks(pictureNs), *film()).bytes).formats

    @Test
    fun `a film says how many pictures it has a second`() {
        val rates = mapOf(41_708_333L to 23.976f, 40_000_000L to 25f, 16_666_667L to 60f)
        for ((pictureNs, rate) in rates) {
            assertEquals(rate, formats(ours(), pictureNs)[0]!!.frameRate, 0.0005f)
            // Media3 reads the number and drops it.
            assertEquals(NO_RATE, formats(media3s(), pictureNs)[0]!!.frameRate, 0f)
        }
    }

    @Test
    fun `a duration that no picture has says nothing`() {
        // The lower half of the last one, which is all that Media3 keeps, would be 23.976.
        for (pictureNs in listOf(null, 0L, 1L, 10_000_000_000L, (1L shl 32) + 41_708_333L)) {
            assertEquals("$pictureNs", NO_RATE, formats(ours(), pictureNs)[0]!!.frameRate, 0f)
        }
    }

    @Test
    fun `how long a sound lasts is no frame rate`() {
        assertEquals(NO_RATE, formats(ours(), 40_000_000L)[1]!!.frameRate, 0f)
    }

    @Test
    fun `ours is a copy of the Media3 in use`() {
        // Another version? Copy its extractor anew. cs3/FORK.md says which lines are ours.
        assertEquals("1.11.1", MediaLibraryInfo.VERSION)
    }
}
