package dev.akash.skyplayer.errors

import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import dev.akash.skyplayer.extract.Mpeg1File
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.errors.ErrorBench.Companion.slowly
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.net.to
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.ByteArrayOutputStream
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import okio.Buffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film.mkv"
private const val CLUSTERS = 60

/** A gap that Media3 seeks over, and that is more than it may read through before the first picture. */
private const val GAP = 5_000_000

/** Films in one file, over a server that refuses, breaks off or ends too early. Media3's own player reads them. */
@RunWith(RobolectricTestRunner::class)
internal class FileLoadsTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = ErrorBench(net)
    private val origin get() = bench.origin
    private val film = longFilm(CLUSTERS)

    /** Where the film was asked for, request after request. */
    private val asked get() = origin.askedFor(FILM).map { it.from() ?: 0 }

    /**
     * How often the film was asked for from a place that [isOne] of those meant: for all from there on, and for a small part.
     * That comes after a refusal which may have been for the form of the request ([RangeForms]).
     */
    private fun asks(isOne: (from: Int) -> Boolean): Pair<Int, Int> {
        val (parts, all) = origin.askedFor(FILM).filter { isOne(it.from() ?: 0) }.partition { it.to() != null }
        return all.size to parts.size
    }

    private val ranges get() = origin.askedFor(FILM).map { it.headers["Range"] }

    private fun open(diskCacheBytes: Long = 0, isLiveHint: Boolean? = null, startMs: Long = 0) =
        bench.open(FILM, StreamKind.FILE, diskCacheBytes, isLiveHint, ErrorBench.TIMES, startMs)

    private fun serve(bytes: ByteArray = film.bytes, instead: (RecordedRequest) -> MockResponse?) =
        origin.on(FILM) { instead(it) ?: Origin.part(bytes, it).build() }

    private fun recovery(error: PlaybackException) = recoveryFrom(
        error,
        KnownOfOpen(
            wasReady = bench.outage.wasReady,
            end = bench.sources.end.ofData(hasShown = bench.outage.wasReady),
            startsAnew = bench.sources.end.facts.startsAnew,
            restartAfterMs = bench.outage.restartAfterMs(),
            firstFailure = bench.sources.rules?.firstFailure,
        ),
    )

    // A connection that can't be opened.

    @Test
    fun `after a viewer's seek it goes on from the place asked for, refused once or for ten seconds`() {
        val (end, cues) = film["cluster9"].toInt() to film["cues"].toInt()
        for (refusals in listOf(1, 5)) {
            val left = AtomicInteger(refusals)
            // The connection breaks and doesn't come back, so what is sought isn't there already.
            serve {
                when (val from = it.from() ?: 0) {
                    0, cues -> null
                    in 1..<end -> ErrorBench.brokenAt(end, film.bytes, it)
                    end -> ErrorBench.status(503)
                    else -> if (left.getAndDecrement() > 0) ErrorBench.status(503) else null
                }
            }
            open()
            bench.runUntil("it has come to the break") { end in asked && bench.outage.wasReady }
            bench.exo.seekTo(80_000)
            bench.runUntil("it goes on") { left.get() < 0 && bench.exo.playbackState == Player.STATE_READY }
            val place = film["cluster40"].toInt()
            assertEquals("$asked", refusals + 1, asked.count { it == place })
            assertEquals("$asked", place, asked.last())
            assertEquals(80_000.0, bench.exo.currentPosition.toDouble(), 3_000.0)
            bench.runUntilEnded()
            assertEquals(emptyList<PlaybackException>(), bench.errors)
            bench.close()
            origin.asked.clear()
        }
    }

    @Test
    fun `a film that breaks in the middle goes on from there`() {
        val end = film["cluster30"].toInt() + 5
        val breaks = AtomicInteger(1)
        serve { if (isMedia(it) && breaks.getAndDecrement() > 0) ErrorBench.brokenAt(end, film.bytes, it) else null }
        open()
        bench.runUntilEnded()
        assertEquals(listOf(0, film["cues"].toInt(), asked[2], end), asked)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertEquals(emptyList<String>(), bench.told)
    }

    @Test
    fun `a film on which we hang up again and again goes on from its byte each time, and nobody hears of it`() {
        serve { if (isMedia(it)) Origin.part(film.bytes, it).slowly(bytes = 500).build() else null }
        val failed = CopyOnWriteArrayList<FailedLoad>()
        open()
        bench.outage.onFailure = failed::add
        bench.runUntilReady()
        for (turn in 1..4) {
            val before = asked.size
            bench.network.startAfresh()
            bench.runUntil("it is asked for the $turn. time") { asked.size > before }
        }
        bench.runUntilEnded()
        val places = asked.drop(2)
        assertEquals("$asked", places.sorted(), places)
        val connections = origin.askedFor(FILM).takeLast(5).map { it.connectionIndex }
        assertEquals("a new one each time", connections.distinct(), connections)
        assertEquals(emptyList<FailedLoad>(), failed)
        assertEquals(emptyList<String>(), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    /** Whether it asks for what lies between a film's head and its index. */
    private fun isMedia(request: RecordedRequest) = (request.from() ?: 0) in 1..<film["cues"].toInt()

    @Test
    fun `a film goes on by itself after fifty seconds without its server`() {
        val end = film["cluster9"].toInt()
        val isGone = AtomicBoolean(true)
        serve {
            when {
                !isMedia(it) || !isGone.get() -> null
                it.from()!! < end -> ErrorBench.brokenAt(end, film.bytes, it)
                else -> ErrorBench.status(503)
            }
        }
        open()
        bench.runUntil("the picture stands") { bench.told.isNotEmpty() }
        bench.runFor(50_000)
        assertEquals(listOf("stands"), bench.told)
        isGone.set(false)
        bench.runUntilEnded()
        assertEquals(listOf("stands"), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertEquals("$asked", setOf(0, film["cues"].toInt(), asked[2], end), asked.toSet())
    }

    @Test
    fun `a film that is refused after a break plays on over it, and nobody sees it`() {
        val end = film["cluster30"].toInt()
        val refusals = AtomicInteger(5)
        serve {
            when {
                !isMedia(it) -> null
                it.from()!! < end -> ErrorBench.brokenAt(end, film.bytes, it, pace = 100_000)
                else -> if (refusals.getAndDecrement() > 0) ErrorBench.status(403) else null
            }
        }
        open()
        bench.runUntilEnded()
        assertEquals("$asked", listOf(0, film["cues"].toInt(), asked[2]) + List(6) { end }, asked)
        assertEquals(listOf("refused"), bench.told)
        assertEquals(1, bench.states.count { it == Player.STATE_BUFFERING })
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `a film that is refused for good is over a minute after what was loaded`() {
        val end = film["cluster30"].toInt()
        serve {
            when {
                !isMedia(it) -> null
                it.from()!! < end -> ErrorBench.brokenAt(end, film.bytes, it, pace = 100_000)
                else -> ErrorBench.status(403)
            }
        }
        open()
        bench.runUntil("the picture stands") { bench.outage.wasReady && bench.exo.playbackState == Player.STATE_BUFFERING }
        assertTrue("it played what it had", bench.exo.currentPosition > 50_000)
        bench.runFor(55_000)
        assertEquals(listOf("refused"), bench.told)
        bench.runFor(6_000)
        assertEquals(listOf("refused", "over"), bench.told)
        // By the table about eighteen, but its waits go by the real clock, which runs ahead of the player's on a busy
        // computer. Without them it would be far more. The table itself is OutageTest's matter.
        val asks = asked.count { it == end }
        assertTrue("$asks", asks in 9..45)
    }

    @Test
    fun `a dead server costs one more try, and a film that is gone none`() {
        for ((status, tries) in mapOf(503 to 2, 404 to 1, 410 to 1)) {
            origin.asked.clear()
            serve { ErrorBench.status(status) }
            open()
            bench.runUntilError()
            assertEquals("$status", tries, asked.size)
            assertEquals(status, failureOf(bench.errors.last()).httpStatus)
            bench.close()
        }
    }

    @Test
    fun `a start further on that can't be had fails, and Media3 doesn't go somewhere else`() {
        val gap = longFilm(CLUSTERS, GAP)
        // Only the index can be had behind the start.
        serve(gap.bytes) {
            val from = it.from() ?: 0
            if (from in 1..<gap["gap"].toInt()) ErrorBench.status(403) else null
        }
        open(startMs = 80_000)
        val error = bench.runUntilError()
        assertEquals(FailureKindMessage.EXPIRED, (recovery(error) as Recovery.GiveUp).failure.kind)
        // Twice more, for the server may still have counted the connection before.
        val (all, parts) = asks { it in 1..<gap["gap"].toInt() && it != gap["cluster0"].toInt() + 8 }
        assertTrue("$ranges", all in 2..3 && parts in 0..2)
    }

    @Test
    fun `an index that can't be had is done without, whatever the server says`() {
        val gap = longFilm(CLUSTERS, GAP)
        val place = gap["cues"].toInt()
        // One that refuses may still count the connection before.
        val parts = mapOf(403 to 1..2, 416 to 1..1)
        for ((status, tries) in mapOf(503 to 3..3, 404 to 1..1, 403 to 2..3, 416 to 1..1)) {
            for (hasLength in listOf(true, false)) {
                origin.asked.clear()
                origin.on(FILM) {
                    when {
                        it.from() == place -> ErrorBench.status(status)
                        hasLength -> Origin.part(gap.bytes, it).build()
                        else -> Origin.withoutLength(gap.bytes, it)
                    }
                }
                open()
                bench.runUntilReady()
                // Without a length the reader begins at the start, and goes there once more.
                val more = if (hasLength) 0 else 1
                val (all, small) = asks { it == place }
                val smallTries = parts[status]?.let { it.first..it.last + more } ?: 0..0
                assertTrue("$status: $ranges", all - more in tries && small in smallTries)
                assertEquals(true, bench.sources.lacksIndex)
                assertEquals(true, bench.exo.isCurrentMediaItemSeekable)
                assertEquals(emptyList<PlaybackException>(), bench.errors)
                bench.close()
            }
        }
    }

    @Test
    fun `on the way back from the index it goes to the place asked for`() {
        val gap = longFilm(CLUSTERS, GAP)
        var refusals = 1
        serve(gap.bytes) {
            val from = it.from() ?: 0
            if (from in 1..<gap["gap"].toInt() && refusals-- > 0) ErrorBench.status(503) else null
        }
        open()
        bench.runUntilReady()
        assertEquals("$asked", listOf(0, gap["cues"].toInt(), asked[2], asked[2]), asked.take(4))
        assertEquals("it has its index", false, bench.sources.lacksIndex)
        assertEquals(true, bench.exo.isCurrentMediaItemSeekable)
    }

    @Test
    fun `refused there for longer than a start may take, it fails with what the server said`() {
        val gap = longFilm(CLUSTERS, GAP)
        serve(gap.bytes) { if ((it.from() ?: 0) in 1..<gap["gap"].toInt()) ErrorBench.status(503) else null }
        open()
        val failure = failureOf(bench.runUntilError())
        assertEquals(FailureKindMessage.NETWORK, failure.kind)
        assertEquals(503, failure.httpStatus)
        assertTrue("$asked", asked.count { it == asked[2] } in 3..4)
    }

    // All of the file in place of a part.

    @Test
    fun `a server that only sends the whole film costs it the index, not five megabytes`() {
        val gap = longFilm(CLUSTERS, GAP)
        for (hasLength in listOf(true, false)) {
            origin.on(FILM) {
                val all = Buffer().write(gap.bytes)
                val answer = MockResponse.Builder()
                (if (hasLength) answer.body(all) else answer.chunkedBody(all, 8_192)).build()
            }
            open()
            bench.runUntilReady()
            assertEquals(true, bench.sources.lacksIndex)
            assertEquals(true, bench.exo.isCurrentMediaItemSeekable)
            assertEquals(emptyList<PlaybackException>(), bench.errors)
            assertEquals(if (hasLength) 1 else 2, asked.count { it == gap["cues"].toInt() })
            bench.close()
            origin.asked.clear()
        }
    }

    /** The reader for these goes to the end first, to find out how long the film is. */
    @Test
    fun `nor does it cost a film of a Video CD more than the length`() {
        val film = ByteArrayOutputStream()
        for (i in 0L..99L) {
            film.write(Mpeg1File.pack(i * 200))
            film.write(Mpeg1File.packet(0xE0, Mpeg1File.sequence + Mpeg1File.group + Mpeg1File.picture(0, 1, size = 60_000), i * 200))
        }
        val bytes = film.toByteArray()
        for (hasLength in listOf(true, false)) {
            origin.on(FILM) {
                val all = Buffer().write(bytes)
                val answer = MockResponse.Builder()
                (if (hasLength) answer.body(all) else answer.chunkedBody(all, 8_192)).build()
            }
            // With no length from either side it would be a channel, whose end is a broken connection.
            open(isLiveHint = false)
            bench.runUntilReady()
            assertEquals(false, bench.exo.isCurrentMediaItemSeekable)
            bench.runUntilEnded()
            assertEquals(19_800.0, bench.exo.currentPosition.toDouble(), 1_000.0)
            assertEquals(emptyList<PlaybackException>(), bench.errors)
            // The start, the end, which is refused, and the start again: once for Media3, and once for the reader.
            assertEquals("$asked", if (hasLength) 1 else 0, asked.count { it > 0 })
            assertTrue("$asked", asked.size <= 4)
            bench.close()
            origin.asked.clear()
        }
    }

    /** The server sends parts of [film] until the request comes at which it [changes]. From then on it sends all of it. */
    private fun sendsPartsUntil(film: ByteArray, changes: (from: Int) -> Boolean) {
        var isWhole = false
        serve(film) {
            isWhole = isWhole || changes(it.from() ?: 0)
            if (isWhole) MockResponse.Builder().body(Buffer().write(film)).build() else null
        }
    }

    /** A film that breaks off in the middle, some megabytes in. From then on the server sends all of it. Gives the place. */
    private fun breaksOffFar(): Int {
        val far = longFilm(CLUSTERS, GAP, gapAfter = 30)
        val end = far["cluster40"].toInt()
        var isBroken = false
        serve(far.bytes) {
            when {
                isBroken -> MockResponse.Builder().body(Buffer().write(far.bytes)).build()
                (it.from() ?: 0) in 1..<far["cues"].toInt() -> {
                    isBroken = true
                    // The gap is large.
                    ErrorBench.brokenAt(end, far.bytes, it, pace = 100_000)
                }
                else -> null
            }
        }
        return end
    }

    @Test
    fun `where a film breaks off and only all of it can be had, it is read through to there`() {
        val end = breaksOffFar()
        open()
        bench.runUntilEnded()
        assertEquals("$asked", 1, asked.count { it == end })
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertEquals(emptyList<String>(), bench.told)
    }

    @Test
    fun `where that would take too long, it plays what it has, and fails with the reason`() {
        val end = breaksOffFar()
        bench.open(FILM, StreamKind.FILE, times = ErrorBench.times(restBytes = 4_000_000), startMs = 0)
        val error = bench.runUntilError()
        assertTrue("what it had was played", bench.exo.currentPosition > 70_000)
        assertEquals(FailureKindMessage.WHOLE_FILE_ONLY, (recovery(error) as Recovery.GiveUp).failure.kind)
        assertEquals("$asked", setOf(end), asked.drop(3).toSet())
    }

    @Test
    fun `an ExoPlayer that is built anew without a break reads through to where the film was`() {
        val far = longFilm(CLUSTERS, GAP, gapAfter = 30)
        var isSecond = false
        sendsPartsUntil(far.bytes) { isSecond && it >= far["cluster30"] && it < far["cues"] }
        open()
        bench.runUntilReady()
        bench.exo.release()
        isSecond = true
        bench.build(startMs = 80_000)
        bench.runUntil("it goes on") { bench.exo.playbackState == Player.STATE_READY }
        assertEquals(80_000.0, bench.exo.currentPosition.toDouble(), 3_000.0)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `a viewer's seek is no reason to give the film up, however long it takes`() {
        val far = longFilm(CLUSTERS, GAP, gapAfter = 30)
        val place = far["cluster40"].toInt()
        sendsPartsUntil(far.bytes) { it == place }
        open()
        bench.runUntilReady()
        bench.exo.seekTo(80_000)
        bench.runUntil("it goes on") { place in asked && bench.exo.playbackState == Player.STATE_READY }
        assertEquals(80_000.0, bench.exo.currentPosition.toDouble(), 3_000.0)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    // What the end of the data means: decision 13.

    private fun bothWays(test: (diskCacheBytes: Long) -> Unit) {
        for (bytes in listOf(0L, 10_000_000L)) {
            test(bytes)
            bench.close()
            origin.asked.clear()
            bench.errors.clear()
            bench.states.clear()
        }
    }

    @Test
    fun `a channel whose server hangs up is no end, and is prepared anew from its start`() = bothWays { cache ->
        val radio = sound(5)
        // An end that comes before Media3 knows the tracks would be an error before the first picture.
        origin.on(FILM) { Origin.withoutLength(radio, it).newBuilder().slowly(bytes = 500).build() }
        open(cache)
        repeat(3) {
            val error = bench.runUntilError()
            assertEquals(Recovery.PrepareAnew(fromStart = true, afterMs = 0), recovery(error))
            bench.exo.seekToDefaultPosition()
            bench.exo.prepare()
            bench.runUntilReady()
        }
        assertTrue("never the end", Player.STATE_ENDED !in bench.states)
        assertEquals(setOf(0), asked.toSet())
        assertTrue("no minute was needed", "over" !in bench.told)
    }

    @Test
    fun `where the app knows that it is a film, that is its end, once the server has nothing behind it`() = bothWays { cache ->
        val film = sound(5)
        origin.on(FILM) { Origin.withoutLength(film, it) }
        open(cache, isLiveHint = false)
        bench.runUntilEnded()
        assertEquals(listOf(0, film.size), asked)
    }

    @Test
    fun `a film without a length that breaks off goes on at that byte`() = bothWays { cache ->
        val end = film["cluster20"].toInt()
        val breaks = AtomicInteger(1)
        origin.on(FILM) {
            val isCut = isMedia(it) && breaks.getAndDecrement() > 0
            Origin.withoutLength(if (isCut) film.bytes.copyOf(end) else film.bytes, it)
        }
        open(cache)
        bench.runUntilEnded()
        assertTrue("$asked", end in asked)
        assertEquals(End.END, bench.sources.end.ofData(hasShown = true))
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `where a tenth is missing at most, that is the end, also in the middle of a sample`() = bothWays { cache ->
        for (cut in listOf(film["cluster55"].toInt(), film["cluster55"].toInt() - 2)) {
            for (hasLength in listOf(true, false)) {
                val bytes = film.bytes.copyOf(cut)
                origin.on(FILM) { if (hasLength) Origin.part(bytes, it).slowly().build() else ends(bytes, it) }
                open(cache)
                bench.runUntil("all is shown") {
                    bench.exo.playbackState == Player.STATE_ENDED || areThrough(bench.renderers) || bench.errors.size > 0
                }
                val end = "cut at $cut, $hasLength: ${bench.exo.currentPosition}, ${bench.errors.map { it.causes().toList() }}"
                assertTrue(end, bench.exo.currentPosition > 100_000)
                assertEquals(End.END, bench.sources.end.ofData(hasShown = true))
                bench.errors.lastOrNull()?.let { assertEquals(Recovery.Ended, recovery(it)) }
                bench.errors.clear()
                bench.close()
            }
        }
        open(cache)
    }

    /** As a server that doesn't name a length, and has nothing behind the last byte. */
    private fun ends(bytes: ByteArray, request: RecordedRequest): MockResponse =
        if ((request.from() ?: 0) >= bytes.size) Origin.part(bytes, request).build()
        else Origin.withoutLength(bytes, request).newBuilder().slowly().build()

    @Test
    fun `a file that was cut off fails where its data ends`() = bothWays { cache ->
        for (cut in listOf(film["cluster30"].toInt(), film["cluster30"].toInt() - 2)) {
            val bytes = film.bytes.copyOf(cut)
            origin.on(FILM) { Origin.part(bytes, it).slowly().build() }
            open(cache)
            bench.runUntil("all is shown") { areThrough(bench.renderers) || bench.errors.size > 0 }
            assertTrue("not before", bench.exo.currentPosition > 55_000)
            assertNotEquals(Player.STATE_ENDED, bench.exo.playbackState)
            assertEquals(End.CUT_OFF, bench.sources.end.ofData(hasShown = true))
            bench.errors.lastOrNull()?.let {
                assertEquals(FailureKindMessage.SOURCE, (recovery(it) as Recovery.GiveUp).failure.kind)
            }
            bench.errors.clear()
            bench.close()
        }
        open(cache)
    }

    @Test
    fun `an end before anything was shown fails`() = bothWays { cache ->
        for (cut in listOf(film["cluster0"].toInt() + 20, film["tracks"].toInt() + 30)) {
            serve(film.bytes.copyOf(cut)) { null }
            open(cache)
            val error = bench.runUntilError()
            assertEquals(FailureKindMessage.SOURCE, (recovery(error) as Recovery.GiveUp).failure.kind)
            bench.close()
        }
        open(cache)
    }

    @Test
    fun `an empty film is asked for once more, and then it fails`() = bothWays { cache ->
        origin.on(FILM) { Origin.withoutLength(ByteArray(0), it) }
        open(cache)
        bench.runUntilError()
        assertEquals(listOf(0, 0), asked)
        assertEquals(FailureKindMessage.NETWORK, failureOf(bench.errors.last()).kind)
    }

    // Letting go.

    @Test
    fun `letting go of the player ends a wait for the server`() {
        val end = film["cluster9"].toInt()
        serve {
            when {
                !isMedia(it) -> null
                it.from()!! < end -> ErrorBench.brokenAt(end, film.bytes, it)
                else -> ErrorBench.status(503)
            }
        }
        bench.open(FILM, StreamKind.FILE, times = OutageTimes(firstMs = 0, againMs = listOf(0, 3_600_000)))
        bench.runUntil("it waits") { loaders().any { it.state == Thread.State.TIMED_WAITING } }
        bench.exo.release()
        bench.runUntil("no loader is left") { loaders().none { it.state == Thread.State.TIMED_WAITING } }
        assertArrayEquals(emptyArray(), bench.errors.toTypedArray())
    }

    private fun loaders() = Thread.getAllStackTraces().filter { (_, calls) ->
        calls.any { it.className == Outage::class.java.name && it.methodName == "pause" }
    }.keys
}
