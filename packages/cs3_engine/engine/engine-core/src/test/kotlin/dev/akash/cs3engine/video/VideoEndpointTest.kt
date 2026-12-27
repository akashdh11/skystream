package dev.akash.cs3engine.video

import com.lagradost.cloudstream3.app
import com.lagradost.cloudstream3.network.CloudflareKiller
import dev.akash.cs3engine.host.ClearanceInterceptor
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.host.PageRequest
import dev.akash.cs3engine.host.PageResponse
import dev.akash.cs3engine.host.WebClearance
import dev.akash.cs3engine.host.WebClearanceStore
import dev.akash.cs3engine.host.WebViewHost
import okhttp3.Cache
import okhttp3.Headers
import okhttp3.HttpUrl
import okhttp3.Interceptor
import okhttp3.MediaType
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody
import okhttp3.ResponseBody.Companion.asResponseBody
import okhttp3.ResponseBody.Companion.toResponseBody
import okio.Buffer
import okio.ForwardingSource
import okio.buffer
import java.io.File
import java.io.IOException
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketException
import java.net.SocketTimeoutException
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlin.concurrent.thread
import kotlin.random.Random
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue
import kotlin.test.fail

/** The endpoint as the app's proxy meets it, over its socket, with sites and an outlet on this machine. */
class VideoEndpointTest {
    private val shared = app.baseClient
    private val log = HostHooks.log
    private val failed = HostHooks.pluginFailed
    private val logged = Collections.synchronizedList(mutableListOf<String>())
    private val opened = mutableListOf<AutoCloseable>()

    /** What stands in for the app's proxy. It takes an answer as it is: no redirect followed, nothing unpacked. */
    private val proxy = OkHttpClient.Builder().followRedirects(false).readTimeout(30, TimeUnit.SECONDS).build()

    @BeforeTest
    fun listen() {
        HostHooks.log = { logged.add(it) }
        app.baseClient = OkHttpClient()
    }

    @AfterTest
    fun restore() {
        opened.asReversed().forEach(AutoCloseable::close)
        VideoInterceptors.clear()
        WebClearanceStore.setSites(emptyMap())
        // What a solve left. No test here may find out that this machine lets only the browser through: that stays.
        WebClearanceStore.cookies.clear()
        HostHooks.webView = null
        HostHooks.pluginFailed = failed
        HostHooks.log = log
        app.baseClient = shared
    }

    private fun site(answer: (Site.Visit) -> Unit) = Site(answer).also(opened::add)

    private fun endpoint(
        requests: Int = VideoEndpoint.REQUESTS,
        headMs: Long = VideoEndpoint.HEAD_MS,
        patienceMs: Long = VideoEndpoint.PATIENCE_MS,
        idleMs: Long = VideoEndpoint.IDLE_MS,
        listen: (Int) -> ServerSocket = VideoEndpoint::listen,
    ) = VideoEndpoint(requests, headMs, patienceMs, idleMs, listen).also { opened += AutoCloseable(it::close) }

    private fun handle(interceptor: Interceptor = AS_IS) = VideoInterceptors.register(interceptor, File("/extensions/a.cs3"))

    /** The app's browser, which clears a check with [clearance], and CloudStream's client as the engine makes it. */
    private fun browser(clearance: WebClearance? = null): Browser {
        app.baseClient = OkHttpClient.Builder().addInterceptor(ClearanceInterceptor).build()
        return Browser(clearance).also { HostHooks.webView = it }
    }

    /** As the app says it of a site: this machine's sites are one. */
    private fun onlyTheBrowserGetsThrough() =
        WebClearanceStore.setSites(mapOf("127.0.0.1" to WebClearance(emptyMap(), "Browser/1.0", browserOnly = true)))

    /** The address the app's proxy asks [endpoint] with. */
    private fun ask(endpoint: VideoEndpoint, vararg query: Pair<String, String>, path: String = "/v1/fetch") =
        HttpUrl.Builder().scheme("http").host("127.0.0.1").port(endpoint.port).encodedPath(path)
            .apply { query.forEach { (name, value) -> addQueryParameter(name, value) } }.build()

    private fun send(endpoint: VideoEndpoint, url: HttpUrl, method: String = "GET", outlet: String? = null, token: String? = endpoint.token, session: String? = null): Response {
        val request = Request.Builder().url(url).method(method, null).header("Accept-Encoding", "identity")
        if (token != null) request.header("X-Sky-Token", token)
        if (outlet != null) request.header("X-Sky-Outlet", outlet)
        if (session != null) request.header("X-Sky-Session", session)
        return proxy.newCall(request.build()).execute()
    }

    /** What the endpoint answers for [url], a video's address. */
    private fun fetch(
        endpoint: VideoEndpoint,
        url: String,
        handle: String = handle(),
        vararg headers: Pair<String, String>,
        method: String = "GET",
        outlet: Site? = null,
    ): Response = send(
        endpoint,
        ask(endpoint, "handle" to handle, "url" to url, "h" to packed(*headers)),
        method,
        outlet?.let { "${it.port} $OUTLET_TOKEN" },
    )

    /** One of its own answers: nothing in it but the status, and no word of a site's. */
    private fun assertRefused(status: Int, answer: Response, why: String = "") = answer.use {
        assertEquals(status, it.code, why)
        assertEquals("", it.body.string(), why)
        assertEquals(emptyList(), it.headers.names().filter { name -> name.startsWith("X-Sky", ignoreCase = true) }, why)
        assertEquals("close", it.header("Connection"), why)
    }

    private class Browser(private val clearance: WebClearance?) : WebViewHost {
        val solves = AtomicInteger()
        val fetches = AtomicInteger()

        /** What a page brings, whatever is asked. */
        @Volatile
        var page = PageResponse(200, "", emptyMap(), "")

        override fun solveCloudflare(url: String, failed: WebClearance?, isPage: Boolean): WebClearance? {
            solves.incrementAndGet()
            return clearance
        }

        override fun fetchInPage(request: PageRequest): PageResponse {
            fetches.incrementAndGet()
            return page.copy(url = request.url)
        }
    }

    /** A reader that can stop reading, and leave. */
    private inner class Reader(endpoint: VideoEndpoint, head: String) : AutoCloseable {
        private val socket = Socket()

        init {
            opened += this
            // Small, so that what it leaves unread is on the endpoint's side.
            socket.receiveBufferSize = 16 * 1024
            socket.soTimeout = 15_000
            socket.connect(InetSocketAddress(LOOPBACK, endpoint.port))
            send(head)
        }

        constructor(endpoint: VideoEndpoint, url: HttpUrl, method: String = "GET") : this(
            endpoint,
            "$method ${url.encodedPath}?${url.encodedQuery} HTTP/1.1\r\nHost: 127.0.0.1\r\nx-sky-token: ${endpoint.token}\r\n\r\n",
        )

        fun send(text: String) = socket.getOutputStream().write(text.toByteArray())

        /** The answer's head, or null when the connection ended before it. */
        fun head(): List<String>? = Site.head(socket)

        /** Reads until [text] has come. */
        fun awaitText(text: String) {
            val read = StringBuilder()
            while (text !in read) {
                val byte = socket.getInputStream().read()
                if (byte < 0) fail("ended after: $read")
                read.append(byte.toChar())
            }
        }

        /** Whether it has an answer, or has been hung up on. */
        fun isAnswered(): Boolean {
            socket.soTimeout = 1
            return try {
                socket.getInputStream().read()
                true
            } catch (_: SocketTimeoutException) {
                false
            } catch (_: IOException) {
                true
            } finally {
                socket.soTimeout = 15_000
            }
        }

        /** Everything up to the connection's end. */
        fun rest(): String = socket.getInputStream().readBytes().decodeToString()

        /** Leaves: with [reset], as a process that dies does. */
        fun leave(reset: Boolean = false) {
            if (reset) socket.setSoLinger(true, 0)
            socket.close()
        }

        override fun close() = socket.close()
    }

    private fun reader(endpoint: VideoEndpoint, url: String, handle: String = handle()) =
        Reader(endpoint, ask(endpoint, "handle" to handle, "url" to url))

    /** One whose request hangs in [handle]'s interceptor, which has it once it is [reached]. */
    private fun hangingReader(endpoint: VideoEndpoint, url: String, handle: String, reached: () -> Boolean): Reader {
        var reader = reader(endpoint, url, handle)
        waitFor("the interceptor") {
            // The last request may still be about to give back its place, or its threads.
            if (reader.isAnswered()) reader = reader(endpoint, url, handle)
            reached()
        }
        return reader
    }

    // Who is let in, and to what.

    @Test
    fun `a request without the token is refused, before anything else is looked at`() {
        val origin = site { it.answer(200, "the site's") }
        val endpoint = endpoint()
        val good = ask(endpoint, "handle" to handle(), "url" to origin.url("/x"))
        for (token in listOf(null, "", "wrong", endpoint.token.dropLast(1), endpoint.token + "0", endpoint.token.uppercase() + "x")) {
            assertRefused(403, send(endpoint, good, token = token), "token: ${token?.length}")
            // Not even whether a path, a method or a handle is known.
            assertRefused(403, send(endpoint, ask(endpoint, path = "/v1/ping"), token = token))
            assertRefused(403, send(endpoint, ask(endpoint, path = "/nothing/here"), token = token))
            assertRefused(403, send(endpoint, good, method = "DELETE", token = token))
            assertRefused(403, send(endpoint, ask(endpoint, "handle" to "cs3:0.0"), token = token))
        }
        val twice = "GET /v1/ping HTTP/1.1\r\nX-Sky-Token: ${endpoint.token}\r\nX-Sky-Token: ${endpoint.token}\r\n\r\n"
        assertEquals("HTTP/1.1 403", Reader(endpoint, twice).head()?.first()?.trim())
        assertEquals("HTTP/1.1 403", Reader(endpoint, "no request at all\r\n\r\n").head()?.first()?.trim())
        assertEquals(emptyList(), origin.visits)
        send(endpoint, good).use { assertEquals("the site's", it.body.string()) }
        assertTrue(Regex("[0-9a-f]{64}").matches(endpoint.token), "256 bits, as hex")
        assertNotEquals(endpoint.token, endpoint().token)
    }

    @Test
    fun `it knows two paths and two methods`() {
        val endpoint = endpoint()
        send(endpoint, ask(endpoint, path = "/v1/ping")).use { assertEquals(200, it.code) }
        for (path in listOf("/", "/v1", "/v1/ping/", "/v1/fetch/x", "/v2/fetch")) assertRefused(404, send(endpoint, ask(endpoint, path = path)), path)
        for (path in listOf("/v1/ping", "/v1/fetch")) {
            for (method in listOf("OPTIONS", "DELETE")) assertRefused(405, send(endpoint, ask(endpoint, path = path), method), "$method $path")
        }
    }

    @Test
    fun `a request that says nothing it can fetch is a 400`() {
        val origin = site { it.answer(200, "the site's") }
        val endpoint = endpoint()
        val handle = handle()
        val url = origin.url("/x")
        val outlet = "1234 $OUTLET_TOKEN"
        for (query in listOf(
            listOf("url" to url),
            listOf("handle" to handle),
            listOf("handle" to handle, "handle" to handle, "url" to url),
            listOf("handle" to handle, "url" to "ftp://skystream.invalid/x"),
            listOf("handle" to handle, "url" to "file:///etc/hosts"),
            listOf("handle" to handle, "url" to "no address"),
            listOf("handle" to handle, "url" to url, "h" to "%%%"),
            listOf("handle" to handle, "url" to url, "h" to "bm90IGpzb24="),
            listOf("handle" to handle, "url" to url, "h" to "e30="),
            listOf("handle" to handle, "url" to url, "h" to "W1sxLDJdXQ=="),
            listOf("handle" to handle, "url" to url, "h" to "W1siYSJdXQ=="),
            listOf("handle" to handle, "url" to url, "h" to packed("no name" to "1")),
            listOf("handle" to handle, "url" to url, "h" to packed("X-Break" to "1\r\nX-In: 2")),
            // OkHttp refuses it, and so an extension's own request can't have it either.
            listOf("handle" to handle, "url" to url, "h" to packed("Cookie" to "name=Jürgen")),
        )) {
            assertRefused(400, send(endpoint, ask(endpoint, *query.toTypedArray()), outlet = outlet), "$query")
        }
        for (broken in listOf("", "1234", "0 x", "65536 x", "x $OUTLET_TOKEN", "1234 $OUTLET_TOKEN x")) {
            assertRefused(400, send(endpoint, ask(endpoint, "handle" to handle, "url" to url), outlet = broken), "outlet: $broken")
        }
        assertEquals(emptyList(), origin.visits)
        // Headers are the one thing it does without.
        send(endpoint, ask(endpoint, "handle" to handle, "url" to url)).use { assertEquals(200, it.code) }
    }

    @Test
    fun `an unknown handle answers 410`() {
        val origin = site { it.answer(200, "the site's") }
        val endpoint = endpoint()
        val handle = handle()
        VideoInterceptors.forget(File("/extensions/a.cs3"))
        for (unknown in listOf(handle, "cs3:00000000.1", "", "x")) assertRefused(410, fetch(endpoint, origin.url("/x"), unknown), unknown)
        assertEquals(emptyList(), origin.visits)
    }

    @Test
    fun `it listens on 127_0_0_1 and on no other address of this Mac`() {
        val endpoint = endpoint()
        Socket().use { it.connect(InetSocketAddress(LOOPBACK, endpoint.port), 2_000) }
        val others = NetworkInterface.getNetworkInterfaces().asSequence().filter { it.isUp }
            .flatMap { it.inetAddresses.asSequence() }.filter { it != LOOPBACK }.toList()
        assertTrue(others.isNotEmpty())
        for (address in others) {
            assertFailsWith<IOException>("$address") { Socket().use { it.connect(InetSocketAddress(address, endpoint.port), 300) } }
        }
    }

    @Test
    fun `a head that is too long, or takes too long, is hung up on`() {
        val endpoint = endpoint()
        val url = ask(endpoint, path = "/v1/ping")
        fun padded(size: Int, times: Int = 1) = Request.Builder().url(url).header("X-Sky-Token", endpoint.token)
            .apply { repeat(times) { addHeader("X-Pad", "x".repeat(size)) } }.build()
        for (pads in listOf(60 * 1024 to 1, 6 * 1024 to 10)) {
            proxy.newCall(padded(pads.first, pads.second)).execute().use { assertEquals(200, it.code) }
        }
        for (pads in listOf(70 * 1024 to 1, 7 * 1024 to 10)) {
            assertFailsWith<IOException>("$pads") { proxy.newCall(padded(pads.first, pads.second)).execute() }
        }
        fun lines(count: Int) = "GET /v1/ping HTTP/1.1\r\nX-Sky-Token: ${endpoint.token}\r\n${"x: 1\r\n".repeat(count - 2)}\r\n"
        assertEquals("HTTP/1.1 200", Reader(endpoint, lines(100)).head()?.first()?.trim())
        assertNull(Reader(endpoint, lines(101)).head())
        // Wherever its end falls.
        for (over in -3..3) runCatching { Reader(endpoint, "GET / HTTP/1.1\r\nX: ${"x".repeat(64 * 1024 - 19 + over)}\r\nY: 1\r\n\r\n").head() }
        assertEquals(emptyList(), logged.toList(), "none of it is a failure of ours")

        assertEquals(10_000L, VideoEndpoint.HEAD_MS)
        val hasty = endpoint(headMs = 300)
        val slow = Reader(hasty, "GET /v1/ping HTTP/1.1\r\n")
        assertNull(slow.head())
        val none = Reader(hasty, "")
        assertNull(none.head())
        val drips = Reader(hasty, "GET /v1/ping HTTP/1.1\r\n")
        waitFor("the end of one that says a little at a time") { runCatching { drips.send("X: 1\r\n") }.isFailure }
    }

    @Test
    fun `connections that say nothing can't stop it - 16 at a time are heard, and one more ends the first of them`() {
        assertEquals(16, VideoEndpoint.HEADLESS)
        val go = CountDownLatch(1)
        val origin = site {
            if (it.target == "/x") return@site it.answer(200, "the site's")
            it.head(200, "Content-Length" to "9", "Connection" to "close")
            it.send("first")
            go.awaitIt("the go")
            it.send("last")
        }
        // Long enough that none ends because its time is up.
        val endpoint = endpoint(headMs = 60_000)
        val film = reader(endpoint, origin.url("/film")).also { it.awaitText("first") }
        val silent = List(200) { Reader(endpoint, if (it % 2 == 0) "" else "GET /v1/ping HTTP/1.1\r\n") }
        waitFor("the end of all but 16") { silent.count { !it.isAnswered() } == 16 }
        assertTrue(endpoint.answers())
        fetch(endpoint, origin.url("/x")).use { assertEquals("the site's", it.body.string()) }
        val last = silent.last()
        assertFalse(last.isAnswered(), "it came last")
        last.send("X-Sky-Token: ${endpoint.token}\r\n\r\n")
        assertEquals("HTTP/1.1 200", last.head()?.first()?.trim())
        go.countDown()
        assertEquals("last", film.rest(), "one that has said what it wants is none of them")
    }

    // What goes through it.

    @Test
    fun `the site gets the request's own headers, and the interceptor sees every request, a HEAD too`() {
        val origin = site { it.answer(200, "0123456789", "Content-Type" to "video/mp2t") }
        val endpoint = endpoint()
        val seen = Collections.synchronizedList(mutableListOf<String>())
        val handle = handle { chain ->
            seen += "${chain.request().method} ${chain.request().url.encodedPath} ${chain.request().header("Referer")}"
            chain.proceed(chain.request().newBuilder().header("X-Signature", "signed").build())
        }
        fetch(endpoint, origin.url("/a.ts?k=1&k=ü"), handle, "Referer" to "https://skystream.invalid/", "X-Two" to "1", "X-Two" to "2").use {
            assertEquals("0123456789", it.body.string())
        }
        fetch(endpoint, origin.url("/b.ts"), handle, method = "HEAD").use {
            assertEquals(listOf("10", "video/mp2t"), listOf("Content-Length", "Content-Type").map(it::header))
            assertEquals(200, it.code)
        }
        assertEquals(listOf("GET /a.ts https://skystream.invalid/", "HEAD /b.ts null"), seen)
        val (first, second) = origin.visits
        assertEquals("GET /a.ts?k=1&k=%C3%BC", "${first.method} ${first.target}")
        assertEquals(listOf("1", "2"), first.headers.filter { it.first == "X-Two" }.map { it.second })
        assertEquals(listOf("signed", "signed"), listOf(first, second).map { it.header("X-Signature") })
        for (visit in listOf(first, second)) assertNull(visit.header("X-Sky-Token"))
    }

    @Test
    fun `a site's status and headers come as they are, without those of its connection`() {
        val origin = site { visit ->
            visit.answer(
                visit.target.drop(1).toInt(), "0123456789", "Content-Type" to "Video/MP2T; x=1", "Content-Range" to "bytes 5-14/100",
                "Set-Cookie" to "a=1", "Set-Cookie" to "b=2", "Content-Disposition" to "inline; filename=\"Käse 日本.mkv\"",
                "Location" to "/elsewhere", "Keep-Alive" to "timeout=5", "Upgrade" to "h2c", "X-Hop" to "1", "Connection" to "x-hop",
                "X-Sky-Final-Url" to "https://forged.invalid/",
            )
        }
        val endpoint = endpoint()
        for (status in listOf(200, 206, 403, 404, 410, 416, 503)) {
            val head = assertNotNull(reader(endpoint, origin.url("/$status")).head())
            assertEquals("HTTP/1.1 $status", head.first().trim())
            assertEquals(
                listOf(
                    "Content-Disposition: inline; filename=\"Käse 日本.mkv\"", "Content-Length: 10", "Content-Range: bytes 5-14/100",
                    "Content-Type: Video/MP2T; x=1", "Connection: close", "Location: /elsewhere", "Set-Cookie: a=1", "Set-Cookie: b=2",
                    "X-Sky-Final-Url: ${origin.url("/$status")}",
                ).sorted(),
                head.drop(1).map { it.toByteArray(Charsets.ISO_8859_1).decodeToString() }.sorted(),
            )
        }
    }

    @Test
    fun `a header with a line break in its name or its value is left out, and forges none`() {
        val origin = site { it.answer(200, "0123456789", "Content-Type" to "video/mp2t") }
        // OkHttp takes such a value from anyone. Such a name takes a function it keeps to itself.
        val addAnyName = Headers.Builder::class.java.getMethod("addLenient\$okhttp", String::class.java, String::class.java)
        val forges = handle { chain ->
            val headers = Headers.Builder().add("X-Good", "1")
                .addUnsafeNonAscii("X-Value", "1\r\nX-Sky-Final-Url: https://forged.invalid/")
                .addUnsafeNonAscii("X-Half", "1\nX-Sky-Final-Url: https://forged.invalid/")
            addAnyName.invoke(headers, "X-Name: 1\r\nX-Sky-Final-Url", "https://forged.invalid/")
            chain.proceed(chain.request()).newBuilder().headers(headers.build()).build()
        }
        val head = assertNotNull(reader(endpoint(), origin.url("/x"), forges).head())
        assertEquals(
            listOf(
                "Connection: close", "Content-Length: 10", "Content-Type: video/mp2t", "X-Good: 1", "X-Sky-Final-Url: ${origin.url("/x")}",
            ),
            head.drop(1).sorted(),
        )
    }

    @Test
    fun `a redirect is followed, and the last address told`() {
        val end = site { it.answer(200, "the end") }
        val start = site { it.answer(302, "", "Location" to end.url("/b%2fc?x=1#part")) }
        fetch(endpoint(), start.url("/a")).use {
            assertEquals("the end", it.body.string())
            assertEquals(end.url("/b%2fc?x=1"), it.header("X-Sky-Final-Url"))
        }
    }

    @Test
    fun `five megabytes arrive whole, with their length known and without`() {
        val body = Random(1).nextBytes(5 * 1024 * 1024)
        val origin = site {
            if (it.target == "/known") return@site it.answer(200, body)
            it.head(200, "Transfer-Encoding" to "chunked", "Connection" to "close")
            for (at in body.indices step 100_000) it.chunk(body.copyOfRange(at, minOf(at + 100_000, body.size)))
            it.send("0\r\n\r\n")
        }
        val endpoint = endpoint()
        fetch(endpoint, origin.url("/known")).use {
            assertEquals("${body.size}", it.header("Content-Length"))
            assertContentEquals(body, it.body.bytes())
        }
        fetch(endpoint, origin.url("/unknown")).use {
            assertEquals(listOf(null, "chunked"), listOf(it.header("Content-Length"), it.header("Transfer-Encoding")))
            assertContentEquals(body, it.body.bytes())
        }
    }

    @Test
    fun `a body the site cuts short is cut short at the reader too`() {
        val origin = site {
            if (it.target == "/known") {
                it.head(200, "Content-Length" to "1000", "Connection" to "close")
                it.send("x".repeat(880))
            } else {
                it.head(200, "Transfer-Encoding" to "chunked", "Connection" to "close")
                it.chunk("x".repeat(880))
            }
        }
        val endpoint = endpoint()
        val known = reader(endpoint, origin.url("/known"))
        assertTrue("Content-Length: 1000" in assertNotNull(known.head()))
        assertEquals(880, known.rest().length)
        val unknown = reader(endpoint, origin.url("/unknown"))
        assertTrue("Transfer-Encoding: chunked" in assertNotNull(unknown.head()))
        assertEquals("370\r\n${"x".repeat(880)}\r\n", unknown.rest(), "no last chunk")
        // As any reader of HTTP takes it.
        for (path in listOf("/known", "/unknown")) {
            fetch(endpoint, origin.url(path)).use { answer -> assertFailsWith<IOException>(path) { answer.body.bytes() } }
        }
        assertEquals(List(4) { "video endpoint: cut" }, logged.map { it.substringBeforeLast(' ') }, "$logged")
    }

    @Test
    fun `a body's length and type are its own, whatever the site's headers say`() {
        val file = "HEAD-".repeat(24) + "x".repeat(880)
        val origin = site { visit ->
            val range = visit.header("Range") ?: return@site visit.answer(200, file, "Content-Type" to "image/png")
            val (from, to) = range.removePrefix("bytes=").split('-').map(String::toInt)
            visit.answer(206, file.substring(from, to + 1), "Content-Type" to "image/png", "Content-Range" to "bytes $from-$to/${file.length}")
        }
        val endpoint = endpoint()
        fun changed(change: (String) -> ResponseBody) = handle { chain ->
            val answer = chain.proceed(chain.request())
            val body = answer.body.string()
            answer.newBuilder().body(change(body)).build()
        }
        // The false head some sites put before a segment is cut off: 1000 bytes on the site, 880 left.
        fetch(endpoint, origin.url("/x"), changed { it.drop(120).toByteArray().toResponseBody("video/mp2t".toMediaType()) }).use {
            assertEquals(listOf("880", "video/mp2t"), listOf("Content-Length", "Content-Type").map(it::header))
            assertEquals("x".repeat(880), it.body.string())
        }
        fetch(endpoint, origin.url("/x"), changed { (it + "more").toResponseBody(null) }).use {
            assertEquals(listOf("1004", "image/png"), listOf("Content-Length", "Content-Type").map(it::header))
            assertEquals(file + "more", it.body.string())
        }
        // Unpacked on the way: nobody knows how long it gets.
        val unknown = changed { Buffer().writeUtf8(it.lowercase()).asResponseBody("video/mp2t".toMediaType(), -1) }
        fetch(endpoint, origin.url("/x"), unknown, "Range" to "bytes=100-199").use {
            assertEquals(206, it.code)
            assertEquals(
                listOf(null, "chunked", "bytes 100-199/1000"),
                listOf("Content-Length", "Transfer-Encoding", "Content-Range").map(it::header),
            )
            assertEquals(file.substring(100, 200).lowercase(), it.body.string())
        }
        // One that promises more than it has isn't whole, and one that has more ends where it promised.
        val short = reader(endpoint, origin.url("/x"), changed { Buffer().writeUtf8("short").asResponseBody(null, 10) })
        assertTrue("Content-Length: 10" in assertNotNull(short.head()))
        assertEquals("short", short.rest())
        val long = reader(endpoint, origin.url("/x"), changed { Buffer().writeUtf8("longer than that").asResponseBody(null, 6) })
        assertTrue("Content-Length: 6" in assertNotNull(long.head()))
        assertEquals("longer", long.rest())
    }

    @Test
    fun `an answer that has no body says so`() {
        val origin = site { it.head(it.target.drop(1).toInt(), "ETag" to "1", "Connection" to "close") }
        val endpoint = endpoint()
        for (status in listOf(204, 304)) {
            val reader = reader(endpoint, origin.url("/$status"))
            val head = assertNotNull(reader.head())
            assertEquals("HTTP/1.1 $status", head.first().trim())
            assertEquals(emptyList(), head.filter { it.startsWith("Content-Length") || it.startsWith("Transfer-Encoding") })
            assertEquals("", reader.rest())
        }
    }

    @Test
    fun `an interceptor may ask in another way than its reader did`() {
        val origin = site { it.answer(200, "0123456789", "Content-Type" to "video/mp2t") }
        val endpoint = endpoint()
        fun asking(method: String) = handle { it.proceed(it.request().newBuilder().method(method, null).build()) }
        // For a site that refuses a HEAD, say. Its reader gets no body, but its length.
        val head = Reader(endpoint, ask(endpoint, "handle" to asking("GET"), "url" to origin.url("/x")), "HEAD")
        assertTrue("Content-Length: 10" in assertNotNull(head.head()))
        assertEquals("", head.rest())
        // And one that waits for a body isn't left waiting.
        fetch(endpoint, origin.url("/x"), asking("HEAD")).use {
            assertEquals("0" to "", it.header("Content-Length") to it.body.string())
        }
        assertEquals(listOf("GET", "HEAD"), origin.visits.map { it.method })
    }

    @Test
    fun `a slow live body arrives as it comes - its head before the first piece is sent, and that one before the last`() {
        val head = CountDownLatch(1)
        val first = CountDownLatch(1)
        val origin = site {
            it.head(200, "Content-Type" to "video/mp2t", "Transfer-Encoding" to "chunked", "Connection" to "close")
            head.awaitIt("the head")
            it.chunk("first")
            first.awaitIt("the first piece")
            it.chunk("last")
            it.send("0\r\n\r\n")
        }
        val reader = reader(endpoint(), origin.url("/live.ts"))
        assertEquals("HTTP/1.1 200", reader.head()?.first()?.trim())
        head.countDown()
        reader.awaitText("first")
        first.countDown()
        assertEquals("\r\n4\r\nlast\r\n0\r\n\r\n", reader.rest())
    }

    @Test
    fun `a site that is silent for 12 seconds and then goes on is waited for`() {
        // OkHttp by itself gives up after 10.
        assertEquals(45_000L, VideoEndpoint.PATIENCE_MS)
        val origin = site {
            Thread.sleep(12_000)
            it.answer(200, "after all")
        }
        fetch(endpoint(), origin.url("/x")).use { assertEquals("after all", it.body.string()) }
    }

    @Test
    fun `a site that stays silent is given up on`() {
        val gone = CountDownLatch(2)
        val origin = site {
            if (it.target == "/later") it.head(200, "Content-Length" to "10", "Connection" to "close")
            it.awaitLeft()
            gone.countDown()
        }
        val endpoint = endpoint(patienceMs = 1_000)
        assertRefused(502, fetch(endpoint, origin.url("/x")))
        val later = reader(endpoint, origin.url("/later"))
        assertEquals("HTTP/1.1 200", later.head()?.first()?.trim())
        assertEquals("", later.rest())
        gone.awaitIt("the end of both requests")
    }

    @Test
    fun `an answer is never the cache's, and a long one isn't cut, whatever an extension gave the shared client`() {
        val origin = site {
            it.head(200, "Cache-Control" to "max-age=3600", "Content-Length" to "${it.target.length}", "Connection" to "close")
            Thread.sleep(500)
            it.send(it.target)
        }
        val folder = File.createTempFile("endpoint", "cache").apply { delete() }
        val cache = Cache(folder, 1024 * 1024).also { opened += AutoCloseable(it::delete) }
        app.baseClient = OkHttpClient.Builder().cache(cache).callTimeout(200, TimeUnit.MILLISECONDS).build()
        val endpoint = endpoint()
        repeat(2) { fetch(endpoint, origin.url("/x")).use { assertEquals("/x", it.body.string()) } }
        assertEquals(2, origin.visits.size)
    }

    @Test
    fun `requests leave through the outlet the app named last, once the extension is done with them`() {
        val outlets = List(2) { site { it.bring(200, "through".toByteArray(), "content-type" to "video/mp2t") } }
        val endpoint = endpoint()
        val signs = handle { it.proceed(it.request().newBuilder().header("X-Signed", "${it.request().url}").build()) }
        for (outlet in outlets) {
            fetch(endpoint, "https://skystream.invalid/x", signs, "X-Mine" to "1", outlet = outlet).use {
                assertEquals("through", it.body.string())
                assertEquals(listOf("video/mp2t", "https://skystream.invalid/x"), listOf("Content-Type", "X-Sky-Final-Url").map(it::header))
                assertFalse("$OUTLET_TOKEN|X-Sky-Headers".toRegex(RegexOption.IGNORE_CASE) in it.headers.toString())
            }
        }
        // Kept until it names another.
        fetch(endpoint, "https://skystream.invalid/y").use { assertEquals("through", it.body.string()) }
        assertEquals(listOf(listOf("x"), listOf("x", "y")), outlets.map { outlet -> outlet.visits.map { Errand(it).url.substringAfterLast('/') } })
        assertEquals(listOf(OUTLET_TOKEN), outlets.flatMap { it.visits }.map { it.header("X-Sky-Token") }.distinct())
        val sent = Errand(outlets[0].visits.single()).headers.toMap()
        assertEquals(listOf("1", "https://skystream.invalid/x"), listOf("X-Mine", "X-Signed").map(sent::get))
    }

    @Test
    fun `the outlet hears which session a request is for, also when the extension builds it anew`() {
        val outlet = site { it.bring(200, "through".toByteArray()) }
        val endpoint = endpoint()
        val anew = handle { it.proceed(Request.Builder().url("https://skystream.invalid/new").build()) }
        for (session in listOf("s-1", "s_2", null)) {
            val address = ask(endpoint, "handle" to anew, "url" to "https://skystream.invalid/x")
            send(endpoint, address, outlet = "${outlet.port} $OUTLET_TOKEN", session = session).close()
        }
        assertEquals(listOf("s-1", "s_2", null), outlet.visits.map { it.header("X-Sky-Session") })
        assertRefused(400, send(endpoint, ask(endpoint, "handle" to anew, "url" to "https://skystream.invalid/x"), session = "a b"))
    }

    // What goes wrong.

    @Test
    fun `whatever an interceptor throws is a 502, and one that ran out of memory is told the app`() {
        val told = Collections.synchronizedList(mutableListOf<Pair<Throwable, Boolean>>())
        HostHooks.pluginFailed = { error, onMainThread -> told += error to onMainThread }
        val origin = site { it.answer(200, "the site's") }
        val endpoint = endpoint()
        val errors = listOf(
            IOException("secret"), IllegalStateException("secret"), NoClassDefFoundError("secret"), StackOverflowError("secret"),
            InterruptedException("secret"), OutOfMemoryError("secret"),
        )
        for (error in errors) {
            assertRefused(502, fetch(endpoint, origin.url("/secret"), handle { throw error }), "$error")
            // Also one that had its answer: that request ends with it.
            assertRefused(502, fetch(endpoint, origin.url("/secret"), handle { it.proceed(it.request()); throw error }), "$error")
        }
        assertEquals(List(2) { errors.last() to false }, told)
        val closed = site {}.also(Site::close)
        assertRefused(502, fetch(endpoint, closed.url("/secret")))
        val weird = handle { chain -> chain.proceed(chain.request()).newBuilder().code(700).build() }
        assertRefused(502, fetch(endpoint, origin.url("/secret"), weird))
        // The log has the status and the error's type, and nothing else.
        val types = errors.flatMap { listOf(it.javaClass.name, it.javaClass.name) } + "java.net.ConnectException" + "java.net.ProtocolException"
        assertEquals(types.map { "video endpoint: 502 $it" }, logged.toList())
        send(endpoint, ask(endpoint, path = "/v1/ping")).use { assertEquals(200, it.code) }
    }

    @Test
    fun `an extension that fails in the middle of a body cuts the answer, and running out of memory there is told too`() {
        val told = Collections.synchronizedList(mutableListOf<Throwable>())
        HostHooks.pluginFailed = { error, _ -> told += error }
        val origin = site { it.answer(200, "0123456789") }
        val memory = OutOfMemoryError("Java heap space")
        val handle = handle { chain ->
            val answer = chain.proceed(chain.request())
            val failing = object : ForwardingSource(answer.body.source()) {
                var reads = 0

                override fun read(sink: Buffer, byteCount: Long): Long = if (reads++ == 0) super.read(sink, 5) else throw memory
            }
            answer.newBuilder().body(failing.buffer().asResponseBody(null, 10)).build()
        }
        val reader = reader(endpoint(), origin.url("/x"), handle)
        assertNotNull(reader.head())
        assertEquals("01234", reader.rest())
        assertSame(memory, told.single())
        assertEquals(listOf("video endpoint: cut java.lang.OutOfMemoryError"), logged.toList())
    }

    @Test
    fun `a body of an extension's own can fail wherever it is asked, and its reader is never left waiting`() {
        val origin = site { it.answer(200, "0123456789") }
        val endpoint = endpoint()
        val never = CountDownLatch(1).also { opened += AutoCloseable(it::countDown) }
        fun body(type: () -> MediaType? = { null }, close: () -> Unit = {}) = handle { chain ->
            chain.proceed(chain.request()).close()
            val source = object : ForwardingSource(Buffer().writeUtf8("its own")) {
                override fun close() = close()
            }.buffer()
            val body = object : ResponseBody() {
                override fun contentType() = type()
                override fun contentLength() = 7L
                override fun source() = source
            }
            Response.Builder().request(chain.request()).protocol(Protocol.HTTP_1_1).code(200).message("").body(body).build()
        }
        assertRefused(502, fetch(endpoint, origin.url("/x"), body(type = { error("no type") })))
        for (close in listOf({ error("not now") }, { while (never.count > 0) runCatching { never.await() } })) {
            assertTrue(reader(endpoint, origin.url("/x"), body(close = close)).rest().endsWith("\r\n\r\nits own"))
        }
    }

    // A site's checks, and its pages.

    @Test
    fun `an answer from inside a page is judged by what is in it, whatever its type - a 502 when the page broke it`() {
        val browser = browser()
        onlyTheBrowserGetsThrough()
        val origin = site { it.answer(403, "a check", CHECK) }
        val endpoint = endpoint()
        val seen = AtomicInteger()
        val handle = handle { seen.incrementAndGet(); it.proceed(it.request()) }
        var asked = 0
        fun answer(type: String?, body: ByteArray, status: Int = 200): Response {
            // A page reads whatever comes as UTF-8.
            browser.page = PageResponse(status, "", listOfNotNull(type?.let { "Content-Type" to it }).toMap(), body.decodeToString())
            return fetch(endpoint, origin.url("/x"), handle).also {
                asked++
                val counts = listOf(seen.get(), origin.visits.size, browser.fetches.get(), browser.solves.get())
                assertEquals(listOf(asked, asked, asked, 0), counts, "the interceptor, the site, its page, solves: $type")
            }
        }
        val playlist = "#EXTM3U\n#EXTINF:4,Käse\na.ts\n"
        for ((type, text) in listOf(
            "application/vnd.apple.mpegurl" to playlist, "audio/x-mpegURL; charset=utf-8" to playlist, "text/vtt" to "WEBVTT",
            "text/html" to playlist, "application/dash+xml" to "<MPD/>", "application/json" to "{}",
            // Sites send a playlist as anything.
            "application/octet-stream" to playlist, "image/png" to playlist, null to playlist,
            "application/octet-stream" to "<?xml version=\"1.0\"?><MPD><Title>Käse</Title></MPD>", null to "WEBVTT",
            // A letter of two bytes lies across the end of what is looked at.
            "text/vtt" to "x".repeat(8 * 1024 - 1) + "ä".repeat(10),
        )) {
            answer(type, text.toByteArray()).use {
                assertEquals(200, it.code, "$type")
                assertEquals(text, it.body.string())
                assertEquals(origin.url("/x"), it.header("X-Sky-Final-Url"))
            }
        }
        // A title in another alphabet's bytes keeps nobody from playing.
        val latin = playlist.toByteArray(Charsets.ISO_8859_1)
        answer("application/vnd.apple.mpegurl", latin).use { assertEquals(latin.decodeToString(), it.body.string()) }
        // The end of a range can cut a letter in two.
        val cut = "WEBVTT Kä".toByteArray().dropLast(1).toByteArray()
        answer("text/vtt", cut).use { assertEquals("WEBVTT K\uFFFD", it.body.string()) }
        for (status in listOf(204, 403, 404, 410, 416)) {
            answer(null, ByteArray(0), status).use { assertEquals(status to "", it.code to it.body.string()) }
        }
        val key = ByteArray(16) { (0x80 + 7 * it).toByte() }
        assertFalse('\u0000' in key.decodeToString(), "only its U+FFFD tell")
        for (type in listOf("video/mp2t", "application/octet-stream", "image/png", null, "text/html", "text/plain", "application/json")) {
            assertRefused(502, answer(type, SEGMENT), "a segment as $type")
            assertRefused(502, answer(type, key), "a key as $type")
        }
    }

    @Test
    fun `where only the browser gets through the site is asked first, and what has no check there comes whole`() {
        val browser = browser()
        onlyTheBrowserGetsThrough()
        val origin = site { it.answer(200, SEGMENT, "Content-Type" to "video/mp2t") }
        fetch(endpoint(), origin.url("/x.ts")).use { assertContentEquals(SEGMENT, it.body.bytes()) }
        assertEquals(0, browser.fetches.get())
    }

    @Test
    fun `an interceptor sees each request once, also when a check has to be solved for it`() {
        val browser = browser(WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0"))
        val origin = site {
            if (it.header("Cookie") == "cf_clearance=ok") it.answer(200, SEGMENT) else it.answer(403, "a check", CHECK)
        }
        val endpoint = endpoint()
        val seen = AtomicInteger()
        val opens = handle { chain ->
            seen.incrementAndGet()
            val url = chain.request().url
            chain.proceed(chain.request().newBuilder().url(url.newBuilder().encodedPath("/open${url.encodedPath}").build()).build())
        }
        fetch(endpoint, origin.url("/x.ts"), opens).use { assertContentEquals(SEGMENT, it.body.bytes()) }
        assertEquals(listOf("/open/x.ts", "/open/x.ts"), origin.visits.map { it.target }, "the check, and the segment")
        assertEquals(listOf(1, 1, 0), listOf(seen.get(), browser.solves.get(), browser.fetches.get()))
        fetch(endpoint, origin.url("/y.ts"), opens).use { assertContentEquals(SEGMENT, it.body.bytes()) }
        assertEquals("/open/y.ts", origin.visits.drop(2).single().target)
        assertEquals(listOf(2, 1, 0), listOf(seen.get(), browser.solves.get(), browser.fetches.get()))
    }

    @Test
    fun `an answer a page broke is a dead site to the interceptor, which may ask another`() {
        val browser = browser()
        onlyTheBrowserGetsThrough()
        browser.page = PageResponse(200, "", mapOf("Content-Type" to "video/mp2t"), SEGMENT.decodeToString())
        val origin = site { if (it.target == "/x.ts") it.answer(403, "a check", CHECK) else it.answer(200, SEGMENT) }
        val falls = handle { chain ->
            try {
                chain.proceed(chain.request())
            } catch (_: IOException) {
                chain.proceed(Request.Builder().url(origin.url("/other.ts")).build())
            }
        }
        fetch(endpoint(), origin.url("/x.ts"), falls).use { assertContentEquals(SEGMENT, it.body.bytes()) }
        assertEquals(listOf("/x.ts", "/other.ts"), origin.visits.map { it.target })
        assertEquals(1, browser.fetches.get())
    }

    @Test
    fun `an extension that gives CloudflareKiller for its videos gets no broken segment either`() {
        val browser = browser()
        onlyTheBrowserGetsThrough()
        // A refusal with none of a check's marks is the killer's alone.
        val origin = site {
            if (it.target == "/free.ts") it.answer(200, SEGMENT) else it.answer(403, "Access Denied", "Server" to "cloudflare")
        }
        val endpoint = endpoint()
        val handle = handle(CloudflareKiller())
        fetch(endpoint, origin.url("/free.ts"), handle).use { assertContentEquals(SEGMENT, it.body.bytes()) }
        assertEquals(0, browser.fetches.get())
        browser.page = PageResponse(200, "", mapOf("Content-Type" to "video/mp2t"), SEGMENT.decodeToString())
        assertRefused(502, fetch(endpoint, origin.url("/x.ts"), handle))
        browser.page = PageResponse(200, "", emptyMap(), "#EXTM3U")
        fetch(endpoint, origin.url("/x.m3u8"), handle).use { assertEquals("#EXTM3U", it.body.string()) }
        assertEquals(listOf(2, 0), listOf(browser.fetches.get(), browser.solves.get()))
    }

    // How much at once.

    @Test
    fun `more requests at once than it has places for get a 503, and a place comes free`() {
        assertEquals(32, VideoEndpoint.REQUESTS)
        val asked = CountDownLatch(2)
        val go = CountDownLatch(1)
        val origin = site {
            if (it.target == "/slow") {
                asked.countDown()
                go.awaitIt("the go")
            }
            it.answer(200, "the site's")
        }
        val endpoint = endpoint(requests = 2)
        val readers = List(2) { reader(endpoint, origin.url("/slow")) }
        asked.awaitIt("both requests")
        assertRefused(503, fetch(endpoint, origin.url("/x")))
        send(endpoint, ask(endpoint, path = "/v1/ping")).use { assertEquals(200, it.code, "a ping takes none") }
        assertRefused(410, fetch(endpoint, origin.url("/x"), "cs3:0.0"), "nor does what can't be fetched")
        go.countDown()
        for (reader in readers) reader.use { assertTrue(it.rest().endsWith("the site's")) }
        awaitAnswer(200) { fetch(endpoint, origin.url("/x")).use { it.code } }
    }

    // Who leaves.

    @Test
    fun `a reader who leaves ends the site's request, before its answer and in the middle of it`() {
        val asked = CountDownLatch(4)
        val gone = CountDownLatch(4)
        val origin = site { visit ->
            asked.countDown()
            if (visit.target == "/middle") {
                visit.head(200, "Content-Type" to "video/mp2t", "Content-Length" to "1000", "Connection" to "close")
                visit.send("first")
            }
            visit.awaitLeft()
            gone.countDown()
        }
        val endpoint = endpoint(idleMs = 100)
        val before = List(2) { reader(endpoint, origin.url("/before")) }
        val middle = List(2) { reader(endpoint, origin.url("/middle")).also { it.awaitText("first") } }
        asked.awaitIt("all four requests")
        for (readers in listOf(before, middle)) {
            readers[0].leave()
            readers[1].leave(reset = true)
        }
        gone.awaitIt("the end of all four")
        // With its threads, whatever they had to say.
        waitFor("the end of its threads") { threads().none { it.name.endsWith("request") } }
        assertEquals(emptyList(), logged.toList(), "leaving is nothing to report")
    }

    @Test
    fun `a reader who stopped reading and then leaves ends the site's request too`() {
        val gone = CountDownLatch(1)
        val sent = AtomicInteger()
        val origin = site { visit ->
            visit.head(200, "Content-Type" to "video/mp2t", "Transfer-Encoding" to "chunked", "Connection" to "close")
            val piece = "x".repeat(64 * 1024)
            runCatching {
                while (true) {
                    visit.chunk(piece)
                    sent.addAndGet(piece.length)
                }
            }
            gone.countDown()
        }
        val reader = reader(endpoint(), origin.url("/film"))
        reader.awaitText("xxx")
        // Full buffers stop the site: for two seconds nothing more goes out.
        var before = -1
        waitFor("the site's stop") { (sent.get() == before).also { stopped -> if (!stopped) { before = sent.get(); Thread.sleep(2_000) } } }
        assertTrue(before < 64 * 1024 * 1024, "$before bytes")
        assertEquals(1, gone.count, "it waits for its reader")
        reader.leave()
        gone.awaitIt("the end of the site's request")
    }

    @Test
    fun `a reader who pauses with some of a whole answer unread loses nothing, and has its connection until it leaves`() {
        // Too much for the reader's buffer, and little enough for the endpoint to be done with it before the reader goes on.
        val body = "0123456789abcdef".repeat(6 * 1024)
        val origin = site { it.answer(200, body) }
        val endpoint = endpoint(requests = 1, idleMs = 100)
        val written = CountDownLatch(1)
        // An answer is closed last, once all of it is written.
        val tells = handle { chain ->
            val answer = chain.proceed(chain.request())
            val source = object : ForwardingSource(answer.body.source()) {
                override fun close() = super.close().also { written.countDown() }
            }
            answer.newBuilder().body(source.buffer().asResponseBody(null, answer.body.contentLength())).build()
        }
        val reader = reader(endpoint, origin.url("/film"), tells)
        assertEquals("HTTP/1.1 200", reader.head()?.first()?.trim())
        written.awaitIt("the end of the writing")
        // On a connection nobody holds, this brings at once what a pause of minutes does: a reset, and the unread is lost.
        reader.send("still here")
        assertEquals(body, reader.rest())
        assertRefused(503, fetch(endpoint, origin.url("/x")), "it is still there, in the only place")
        reader.leave()
        waitFor("the end of its threads") { threads().none { it.name.endsWith("request") } }
        fetch(endpoint, origin.url("/x")).use { assertEquals(200, it.code, "the place is free") }
    }

    @Test
    fun `an interceptor that hangs is interrupted when its reader leaves, and one that won't hear it keeps no place`() {
        val hangs = CountDownLatch(2)
        val interrupted = CountDownLatch(1)
        val never = CountDownLatch(1).also { opened += AutoCloseable(it::countDown) }
        val origin = site { it.answer(200, "the site's") }
        val endpoint = endpoint(requests = 1)
        val sleeps = handle {
            hangs.countDown()
            try {
                Thread.sleep(60_000)
            } catch (e: InterruptedException) {
                interrupted.countDown()
            }
            it.proceed(it.request())
        }
        val deaf = handle {
            hangs.countDown()
            while (never.count > 0) runCatching { never.await() }
            it.proceed(it.request())
        }
        for ((left, handle) in listOf(1L to sleeps, 0L to deaf)) {
            hangingReader(endpoint, origin.url("/hangs"), handle) { hangs.count == left }.leave()
            awaitAnswer(200) { fetch(endpoint, origin.url("/x")).use { it.code } }
        }
        interrupted.awaitIt("the interrupt")
        never.countDown()
        assertTrue(origin.visits.none { it.target == "/hangs" }, "nobody waits for those any more")
    }

    @Test
    fun `interceptors that hang for good use its threads up in the end - it says so, and works again when they let go`() {
        val hanging = AtomicInteger()
        val never = CountDownLatch(1).also { opened += AutoCloseable(it::countDown) }
        val origin = site { it.answer(200, "the site's") }
        // Four threads, two for each request.
        val endpoint = endpoint(requests = 1)
        val deaf = handle {
            hanging.incrementAndGet()
            while (never.count > 0) runCatching { never.await() }
            it.proceed(it.request())
        }
        fun get() = fetch(endpoint, origin.url("/x")).use { it.code }
        fun ping() = send(endpoint, ask(endpoint, path = "/v1/ping")).use { it.code }
        for (count in 1..3) {
            awaitAnswer(200, ::get)
            hangingReader(endpoint, origin.url("/hangs"), deaf) { hanging.get() == count }.leave()
        }
        // One thread is left. It can answer, and not fetch.
        awaitAnswer(503, ::get)
        awaitAnswer(503, ::ping)
        assertFalse(endpoint.answers(), "so that [running] starts another")
        never.countDown()
        awaitAnswer(200, ::get)
        awaitAnswer(200, ::ping)
    }

    // Its listener.

    @Test
    fun `the listener comes back - a stream that plays goes on, on the same port and with the same token`() {
        val go = CountDownLatch(1)
        val origin = site {
            if (it.target == "/x") return@site it.answer(200, "the site's")
            it.head(200, "Content-Type" to "video/mp2t", "Content-Length" to "9", "Connection" to "close")
            it.send("first")
            go.awaitIt("the go")
            it.send("last")
        }
        val endpoint = endpoint()
        val (port, token) = endpoint.port to endpoint.token
        val stream = reader(endpoint, origin.url("/film")).also { it.awaitText("first") }
        repeat(3) {
            endpoint.dropListener()
            // Nobody asks the endpoint to run in between.
            awaitAnswer(200) { fetch(endpoint, origin.url("/x")).use { it.code } }
        }
        assertEquals(port to token, endpoint.port to endpoint.token)
        go.countDown()
        assertEquals("last", stream.rest())
    }

    @Test
    fun `a listener that can't be had, or fails at once, is tried for with longer and longer pauses`() {
        assertEquals(listOf(0L, 100, 200, 400, 800, 1_600, 2_000, 2_000), generateSequence(0L, VideoEndpoint::longer).take(8).toList())
        val tries = Collections.synchronizedList(mutableListOf<Long>())
        val accepts = AtomicInteger()
        var other: ServerSocket? = null
        val endpoint = endpoint { port ->
            if (port == 0) return@endpoint VideoEndpoint.listen(0)
            tries += System.nanoTime()
            when (tries.size) {
                // Someone else has the port.
                1 -> {
                    other = VideoEndpoint.listen(port).also(opened::add)
                    VideoEndpoint.listen(port)
                }
                2 -> VideoEndpoint.listen(port)
                // It listens, and is lost at once: asked twice, iOS would never answer the second time.
                3, 4 -> {
                    other?.close()
                    val error = if (tries.size == 3) SocketException("Bad file descriptor") else OutOfMemoryError("Java heap space")
                    object : ServerSocket(port, 50, LOOPBACK) {
                        override fun accept(): Socket {
                            accepts.incrementAndGet()
                            throw error
                        }
                    }
                }
                else -> VideoEndpoint.listen(port)
            }
        }
        endpoint.dropListener()
        awaitAnswer(200) { send(endpoint, ask(endpoint, path = "/v1/ping")).use { it.code } }
        assertEquals(5, tries.size)
        assertEquals(2, accepts.get(), "each was asked once")
        val pauses = synchronized(tries) { tries.zipWithNext { a, b -> (b - a) / 1_000_000 } }
        for ((least, pause) in listOf(100, 200, 400, 800).zip(pauses)) assertTrue(pause >= least, "$pauses")
        // One that works starts them over.
        endpoint.dropListener()
        waitFor("the next listener") { tries.size == 6 }
        awaitAnswer(200) { send(endpoint, ask(endpoint, path = "/v1/ping")).use { it.code } }
    }

    @Test
    fun `a closed endpoint is gone - its port, its requests and its loop`() {
        val gone = CountDownLatch(1)
        val origin = site {
            it.head(200, "Content-Length" to "10", "Connection" to "close")
            it.send("first")
            it.awaitLeft()
            gone.countDown()
        }
        val opens = AtomicInteger()
        val endpoint = endpoint { opens.incrementAndGet(); VideoEndpoint.listen(it) }
        val reader = reader(endpoint, origin.url("/x")).also { it.awaitText("first") }
        endpoint.close()
        gone.awaitIt("the end of the site's request")
        assertEquals("", runCatching { reader.rest() }.getOrDefault(""))
        assertFailsWith<IOException> { Socket(LOOPBACK, endpoint.port).close() }
        endpoint.close()
        assertFalse(endpoint.answers())
        assertEquals(1, opens.get(), "none is opened again")
    }

    @Test
    fun `running answers with the endpoint that runs, and with a new one when that is gone`() {
        val first = VideoEndpoint.running().also { opened += AutoCloseable(it::close) }
        assertSame(first, VideoEndpoint.running())
        send(first, ask(first, path = "/v1/ping")).use { assertEquals(200, it.code) }
        first.dropListener()
        assertSame(first, VideoEndpoint.running(), "it waited for the listener to come back")
        send(first, ask(first, path = "/v1/ping")).use { assertEquals(200, it.code) }
        first.close()
        val second = VideoEndpoint.running().also { opened += AutoCloseable(it::close) }
        assertNotEquals(first.token, second.token)
        send(second, ask(second, path = "/v1/ping")).use { assertEquals(200, it.code) }
        val several = Collections.synchronizedSet(mutableSetOf<VideoEndpoint>())
        List(8) { thread { several += VideoEndpoint.running() } }.forEach(Thread::join)
        assertEquals(setOf(second), several.toSet())
    }

    @Test
    fun `a listener that died without a word is found out by a ping, and opened again`() {
        val opens = AtomicInteger()
        val endpoint = endpoint { port ->
            if (opens.incrementAndGet() > 1) return@endpoint VideoEndpoint.listen(port)
            object : ServerSocket(port, 50, LOOPBACK) {
                private val closed = CountDownLatch(1)

                /** The kernel takes connections, and nobody hears of them. */
                override fun accept(): Socket {
                    closed.await()
                    throw SocketException("Socket closed")
                }

                override fun close() {
                    super.close()
                    closed.countDown()
                }
            }
        }
        assertTrue(endpoint.answers())
        assertEquals(2, opens.get())
        send(endpoint, ask(endpoint, path = "/v1/ping")).use { assertEquals(200, it.code) }
    }

    @Test
    fun `its threads keep no process alive, and all but its loop end when there is nothing to do`() {
        waitFor("the end of other tests' threads") { threads().isEmpty() }
        val origin = site { it.answer(200, "the site's") }
        val endpoint = endpoint(idleMs = 100)
        reader(endpoint, origin.url("/x")).use { assertTrue(it.rest().endsWith("the site's")) }
        assertTrue(threads().all(Thread::isDaemon))
        waitFor("their end") { threads().size == 1 }
        fetch(endpoint, origin.url("/x")).use { assertEquals(200, it.code, "and come back") }
    }

    /** The endpoints' threads: a loop each, and those of requests. */
    private fun threads() = Thread.getAllStackTraces().keys.filter { it.name.startsWith("video endpoint") }

    /** Asks again until the answer is [status]: what a test waits for has no event it could hear. */
    private fun awaitAnswer(status: Int, ask: () -> Int) = waitFor("a $status") { runCatching(ask).getOrNull() == status }

    private fun waitFor(what: String, met: () -> Boolean) {
        val end = System.nanoTime() + 10_000_000_000
        while (!met()) {
            if (System.nanoTime() > end) fail("$what didn't come within 10 s")
            Thread.sleep(10)
        }
    }

    private companion object {
        const val OUTLET_TOKEN = "what-the-outlet-lets-in"
        val AS_IS = Interceptor { it.proceed(it.request()) }

        /** A header by which a site says that its answer is a check. */
        val CHECK = "cf-mitigated" to "challenge"

        /** The start of a segment, which is no text. */
        val SEGMENT = byteArrayOf(0x47, 0x40, 0, 0x10, 0, 0, 0xB0.toByte(), 0x0D, 0, 1)
    }
}
