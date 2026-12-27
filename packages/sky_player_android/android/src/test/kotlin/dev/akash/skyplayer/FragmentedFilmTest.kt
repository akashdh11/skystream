package dev.akash.skyplayer

import android.net.Uri
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.File
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film.mp4"

/** So long is a fragment, and so many bytes does it have. */
private const val STEP_MS = 2_000
private const val STEP_BYTES = 20_000

/** So much of the end is asked for. */
private const val END_BYTES = 256 shl 10

/** What the viewer sees of an MP4 in fragments that says nothing of its length in front, as ffmpeg writes them. */
@RunWith(RobolectricTestRunner::class)
internal class FragmentedFilmTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player
    private val origin get() = net.origin
    private var seeks = 0L
    private var opens = 0L

    /** Where the film was asked for, request after request, since it was opened last. */
    private val asked get() = origin.askedFor(FILM).map { it.from() ?: 0 }
    private val failures get() = bench.events.filter { it.kind == EventKindMessage.FAILED && it.openId == opens }

    /** The lengths that were told since then, each once. */
    private val lengths get() = bench.snapshots.filter { it.openId == opens && it.durationMs != 0L }.map { it.durationMs }.distinct()

    /** Five minutes of sound. */
    private inner class Film(
        isIndexed: Boolean = true,
        lastMs: Int = STEP_MS,
        saysMs: Int = 0,
        stepBytes: Int = STEP_BYTES,
        table: (List<Int>) -> ByteArray = ::table,
    ) {
        val places: List<Int>
        val bytes: ByteArray
        val end get() = bytes.size - END_BYTES

        init {
            var film = mp4Front(saysMs = saysMs)
            places = List(150) {
                val fragment = fragment(it * STEP_MS, if (it == 149) lastMs else STEP_MS, stepBytes)
                val index = box("sidx", ints(0, 1, 1000, it * STEP_MS, 0, 1, fragment.size, STEP_MS, 0))
                if (isIndexed) film += index
                film.size.also { film += fragment }
            }
            bytes = film + table(places)
        }

        fun placeAt(second: Int) = places[second * 1_000 / STEP_MS]
    }

    private fun fragment(fromMs: Int, ms: Int, bytes: Int): ByteArray {
        val run = box("trun", ints(1, 40, 80)) // The samples lie 80 bytes behind the moof's start.
        val samples = box("traf", box("tfhd", ints(8, 1, ms / 40)), box("tfdt", ints(0, fromMs)), run)
        return box("moof", samples) + box("mdat", ByteArray(bytes))
    }

    /** All [places], a fragment every [stepMs], and in front of them so many entries of a track that isn't there. */
    private fun table(places: List<Int>, others: Int = 0, stepMs: Int = STEP_MS): ByteArray {
        val points = places.flatMapIndexed { i, place -> listOf(i * stepMs, place, 0x01010100) }
        // Each entry has a byte for each of three numbers. A fourth fills them up here, so the sample's takes two.
        fun list(track: Int, points: IntArray) = box("tfra", ints(0, track, 1, points.size / 3), ints(*points))
        val lists = list(7, IntArray(others * 3) { it }) + list(1, points.toIntArray())
        return box("mfra", lists, box("mfro", ints(0, 8 + lists.size + 16)))
    }

    /** Gives [film] in parts, but for its end where [atEnd] has another answer. */
    private fun serve(film: Film, atEnd: () -> MockResponse? = { null }) = origin.on(FILM) {
        atEnd().takeIf { _ -> (it.from() ?: 0) >= film.end } ?: Origin.part(film.bytes, it)
            .addHeader("Accept-Ranges", "bytes")
            .throttleBody(100_000, 10, TimeUnit.MILLISECONDS)
            .build()
    }

    /** What a server may say to whoever asks for the end of [film]. */
    private fun refusals(film: Film): Map<String, () -> MockResponse> = mapOf(
        "forbidden" to { MockResponse(code = 403) },
        "nothing there" to { MockResponse(code = 416) },
        "too busy" to { MockResponse(code = 503) },
        "hangs up" to { MockResponse.Builder().onRequestStart(SocketEffect.CloseSocket()).build() },
        "breaks off" to {
            MockResponse.Builder().code(206)
                .addHeader("Content-Range", "bytes ${film.end}-${film.bytes.size - 1}/${film.bytes.size}")
                .body(Buffer().write(film.bytes, film.end, 1_000))
                .setHeader("Content-Length", END_BYTES)
                .onResponseEnd(SocketEffect.ShutdownConnection)
                .build()
        },
        // Whoever reads through that is there in five minutes.
        "sends all of it" to { MockResponse.Builder().body(Buffer().write(film.bytes)).throttleBody(10_000, 1, TimeUnit.SECONDS).build() },
        "says nothing" to { MockResponse.Builder().headersDelay(60, TimeUnit.SECONDS).build() },
    )

    private fun open(
        startMs: Long? = null,
        uri: String = origin.at(FILM),
        isLocal: Boolean = false,
        bufferMs: Long = 50_000,
        // A silent server has so long, in place of five seconds.
        silentMs: Long = 500,
    ) {
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.speed = 20
        origin.asked.clear()
        net.leastPauseMs = silentMs
        player.open(bench.request(++opens, startMs, isLocal = isLocal, uri = uri, maxBufferMs = bufferMs))
    }

    private fun awaitPlaying(atS: Int = 0) = bench.runUntil("it plays at $atS s") {
        bench.now.run { openId == opens && seekId == seeks && playing && positionMs in atS * 1_000L..atS * 1_000L + 20_000 }
    }

    private fun jump(toS: Int) {
        player.seekTo(++seeks, toS * 1_000L, false)
        awaitPlaying(toS)
    }

    @Test
    fun `a film with an index in front of each fragment is known whole once it has begun`() {
        val film = Film().also { serve(it) }
        open()
        awaitPlaying()
        bench.runUntil("its length is there") { bench.now.durationMs != 0L }
        assertEquals(listOf(300_000L), lengths)
        // The film first, once its end, and then the film where it was left.
        assertEquals("$asked", listOf(0, film.end), asked.take(2))
        jump(toS = 200)
        assertEquals(film.placeAt(200), asked.last())
        jump(toS = 100)
        assertEquals("$asked", 1, asked.count { it == film.end })
        assertEquals(listOf(300_000L), lengths)
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `a server that gives each answer another mark gives parts all the same`() {
        val film = Film()
        var answers = 0
        origin.on(FILM) {
            // Asked for a part of what it marked before, it has something else by now.
            val answer = if (it.headers["If-Range"] == null) Origin.part(film.bytes, it) else {
                MockResponse.Builder().body(Buffer().write(film.bytes))
            }
            answer.addHeader("Accept-Ranges", "bytes").addHeader("ETag", "\"${answers++}\"").build()
        }
        open(startMs = 200_000)
        awaitPlaying(200)
        assertEquals(listOf(0, film.end, film.placeAt(200)), asked)
    }

    @Test
    fun `whoever begins farther on goes there by the table`() {
        val film = Film().also { serve(it) }
        open(startMs = 200_000)
        awaitPlaying(200)
        assertEquals(listOf(0, film.end, film.placeAt(200)), asked)
        assertEquals(300_000, bench.now.durationMs)
    }

    @Test
    fun `another ExoPlayer goes on by the same table`() {
        val film = Film().also { serve(it) }
        open()
        awaitPlaying()
        bench.runUntil("its length is there") { bench.now.durationMs != 0L }
        jump(toS = 100)
        player.setOnScreen(false)
        bench.pass(30_000)
        assertNull(player.playback!!.exo)
        player.setOnScreen(true)
        awaitPlaying(100)
        assertEquals(2, bench.builds.size)
        assertEquals("$asked", 1, asked.count { it == film.end })
        assertEquals(listOf(300_000L), lengths)
    }

    @Test
    fun `where the end can't be had, the film plays on without a word, and is sought in by what has been read`() {
        // The larger one is stored: another thread asks for it.
        for (stepBytes in listOf(STEP_BYTES, 3 * STEP_BYTES)) {
            val film = Film(stepBytes = stepBytes)
            for ((what, answer) in refusals(film)) {
                serve(film, answer)
                open()
                awaitPlaying(atS = 30)
                assertEquals(what, emptyList<Any>(), failures)
                assertEquals(what, emptyList<Long>(), lengths)
                // After a 403 the server may only still count the film's connection.
                assertTrue("$what: $asked", asked.count { it == film.end } in if (what == "forbidden") 1..3 else 1..1)
                assertEquals(what, opens.toInt(), bench.builds.size)
                val isRefused = what == "forbidden" || what == "too busy"
                assertEquals(what, isRefused, player.playback!!.isTurnedAwayBy(Uri.parse(origin.at(FILM)).authority))
                jump(toS = 10)
                jump(toS = 150)
                assertEquals(what, emptyList<Any>(), failures)
            }
        }
    }

    @Test
    fun `nor does a jump that waits for it end the film`() {
        val film = Film()
        for ((what, answer) in refusals(film)) {
            serve(film, answer)
            // It has no reason to ask for the end before the jump.
            open(bufferMs = 2_000)
            awaitPlaying()
            jump(toS = 100)
            assertTrue("$what: $asked", film.end in asked)
            bench.runUntil("it plays on: $what") { bench.now.positionMs > 130_000 }
            assertEquals(what, emptyList<Any>(), failures)
        }
    }

    @Test
    fun `whoever begins farther on reads through to there, but not for long`() {
        for ((stepBytes, isFar) in listOf(STEP_BYTES to false, 3 * STEP_BYTES to true)) {
            val film = Film(stepBytes = stepBytes).also { serve(it) { MockResponse(code = 416) } }
            open(startMs = 200_000)
            if (isFar) {
                // The app goes on there with another source.
                bench.runUntil("it is told") { failures.isNotEmpty() }
                assertEquals(FailureKindMessage.WHOLE_FILE_ONLY, failures.single().failureKind)
            } else {
                awaitPlaying(200)
                assertEquals(listOf(0, film.end, film.places[0]), asked)
            }
        }
    }

    @Test
    fun `whoever goes elsewhere before the end has come asks for it later, and so does another ExoPlayer`() {
        val film = Film()
        var isSlow = true
        serve(film) {
            if (!isSlow) null
            else Origin.part(film.bytes, origin.askedFor(FILM).last()).headersDelay(20, TimeUnit.SECONDS).build()
        }
        fun openSlowly() {
            isSlow = true
            open(silentMs = 60_000)
            bench.runUntil("its end is asked for") { film.end in asked }
        }
        openSlowly()
        bench.runUntil("its first seconds are no longer held") { bench.now.positionMs > 5_000 }
        isSlow = false
        jump(toS = 0)
        bench.runUntil("its length is there") { bench.now.durationMs != 0L }
        assertEquals("$asked", 2, asked.count { it == film.end })

        // Whoever goes to where only the end knows the way asks for it at once, as often as they do.
        openSlowly()
        for (times in 2..5) {
            player.seekTo(++seeks, times * 40_000L, false)
            bench.runUntil("it is asked for again") { asked.count { it == film.end } == times }
        }
        isSlow = false
        jump(toS = 100)
        val all = "$asked, ${bench.builds.size} builds"
        assertEquals(all, 6, asked.count { it == film.end })
        assertEquals(all, film.placeAt(100), asked.last())
        assertEquals(300_000, bench.now.durationMs)

        openSlowly()
        player.setOnScreen(false)
        bench.runUntil("it is let go of") { bench.pass(1_000).let { player.playback!!.exo == null } }
        isSlow = false
        player.setOnScreen(true)
        bench.runUntil("its length is there") { bench.now.durationMs != 0L }
        assertEquals(listOf(300_000L), lengths)
    }

    @Test
    fun `the end is asked for once there is enough of the sound too, which lies behind the pictures`() {
        // Ten seconds of 25 pictures each, and only then their sound.
        fun samples(track: Int, fromMs: Int, at: Int) =
            box("traf", box("tfhd", ints(8, track, 40)), box("tfdt", ints(0, fromMs)), box("trun", ints(1, 250, at)))
        var bytes = mp4Front(picture = "H263")
        val places = List(30) {
            val fragment = box("moof", samples(2, it * 10_000, 136), samples(1, it * 10_000, 136 + 50_000)) + box("mdat", ByteArray(100_000))
            bytes += box("sidx", ints(0, 2, 1000, it * 10_000, 0, 1, fragment.size, 10_000, 0))
            bytes.size.also { bytes += fragment }
        }
        val points = places.flatMapIndexed { i, place -> listOf(i * 10_000, place, 0x01010100) }
        val list = box("tfra", ints(0, 2, 1, places.size), ints(*points.toIntArray()))
        val film = bytes + box("mfra", list, box("mfro", ints(0, 8 + list.size + 16)))
        origin.on(FILM) { Origin.part(film, it).addHeader("Accept-Ranges", "bytes").build() }
        open()
        bench.runUntil("its length is there") { bench.now.durationMs == 300_000L }
        assertEquals(film.size - END_BYTES, asked[1])
        // The film goes on where it was left: behind the sound of eight seconds.
        assertTrue("$asked, ${places.take(2)}", asked[2] > places[0] + 50_000)
    }

    @Test
    fun `an end that says nothing, or that belongs to another film, changes nothing`() {
        val places = Film().places
        val ends = mapOf(
            "none" to ByteArray(0),
            "of another film" to table(places.map { it + 30_000 }),
            "backwards" to table(places.asReversed()),
            "broken off" to table(places).run { copyOfRange(100, size) },
            "with places behind the film" to table(places.mapIndexed { i, it -> if (i < 75) it else it + 5_000_000 }),
            "of other times" to table(places, stepMs = 3 * STEP_MS),
            "longer than what was asked for" to table(places, others = 25_000),
        )
        for ((what, end) in ends) {
            serve(Film { end })
            open()
            awaitPlaying(atS = 30)
            assertEquals(what, 0, bench.now.durationMs)
            jump(toS = 200)
            assertEquals(what, emptyList<Any>(), failures)
        }
    }

    @Test
    fun `a film without any index in front has its length from the first moment`() {
        // Some have the length of their first fragment in front.
        val film = Film(isIndexed = false, saysMs = STEP_MS).also { serve(it) }
        open()
        awaitPlaying()
        assertEquals(listOf(300_000L), lengths)
        serve(Film(isIndexed = false))
        open()
        awaitPlaying()
        assertEquals(listOf(300_000L), lengths)
        val file = File(bench.context.cacheDir, "film.mp4").apply { writeBytes(film.bytes) }
        open(startMs = 200_000, uri = "file://${file.path}", isLocal = true)
        awaitPlaying(200)
        assertEquals(listOf(300_000L), lengths)
    }

    @Test
    fun `the end of a film is told as it is, once that has been read`() {
        for (isIndexed in listOf(true, false)) {
            serve(Film(isIndexed, lastMs = 400))
            open()
            awaitPlaying()
            jump(toS = 290)
            bench.runUntil("it is known") { bench.now.durationMs in 298_390..298_410 }
            assertEquals("$isIndexed: $lengths", 2, lengths.size)
        }
    }
}
