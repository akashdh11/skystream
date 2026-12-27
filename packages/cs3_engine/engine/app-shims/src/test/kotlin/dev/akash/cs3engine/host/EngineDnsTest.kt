package dev.akash.cs3engine.host

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.databind.ObjectMapper
import com.sun.net.httpserver.HttpServer
import dev.akash.cs3engine.stubs.MainThread
import okhttp3.Call
import okhttp3.Dns
import okhttp3.EventListener
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketAddress
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import javax.net.SocketFactory
import kotlin.concurrent.thread
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/** What the app says of a host, unless a test has it say something else. */
private const val APP = "203.0.113.1"

/** Where the system's DNS finds every host. */
private const val SYSTEM = "198.51.100.1"

private const val MINUTE = 60_000L

/**
 * DNS over HTTPS in the engine: the app is asked where a host is (plan NP-05, Task 15A). The test plays the app, through
 * [HostHooks.event], the system's DNS, the time, and the network: every address leads to one server on this machine,
 * unless a test has it refuse, or stay silent.
 */
class EngineDnsTest {
    /** The time, which only a test moves. */
    private class TestClock : EngineDns.Clock() {
        @Volatile
        private var now = 1_000_000L

        /** How long each lookup was to wait for the app, at most. */
        val waits = CopyOnWriteArrayList<Long>()

        override fun now(): Long = now

        override fun await(answered: CountDownLatch, ms: Long) {
            val end = now + ms
            waits += ms
            while (now < end && !answered.await(1, TimeUnit.MILLISECONDS)) { /* until the test moves the time, or answers */ }
        }

        @Synchronized
        fun advance(ms: Long) {
            now += ms
        }
    }

    /** The network, by address. */
    private inner class Network : SocketFactory() {
        /** Every address a connection was made to, in order. */
        val dialled = CopyOnWriteArrayList<String>()

        /** What happens to a connection to an address, before it is made: it may throw, or wait until the socket closes. */
        val before = ConcurrentHashMap<String, (closed: CountDownLatch) -> Unit>()

        /** The port on this machine that an address leads to, when it isn't the server's. */
        val ports = ConcurrentHashMap<String, Int>()

        override fun createSocket(): Socket = object : Socket() {
            private val closed = CountDownLatch(1)

            override fun connect(endpoint: SocketAddress, timeout: Int) {
                val address = (endpoint as InetSocketAddress).address.hostAddress
                dialled += address
                before[address]?.invoke(closed)
                super.connect(InetSocketAddress("127.0.0.1", ports[address] ?: server.address.port), timeout)
            }

            override fun close() {
                closed.countDown()
                super.close()
            }
        }

        override fun createSocket(host: String, port: Int): Socket = throw UnsupportedOperationException()
        override fun createSocket(host: String, port: Int, local: InetAddress, localPort: Int): Socket = throw UnsupportedOperationException()
        override fun createSocket(host: InetAddress, port: Int): Socket = throw UnsupportedOperationException()
        override fun createSocket(host: InetAddress, port: Int, local: InetAddress, localPort: Int): Socket = throw UnsupportedOperationException()

        fun refuse(address: String) {
            before[address] = { throw ConnectException("Connection refused") }
        }

        /** The address answers nothing at all; what is returned opens when a connection to it has begun. */
        fun silence(address: String): CountDownLatch {
            val begun = CountDownLatch(1)
            before[address] = { closed ->
                begun.countDown()
                closed.await()
                throw SocketException("Socket closed")
            }
            return begun
        }
    }

    private val mapper = ObjectMapper()
    private val clock = TestClock()
    private val network = Network()
    private val pool = Executors.newCachedThreadPool()
    private lateinit var server: HttpServer

    /** Every request the server got: its method and host. */
    private val requests = CopyOnWriteArrayList<String>()

    /** Where the server sends a request for a host instead, with status 307. */
    private val redirects = ConcurrentHashMap<String, String>()

    /** What the app says of a host as soon as it is asked; with none, the test answers ([question]). */
    private var app: ((host: String) -> String?)? = { APP }

    /** The questions the app has got: every one, and those not taken with [question] yet. */
    private val asked = CopyOnWriteArrayList<String>()
    private val questions = LinkedBlockingQueue<JsonNode>()

    /** What else the engine told the app. */
    private val events = CopyOnWriteArrayList<String>()

    /** The hosts the system's DNS was asked for. */
    private val system = CopyOnWriteArrayList<String>()
    private val lines = CopyOnWriteArrayList<String>()
    private val log = HostHooks.log

    private val client: OkHttpClient = client(OkHttpClient.Builder())

    /** One of the engine's own clients, on the test's network, made as the engine makes them. */
    private fun client(builder: OkHttpClient.Builder) = EngineDns.client(builder.socketFactory(network))

    @BeforeTest
    fun start() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/") { exchange ->
            val host = exchange.requestHeaders.getFirst("Host").substringBefore(':')
            exchange.requestBody.readBytes()
            requests += "${exchange.requestMethod} $host"
            val body = "from $host".toByteArray()
            val to = redirects[host]
            to?.let { exchange.responseHeaders.set("Location", it) }
            exchange.sendResponseHeaders(if (to == null) 200 else 307, body.size.toLong())
            exchange.responseBody.use { it.write(body) }
        }
        server.start()
        HostHooks.log = { lines += it }
        HostHooks.event = { json ->
            val event = mapper.readTree(json)
            if (event.path("event").asText() == "dnsRequest") {
                val host = event.path("host").asText()
                asked += host
                val answer = app
                if (answer == null) questions.put(event) else EngineDns.reply(event.path("rid").asLong(), answer(host))
            } else {
                events += json
            }
        }
        EngineDns.clock = clock
        EngineDns.system = Dns { host ->
            system += host
            listOf(address(SYSTEM, host))
        }
        EngineDns.set(true)
    }

    @AfterTest
    fun stop() {
        EngineDns.set(false)
        EngineDns.clock = EngineDns.Clock()
        EngineDns.system = Dns.SYSTEM
        HostHooks.event = {}
        HostHooks.log = log
        WebClearanceStore.clear()
        pool.shutdownNow()
        server.stop(0)
        for (line in lines) assertNamesNobody(line)
    }

    /** [text] holds no host of these tests, nor any address. */
    private fun assertNamesNobody(text: String?) {
        val line = text ?: return
        assertFalse(line.contains(".test"), line)
        assertFalse(Regex("""\d+\.\d+\.\d+\.\d+""").containsMatchIn(line), line)
    }

    private fun address(text: String, host: String): InetAddress =
        InetAddress.getByAddress(host, text.split('.').map { it.toInt().toByte() }.toByteArray())

    /** Where the engine's clients find [host]. */
    private fun find(host: String): String = EngineDns.lookup(host).single().hostAddress

    private fun <T> later(block: () -> T): CompletableFuture<T> = CompletableFuture.supplyAsync(block, pool)

    private fun <T> CompletableFuture<T>.now(): T = get(10, TimeUnit.SECONDS)

    /** The next question the app got: its number. */
    private fun question(host: String): Long {
        val event = assertNotNull(questions.poll(10, TimeUnit.SECONDS), "the app wasn't asked")
        assertEquals(host, event.path("host").asText())
        return event.path("rid").asLong()
    }

    private fun until(condition: () -> Boolean) {
        val end = System.nanoTime() + TimeUnit.SECONDS.toNanos(10)
        while (!condition()) {
            assertTrue(System.nanoTime() < end, "it never happened")
            Thread.sleep(1)
        }
    }

    private fun call(host: String, post: Boolean = false, client: OkHttpClient = this.client, scheme: String = "http"): Call =
        client.newCall(
            Request.Builder().url("$scheme://$host:${server.address.port}/").apply { if (post) post("a form".toRequestBody()) }.build(),
        )

    private fun Call.body(): String = execute().use { it.body.string() }

    // Who is asked.

    @Test
    fun `off, the app is asked nothing, and a connection that fails isn't tried again`() {
        EngineDns.set(false)
        assertEquals(SYSTEM, find("site.test"))
        network.refuse(SYSTEM)
        assertFailsWith<ConnectException> { call("site.test").body() }
        assertEquals(listOf(SYSTEM), network.dialled)
        assertEquals(emptyList(), asked)
    }

    @Test
    fun `on, a host is where the app says, and the system's DNS isn't asked`() {
        app = { host -> if (host == "one.test") "203.0.113.7" else "203.0.113.8" }
        assertEquals("from one.test", call("one.test").body())
        assertEquals("from two.test", call("two.test").body())
        assertEquals(listOf("203.0.113.7", "203.0.113.8"), network.dialled)
        assertEquals(listOf("one.test", "two.test"), asked)
        assertEquals(emptyList(), system)
    }

    @Test
    fun `the names only a home network or this device knows are the system's`() {
        val near = listOf("localhost", "nas", "app.localhost", "printer.local", "NAS.Lan", "tv.home.arpa", "db.internal", "nas.local.", "::1")
        for (host in near) assertEquals(SYSTEM, find(host), host)
        assertEquals(near, system)
        assertEquals(emptyList(), asked)
        for (host in listOf("local.test", "notlocal", "lan.example", "mylan.com", "home.arpa.example")) find(host)
        assertEquals(listOf("local.test", "lan.example", "mylan.com", "home.arpa.example"), asked)
    }

    @Test
    fun `on the main thread, over which the answer would come, nobody is asked`() {
        val found = CompletableFuture<String>()
        MainThread.post { found.complete(find("site.test")) }
        assertEquals(SYSTEM, found.now())
        assertEquals(emptyList(), asked)
    }

    // What is remembered.

    @Test
    fun `what the app said counts for a minute, whatever it was`() {
        val said = mapOf("found.test" to APP, "blocked.test" to "0.0.0.0", "unknown.test" to null)
        app = { said[it] }
        val found = { said.keys.map { runCatching { find(it) }.getOrNull() } }
        assertEquals(listOf(APP, null, SYSTEM), found())
        clock.advance(MINUTE - 1)
        assertEquals(listOf(APP, null, SYSTEM), found())
        assertEquals(APP, find("Found.TEST."), "one host, however it is written")
        assertEquals(said.keys.toList(), asked)
        clock.advance(1)
        assertEquals(listOf(APP, null, SYSTEM), found())
        assertEquals(said.keys.toList() + said.keys, asked)
    }

    @Test
    fun `512 hosts are kept, and the oldest go first`() {
        find("1.test")
        clock.advance(MINUTE / 2)
        for (n in 2..512) find("$n.test")
        clock.advance(MINUTE / 2)
        // Asked anew, the oldest is the newest.
        find("1.test")
        find("513.test")
        asked.clear()
        for (host in listOf("1.test", "3.test", "513.test")) find(host)
        assertEquals(emptyList(), asked)
        find("2.test")
        assertEquals(listOf("2.test"), asked)
    }

    // One question.

    @Test
    fun `twenty lookups of a host at once are one question`() {
        app = null
        val found = List(20) { later { find("site.test") } }
        val rid = question("site.test")
        until { clock.waits.size == 20 }
        EngineDns.reply(rid, APP)
        for (one in found) assertEquals(APP, one.now())
        assertEquals(listOf("site.test"), asked)
    }

    @Test
    fun `twenty hosts are asked for at once, and none waits for another's answer`() {
        app = null
        val found = List(20) { n -> later { find("$n.test") } }
        val rids = List(20) { assertNotNull(questions.poll(10, TimeUnit.SECONDS)) }.associate { it.path("host").asText() to it.path("rid").asLong() }
        for (n in 19 downTo 0) {
            EngineDns.reply(rids.getValue("$n.test"), "203.0.113.$n")
            assertEquals("203.0.113.$n", found[n].now())
        }
    }

    @Test
    fun `an answer that comes after 5 s is too late for its lookup, and serves the next`() {
        app = null
        val first = later { find("site.test") }
        val rid = question("site.test")
        until { clock.waits.size == 1 }
        clock.advance(3_000)
        val second = later { find("site.test") }
        until { clock.waits.size == 2 }
        assertEquals(listOf(5_000L, 2_000L), clock.waits, "from the question on")
        clock.advance(1_999)
        assertFalse(first.isDone || second.isDone)
        clock.advance(1)
        assertEquals(SYSTEM, first.now())
        assertEquals(SYSTEM, second.now())
        clock.advance(20_000)
        EngineDns.reply(rid, APP)
        assertEquals(APP, find("site.test"))
        clock.advance(MINUTE - 1)
        assertEquals(APP, find("site.test"), "a minute from the answer on")
        assertEquals(listOf("site.test"), asked)
    }

    @Test
    fun `an app that never answers costs a host 5 s, and nothing for the rest of the minute`() {
        app = null
        val first = later { find("site.test") }
        question("site.test")
        until { clock.waits.size == 1 }
        clock.advance(5_000)
        assertEquals(SYSTEM, first.now())
        clock.advance(54_999)
        // The time stands still: a lookup that waited would never end.
        assertEquals(SYSTEM, later { find("site.test") }.now())
        assertEquals(listOf("site.test"), asked)
        clock.advance(1)
        val again = later { find("site.test") }
        EngineDns.reply(question("site.test"), APP)
        assertEquals(APP, again.now())
    }

    @Test
    fun `an answer that is no IPv4 address is none`() {
        val nonsense = listOf(
            "other.test", "", " ", "1", "1.2.3", "1.2.3.4.5", "1.2.3.256", "1.2.3.", "1.2.3.-4", "+1.2.3.4", " 1.2.3.4", "1.2.3.4 ",
            "1.2.3.0x4", "1.2.3.0004", "1.2.3.٤", "::1", "1.2.3.4:80", "[1.2.3.4]",
        )
        for ((n, answer) in nonsense.withIndex()) {
            app = { answer }
            assertEquals(SYSTEM, find("$n.test"), "'$answer'")
        }
        assertEquals(nonsense.indices.map { "$it.test" }, system)
    }

    @Test
    fun `an answer nobody asked for changes nothing, nor does a second one`() {
        app = null
        val found = later { find("site.test") }
        val rid = question("site.test")
        EngineDns.reply(rid + 1, "203.0.113.9")
        EngineDns.reply(0, "203.0.113.9")
        EngineDns.reply(rid, APP)
        EngineDns.reply(rid, "203.0.113.9")
        assertEquals(APP, found.now())
        assertEquals(APP, find("site.test"))
    }

    @Test
    fun `a host its service blocks is found nowhere, at once`() {
        app = { "0.0.0.0" }
        val error = assertFailsWith<UnknownHostException> { call("site.test").body() }
        assertNamesNobody(error.message)
        assertFailsWith<UnknownHostException> { find("site.test") }
        assertEquals(listOf("site.test"), asked)
        assertEquals(emptyList(), system)
        assertEquals(emptyList(), network.dialled)
    }

    @Test
    fun `a lookup whose thread is interrupted ends, and names nobody`() {
        app = null
        val failure = CompletableFuture<Pair<Throwable?, Boolean>>()
        val looking = thread {
            val error = runCatching { find("site.test") }.exceptionOrNull()
            failure.complete(error to Thread.currentThread().isInterrupted)
        }
        until { clock.waits.size == 1 }
        looking.interrupt()
        val (error, interrupted) = failure.now()
        assertTrue(error is InterruptedIOException, "$error")
        assertNamesNobody(error.message)
        assertTrue(interrupted)
    }

    // A change of the setting.

    @Test
    fun `every setting forgets what the app said, also when it stays on`() {
        find("site.test")
        app = { "203.0.113.2" }
        EngineDns.set(true)
        assertEquals("203.0.113.2", find("site.test"))
        EngineDns.set(false)
        assertEquals(SYSTEM, find("site.test"))
        EngineDns.set(true)
        assertEquals("203.0.113.2", find("site.test"))
        assertEquals(List(3) { "site.test" }, asked)
    }

    @Test
    fun `a setting in the middle of a question drops its answer`() {
        app = null
        val found = later { find("site.test") }
        val old = question("site.test")
        until { clock.waits.size == 1 }
        clock.advance(4_000)
        EngineDns.set(true)
        val new = question("site.test")
        EngineDns.reply(old, APP)
        until { clock.waits.size == 2 }
        assertEquals(5_000L, clock.waits.last(), "a question of its own")
        EngineDns.reply(new, "203.0.113.2")
        assertEquals("203.0.113.2", found.now())

        val other = later { find("other.test") }
        question("other.test")
        EngineDns.set(false)
        assertEquals(SYSTEM, other.now())
    }

    @Test
    fun `every setting closes the idle connections, those of an extension's own client from a shared one too`() {
        val extension = client.newBuilder().addInterceptor { it.proceed(it.request()) }.build()
        for (on in listOf(true, false)) {
            call("site.test").body()
            call("other.test", client = extension).body()
            until { client.connectionPool.idleConnectionCount() == 2 }
            EngineDns.set(on)
            assertEquals(0, client.connectionPool.connectionCount())
        }
    }

    // An address that takes no connection.

    @Test
    fun `an address that refuses gives way to the system's at once, for ten minutes`() {
        network.refuse(APP)
        for (post in listOf(false, true)) {
            assertEquals("from site.test", call("site.test", post).body())
            assertEquals(listOf(APP, SYSTEM), network.dialled, "once more, and once")
            assertEquals(listOf(if (post) "POST site.test" else "GET site.test"), requests)
            assertEquals(1, lines.size, "$lines")
            assertTrue(lines.single().contains("ConnectException"))
            for (list in listOf(network.dialled, requests, lines, asked)) list.clear()

            client.connectionPool.evictAll()
            clock.advance(599_999)
            call("site.test", post).body()
            assertEquals(listOf(SYSTEM), network.dialled)
            assertEquals(emptyList(), asked)
            clock.advance(1)
            assertEquals(APP, find("site.test"))
            assertEquals(listOf("site.test"), asked)
            EngineDns.set(true)
            for (list in listOf(network.dialled, requests, lines, asked)) list.clear()
        }
    }

    @Test
    fun `so it does for a client an extension made from a shared one, and for calls at the same time`() {
        val begun = CountDownLatch(2)
        network.before[APP] = {
            begun.countDown()
            begun.await(10, TimeUnit.SECONDS)
            throw ConnectException("Connection refused")
        }
        val extension = client.newBuilder().addInterceptor { it.proceed(it.request().newBuilder().header("X-Own", "1").build()) }.build()
        val calls = List(2) { later { call("site.test", client = extension).body() } }
        for (one in calls) assertEquals("from site.test", one.now())
        assertEquals(1, lines.size, "one line for the host: $lines")
    }

    @Test
    fun `where the system's address takes no connection either, the request fails, and the next is made once`() {
        network.refuse(APP)
        network.refuse(SYSTEM)
        // As every further engine in a process makes its clients.
        val twice = client(client.newBuilder())
        assertFailsWith<ConnectException> { call("site.test", client = twice).body() }
        assertEquals(listOf(APP, SYSTEM), network.dialled)
        assertFailsWith<ConnectException> { call("site.test", client = twice).body() }
        assertEquals(listOf(APP, SYSTEM, SYSTEM), network.dialled)
    }

    @Test
    fun `a host the system's DNS doesn't find isn't left to it, as after a moment offline`() {
        network.refuse(APP)
        EngineDns.system = Dns { throw UnknownHostException("offline") }
        assertFailsWith<UnknownHostException> { call("site.test").body() }
        network.before.clear()
        assertEquals("from site.test", call("site.test").body())
        assertEquals(listOf(APP, APP), network.dialled)
    }

    @Test
    fun `after a redirect the request isn't made again, only the host is left to the system's`() {
        app = { host -> if (host == "first.test") "203.0.113.2" else APP }
        redirects["first.test"] = "http://second.test:${server.address.port}/"
        network.refuse(APP)
        assertFailsWith<ConnectException> { call("first.test", post = true).body() }
        assertEquals(listOf("POST first.test"), requests, "the first site gets it once")
        assertEquals("from second.test", call("first.test", post = true).body())
        assertEquals(listOf(APP, SYSTEM), network.dialled.filter { it != "203.0.113.2" })
    }

    @Test
    fun `a dead server that a site sends to says nothing of the site`() {
        // A bare address, and a host the app has no address for.
        app = { host -> APP.takeIf { host == "first.test" } }
        for (dead in listOf("198.51.100.9", "second.test")) {
            redirects["first.test"] = "http://$dead:${server.address.port}/"
            network.refuse(if (dead == "second.test") SYSTEM else dead)
            assertFailsWith<ConnectException> { call("first.test").body() }
            assertEquals(APP, find("first.test"), "after $dead")
        }
    }

    @Test
    fun `an address whose connection runs out of time gives way too`() {
        network.before[APP] = { throw SocketTimeoutException("connect timed out") }
        assertEquals("from site.test", call("site.test").body())
        assertEquals(listOf(APP, SYSTEM), network.dialled)
        assertTrue(lines.single().contains("SocketTimeoutException"))
    }

    @Test
    fun `a call that ends while the address has been silent for 3 s leaves the host to the system's`() {
        for ((ms, left) in listOf(2_999L to APP, 3_000L to SYSTEM)) {
            EngineDns.set(true)
            val begun = network.silence(APP)
            val silent = call("site.test")
            val failed = later { assertFailsWith<IOException> { silent.body() } }
            assertTrue(begun.await(10, TimeUnit.SECONDS))
            clock.advance(ms)
            silent.cancel()
            failed.now()
            assertEquals(left, find("site.test"), "after $ms ms")
        }
        assertEquals(1, lines.size, "$lines")
        assertEquals(listOf(APP, APP), network.dialled, "a call that ended isn't made again")
    }

    @Test
    fun `so does a call whose own time runs out, as NiceHttp's timeout has it`() {
        val limited = client(OkHttpClient.Builder().connectTimeout(2, TimeUnit.SECONDS).callTimeout(2, TimeUnit.SECONDS))
        network.before[APP] = { closed ->
            clock.advance(3_000)
            closed.await()
            throw SocketException("Socket closed")
        }
        assertFailsWith<InterruptedIOException> { call("site.test", client = limited).body() }
        assertEquals("from site.test", call("site.test").body())
        assertEquals(listOf(APP, SYSTEM), network.dialled)
    }

    @Test
    fun `an old address that takes no connection says nothing of a new one`() {
        val begun = network.silence(APP)
        val old = call("site.test")
        val failed = later { assertFailsWith<IOException> { old.body() } }
        assertTrue(begun.await(10, TimeUnit.SECONDS))
        clock.advance(MINUTE)
        app = { "203.0.113.2" }
        assertEquals("203.0.113.2", find("site.test"))
        old.cancel()
        failed.now()
        assertEquals("203.0.113.2", find("site.test"))
        assertEquals(emptyList(), lines)
    }

    @Test
    fun `an address that connects and then breaks the TLS handshake stays the app's`() {
        ServerSocket(0, 50, InetAddress.getByName("127.0.0.1")).use { cut ->
            thread(isDaemon = true) {
                runCatching {
                    while (true) {
                        val connection = cut.accept()
                        clock.advance(3_000)
                        connection.close()
                    }
                }
            }
            network.ports[APP] = cut.localPort
            assertFailsWith<IOException> { call("site.test", scheme = "https").body() }
            assertEquals(listOf(APP), network.dialled)
            assertEquals(APP, find("site.test"))
            assertEquals(emptyList(), system)
            assertEquals(emptyList(), lines)
        }
    }

    @Test
    fun `an answer that breaks off says nothing of its address`() {
        ServerSocket(0, 50, InetAddress.getByName("127.0.0.1")).use { cut ->
            thread(isDaemon = true) {
                runCatching {
                    while (true) {
                        val connection = cut.accept()
                        connection.getInputStream().read()
                        clock.advance(3_000)
                        connection.close()
                    }
                }
            }
            network.ports[APP] = cut.localPort
            assertFailsWith<IOException> { call("site.test").body() }
            assertEquals(APP, find("site.test"))
            assertEquals(emptyList(), system)
            assertEquals(emptyList(), lines)
        }
    }

    @Test
    fun `a web socket whose address refuses fails, and the next goes where the system's DNS finds the host`() {
        network.refuse(APP)
        repeat(2) {
            val failed = CompletableFuture<Throwable>()
            client.newWebSocket(
                Request.Builder().url("http://ws.test:${server.address.port}/").build(),
                object : WebSocketListener() {
                    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                        failed.complete(t)
                    }
                },
            )
            failed.now()
        }
        assertEquals(listOf(APP, SYSTEM), network.dialled)
        assertEquals(listOf("GET ws.test"), requests, "the server refuses to be a web socket's, and got one request")
    }

    @Test
    fun `so does a call of a client with a listener of its own, and nothing is sent twice`() {
        val own = client.newBuilder().eventListener(object : EventListener() {}).build()
        network.refuse(APP)
        assertFailsWith<ConnectException> { call("site.test", post = true, client = own).body() }
        assertEquals("from site.test", call("site.test", post = true, client = own).body())
        assertEquals(listOf("POST site.test"), requests)
    }

    @Test
    fun `a site that moved stays moved through a repeat`() {
        val shared = client(OkHttpClient.Builder().addInterceptor(ClearanceInterceptor))
        WebClearanceStore.setMoves(mapOf("old.test" to "http://new.test:${server.address.port}"))
        network.refuse(APP)
        repeat(2) { assertEquals("from new.test", call("old.test", client = shared).body()) }
        assertEquals(listOf("new.test"), asked)
        assertEquals(emptyList(), events, "the app isn't told that the new site is gone")
    }
}
