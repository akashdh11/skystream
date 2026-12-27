package dev.akash.skyplayer.net

import android.content.Context
import androidx.media3.common.C
import androidx.media3.datasource.DataSpec
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.has
import java.io.IOException
import java.net.InetAddress
import java.net.SocketTimeoutException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import mockwebserver3.MockResponse
import mockwebserver3.MockResponseBody
import mockwebserver3.RecordedRequest
import okhttp3.Dns
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okio.BufferedSink
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film"
private const val LIST = "/list"

/**
 * Servers that take a request, and then say nothing any more: [SilentHosts], and what [SourceNetwork] does about it.
 */
@RunWith(RobolectricTestRunner::class)
internal class SilentHostsTest {
    private val origins = mutableListOf<Origin>()
    private val isOver = CountDownLatch(1)

    @After
    fun end() {
        isOver.countDown()
        origins.forEach(Origin::close)
    }

    private fun origin(protocol: Protocol, address: String = "127.0.0.1", port: Int = 0) =
        Origin(protocols = listOf(protocol), address = address, port = port).also { origins += it }

    /** Says nothing until the test is over, or gives the first half of its answer and then nothing. */
    private fun silence(inTheMiddle: Boolean): MockResponse {
        if (!inTheMiddle) isOver.await()
        return body(200_000) {
            it.write(ByteArray(100_000)).flush()
            isOver.await()
        }
    }

    private fun body(length: Long, write: (BufferedSink) -> Unit): MockResponse {
        val body = object : MockResponseBody {
            override val contentLength = length
            override fun writeTo(sink: BufferedSink) = write(sink)
        }
        return MockResponse.Builder().body(body).build()
    }

    /** A film's way to the server, which loses its patience sooner than in the app. */
    private fun network(protocol: Protocol, vararg addresses: String): SourceNetwork {
        val client = OkHttpClient.Builder()
            .protocols(listOf(protocol))
            .dns { addresses.map(InetAddress::getByName) }
            .readTimeout(2, TimeUnit.SECONDS)
            // On a busy Mac the second address would win now and then.
            .fastFallback(false)
            .build()
        return SourceNetwork(
            context = ApplicationProvider.getApplicationContext<Context>(),
            source = sourceOf("http://films.example$FILM"),
            stack = NetworkStack.OKHTTP,
            cronet = null,
            callbacks = Runnable::run,
            client = lazyOf(client),
            cache = null,
            isPoolOurs = true,
        ) {}
    }

    private fun SourceNetwork.read(address: String) = file().read(address)

    private fun SourceNetwork.assertSilent(address: String) {
        val error = assertThrows(IOException::class.java) { read(address) }
        assertTrue("$error", error.has<SocketTimeoutException>())
    }

    @Test
    fun `over HTTP2 the next request has another connection, and what runs beside the silent one goes on`() {
        val origin = origin(Protocol.H2_PRIOR_KNOWLEDGE)
        for (inTheMiddle in listOf(false, true)) {
            val turns = AtomicInteger()
            val mayEnd = CountDownLatch(1)
            origin.on(FILM) { if (turns.getAndIncrement() == 0) silence(inTheMiddle) else MockResponse(body = "film") }
            origin.on("/beside") {
                body(2) {
                    it.writeByte(1).flush()
                    mayEnd.await()
                    it.writeByte(2)
                }
            }
            val network = network(Protocol.H2_PRIOR_KNOWLEDGE, "127.0.0.1")
            val beside = network.file().createDataSource()
            beside.open(DataSpec.Builder().setUri(origin.at("/beside")).build())
            assertEquals(1, beside.read(ByteArray(2), 0, 2))

            origin.asked.clear()
            network.assertSilent(origin.at(FILM))
            assertEquals("film", network.read(origin.at(FILM)))
            val (silent, next) = origin.askedFor(FILM).map { it.connectionIndex }
            assertNotEquals("in the middle: $inTheMiddle", silent, next)
            mayEnd.countDown()
            assertEquals(1, beside.read(ByteArray(2), 0, 2))
            assertEquals(C.RESULT_END_OF_INPUT, beside.read(ByteArray(2), 0, 2))
            beside.close()
            // One silence, one new connection.
            assertEquals("film", network.read(origin.at(FILM)))
            assertEquals(next, origin.asked.last().connectionIndex)
        }
    }

    @Test
    fun `a host that falls silent over IPv6 is asked over IPv4 from then on`() {
        for (protocol in listOf(Protocol.H2_PRIOR_KNOWLEDGE, Protocol.HTTP_1_1)) {
            for (inTheMiddle in listOf(false, true)) {
                val good = origin(protocol)
                val silent = origin(protocol, "::1", good.port)
                good.serve(FILM, "film".toByteArray())
                // It has served something before, so OkHttp trusts this address.
                silent.serve(LIST, "list".toByteArray())
                silent.on(FILM) { silence(inTheMiddle) }
                val network = network(protocol, "::1", "127.0.0.1")
                assertEquals("list", network.read(good.at(LIST)))
                network.assertSilent(good.at(FILM))
                val what = "$protocol, in the middle: $inTheMiddle"
                assertEquals(what, "film", network.read(good.at(FILM)))
                // Also over the next connection.
                network.startAfresh()
                assertEquals(what, "film", network.read(good.at(FILM)))
                assertEquals(what, listOf(LIST, FILM) to listOf(FILM, FILM), silent.paths() to good.paths())
                network.close()
            }
        }
    }

    private fun Origin.paths() = asked.map { it.url.encodedPath }

    /** Silent once, and then good. */
    private fun Origin.fallsSilentOnce() {
        val turns = AtomicInteger()
        on(FILM) { request: RecordedRequest ->
            val isFirst = turns.getAndIncrement() == 0
            if (isFirst) silence(inTheMiddle = false) else Origin.part("film".toByteArray(), request).build()
        }
    }

    @Test
    fun `where IPv4 doesn't connect, or falls silent too, IPv6 has another chance`() {
        val protocol = Protocol.H2_PRIOR_KNOWLEDGE
        val alone = origin(protocol, "::1").apply { fallsSilentOnce() }
        network(protocol, "::1", "127.0.0.1").run {
            assertSilent(alone.at(FILM))
            assertThrows(IOException::class.java) { read(alone.at(FILM)) }
            assertEquals("film", read(alone.at(FILM)))
        }
        assertEquals(2, alone.asked.size)

        val second = origin(protocol).apply { fallsSilentOnce() }
        val first = origin(protocol, "::1", second.port).apply { fallsSilentOnce() }
        network(protocol, "::1", "127.0.0.1").run {
            repeat(2) { assertSilent(first.at(FILM)) }
            assertEquals("film", read(first.at(FILM)))
        }
        assertEquals(2 to 1, first.asked.size to second.asked.size)
    }

    /** Many a link is signed for the address that the viewer had, and that was the one over IPv6. */
    @Test
    fun `so it has where IPv4 refuses, and on another network`() {
        for (protocol in listOf(Protocol.H2_PRIOR_KNOWLEDGE, Protocol.HTTP_1_1)) {
            for (code in listOf(401, 403)) {
                val second = origin(protocol).apply { on(FILM) { MockResponse(code = code) } }
                val first = origin(protocol, "::1", second.port).apply { fallsSilentOnce() }
                val network = network(protocol, "::1", "127.0.0.1")
                network.assertSilent(first.at(FILM))
                // A 403 may also be for how the film was asked for. So a small part of it is asked for at once, over IPv6.
                if (code != 403) {
                    val error = assertThrows(IOException::class.java) { network.read(first.at(FILM)) }
                    assertEquals("$protocol", code, failureOf(error).httpStatus)
                }
                assertEquals("$protocol $code", "film", network.read(first.at(FILM)))
                assertEquals("$protocol $code", 2 to 1, first.asked.size to second.asked.size)
                network.close()
            }
            val good = origin(protocol).apply { serve(FILM, "film".toByteArray()) }
            val first = origin(protocol, "::1", good.port).apply { fallsSilentOnce() }
            val network = network(protocol, "::1", "127.0.0.1")
            network.assertSilent(first.at(FILM))
            network.startAfresh(isOtherNetwork = true)
            assertEquals("film", network.read(first.at(FILM)))
            assertEquals("$protocol, another network", 2 to 0, first.asked.size to good.asked.size)
            network.close()
        }
    }

    @Test
    fun `a host that has only IPv6 is asked over it again`() {
        val origin = origin(Protocol.HTTP_1_1, "::1").apply { fallsSilentOnce() }
        network(Protocol.HTTP_1_1, "::1").run {
            assertSilent(origin.at(FILM))
            assertEquals("film", read(origin.at(FILM)))
        }
    }

    @Test
    fun `of all other hosts OkHttp hears what the DNS says by itself`() {
        val said = Dns.SYSTEM.newCall(Dns.Request("films.example"))
        val dns = object : Dns {
            override fun lookup(hostname: String) = listOf("::1", "127.0.0.1").map(InetAddress::getByName)
            override fun newCall(request: Dns.Request) = said
        }
        val hosts = SilentHosts()
        assertSame(said, hosts.over(dns).newCall(Dns.Request("films.example")))
        assertEquals(dns.lookup("films.example"), hosts.over(dns).lookup("films.example"))
        assertEquals("or no two requests would share a connection", hosts.over(dns), hosts.over(dns))
        assertNotEquals(hosts.over(dns), SilentHosts().over(dns))
    }
}
