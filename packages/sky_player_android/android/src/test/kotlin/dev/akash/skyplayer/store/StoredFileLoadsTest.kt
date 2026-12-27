package dev.akash.skyplayer.store

import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.ErrorBench.Companion.slowly
import dev.akash.skyplayer.errors.ErrorBench.Companion.status
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.net.to
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import mockwebserver3.MockResponse
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film.mkv"
private const val CLUSTERS = 60

/** As in FileLoadsTest: over bad servers, by Media3's own player. With a store between them the viewer is to be no worse off. */
@RunWith(RobolectricTestRunner::class)
internal class StoredFileLoadsTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = ErrorBench(net)
    private val origin get() = bench.origin
    private val film = longFilm(CLUSTERS)
    private val cues = film["cues"].toInt()
    private lateinit var stored: StoredFilm

    /** Where the film was asked for, request after request. */
    private val asked get() = origin.askedFor(FILM).map { it.from() ?: 0 }

    /** How often all was asked for from a [place] on, and how often a small part there. For that see FileLoadsTest. */
    private fun asks(place: Int): Pair<Int, Int> {
        val (parts, all) = origin.askedFor(FILM).filter { it.from() == place }.partition { it.to() != null }
        return all.size to parts.size
    }

    private val ranges get() = origin.askedFor(FILM).map { it.headers["Range"] }

    private fun open(film: MatroskaFile = this.film, startMs: Long = 0) {
        stored = StoredFilm(smallStore(film), File(net.context.cacheDir, StoredFilm.FOLDER))
        bench.newFilm = { stored }
        bench.open(FILM, StreamKind.FILE, times = ErrorBench.TIMES, startMs = startMs)
    }

    /** For a test with more than one film. */
    private fun next() {
        assertNotNull(stored.store)
        bench.close()
        origin.asked.clear()
        bench.states.clear()
    }

    /** So slowly that nobody waits for the index over the connection that is there. What [instead] gives goes first. */
    private fun serve(film: MatroskaFile = this.film, instead: (from: Int) -> MockResponse?) = origin.on(FILM) {
        instead(it.from() ?: 0) ?: Origin.part(film.bytes, it).slowly().build()
    }

    /** Every connection breaks at [end]. What is asked for from there on [then] says, once the film plays. */
    private fun breaksAt(end: Int, pace: Long = 100, then: (from: Int) -> MockResponse?) = origin.on(FILM) {
        val from = it.from() ?: 0
        when {
            from >= cues -> null
            from < end -> ErrorBench.brokenAt(end, film.bytes, it, pace)
            else -> bench.onceItPlays { then(from) }
        } ?: Origin.part(film.bytes, it).build()
    }

    private fun assertNoError() {
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertNotNull(stored.store)
    }

    @Test
    fun `a film is asked for at its start, its index, and where the first connection was left`() {
        serve { null }
        open()
        bench.runUntilEnded()
        assertEquals("$asked", listOf(0, cues), asked.take(2))
        assertEquals("$asked", 3, asked.size)
        assertTrue("$asked", asked.last() < cues)
        assertNoError()
    }

    @Test
    fun `after a viewer's seek it goes on from the place asked for, refused once or for ten seconds`() {
        val end = film["cluster9"].toInt()
        val place = film["cluster40"].toInt()
        for (refusals in listOf(1, 5)) {
            val left = AtomicInteger(refusals)
            breaksAt(end) { if (it == end || left.getAndDecrement() > 0) status(503) else null }
            open()
            bench.runUntil("it has come to the break") { end in asked && bench.outage.wasReady }
            bench.exo.seekTo(80_000)
            bench.runUntil("it goes on") { left.get() < 0 && bench.exo.playbackState == Player.STATE_READY }
            assertEquals("$asked", refusals + 1, asked.count { it == place })
            assertEquals("$asked", place, asked.last())
            assertEquals(80_000.0, bench.exo.currentPosition.toDouble(), 3_000.0)
            bench.runUntilEnded()
            assertNoError()
            next()
        }
    }

    @Test
    fun `a film goes on by itself after fifty seconds without its server`() {
        val end = film["cluster9"].toInt()
        val isGone = AtomicBoolean(true)
        breaksAt(end) { if (isGone.get()) status(503) else null }
        open()
        bench.runUntil("the picture stands") { bench.told.isNotEmpty() }
        bench.runFor(50_000)
        assertEquals(listOf("stands"), bench.told)
        isGone.set(false)
        bench.runUntilEnded()
        assertEquals(listOf("stands"), bench.told)
        assertNoError()
    }

    @Test
    fun `a film that is refused after a break plays on over it, and nobody sees it`() {
        val end = film["cluster30"].toInt()
        val refusals = AtomicInteger(5)
        breaksAt(end, pace = 100_000) { if (refusals.getAndDecrement() > 0) status(403) else null }
        open()
        bench.runUntilEnded()
        // On a busy Mac the first connection may be at its end before the index is asked for.
        assertEquals("$asked", listOf(0, cues), asked.filter { it != end }.take(2))
        assertEquals("$asked", 6, asked.count { it == end })
        assertTrue("once more at most, where the first connection was left: $asked", asked.size in 8..9 && asked.all { it <= end || it == cues })
        assertEquals(listOf("refused"), bench.told)
        assertEquals(1, bench.states.count { it == Player.STATE_BUFFERING })
        assertNoError()
    }

    @Test
    fun `a film that is refused for good is over a minute after what was loaded`() {
        val end = film["cluster30"].toInt()
        breaksAt(end, pace = 100_000) { status(403) }
        open()
        bench.runUntil("the picture stands") { bench.outage.wasReady && bench.exo.playbackState == Player.STATE_BUFFERING }
        assertTrue("it played what it had", bench.exo.currentPosition > 50_000)
        bench.runFor(55_000)
        assertEquals(listOf("refused"), bench.told)
        bench.runFor(6_000)
        assertEquals(listOf("refused", "over"), bench.told)
        // As in FileLoadsTest: about eighteen by the table.
        val asks = asked.count { it == end }
        assertTrue("$asks", asks in 9..45)
    }

    @Test
    fun `a start further on that can't be had fails with what the server said`() {
        val place = film["cluster40"].toInt()
        serve { if (it == place) status(403) else null }
        open(startMs = 80_000)
        assertEquals(403, failureOf(bench.runUntilError()).httpStatus)
        // Twice more, for the server may still have counted the connection before.
        val (all, parts) = asks(place)
        assertTrue("$ranges", all in 2..3 && parts in 0..2)
    }

    @Test
    fun `an index that can't be had is done without, whatever the server says`() {
        val parts = mapOf(403 to 1..2, 416 to 1..1)
        for ((code, tries) in mapOf(503 to 3..3, 404 to 1..1, 403 to 2..3, 416 to 1..1)) {
            serve { if (it == cues) status(code) else null }
            open()
            bench.runUntilReady()
            val (all, small) = asks(cues)
            assertTrue("$code: $ranges", all in tries && small in (parts[code] ?: 0..0))
            assertEquals("$code", true, bench.sources.lacksIndex)
            assertEquals("$code", true, bench.exo.isCurrentMediaItemSeekable)
            assertNoError()
            next()
        }
    }

    @Test
    fun `a server that still counts the connection before costs neither the index nor a jump, nor the next film`() {
        val place = film["cluster40"].toInt()
        // Each is asked for right after our last connection. The way back from the index isn't refused here: the picture may be
        // there by then or not, and only once it is the app hears of a refusal at once.
        val counts = ConcurrentHashMap.newKeySet<Int>().apply { addAll(listOf(cues, place)) }
        serve { if (counts.remove(it)) status(403) else null }
        open()
        bench.runUntilReady()
        assertEquals("$asked", true, bench.exo.isCurrentMediaItemSeekable)
        assertEquals("it has its index", false, bench.sources.lacksIndex)
        assertEquals("$asked", 2, asked.count { it == cues })
        assertEquals("the viewer hears nothing", emptyList<String>(), bench.told)
        bench.exo.seekTo(80_000)
        bench.runUntil("it goes on") { place in asked && bench.exo.playbackState == Player.STATE_READY }
        assertEquals("$asked", 2, asked.count { it == place })
        assertNoError()
        next()
        counts += 0
        open()
        bench.runUntilReady()
        assertEquals("$asked", 2, asked.count { it == 0 })
        assertNoError()
    }

    @Test
    fun `a server that only sends the whole film costs it the index`() {
        val gap = longFilm(CLUSTERS, gap = 5_000_000)
        origin.on(FILM) { MockResponse.Builder().body(Buffer().write(gap.bytes)).slowly(10_000).build() }
        open(gap)
        bench.runUntilReady()
        assertEquals(true, bench.sources.lacksIndex)
        assertEquals(true, bench.exo.isCurrentMediaItemSeekable)
        assertEquals("$asked", 1, asked.count { it == gap["cues"].toInt() })
        assertNoError()
    }

    @Test
    fun `a viewer's seek is no reason to give the film up, however long it takes`() {
        val far = longFilm(CLUSTERS, gap = 5_000_000, gapAfter = 30)
        val place = far["cluster40"].toInt()
        // From this place on it sends all of the film.
        serve(far) { if (it == place) MockResponse.Builder().body(Buffer().write(far.bytes)).build() else null }
        open(far)
        bench.runUntilReady()
        bench.exo.seekTo(80_000)
        bench.runUntil("it goes on") { place in asked && bench.exo.playbackState == Player.STATE_READY }
        assertEquals(80_000.0, bench.exo.currentPosition.toDouble(), 3_000.0)
        assertNoError()
    }
}
