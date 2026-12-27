package dev.akash.cs3engine.video

import dev.akash.cs3engine.host.WebClearance
import dev.akash.cs3engine.host.WebClearanceStore
import okhttp3.Headers
import okhttp3.Interceptor
import okhttp3.OkHttp
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okio.Buffer
import okio.GzipSink
import okio.buffer
import java.io.IOException
import java.util.concurrent.atomic.AtomicReference
import kotlin.random.Random
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse

/** The way out of the endpoint's client, with a stand-in for the app's outlet: `outlet_route_test.dart` tests that one. */
class OutletInterceptorTest {
    private val sites = mutableListOf<Site>()
    private val asIs = Interceptor { it.proceed(it.request()) }

    @AfterTest
    fun stop() = sites.forEach(Site::close)

    private fun site(answer: (Site.Visit) -> Unit) = Site(answer).also(sites::add)

    /** The endpoint's client: [extension] is the interceptor of one, and [outlet] what the app named. */
    private fun client(outlet: Site?, extension: Interceptor = asIs): OkHttpClient {
        val named = outlet?.let { Outlet(it.port, TOKEN) }
        return OkHttpClient.Builder().addInterceptor(extension).addInterceptor(OutletInterceptor { named }).build()
    }

    private fun OkHttpClient.get(url: String, vararg headers: Pair<String, String>): Response =
        newCall(Request.Builder().url(url).headers(Headers.headersOf(*headers.flatMap { it.toList() }.toTypedArray())).build()).execute()

    private fun gzip(bytes: ByteArray): ByteArray =
        Buffer().also { packed -> GzipSink(packed).buffer().use { it.write(bytes) } }.readByteArray()

    @Test
    fun `a request arrives at the outlet as the extension's interceptor left it`() {
        val outlet = site { it.bring(200, "ok".toByteArray()) }
        val client = client(outlet) { chain ->
            chain.proceed(
                chain.request().newBuilder()
                    .url("https://cdn.skystream.invalid/a%20b/live.m3u8?x=1&x=ü#t=5")
                    .removeHeader("X-Gone")
                    .header("Referer", "https://changed.invalid/")
                    .addHeader("x-TwIce", "1")
                    .addHeader("x-TwIce", "2")
                    .build(),
            )
        }
        client.get(
            "http://skystream.invalid/live.m3u8",
            "X-Gone" to "1", "Referer" to "https://first.invalid/", "user-AGENT" to "Player/1.0",
        ).close()
        val visit = outlet.visits.single()
        assertEquals(listOf("GET", "/out", TOKEN), listOf(visit.method, visit.target, visit.header("X-Sky-Token")))
        val errand = Errand(visit)
        assertEquals("https://cdn.skystream.invalid/a%20b/live.m3u8?x=1&x=%C3%BC", errand.url)
        assertEquals(
            listOf("user-AGENT" to "Player/1.0", "Referer" to "https://changed.invalid/", "x-TwIce" to "1", "x-TwIce" to "2"),
            errand.headers,
        )
    }

    @Test
    fun `a request built from nothing goes there too, with OkHttp's own agent`() {
        val outlet = site { it.bring(200, "ok".toByteArray()) }
        val client = client(outlet) { chain ->
            chain.proceed(Request.Builder().url("https://other.invalid/built").head().build())
        }
        client.get("http://skystream.invalid/live.m3u8", "X-Mine" to "1").close()
        val errand = Errand(outlet.visits.single())
        assertEquals("HEAD" to "https://other.invalid/built", errand.method to errand.url)
        assertEquals(listOf("User-Agent" to "okhttp/${OkHttp.VERSION}"), errand.headers)
    }

    @Test
    fun `a clearance's cookie for https alone goes to the outlet by name, for it may go out to https alone`() {
        WebClearanceStore.setSites(
            mapOf(
                "skystream.invalid" to
                    WebClearance(mapOf("cf_clearance" to "ok", "seen" to "1"), "Browser/1.0", secure = setOf("cf_clearance")),
            ),
        )
        try {
            val outlet = site { it.bring(200, "ok".toByteArray()) }
            val client = client(outlet) { it.proceed(WebClearanceStore.apply(it.request())) }
            for (scheme in listOf("https", "http")) client.get("$scheme://skystream.invalid/a.ts").close()
            // The outlet follows the redirects: from http to https too.
            for (visit in outlet.visits) {
                assertEquals("cf_clearance=ok; seen=1", Errand(visit).headers.single { it.first == "Cookie" }.second)
                assertEquals(listOf("cf_clearance" to "ok"), unpack(visit.header("X-Sky-Secure")!!))
            }
            client.get("https://other.invalid/a.ts").close()
            assertEquals(null, outlet.visits.last().header("X-Sky-Secure"))
        } finally {
            WebClearanceStore.setSites(emptyMap())
        }
    }

    @Test
    fun `the extension sees what the site answered, and nothing of ours`() {
        val outlet = site {
            it.bring(
                206, "0123456789".toByteArray(),
                "content-type" to "video/mp2t", "content-range" to "bytes 0-9/100", "set-cookie" to "a=1", "set-cookie" to "b=2",
                "content-disposition" to "inline; filename=\"Käse 日本.mkv\"",
                finalUrl = "https://edge.invalid/x%2fy?k=1",
            )
        }
        client(outlet).get("https://skystream.invalid/x", "X-Mine" to "1").use { answer ->
            assertEquals(206, answer.code)
            assertEquals(
                listOf(
                    "content-type" to "video/mp2t", "content-range" to "bytes 0-9/100", "set-cookie" to "a=1", "set-cookie" to "b=2",
                    "content-disposition" to "inline; filename=\"Käse 日本.mkv\"",
                ),
                answer.headers.toList(),
            )
            assertEquals("https://edge.invalid/x%2fy?k=1", "${answer.request.url}")
            assertEquals(listOf("X-Mine" to "1"), answer.request.headers.toList())
            assertEquals(10L to "video/mp2t", answer.body.contentLength() to "${answer.body.contentType()}")
            assertEquals("0123456789", answer.body.string())
            // An OkHttp answer leads to the request that was on the wire, which has the token.
            assertEquals(listOf(null, null, null), listOf(answer.networkResponse, answer.cacheResponse, answer.priorResponse))
            for (ours in listOf(TOKEN, "${outlet.port}", "X-Sky")) {
                assertFalse("$answer ${answer.headers} ${answer.request} ${answer.message}".contains(ours, ignoreCase = true), ours)
            }
        }
    }

    @Test
    fun `without a redirect the answer's request is the one the extension sent, its fragment too`() {
        val outlet = site { it.bring(404, "none".toByteArray()) }
        client(outlet).get("https://skystream.invalid/x#t=5", "Authorization" to "Bearer made-up").use { answer ->
            assertEquals(404 to "https://skystream.invalid/x#t=5", answer.code to "${answer.request.url}")
            assertEquals("Bearer made-up", answer.request.header("Authorization"))
        }
    }

    @Test
    fun `after a redirect to another scheme, host or port the request has no Authorization, as with OkHttp`() {
        val last = AtomicReference<String>()
        val outlet = site { it.bring(200, "ok".toByteArray(), finalUrl = last.get()) }
        val client = client(outlet)
        for ((end, kept) in listOf(
            "http://skystream.invalid:8080/elsewhere" to "Bearer made-up",
            "http://skystream.invalid:8081/x" to null,
            "https://skystream.invalid:8080/x" to null,
            "http://cdn.skystream.invalid:8080/x" to null,
        )) {
            last.set(end)
            client.get("http://skystream.invalid:8080/x", "Authorization" to "Bearer made-up", "X-Mine" to "1").use { answer ->
                assertEquals(end, "${answer.request.url}")
                assertEquals(listOf(kept, "1"), listOf("Authorization", "X-Mine").map(answer.request::header), end)
            }
        }
    }

    @Test
    fun `an interceptor that proceeds twice makes two requests, and has to close the first answer`() {
        val outlet = site { visit -> visit.bring(if ("again" in Errand(visit).url) 200 else 403, "ok".toByteArray()) }
        val again = Request.Builder().url("https://skystream.invalid/again").build()
        val twice = client(outlet) { chain ->
            chain.proceed(chain.request()).use { assertEquals(403, it.code) }
            chain.proceed(again)
        }
        twice.get("https://skystream.invalid/first").use { assertEquals(200, it.code) }
        assertEquals(listOf("first", "again"), outlet.visits.map { Errand(it).url.substringAfterLast('/') })
        // What OkHttp says to an extension that forgets, and so CloudStream.
        val open = client(outlet) { chain ->
            chain.proceed(chain.request())
            chain.proceed(again)
        }
        assertFailsWith<IllegalStateException> { open.get("https://skystream.invalid/first") }
    }

    @Test
    fun `an interceptor may catch the outlet's refusal and ask another address`() {
        // A refusal with a body nobody has read: OkHttp lets no second request out while the first answer is open.
        val outlet = site { if ("dead" in Errand(it).url) it.answer(502, "refused") else it.bring(200, "ok".toByteArray()) }
        val client = client(outlet) { chain ->
            try {
                chain.proceed(chain.request())
            } catch (_: IOException) {
                chain.proceed(Request.Builder().url("https://skystream.invalid/other").build())
            }
        }
        client.get("https://skystream.invalid/dead").use { assertEquals("ok", it.body.string()) }
        assertEquals(listOf("dead", "other"), outlet.visits.map { Errand(it).url.substringAfterLast('/') })
    }

    @Test
    fun `a POST, and a cookie with an umlaut, go out past the outlet`() {
        val outlet = site { it.bring(200, "ok".toByteArray()) }
        val origin = site { it.answer(200, "the site's") }
        val umlaut = Headers.Builder().addUnsafeNonAscii("Cookie", "name=Jürgen").build()
        for (request in listOf(
            Request.Builder().url(origin.url("/token")).post("q=1".toRequestBody()).build(),
            Request.Builder().url(origin.url("/options")).method("OPTIONS", null).build(),
            Request.Builder().url(origin.url("/live.m3u8")).headers(umlaut).build(),
        )) {
            client(outlet) { it.proceed(request) }.get("https://skystream.invalid/x").use { assertEquals("the site's", it.body.string()) }
        }
        assertEquals(listOf("POST /token", "OPTIONS /options", "GET /live.m3u8"), origin.visits.map { "${it.method} ${it.target}" })
        assertEquals(emptyList(), outlet.visits)
    }

    @Test
    fun `where no outlet was named OkHttp goes out itself`() {
        val origin = site { it.answer(200, "the site's") }
        client(null).get(origin.url("/x")).use { assertEquals("the site's", it.body.string()) }
    }

    @Test
    fun `an answer of the outlet's own, an unreadable one and none at all are a dead site to the extension`() {
        val address = "https://skystream.invalid/secret-path"
        fun fails(outlet: Site) {
            val error = assertFailsWith<IOException> { client(outlet).get(address) }
            for (secret in listOf(TOKEN, "skystream")) assertFalse(secret in "$error", "$error")
        }
        // Its own never have the site's last address.
        for (status in listOf(400, 403, 502)) fails(site { it.answer(status, "") })
        fails(site { it.answer(200, "ok", "X-Sky-Headers" to packed()) })
        fails(site { it.answer(200, "ok", "X-Sky-Final-Url" to "not an address", "X-Sky-Headers" to packed()) })
        fails(site { it.answer(200, "ok", "X-Sky-Final-Url" to address) })
        fails(site { it.answer(200, "ok", "X-Sky-Final-Url" to address, "X-Sky-Headers" to "bm90IGpzb24=") })
        fails(site { it.answer(200, "ok", "X-Sky-Final-Url" to address, "X-Sky-Headers" to "W1sxXV0=") })
        fails(site {}.also(Site::close))
    }

    @Test
    fun `a gzip body is unpacked only where OkHttp would have asked for it`() {
        val body = gzip("the playlist".toByteArray())
        val outlet = site { it.bring(200, body, "Content-Encoding" to "gzip", "Content-Length" to "${body.size}", "ETag" to "1") }
        val client = client(outlet)
        client.get("https://skystream.invalid/x").use { answer ->
            assertEquals(listOf("ETag" to "1"), answer.headers.toList(), "its length and its packing are gone")
            assertEquals(-1L, answer.body.contentLength())
            assertEquals("the playlist", answer.body.string())
        }
        for (asked in listOf(
            listOf("Accept-Encoding" to "gzip"),
            listOf("range" to "bytes=0-"),
            listOf("accept-encoding" to "gzip", "Range" to "bytes=0-"),
        )) {
            client.get("https://skystream.invalid/x", *asked.toTypedArray()).use { answer ->
                assertEquals(listOf("gzip", "${body.size}"), listOf("Content-Encoding", "Content-Length").map(answer::header), "$asked")
                assertEquals(body.toList(), answer.body.bytes().toList(), "$asked")
            }
        }
        // An answer without a body has nothing to unpack. A HEAD's length stays the file's.
        val unchanged = site { it.bring(304, ByteArray(0), "Content-Encoding" to "gzip", "ETag" to "1") }
        client(unchanged).get("https://skystream.invalid/x", "If-None-Match" to "1").use { answer ->
            assertEquals(listOf("304", "gzip", ""), listOf("${answer.code}", answer.header("Content-Encoding"), answer.body.string()))
        }
        client(outlet) { it.proceed(it.request().newBuilder().head().build()) }.get("https://skystream.invalid/x").use { answer ->
            assertEquals(listOf("gzip", "${body.size}"), listOf("Content-Encoding", "Content-Length").map(answer::header))
            assertEquals("", answer.body.string())
        }
    }

    @Test
    fun `a body the outlet cuts short fails while it's read, packed or not`() {
        val body = Random(1).nextBytes(20_000)
        val outlet = site { visit ->
            val packed = "gzip" in Errand(visit).url
            visit.head(
                200, "Transfer-Encoding" to "chunked", "Connection" to "close", "X-Sky-Final-Url" to Errand(visit).url,
                "X-Sky-Headers" to if (packed) packed("Content-Encoding" to "gzip") else packed(),
            )
            // All of it once, but for the last chunk: nobody can know that it was all.
            visit.chunk((if (packed) gzip(body) else body).let { if ("half" in Errand(visit).url) it.copyOf(it.size / 2) else it })
        }
        for (path in listOf("half", "all", "half-gzip", "all-gzip")) {
            client(outlet).get("https://skystream.invalid/$path").use { answer ->
                assertEquals(200, answer.code)
                assertFailsWith<IOException>(path) { answer.body.bytes() }
            }
        }
    }

    @Test
    fun `an outlet named later takes the next request`() {
        val outlets = List(2) { site { it.bring(200, "ok".toByteArray()) } }
        var newest = outlets[0]
        val client = OkHttpClient.Builder().addInterceptor(OutletInterceptor { Outlet(newest.port, TOKEN) }).build()
        client.get("https://skystream.invalid/first").close()
        newest = outlets[1]
        client.get("https://skystream.invalid/second").close()
        assertEquals(listOf("first", "second"), outlets.map { Errand(it.visits.single()).url.substringAfterLast('/') })
        assertFalse(TOKEN in "${Outlet(newest.port, TOKEN)}", "it can't get into a log by accident")
    }

    private companion object {
        const val TOKEN = "what-the-outlet-lets-in"
    }
}
