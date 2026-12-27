package dev.akash.skyplayer.net

import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.previews.Tap
import java.io.IOException
import java.io.InterruptedIOException
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film"

/**
 * What a film has asked for ends, and is asked for over new connections: [RunningCalls], [SourceNetwork.startAfresh].
 */
@RunWith(RobolectricTestRunner::class)
internal class RunningCallsTest {
    @get:Rule
    val bench = NetworkBench()
    private val film = ByteArray(4 shl 20) { it.toByte() }

    /** So slow that nobody has all of it before a test is through with it: ten seconds. */
    private fun Origin.servesSlowly() =
        on(FILM) { Origin.part(film, it).throttleBody(1L shl 16, 160, TimeUnit.MILLISECONDS).build() }

    /** A loader that has begun to read, and rests. */
    private fun SourceNetwork.begins(origin: Origin, position: Long = 0): DataSource =
        file().createDataSource().also { it.begin(origin, position) }

    private fun DataSource.begin(origin: Origin, position: Long) {
        open(DataSpec.Builder().setUri(origin.at(FILM)).setPosition(position).build())
        assertEquals(1, read(ByteArray(1), 0, 1))
    }

    /** Reads until it breaks. */
    private fun DataSource.breaksWith(): IOException = assertThrows(IOException::class.java) {
        val into = ByteArray(1 shl 16)
        while (read(into, 0, into.size) != C.RESULT_END_OF_INPUT) Unit
    }

    private fun Origin.connections() = askedFor(FILM).map { it.connectionIndex }

    @Test
    fun `the next request has a connection of its own, though the loader that rests still holds the old one`() {
        for (protocol in listOf(Protocol.HTTP_1_1, Protocol.H2_PRIOR_KNOWLEDGE)) {
            bench.appClient = OkHttpClient.Builder().dns(Origin.names).protocols(listOf(protocol)).build()
            Origin(protocols = listOf(protocol)).use { origin ->
                origin.servesSlowly()
                val network = bench.open(sourceOf(origin.at(FILM)))
                val resting = network.begins(origin)
                repeat(2) {
                    network.startAfresh()
                    val next = network.begins(origin, 1_000)
                    assertEquals("$protocol ${origin.connections()}", it + 2, origin.connections().distinct().size)
                    next.close()
                }
                // As soon as it goes on it hears of it, and asks for the rest with the same source, as Media3's do.
                val error = resting.breaksWith()
                assertTrue("$protocol $error", error.has<HungUp>())
                resting.close()
                resting.begin(origin, 5_000)
                assertEquals("$protocol", 5_000, origin.asked.last().from())
                resting.close()
                network.close()
            }
        }
    }

    @Test
    fun `over HTTP2 the old connection is closed as soon as nobody reads from it any more`() {
        val lines = CopyOnWriteArrayList<Socket>()
        bench.appClient = OkHttpClient.Builder().dns(Origin.names).protocols(listOf(Protocol.H2_PRIOR_KNOWLEDGE))
            .addNetworkInterceptor {
                lines += checkNotNull(it.connection()).socket()
                it.proceed(it.request())
            }.build()
        Origin(protocols = listOf(Protocol.H2_PRIOR_KNOWLEDGE)).use { origin ->
            origin.servesSlowly()
            val network = bench.open(sourceOf(origin.at(FILM)))
            val resting = List(2) { network.begins(origin) }
            network.startAfresh()
            val next = network.begins(origin, 1_000)
            val (old, new) = lines.distinct()
            for (one in resting) {
                assertTrue(one.breaksWith().has<HungUp>())
                one.close()
            }
            waitUntil("the old one is closed") { old.isClosed }
            assertFalse(new.isClosed)
            // The open is over, and somebody still reads.
            network.close()
            next.close()
            waitUntil("the new one is closed") { new.isClosed }
        }
    }

    @Test
    fun `a request that broke by itself is no work of ours, not even after we have hung up on another`() {
        val origin = bench.origin
        origin.servesSlowly()
        origin.on("/breaks") {
            MockResponse.Builder().body("x".repeat(100_000)).onResponseBody(SocketEffect.CloseSocket()).build()
        }
        val network = bench.open(sourceOf(origin.at(FILM)))
        network.begins(origin)
        network.startAfresh()
        val error = assertThrows(IOException::class.java) { network.file().read(origin.at("/breaks")) }
        assertFalse("$error", error.has<HungUp>())
    }

    @Test
    fun `the app keeps its connections, also where the film goes over its client`() {
        val origin = bench.origin
        origin.servesSlowly()
        origin.serve("/app", "app".toByteArray())
        bench.interceptBy { Interceptor { it.proceed(it.request()) } }
        fun appAsks(): Int {
            val request = Request.Builder().url(origin.at("/app")).build()
            bench.appClient.newCall(request).execute().use { it.body.string() }
            return origin.askedFor("/app").last().connectionIndex
        }
        val network = bench.open(sourceOf(origin.at(FILM), handle = "x:1"))
        val resting = network.begins(origin)
        val before = appAsks()
        network.startAfresh()
        assertTrue(resting.breaksWith().has<HungUp>())
        network.begins(origin).close()
        assertEquals(2, origin.connections().distinct().size)
        assertEquals("the one it had", before, appAsks())
    }

    @Test
    fun `what the pictures on the seek bar read goes on, and their next request has a new connection`() {
        val origin = bench.origin
        origin.servesSlowly()
        origin.on("/part") {
            MockResponse.Builder().body("x".repeat(300_000)).throttleBody(10_000, 10, TimeUnit.MILLISECONDS).build()
        }
        val network = bench.open(sourceOf(origin.at(FILM)))
        val tap = Tap().apply { picture(isWanted = true) }
        val pictures = network.beside(tap, StreamKind.FILE)
        val resting = network.begins(origin)
        val theirs = pictures.file().createDataSource()
        theirs.open(DataSpec.Builder().setUri(origin.at("/part")).build())

        network.startAfresh()
        assertTrue(resting.breaksWith().has<HungUp>())
        val into = ByteArray(1 shl 16)
        var bytes = 0
        while (true) bytes += theirs.read(into, 0, into.size).takeIf { it != C.RESULT_END_OF_INPUT } ?: break
        assertEquals("all of it", 300_000, bytes)
        // Its connection is free again, but it is an old one.
        theirs.close()
        val old = origin.asked.map { it.connectionIndex }
        assertEquals("x".repeat(300_000), pictures.file().read(origin.at("/part")))
        assertFalse("$old", origin.asked.last().connectionIndex in old)
        tap.shut()
    }

    @Test
    fun `an open that is over keeps none of its own connections, and the app keeps its`() {
        val origin = bench.origin
        origin.serve("/small", "small".toByteArray())
        val lines = CopyOnWriteArrayList<Socket>()
        bench.appClient = bench.appClient.newBuilder().addNetworkInterceptor {
            lines += checkNotNull(it.connection()).socket()
            it.proceed(it.request())
        }.build()
        bench.interceptBy { Interceptor { it.proceed(it.request()) } }
        val network = bench.open(sourceOf(origin.at("/small"), handle = "x:1"))
        network.file().read(origin.at("/small"))
        network.startAfresh()
        network.file().read(origin.at("/small"))
        assertEquals(2, lines.distinct().size)
        assertFalse("it waits for the next request", lines.last().isClosed)

        network.close()
        waitUntil("its own is closed") { lines.last().isClosed }
        assertFalse(lines.first().isClosed)
    }

    @Test
    fun `it knows the last eight that run, and none that is over`() {
        val origin = bench.origin
        origin.serve("/small", "small".toByteArray())
        origin.on("/hangs") { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        val calls = RunningCalls()
        val client = calls.over(bench.appClient)
        fun call(path: String) = client.newCall(Request.Builder().url(origin.at(path)).build())

        call("/small").execute().use { it.body.string() }
        assertThrows(IOException::class.java) { call("/small").apply { cancel() }.execute() }
        assertEquals(emptyList<Call>(), calls.take())

        val hanging = List(10) { call("/hangs") }
        for (one in hanging) one.enqueue(Unheard)
        assertEquals(hanging.takeLast(8), calls.take())
        assertEquals("once", emptyList<Call>(), calls.take())
        for (one in hanging) one.cancel()

        val last = call("/hangs").apply { enqueue(Unheard) }
        calls.cancel()
        assertTrue(last.isCanceled())
        assertEquals(4, calls.hangUps)
    }

    @Test
    fun `who else hears of the client's requests goes on hearing of them`() {
        val origin = bench.origin
        origin.on("/hangs") { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        val (all, some) = RunningCalls() to RunningCalls()
        val client = some.over(all.over(bench.appClient))
        val call = client.newCall(Request.Builder().url(origin.at("/hangs")).build()).apply { enqueue(Unheard) }
        assertEquals(listOf(call) to listOf(call), all.take() to some.take())
        call.cancel()
    }

    @Test
    fun `whoever is interrupted while a request begins never asks`() {
        val origin = bench.origin
        origin.serve(FILM, film)
        val network = bench.open(sourceOf(origin.at(FILM)))
        val source = network.file().createDataSource()
        Thread.currentThread().interrupt()
        val error = assertThrows(IOException::class.java) { source.begin(origin, 0) }
        assertTrue("it stays so for whoever looks later", Thread.interrupted())
        assertTrue("$error", error.has<InterruptedIOException>() && !error.has<HungUp>())
        source.close()
        assertEquals(emptyList<Call>(), network.calls.take())
        source.begin(origin, 7)
        assertEquals(listOf(7), origin.asked.map { it.from() })
        source.close()
    }

    private object Unheard : Callback {
        override fun onFailure(call: Call, e: IOException) = Unit
        override fun onResponse(call: Call, response: Response) = response.close()
    }
}
