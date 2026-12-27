package dev.akash.skyplayer.net

import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.datasource.okhttp.OkHttpDataSource
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.faultOf
import dev.akash.skyplayer.errors.isCancelled
import java.io.IOException
import java.net.Socket
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import okhttp3.Protocol
import okio.Buffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film.mkv"

/** Where a server falls silent. Its five seconds are [SHORT_MS] here. */
@RunWith(RobolectricTestRunner::class)
internal class SecondAskTest {
    @get:Rule
    val net = NetworkBench()

    @get:Rule
    val bench = ErrorBench(net)
    private val origin get() = net.origin
    private val film = ByteArray(40_000) { (it * 7 + it / 256 * 13).toByte() }
    private val mayAsk = AtomicBoolean(true)

    /** What was asked for, in order: "from-to", as the request says it. */
    private val asked get() = origin.askedFor(FILM).map { it.headers["Range"]?.removePrefix("bytes=") ?: "all" }

    /** Over [cronet], or without one over OkHttp. What the bench has is asked for its Cronet once in a test, so this is another. */
    private fun network(cronet: FakeCronet? = null): SourceNetwork {
        val stacks = HttpStacks(net.context, { cronet }, { Origin.names.lookup(it) }, { net.appClient }, { Pauses(SHORT_MS) }) { _, _ -> }
        val network = stacks.open(sourceOf(origin.at(FILM), StreamKind.FILE), doh = null, diskCacheBytes = 0)
        assertEquals(if (cronet == null) NetworkStack.OKHTTP else NetworkStack.CRONET, network.stack)
        return network
    }

    private fun source(network: SourceNetwork = network()): DataSource =
        network.file(isStored = true, mayAskTwice = mayAsk::get).createDataSource()

    /** What is asked for, of which so many [bytes] come, and the rest [afterMs] later. */
    private fun silent(request: RecordedRequest, bytes: Long, afterMs: Long = 20_000): MockResponse =
        Origin.part(film, request).throttleBody(bytes, afterMs, TimeUnit.MILLISECONDS).build()

    private fun DataSource.all(from: Long = 0): ByteArray = try {
        open(DataSpec.Builder().setUri(origin.at(FILM)).setPosition(from).build())
        DataSourceUtil.readToEnd(this)
    } finally {
        DataSourceUtil.closeQuietly(this)
    }

    private fun assertFilm(bytes: ByteArray, from: Int = 0) =
        assertTrue("${bytes.size} bytes", film.copyOfRange(from, film.size).contentEquals(bytes))

    private fun lasts(what: () -> Unit): Long {
        val sinceNs = System.nanoTime()
        what()
        return (System.nanoTime() - sinceNs) / 1_000_000
    }

    @After
    fun `no second request is left`() {
        val threads = { Thread.getAllStackTraces().keys.count { it.isAlive && it.name == "SkyPlayer second" } }
        waitUntil("the second requests are over") { threads() == 0 }
    }

    @Test
    fun `a server that falls silent in the middle is asked for the rest beside it, over both stacks`() {
        for (cronet in listOf(null, FakeCronet())) {
            origin.asked.clear()
            origin.on(FILM) { if (it.from() == null) silent(it, 10_000) else Origin.part(film, it).build() }
            val ms = lasts { assertFilm(source(network(cronet)).all()) }
            assertEquals(listOf("all", "10000-39999"), asked)
            assertTrue("$ms", ms < 10_000)
        }
    }

    @Test
    fun `it is asked again each time, and never for what is here`() {
        origin.on(FILM) { if ((it.from() ?: 0) < 30_000) silent(it, 10_000) else Origin.part(film, it).build() }
        assertFilm(source().all(from = 5_000).let { film.copyOf(5_000) + it })
        assertEquals(listOf("5000-", "15000-39999", "25000-39999", "35000-39999"), asked)
    }

    @Test
    fun `where no answer comes the second one's is taken`() {
        var requests = 0
        origin.on(FILM) {
            if (++requests == 1) Origin.part(film, it).headersDelay(20, TimeUnit.SECONDS).build() else Origin.part(film, it).build()
        }
        assertFilm(source().all(from = 7).let { film.copyOf(7) + it })
        assertEquals(listOf("7-", "7-"), asked)
    }

    @Test
    fun `whoever is only slow is read on, and has twice that time from then on`() {
        origin.on(FILM) {
            if (it.from() == null) silent(it, 14_000, afterMs = SHORT_MS * 2)
            else Origin.part(film, it).headersDelay(SHORT_MS * 2, TimeUnit.MILLISECONDS).build()
        }
        // The second one needs as long as the first, which has its next piece sooner.
        val network = network()
        assertFilm(source(network).all())
        assertEquals("one for the first pause, and none for the next", 2, asked.size)
        assertFilm(source(network).all())
        assertEquals("nor in the next request", 3, asked.size)
    }

    @Test
    fun `pauses that are shorter say nothing`() {
        origin.on(FILM) { silent(it, 10_000, afterMs = SHORT_MS / 2) }
        assertFilm(source().all())
        assertEquals(1, asked.size)
    }

    @Test
    fun `where a server refuses the second one the silent first ends, and the next has twice that time, over both stacks`() {
        for (cronet in listOf(null, FakeCronet())) {
            origin.asked.clear()
            origin.on(FILM) {
                when (asked.size) {
                    1 -> silent(it, 15_000)
                    2 -> MockResponse.Builder().code(429).build()
                    else -> silent(it, 5_000, afterMs = SHORT_MS * 3 / 2)
                }
            }
            val network = network(cronet)
            val ms = lasts {
                val error = assertThrows(HttpDataSourceException::class.java) { source(network).all() }
                assertEquals(LoadFault.CONNECTION, faultOf(error))
                assertFalse("whoever reads the film goes on", isCancelled(error))
            }
            assertTrue("$ms", ms < 10_000)
            assertFalse("the thread is no longer told to stop", Thread.interrupted())
            assertFilm(source(network).all(from = 15_000), from = 15_000)
            assertEquals("and it isn't asked twice again", listOf("all", "15000-39999", "15000-"), asked)
        }
    }

    @Test
    fun `nothing goes over the silent session of Cronet, unless the server may refuse OkHttp itself`() {
        for ((status, overCronet) in listOf(429 to 2, 403 to 3)) {
            origin.asked.clear()
            origin.on(FILM) {
                when (asked.size) {
                    2 -> silent(it, 15_000)
                    3 -> MockResponse(code = status)
                    else -> Origin.part(film, it).build()
                }
            }
            val cronet = FakeCronet()
            val network = network(cronet)
            assertFilm(source(network).all())
            assertThrows(HttpDataSourceException::class.java) { source(network).all() }
            assertFilm(source(network).all(from = 15_000), from = 15_000)
            assertEquals("$status", overCronet, cronet.requests.size)
        }
    }

    @Test
    fun `the silent first ends there also while nobody may ask twice`() {
        origin.on(FILM) {
            if (asked.size != 2) silent(it, 15_000)
            else MockResponse.Builder().code(429).build().also { mayAsk.set(false) }
        }
        val ms = lasts { assertThrows(HttpDataSourceException::class.java) { source().all() } }
        assertTrue("$ms", ms < 10_000)
    }

    @Test
    fun `a number that says nothing of how many it takes ends nothing, and it isn't asked twice again`() {
        for (status in listOf(400, 404, 410, 416, 500)) {
            origin.asked.clear()
            origin.on(FILM) {
                if (asked.size == 2) MockResponse.Builder().code(status).build()
                else silent(it, 15_000, afterMs = SHORT_MS * 3)
            }
            val network = network()
            assertFilm(source(network).all())
            assertFilm(source(network).all())
            assertEquals("$status", listOf("all", "15000-39999", "all"), asked)
        }
    }

    @Test
    fun `nor does a 403 before a second answer, as the link may be good for one request`() {
        origin.on(FILM) {
            when (asked.size) {
                2 -> MockResponse.Builder().code(403).build()
                4 -> silent(it, 15_000)
                else -> silent(it, 15_000, afterMs = SHORT_MS * 3)
            }
        }
        val network = network()
        assertFilm(source(network).all())
        assertFilm(source(network).all())
        val ms = lasts { assertThrows(HttpDataSourceException::class.java) { source(network).all() } }
        assertTrue("$ms", ms < 10_000)
        assertEquals(listOf("all", "15000-39999", "all", "all"), asked)
    }

    @Test
    fun `a server that refuses what follows a connection of ours takes one, too, and isn't asked twice for that`() {
        for ((status, cronet) in listOf(429 to null, 503 to null, 509 to null, 503 to FakeCronet())) {
            origin.asked.clear()
            origin.on(FILM) {
                when (asked.size) {
                    2 -> MockResponse(code = status)
                    3 -> silent(it, 15_000)
                    else -> Origin.part(film, it).build()
                }
            }
            val network = network(cronet)
            assertFilm(source(network).all())
            assertThrows(InvalidResponseCodeException::class.java) { source(network).all() }
            // As the film's rules have it from then on.
            mayAsk.set(false)
            val ms = lasts { assertThrows(HttpDataSourceException::class.java) { source(network).all() } }
            assertTrue("$status: $ms", ms < 10_000)
            assertFilm(source(network).all(from = 15_000), from = 15_000)
            assertEquals("$status", listOf("all", "all", "all", "15000-"), asked)
            // Nothing has shown that the server takes OkHttp.
            if (cronet != null) assertEquals(4, cronet.requests.size)
            mayAsk.set(true)
        }
    }

    @Test
    fun `a refusal says nothing of that where none of ours was before it, or where it may be about the request`() {
        origin.on(FILM) {
            when (asked.size) {
                1 -> MockResponse(code = 503)
                2 -> silent(it, 15_000)
                else -> Origin.part(film, it).build()
            }
        }
        val network = network()
        assertThrows(InvalidResponseCodeException::class.java) { source(network).all() }
        assertFilm(source(network).all())
        assertEquals(listOf("all", "all", "15000-39999"), asked)

        val pauses = Pauses()
        for (status in listOf(403, 404, 416, 500)) {
            pauses.wasRefusedAfterOne(status)
            pauses.answered()
            assertFalse("$status", pauses.takesOne)
        }
    }

    @Test
    fun `nor one after which it lets nobody in for long, as it may have had enough of us`() {
        for ((afterMs, takesOne) in listOf(5_000L to true, 5_001L to false)) {
            var nowMs = 0L
            val pauses = Pauses(nowMs = { nowMs })
            pauses.wasRefusedAfterOne(509)
            assertFalse("not before the next one is answered", pauses.takesOne)
            nowMs = afterMs
            repeat(2) { pauses.answered() }
            assertEquals("$afterMs", takesOne, pauses.takesOne)
            assertEquals("$afterMs", takesOne, pauses.refusesTwo)
        }
    }

    @Test
    fun `until its answer such a server has twice that time from the first`() {
        origin.on(FILM) {
            if (asked.size > 1) MockResponse.Builder().code(429).build()
            else Origin.part(film, it).headersDelay(SHORT_MS * 3 / 2, TimeUnit.MILLISECONDS).build()
        }
        assertFilm(source().all())
        assertEquals(2, asked.size)
    }

    @Test
    fun `once the next connection has brought much the time is as it was`() {
        val pauses = Pauses(leastMs = 5_000)
        assertEquals(listOf(5_000L, 10_000L), listOf(true, false).map(pauses::cutMs))
        pauses.cut()
        pauses.came((8 shl 20) - 1)
        assertEquals(listOf(10_000L, 20_000L), listOf(true, false).map(pauses::cutMs))
        pauses.came(1)
        assertEquals(5_000L, pauses.cutMs(hasAnswered = true))
        pauses.cut()
        pauses.came(8 shl 20)
        assertEquals("one that needs it again rests now and then", 10_000L, pauses.cutMs(hasAnswered = true))
    }

    @Test
    fun `whoever is to stop in that moment still hears of it where no interrupt ends a request`() {
        val http = OkHttpDataSource.Factory(net.appClient).createDataSource()
        for ((asker, isLeft) in listOf(Asker(http, hangUp = {}) to true, Asker(http) to false)) {
            Thread.currentThread().interrupt()
            asker.forgetsTheSign()
            assertEquals(isLeft, Thread.interrupted())
        }
    }

    @Test
    fun `a film goes on over the next connection to a server that takes one`() {
        net.leastPauseMs = SHORT_MS
        origin.on(FILM) {
            when (asked.size) {
                1 -> silent(it, 100)
                2 -> MockResponse.Builder().code(503).build()
                else -> Origin.part(film, it).build()
            }
        }
        val ms = lasts {
            bench.open(FILM, times = ErrorBench.TIMES)
            // It has no tracks yet, so Media3 asks again, by the clock that only the bench moves.
            bench.runUntil("it is asked again") { asked.size > 2 }
        }
        assertTrue("$ms", ms < 10_000)
        bench.close()
    }

    /** Its first connection has 10,000 bytes, and ends when the second one comes. That one's answer comes [afterMs] later. */
    private fun breaksForTheSecond(afterMs: Long) {
        lateinit var first: Socket
        origin.on(FILM) {
            if (it.from() == null) {
                first = origin.sockets.last()
                silent(it, 10_000)
            } else {
                first.close()
                Origin.part(film, it).headersDelay(afterMs, TimeUnit.MILLISECONDS).build()
            }
        }
    }

    @Test
    fun `a server that ends the first connection for the second one costs nothing, over both stacks`() {
        for (cronet in listOf(null, FakeCronet())) {
            origin.asked.clear()
            breaksForTheSecond(afterMs = SHORT_MS / 2)
            assertFilm(source(network(cronet)).all())
            assertEquals(2, asked.size)
        }
    }

    @Test
    fun `a broken connection is told soon, though the second one says nothing`() {
        breaksForTheSecond(afterMs = 20_000)
        val ms = lasts { assertThrows(IOException::class.java) { source().all() } }
        assertTrue("$ms", ms < 10_000)
        assertEquals(2, asked.size)
    }

    @Test
    fun `another file, or another part of it, is none`() {
        val other = ByteArray(50_000) { 1 }
        val answers = listOf<(RecordedRequest) -> MockResponse.Builder>(
            { Origin.range(other, it.from()!!, it.to()!!) },
            // The whole of another one, for whoever doesn't know of ranges.
            { MockResponse.Builder().body(Buffer().write(other)) },
            { Origin.range(film, 0, it.to()!! - it.from()!!) },
        )
        for (answer in answers) for (from in listOf(0, 7)) {
            origin.asked.clear()
            var requests = 0
            origin.on(FILM) { if (++requests == 1) silent(it, 15_000, afterMs = SHORT_MS * 3) else answer(it).build() }
            assertFilm(source().all(from.toLong()), from)
            assertTrue("$asked", asked.size > 1)
        }
    }

    @Test
    fun `what is read through up to the place is no silence, over both stacks`() {
        for (cronet in listOf(null, FakeCronet())) {
            origin.asked.clear()
            origin.on(FILM) {
                MockResponse.Builder().body(Buffer().write(film)).throttleBody(5_000, SHORT_MS / 2, TimeUnit.MILLISECONDS).build()
            }
            assertFilm(source(network(cronet)).all(from = 35_000), from = 35_000)
            assertEquals(1, asked.size)
        }
    }

    @Test
    fun `nor does what is asked for after a silent one has ended`() {
        overHttp2 { origin ->
            origin.on(FILM) {
                when (origin.askedFor(FILM).size) {
                    1 -> silent(it, 15_000)
                    2 -> MockResponse.Builder().code(429).build()
                    else -> Origin.part(film, it).build()
                }
            }
            net.leastPauseMs = SHORT_MS
            val source = source(net.open(sourceOf(origin.at(FILM), StreamKind.FILE)))
            val spec = DataSpec.Builder().setUri(origin.at(FILM)).build()
            source.open(spec)
            assertThrows(HttpDataSourceException::class.java) { DataSourceUtil.readToEnd(source) }
            source.close()
            source.open(spec.subrange(15_000))
            assertFilm(DataSourceUtil.readToEnd(source), from = 15_000)
            source.close()
            assertEquals(listOf(0, 1, 2), origin.askedFor(FILM).map { it.connectionIndex })
        }
    }

    private fun overHttp2(test: (Origin) -> Unit) {
        val http2 = listOf(Protocol.H2_PRIOR_KNOWLEDGE)
        net.appClient = net.appClient.newBuilder().protocols(http2).build()
        Origin(protocols = http2).use(test)
    }

    @Test
    fun `the second one never goes over a connection that both would share`() {
        overHttp2 { origin ->
            var requests = 0
            origin.on(FILM) {
                val answer = Origin.part(film, it)
                if (++requests == 1) answer.headersDelay(SHORT_MS * 5, TimeUnit.MILLISECONDS).build() else answer.build()
            }
            net.leastPauseMs = SHORT_MS
            val network = net.open(sourceOf(origin.at(FILM), StreamKind.FILE))
            val got = ByteArray(film.size)
            val source = source(network)
            source.open(DataSpec.Builder().setUri(origin.at(FILM)).build())
            DataSourceUtil.readToEnd(source).copyInto(got)
            source.close()
            assertFilm(got)
            assertEquals(listOf(0, 1), origin.askedFor(FILM).map { it.connectionIndex })
        }
    }

    @Test
    fun `once we hang up ourselves nothing goes over the second one's connection either`() {
        var requests = 0
        origin.on(FILM) { if (++requests == 1) silent(it, 10_000) else Origin.part(film, it).build() }
        val network = network()
        val source = source(network)
        repeat(2) { assertFilm(source.all()) }
        network.startAfresh()
        assertFilm(source.all())
        assertEquals(listOf(0, 1, 1, 2), origin.askedFor(FILM).map { it.connectionIndex })
    }

    @Test
    fun `what has no length is asked for once, and so is all where it isn't allowed`() {
        origin.on(FILM) {
            MockResponse.Builder().chunkedBody(Buffer().write(film), 1_000).throttleBody(15_000, SHORT_MS * 3, TimeUnit.MILLISECONDS)
                .build()
        }
        runCatching { source().all() }
        assertEquals(1, asked.size)

        origin.asked.clear()
        mayAsk.set(false)
        origin.on(FILM) { silent(it, 15_000, afterMs = SHORT_MS * 3) }
        assertFilm(source().all())
        assertEquals(1, asked.size)
    }

    @Test
    fun `a film's server is asked twice, but no channel's, and none that has turned us away`() {
        net.leastPauseMs = SHORT_MS
        for ((isLiveHint, isBusy) in listOf(null to false, false to false, true to false, null to true)) {
            val film = "/$isLiveHint-$isBusy.mkv"
            val asked = { origin.askedFor(film).map { it.headers["Range"] } }
            origin.on(film) { if (isBusy && asked().size == 1) MockResponse(code = 429) else silent(it, 100) }
            bench.open(film, isLiveHint = isLiveHint, times = ErrorBench.TIMES)
            // One that had no time is asked again by itself.
            val once = if (isBusy) 2 else 1
            waitUntil("it is asked") { asked().size == once }
            val isAskedTwice = isLiveHint != true && !isBusy
            if (isAskedTwice) waitUntil("it is asked twice") { asked().size > once } else Thread.sleep(SHORT_MS * 4)
            assertEquals("$film ${asked()}", isAskedTwice, asked().size > once)
            bench.close()
        }
    }

    @Test
    fun `what the film can do without is given up when it is silent, and not asked for twice, over both stacks`() {
        for (cronet in listOf(null, FakeCronet())) for (bytes in listOf(0L, 10_000L)) {
            origin.asked.clear()
            origin.on(FILM) {
                if (bytes == 0L) Origin.part(film, it).headersDelay(20, TimeUnit.SECONDS).build() else silent(it, bytes)
            }
            val source = source(network(cronet))
            val spec = DataSpec.Builder().setUri(origin.at(FILM)).setPosition(7).setCustomData(Spare).build()
            val ms = lasts {
                val error = assertThrows(IOException::class.java) { source.open(spec).let { DataSourceUtil.readToEnd(source) } }
                assertFalse("$error", isCancelled(error))
            }
            DataSourceUtil.closeQuietly(source)
            assertTrue("$ms", ms < 10_000)
            assertEquals(listOf("7-"), asked)
        }
    }

    @Test
    fun `whoever has enough and doesn't read has nobody to wait for`() {
        origin.on(FILM) { silent(it, 10_000, afterMs = SHORT_MS * 2) }
        val source = source()
        source.open(DataSpec.Builder().setUri(origin.at(FILM)).build())
        val piece = ByteArray(5_000)
        assertTrue(source.read(piece, 0, piece.size) > 0)
        Thread.sleep(SHORT_MS * 3)
        assertEquals(1, asked.size)
        source.close()
    }

    @Test
    fun `whoever goes elsewhere is through with both at once`() {
        origin.on(FILM) { silent(it, 10_000) }
        val network = network()
        val source = source(network)
        source.open(DataSpec.Builder().setUri(origin.at(FILM)).build())
        val reader = thread {
            assertThrows(IOException::class.java) { DataSourceUtil.readToEnd(source) }
            DataSourceUtil.closeQuietly(source)
        }
        // The second one has its first bytes at once, and is silent then: from there a third is asked.
        waitUntil("it is asked again") { asked.size == 3 }
        reader.interrupt()
        network.filmCalls.cancel()
        reader.join(2_000)
        assertTrue("it still waits", !reader.isAlive)
    }

    private companion object {
        const val SHORT_MS = 400L
    }
}
