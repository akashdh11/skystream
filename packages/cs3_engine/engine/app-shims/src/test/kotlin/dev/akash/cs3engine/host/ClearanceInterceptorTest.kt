package dev.akash.cs3engine.host

import com.lagradost.cloudstream3.network.CloudflareKiller
import com.sun.net.httpserver.HttpServer
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import java.io.IOException
import java.net.InetSocketAddress
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ClearanceInterceptorTest {
    private data class Answer(
        val status: Int,
        val body: String,
        val server: String? = "cloudflare",
        val headers: Map<String, String> = emptyMap(),
    )

    private val challenge = Answer(
        403,
        "<html><head><title>Just a moment...</title></head><body><script>window._cf_chl_opt={cRay:'1'}</script></body></html>",
    )
    private val block = Answer(
        403,
        "<html><head><title>Attention Required! | Cloudflare</title></head>" +
            "<body><div id=\"cf-error-details\">Sorry, you have been blocked</div></body></html>",
    )

    private lateinit var server: HttpServer

    /** How the site answers a request carrying [cookie]. */
    private var site: (cookie: String?) -> Answer = { Answer(200, "ok", null) }
    private val browser = FakeBrowser()
    private val shared = ClearanceInterceptor.on(OkHttpClient.Builder()).build()

    /** Where the server sends a request for a host and path instead, and with which status; null answers it. */
    private var redirect: (host: String, path: String) -> Pair<Int, String>? = { _, _ -> null }
    private val hosts = mutableListOf<String>()

    /** The method of every request the server got, in order. */
    private val methods = mutableListOf<String>()
    private val events = mutableListOf<String>()

    /** Every name is this machine, so `old.test` and `new.test` are two sites on the one server. */
    private val anyHost =
        ClearanceInterceptor.on(OkHttpClient.Builder().dns { listOf(java.net.InetAddress.getByName("127.0.0.1")) }).build()

    private fun at(host: String, path: String) = "http://$host:${server.address.port}$path"

    @BeforeTest
    fun start() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/") { exchange ->
            val host = exchange.requestHeaders.getFirst("Host") ?: ""
            hosts += host
            methods += exchange.requestMethod
            redirect(host, exchange.requestURI.toString())?.let { (code, location) ->
                exchange.responseHeaders.set("Location", location)
                exchange.sendResponseHeaders(code, -1)
                exchange.close()
                return@createContext
            }
            val answer = site(exchange.requestHeaders.getFirst("Cookie"))
            val bytes = answer.body.toByteArray()
            answer.server?.let { exchange.responseHeaders.set("Server", it) }
            answer.headers.forEach { (name, value) -> exchange.responseHeaders.set(name, value) }
            exchange.responseHeaders.set("Content-Type", "text/html")
            exchange.sendResponseHeaders(answer.status, bytes.size.toLong())
            exchange.responseBody.use { it.write(bytes) }
        }
        server.start()
        WebClearanceStore.clear()
        HostHooks.webView = browser
        HostHooks.event = { events += it }
    }

    @AfterTest
    fun stop() {
        server.stop(0)
        HostHooks.webView = null
        HostHooks.event = {}
        WebClearanceStore.clear()
    }

    private fun url(path: String) = "http://127.0.0.1:${server.address.port}$path"

    private fun get(path: String, client: OkHttpClient = shared): Response =
        client.newCall(Request.Builder().url(url(path)).build()).execute()

    /** The site takes the cookie the browser's solve brings back. */
    private fun clearanceWorks() {
        site = { cookie -> if (cookie?.contains("cf_clearance=ok") == true) Answer(200, "the page", null) else challenge }
        browser.clearance = WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0")
    }

    /** The site refuses even a fresh clearance; its own pages get through. */
    private fun onlyTheBrowserGetsThrough() {
        site = { challenge }
        browser.clearance = WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0")
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/plain"), "from the page") }
    }

    @Test
    fun `a challenge is cleared in the browser and the request sent again with its cookie`() {
        clearanceWorks()
        get("/a").use {
            assertEquals(200, it.code)
            assertEquals("the page", it.body.string())
        }
        assertEquals(listOf(url("/a")), browser.solves)
        assertEquals(listOf<WebClearance?>(null), browser.failed, "it carried none")
        assertEquals(0, browser.fetches.size)
    }

    @Test
    fun `the app hears each time that a request is no page load, as its address can hold a key`() {
        // One the app held is refused, so the app is asked again.
        site = { cookie -> if (cookie?.contains("cf_clearance=new") == true) Answer(200, "the list", null) else challenge }
        val path = "/of-one-person/list?for=them"
        fun solvedAs(request: Request.Builder): List<Boolean> {
            WebClearanceStore.clear()
            browser.solves.clear()
            browser.pages.clear()
            browser.answer = ::heldThenEarned
            shared.newCall(request.url(url(path)).build()).execute().use { assertEquals("the list", it.body.string()) }
            assertEquals(List(2) { url(path) }, browser.solves, "solved where the request ended")
            return browser.pages.toList()
        }
        val none = listOf(false, false)
        assertEquals(none, solvedAs(Request.Builder().header("ACCEPT", "application/json, text/plain, */*")))
        assertEquals(none, solvedAs(Request.Builder().header("Accept", "*/*").addHeader("accept", "Application/JSON")))
        assertEquals(none, solvedAs(Request.Builder().header("x-requested-with", "XMLHttpRequest")))
        assertEquals(none, solvedAs(Request.Builder().post("q=naruto".toRequestBody())))
        assertEquals(listOf(true, true), solvedAs(Request.Builder().header("Accept", "*/*")))
    }

    @Test
    fun `it hears so behind CloudflareKiller too, once the site's page has got through`() {
        site = { accessDenied }
        browser.answer = ::heldThenEarned
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/plain"), "the results") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        val form = "q=naruto".toRequestBody("application/x-www-form-urlencoded".toMediaType())
        killer.newCall(Request.Builder().url(url("/search")).post(form).build()).execute().use {
            assertEquals("the results", it.body.string())
        }
        assertEquals(listOf(false, false), browser.pages)
    }

    /** One the app held when no clearance was refused, and one its browser earns after that. */
    private fun heldThenEarned(failed: WebClearance?) = if (failed == null) {
        WebClearance(mapOf("cf_clearance" to "old"), "Browser/1.0", earned = false)
    } else {
        WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0")
    }

    @Test
    fun `a challenge marked in its headers is cleared and sent again, its body never read`() {
        // Moplix's API: Cloudflare says so in `cf-mitigated`, and the body stays unread. A second
        // request on the call while that response is open is refused by OkHttp.
        site = { cookie ->
            if (cookie?.contains("cf_clearance=ok") == true) {
                Answer(200, "the results", null)
            } else {
                Answer(403, "<html>${"x".repeat(200_000)}</html>", headers = mapOf("cf-mitigated" to "challenge"))
            }
        }
        browser.clearance = WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0")
        get("/api/v1/search/batman").use {
            assertEquals(200, it.code)
            assertEquals("the results", it.body.string())
        }
        assertEquals(1, browser.solves.size)
    }

    /** Kinolar's: the site's own refusal of clients, through Cloudflare, with none of its marks. */
    private val accessDenied = Answer(403, "<html><head><title>Access Denied</title></head><body>Access Denied</body></html>")

    @Test
    fun `CloudflareKiller asks the browser about a Cloudflare refusal it can't read, as CloudStream's does`() {
        site = { cookie -> if (cookie?.contains("session=ok") == true) Answer(200, "the results", null) else accessDenied }
        browser.clearance = WebClearance(mapOf("session" to "ok"), "Browser/1.0")
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/?do=search&story=batman", killer).use { assertEquals("the results", it.body.string()) }
        assertEquals(1, browser.solves.size)
    }

    @Test
    fun `behind CloudflareKiller, a refusal its page meets too is the site's own - it comes back, and the host stays as it was`() {
        // The browser-requests review: a fresh clearance that didn't lift a Cloudflare 403 marked the host browser-only
        // for good, though its page fared no better: a site's own refusal (a title it won't serve) then sent every later
        // request of the host through its page, slower and as text only.
        site = { accessDenied }
        browser.clearance = WebClearance(mapOf("session" to "ok"), "Browser/1.0")
        browser.page = { request -> PageResponse(403, request.url, mapOf("Content-Type" to "text/html"), "the page was refused too") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/title/9", killer).use {
            assertEquals(403, it.code)
            // The site's own answer, as it came: not the page's.
            assertEquals("cloudflare", it.header("Server"))
            assertTrue(it.body.string().contains("<title>Access Denied</title>"))
        }
        assertEquals(1, browser.fetches.size, "its page was asked")
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
        assertTrue(events.none { it.contains("siteBrowserOnly") })
    }

    @Test
    fun `behind CloudflareKiller, an origin's own 503 is its answer - no solve, no page, nothing marked`() {
        // The streaming follow-ups' reviews: a 503 with none of a check's marks is the origin's own (overload,
        // maintenance). One that cleared in the seconds a page probe takes marked the site browser-only for good; and
        // each one cost a hidden solve. A 503 that is a check carries its marks.
        site = { Answer(503, "<html><head><title>Service Unavailable</title></head><body>Try again later</body></html>") }
        browser.clearance = WebClearance(mapOf("session" to "ok"), "Browser/1.0")
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/html"), "from the page") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/title/9", killer).use {
            assertEquals(503, it.code)
            assertTrue(it.body.string().contains("Try again later"))
        }
        assertEquals(0, browser.solves.size, "no solve")
        assertEquals(0, browser.fetches.size, "no page asked")
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
    }

    @Test
    fun `behind CloudflareKiller, a refusal its page gets through lets only the browser through, and the app hears it`() {
        // Kinolar: an "Access Denied" with none of Cloudflare's marks, which its pages get past.
        site = { accessDenied }
        browser.clearance = WebClearance(mapOf("session" to "ok"), "Browser/1.0")
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/html"), "the results") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/?do=search&story=batman", killer).use { assertEquals("the results", it.body.string()) }
        assertTrue(WebClearanceStore.isBrowserOnly("127.0.0.1"))
        assertTrue(events.any { it.contains("siteBrowserOnly") && it.contains(url("/")) }, events.toString())
        // Known now: the next request goes to the page first.
        get("/?do=search&story=robin", killer).use { assertEquals("the results", it.body.string()) }
        assertEquals(1, browser.solves.size)
    }

    @Test
    fun `the shared interceptor alone leaves a refusal it can't read alone, as the app does`() {
        site = { accessDenied }
        browser.clearance = WebClearance(mapOf("session" to "ok"), "Browser/1.0")
        get("/a").use { assertEquals(403, it.code) }
        assertEquals(0, browser.solves.size)
    }

    @Test
    fun `block pages, and the site's own errors, never ask the browser`() {
        site = { block }
        get("/a").use { assertEquals(403, it.code) }
        site = { Answer(503, "<html><title>Down for maintenance</title></html>") }
        get("/b").use { assertEquals(503, it.code) }
        assertEquals(0, browser.solves.size)
    }

    @Test
    fun `AWS WAF's and Vercel's challenge headers go to the browser, whatever the server`() {
        site = { cookie ->
            if (cookie?.contains("aws-waf-token") == true) {
                Answer(200, "the page", null)
            } else {
                Answer(202, "<html><script>window.gokuProps={}</script></html>", "Server", mapOf("x-amzn-waf-action" to "challenge"))
            }
        }
        browser.clearance = WebClearance(mapOf("aws-waf-token" to "ok"), "Browser/1.0")
        get("/a").use { assertEquals("the page", it.body!!.string()) }
        site = { cookie ->
            if (cookie?.contains("_vcrcs") == true) {
                Answer(200, "the page", null)
            } else {
                Answer(429, "<html><title>Vercel Security Checkpoint</title></html>", "Vercel", mapOf("x-vercel-mitigated" to "challenge"))
            }
        }
        browser.clearance = WebClearance(mapOf("_vcrcs" to "ok"), "Browser/1.0")
        get("/b").use { assertEquals("the page", it.body!!.string()) }
        assertEquals(2, browser.solves.size)
    }

    @Test
    fun `an Anubis or HostAdmin check comes as a 200 page, and goes to the browser`() {
        val anubis = "<!doctype html><html><head><title>Making sure you&#39;re not a bot!</title>" +
            "<link rel=\"stylesheet\" href=\"/.within.website/x/xess/xess.min.css\"></head></html>"
        site = { cookie -> if (cookie != null) Answer(200, "the page", null) else Answer(200, anubis, "nginx") }
        browser.clearance = WebClearance(mapOf("techaro.lol-anubis-auth" to "ok"), "Browser/1.0")
        get("/a").use { assertEquals("the page", it.body!!.string()) }
        val hostAdmin = "<!DOCTYPE html><html><head><title>Verification...</title></head><body>Checking your browser</body></html>"
        site = { cookie ->
            if (cookie?.contains("ha-waf-ticket=ok") == true) {
                Answer(200, "the page", null)
            } else {
                Answer(200, hostAdmin, "cloudflare", mapOf("Set-Cookie" to "ha-waf-ticket=abc; Path=/; HttpOnly"))
            }
        }
        browser.clearance = WebClearance(mapOf("ha-waf-ticket" to "ok"), "Browser/1.0")
        get("/b").use { assertEquals("the page", it.body!!.string()) }
        assertEquals(2, browser.solves.size)
    }

    @Test
    fun `an ordinary 200 page is never a check`() {
        site = { Answer(200, "<html><title>Verification...</title><p>HostAdmin docs</p></html>", "nginx") }
        get("/a").use { assertEquals(200, it.code) }
        assertEquals(0, browser.solves.size)
    }

    @Test
    fun `DDoS-Guard's check goes to the browser too, as in the app`() {
        site = { cookie ->
            if (cookie != null) {
                Answer(200, "the page", null)
            } else {
                Answer(403, "<html><title>DDoS-Guard</title><script src=\"https://check.ddos-guard.net/check.js\"></script></html>", "ddos-guard")
            }
        }
        browser.clearance = WebClearance(mapOf("__ddg1_" to "ok"), "Browser/1.0")
        get("/a").use { assertEquals(200, it.code) }
        assertEquals(1, browser.solves.size)
    }

    @Test
    fun `a site that refuses its fresh clearance gets the request from one of its pages`() {
        onlyTheBrowserGetsThrough()
        browser.page = { request ->
            PageResponse(
                200,
                "${request.url}?from=page",
                mapOf("Content-Type" to "application/json; charset=utf-8", "Content-Encoding" to "gzip", "Content-Length" to "999"),
                """{"from":"page"}""",
            )
        }
        get("/api").use {
            assertEquals(200, it.code)
            assertEquals("""{"from":"page"}""", it.body.string())
            assertEquals("application/json; charset=utf-8", it.header("Content-Type"))
            assertNull(it.header("Content-Encoding"))
            assertNull(it.header("Content-Length"))
            assertEquals("from=page", it.request.url.query)
        }
        assertEquals(listOf(url("/api")), browser.fetches.map { it.url })
        // The app hears it, to keep it for the engine's later runs.
        assertTrue(events.any { it.contains("siteBrowserOnly") && it.contains(url("/api")) }, events.toString())
        // Known now: the next request goes to the page first, with no solve.
        get("/api").use { assertEquals(200, it.code) }
        assertEquals(1, browser.solves.size)
        assertEquals(2, browser.fetches.size)
    }

    @Test
    fun `the clearance a check refused is named when the browser is asked, so the app solves again`() {
        // The streaming follow-ups' review: a clearance that lapsed sooner than the app expected was still fresh to it,
        // came back as it was, met the check again, and marked the site browser-only for good.
        WebClearanceStore.setSites(mapOf("127.0.0.1" to WebClearance(mapOf("cf_clearance" to "lapsed"), "Browser/1.0")))
        clearanceWorks()
        get("/a").use { assertEquals("the page", it.body.string()) }
        assertEquals(listOf<Map<String, String>?>(mapOf("cf_clearance" to "lapsed")), browser.failed.map { it?.cookies })
    }

    /** A clearance with one cookie for https alone. */
    private val halfSecure =
        WebClearance(mapOf("cf_clearance" to "ok", "seen" to "1"), "Browser/1.0", secure = setOf("cf_clearance"))

    @Test
    fun `a cookie for https alone stays off plain http, on the shared clients and on an extension's own`() {
        WebClearanceStore.setSites(mapOf("127.0.0.1" to halfSecure))
        val got = mutableListOf<String?>()
        site = { cookie -> Answer(200, "ok", null).also { got += cookie } }
        // The request itself keeps it: a redirect may send it on to https.
        get("/a").use { assertEquals("cf_clearance=ok; seen=1", it.request.header("Cookie")) }
        // So it does behind `CloudflareKiller` there. On a client of the extension's own nobody would take it off later.
        get("/a", shared.newBuilder().addInterceptor(CloudflareKiller()).build())
            .use { assertEquals("cf_clearance=ok; seen=1", it.request.header("Cookie")) }
        get("/a", OkHttpClient.Builder().addInterceptor(CloudflareKiller()).build())
            .use { assertEquals("seen=1", it.request.header("Cookie")) }
        assertEquals(listOf<String?>("seen=1", "seen=1", "seen=1"), got)
        assertEquals("seen=1", CloudflareKiller().getCookieHeaders(url("/a"))["Cookie"])
        assertEquals("cf_clearance=ok; seen=1", CloudflareKiller().getCookieHeaders("https://127.0.0.1/a")["Cookie"])
        // The browser's jar keeps what other tests gave this machine: a site of this one's own.
        WebClearanceStore.setSites(mapOf("jar.test" to halfSecure))
        val jar = android.webkit.CookieManager.getInstance()
        assertEquals("seen=1", jar.getCookie("http://jar.test/a"))
        assertEquals("cf_clearance=ok; seen=1", jar.getCookie("https://jar.test/a"))
    }

    @Test
    fun `a redirect to https brings the cookies for https alone along, and one to http leaves them behind on any host`() {
        // One a solve brought, one the app holds.
        WebClearanceStore.put("www.site.test", halfSecure)
        WebClearanceStore.setSites(mapOf("held.test" to halfSecure))
        for (host in listOf("www.site.test", "held.test")) {
            val asked = WebClearanceStore.apply(Request.Builder().url("http://$host/a").header("Cookie", "own=1").build())
            // As OkHttp follows a redirect: the same request at another address.
            val there = asked.newBuilder().url("https://$host/a").build()
            val back = there.newBuilder().url("http://cdn.test/a").build()
            assertEquals(
                listOf<String?>("own=1; seen=1", "own=1; cf_clearance=ok; seen=1", "own=1; seen=1"),
                listOf(asked, there, back).map { WebClearanceStore.forTheWire(it).header("Cookie") },
                host,
            )
        }
    }

    /** What went out to `site.test`, over http and https alike: the scheme and the cookie. */
    private val wire = mutableListOf<String>()

    /** `site.test` on both, in place of a network. It takes `cf_clearance=ok`, checks any other, and [sent] on it answers first. */
    private fun bothWays(killer: Boolean = false, sent: (Request) -> Response? = { null }): OkHttpClient {
        val client = if (killer) OkHttpClient.Builder().addInterceptor(CloudflareKiller()) else ClearanceInterceptor.on(OkHttpClient.Builder())
        return client.addInterceptor { chain ->
            // The network interceptors' part: there is no network here for them.
            val request = WebClearanceStore.forTheWire(chain.request())
            val cookie = request.header("Cookie")
            wire += "${request.url.scheme} $cookie"
            sent(chain.request()) ?: answer(chain.request(), if (cookie?.contains("cf_clearance=ok") == true) Answer(200, "the page", null) else challenge)
        }.build()
    }

    private fun answer(request: Request, answer: Answer): Response =
        Response.Builder().request(request).protocol(Protocol.HTTP_1_1).code(answer.status).message("")
            .apply { answer.server?.let { header("Server", it) } }
            .header("Content-Type", "text/html").body(answer.body.toResponseBody()).build()

    private fun OkHttpClient.get(url: String) = newCall(Request.Builder().url(url).build()).execute()

    @Test
    fun `a check met over http, where a clearance stayed behind, is asked again over https and costs no solve`() {
        WebClearanceStore.setSites(mapOf("site.test" to halfSecure))
        for (killer in listOf(false, true)) {
            wire.clear()
            bothWays(killer).get("http://www.site.test/a?q=1").use {
                assertEquals("the page", it.body.string())
                assertEquals("https://www.site.test/a?q=1", it.request.url.toString())
            }
            // Behind `CloudflareKiller` the request has the one of them already. Their order says nothing to a site.
            val both = if (killer) "seen=1; cf_clearance=ok" else "cf_clearance=ok; seen=1"
            assertEquals(listOf("http seen=1", "https $both"), wire, "killer: $killer")
        }
        assertEquals(0, browser.solves.size)
        assertFalse(WebClearanceStore.isBrowserOnly("www.site.test"))
    }

    @Test
    fun `a clearance for https alone that a check over http earned takes its request to https, and nothing is marked`() {
        browser.clearance = halfSecure
        bothWays().get("http://site.test/a").use { assertEquals("the page", it.body.string()) }
        assertEquals(listOf("http null", "https cf_clearance=ok; seen=1"), wire)
        assertEquals(listOf("http://site.test/a"), browser.solves)
        assertTrue(events.isEmpty(), events.toString())
    }

    @Test
    fun `one that is refused over https is named, and one that is earned and refused there lets only the browser through`() {
        val lapsed = WebClearance(mapOf("cf_clearance" to "old"), "Browser/1.0", secure = setOf("cf_clearance"))
        WebClearanceStore.setSites(mapOf("site.test" to lapsed))
        browser.clearance = WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0", secure = setOf("cf_clearance"))
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/plain"), "from the page") }
        bothWays().get("http://site.test/a").use { assertEquals("from the page", it.body.string()) }
        assertEquals(listOf("http null", "https cf_clearance=old", "https cf_clearance=new"), wire)
        assertEquals(listOf<Map<String, String>?>(lapsed.cookies), browser.failed.map { it?.cookies })
        assertEquals(listOf("https://site.test/a"), browser.fetches.map { it.url })
        assertTrue(WebClearanceStore.isBrowserOnly("site.test"))
    }

    @Test
    fun `where https isn't to be had, a check over http is the answer, and nothing is held against the clearance`() {
        // An address with a port of its own, and a site that sends https back to http.
        WebClearanceStore.setSites(mapOf("127.0.0.1" to halfSecure, "site.test" to halfSecure))
        site = { challenge }
        get("/a").use { assertEquals(403, it.code) }
        assertEquals(1, hosts.size)
        val back = bothWays { request ->
            val home = request.newBuilder().url(request.url.newBuilder().scheme("http").port(80).build()).build()
            answer(home, challenge).takeIf { request.isHttps }
        }
        back.get("http://site.test/a").use { assertEquals(403, it.code) }
        assertEquals(listOf("http seen=1", "https cf_clearance=ok; seen=1"), wire)
        // Earned over http, and with no way to take it along.
        WebClearanceStore.clear()
        browser.clearance = halfSecure
        get("/a").use { assertEquals(403, it.code) }
        assertEquals(1, browser.solves.size)
        assertEquals(0, browser.fetches.size)
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
        assertTrue(events.isEmpty(), events.toString())
    }

    @Test
    fun `a web socket over plain http goes without the cookies for https alone`() {
        // OkHttp shows its request to no network interceptor.
        WebClearanceStore.setSites(mapOf("127.0.0.1" to halfSecure))
        val got = java.util.concurrent.LinkedBlockingQueue<String>()
        site = { cookie -> Answer(200, "no web socket", null).also { got += cookie.orEmpty() } }
        shared.newWebSocket(Request.Builder().url(url("/a")).build(), object : okhttp3.WebSocketListener() {})
        assertEquals("seen=1", got.poll(10, java.util.concurrent.TimeUnit.SECONDS))
    }

    @Test
    fun `a refusal names no clearance as refused - it may be the site's own answer`() {
        WebClearanceStore.setSites(mapOf("127.0.0.1" to WebClearance(mapOf("session" to "held"), "Browser/1.0")))
        site = { cookie -> if (cookie?.contains("session=ok") == true) Answer(200, "the results", null) else accessDenied }
        browser.clearance = WebClearance(mapOf("session" to "ok"), "Browser/1.0")
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/?do=search&story=batman", killer).use { assertEquals("the results", it.body.string()) }
        assertEquals(listOf<WebClearance?>(null), browser.failed)
    }

    @Test
    fun `a clearance its host holds but the request never carried isn't named - a redirect brought the request there`() {
        WebClearanceStore.setSites(mapOf("new.test" to WebClearance(mapOf("cf_clearance" to "lapsed"), "Browser/1.0")))
        redirect = { host, path -> if (host.startsWith("old.test")) 302 to at("new.test", path) else null }
        clearanceWorks()
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().use {
            assertEquals("the page", it.body.string())
        }
        assertEquals(listOf<WebClearance?>(null), browser.failed)
    }

    @Test
    fun `a clearance the app held, not one its browser earned in the solve, proves nothing when the check comes back`() {
        // Fresh by the app's clock, it may have lapsed sooner. Named in a second ask, the app hands back one it holds
        // again (another came meanwhile): still nothing is marked.
        onlyTheBrowserGetsThrough()
        browser.clearance = WebClearance(mapOf("cf_clearance" to "held"), "Browser/1.0", earned = false)
        get("/a").use {
            assertEquals(403, it.code)
            assertTrue(it.body.string().contains("_cf_chl_opt"))
        }
        assertEquals(2, browser.solves.size, "asked again, naming it")
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
        assertTrue(events.none { it.contains("siteBrowserOnly") }, events.toString())
        assertEquals(0, browser.fetches.size)
    }

    @Test
    fun `a host found browser-only while its request waited on the app gets that request from its page`() {
        // Requests sent together: another one's solve found the site lets only the browser through.
        onlyTheBrowserGetsThrough()
        browser.clearance = WebClearance(mapOf("cf_clearance" to "held"), "Browser/1.0", earned = false)
        browser.onSolve = { WebClearanceStore.markBrowserOnly("127.0.0.1") }
        get("/a").use { assertEquals("from the page", it.body.string()) }
        assertEquals(1, browser.fetches.size)
    }

    /** A clearance the app held from before: handed back until it's named as refused, when the browser earns [earned]. */
    private fun heldUntilNamed(earned: WebClearance?): WebClearance {
        val held = WebClearance(mapOf("cf_clearance" to "held"), "Browser/1.0", earned = false)
        browser.answer = { failed -> if (failed?.cookies == held.cookies) earned else held }
        return held
    }

    @Test
    fun `a held clearance that meets the check again is named in a second ask, and the one the browser earns gets through`() {
        // The engine had none for the host, so the first ask named none: the app handed back one it held, which had
        // lapsed. The streaming follow-ups' second review: that request came back failed, and so did the next.
        site = { cookie -> if (cookie?.contains("cf_clearance=new") == true) Answer(200, "the page", null) else challenge }
        val held = heldUntilNamed(WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0"))
        get("/a").use { assertEquals("the page", it.body.string()) }
        assertEquals(listOf(null, held.cookies), browser.failed.map { it?.cookies })
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
    }

    @Test
    fun `a lapsed clearance on a host a redirect brought the request to is named in the second ask - the request isn't left failing`() {
        // The redirect carried the asked host's cookies: the reached host's own clearance was never on it, so the first
        // ask named none, and every request through the redirect failed until the app's clock let it lapse.
        WebClearanceStore.setSites(mapOf("new.test" to WebClearance(mapOf("cf_clearance" to "held"), "Browser/1.0")))
        redirect = { host, path -> if (host.startsWith("old.test")) 302 to at("new.test", path) else null }
        site = { cookie -> if (cookie?.contains("cf_clearance=new") == true) Answer(200, "the page", null) else challenge }
        val held = heldUntilNamed(WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0"))
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().use {
            assertEquals("the page", it.body.string())
        }
        assertEquals(listOf(null, held.cookies), browser.failed.map { it?.cookies })
    }

    @Test
    fun `on a host that lets only the browser through, a check names no clearance - it says nothing of its age`() {
        // A request a page couldn't send goes direct, and meets the check as always: naming its clearance had the app
        // drop it, learn a 5-minute lifetime and solve again, for nothing.
        onlyTheBrowserGetsThrough()
        browser.page = { null }
        WebClearanceStore.setSites(
            mapOf("127.0.0.1" to WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0", browserOnly = true)),
        )
        get("/a").use { assertEquals(403, it.code) }
        assertEquals(listOf<WebClearance?>(null), browser.failed)
    }

    @Test
    fun `behind CloudflareKiller, a refusal past a held clearance its page gets through is solved again - nothing marked when that gets through`() {
        // Kinolar's ticket lapsed sooner than the app expected: the site wanted a new one, not only the browser.
        site = { cookie -> if (cookie?.contains("cf_clearance=new") == true) Answer(200, "the results", null) else accessDenied }
        val held = heldUntilNamed(WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0"))
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/html"), "from the page") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/?do=search&story=batman", killer).use { assertEquals("the results", it.body.string()) }
        assertEquals(listOf(null, held.cookies), browser.failed.map { it?.cookies })
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
        assertTrue(events.none { it.contains("siteBrowserOnly") }, events.toString())
    }

    @Test
    fun `behind CloudflareKiller, a refusal that the clearance the browser earns meets too, while its page gets through, lets only the browser through`() {
        site = { accessDenied }
        heldUntilNamed(WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0"))
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/html"), "from the page") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/?do=search&story=batman", killer).use { assertEquals("from the page", it.body.string()) }
        assertEquals(2, browser.solves.size)
        assertTrue(WebClearanceStore.isBrowserOnly("127.0.0.1"))
    }

    @Test
    fun `behind CloudflareKiller, a refusal past a held clearance its page gets through, with no new one to be had, comes from the page unmarked`() {
        site = { accessDenied }
        heldUntilNamed(null)
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/html"), "from the page") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/?do=search&story=batman", killer).use { assertEquals("from the page", it.body.string()) }
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
    }

    @Test
    fun `behind CloudflareKiller, a refusal its page gets past on a host found browser-only meanwhile costs no second solve`() {
        // Requests sent together: another one's found the site lets only the browser through while this one waited.
        site = { accessDenied }
        heldUntilNamed(WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0"))
        browser.onSolve = { WebClearanceStore.markBrowserOnly("127.0.0.1") }
        browser.page = { request -> PageResponse(200, request.url, mapOf("Content-Type" to "text/html"), "from the page") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/?do=search&story=batman", killer).use { assertEquals("from the page", it.body.string()) }
        assertEquals(1, browser.solves.size)
    }

    @Test
    fun `behind CloudflareKiller, a refusal its page meets too costs no second solve, even past a held clearance`() {
        site = { accessDenied }
        heldUntilNamed(WebClearance(mapOf("cf_clearance" to "new"), "Browser/1.0"))
        browser.page = { request -> PageResponse(403, request.url, mapOf("Content-Type" to "text/html"), "the page was refused too") }
        val killer = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/title/9", killer).use { assertEquals(403, it.code) }
        assertEquals(1, browser.solves.size)
        assertFalse(WebClearanceStore.isBrowserOnly("127.0.0.1"))
    }

    @Test
    fun `a site the app says lets only the browser through goes to the page first`() {
        onlyTheBrowserGetsThrough()
        WebClearanceStore.setSites(
            mapOf("127.0.0.1" to WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0", browserOnly = true)),
        )
        get("/a").use { assertEquals("from the page", it.body.string()) }
        assertEquals(0, browser.solves.size)
        assertEquals(1, browser.fetches.size)
    }

    /**
     * A site known to let only the browser through, whose clearance lapsed: its page answers nothing until the browser
     * earned a new one.
     */
    private fun lapsedWhereOnlyTheBrowserGetsThrough() {
        onlyTheBrowserGetsThrough()
        WebClearanceStore.setSites(
            mapOf("127.0.0.1" to WebClearance(mapOf("cf_clearance" to "old"), "Browser/1.0", browserOnly = true)),
        )
        val answers = browser.page
        browser.page = { request -> if (browser.solves.isEmpty()) null else answers(request) }
    }

    @Test
    fun `a page that a lapsed clearance kept from answering is asked again with the new one - the request isn't left failing`() {
        lapsedWhereOnlyTheBrowserGetsThrough()
        get("/a").use { assertEquals("from the page", it.body.string()) }
        assertEquals(1, browser.solves.size)
        assertEquals(2, browser.fetches.size)
        // And the next goes to the page alone.
        get("/b").use { assertEquals("from the page", it.body.string()) }
        assertEquals(1, browser.solves.size)
        assertEquals(3, browser.fetches.size)
    }

    @Test
    fun `it is asked again too when the app's list, without the lapsed site, comes in while the browser solves`() {
        lapsedWhereOnlyTheBrowserGetsThrough()
        browser.onSolve = { WebClearanceStore.setSites(emptyMap()) }
        get("/a").use { assertEquals("from the page", it.body.string()) }
        assertEquals(1, browser.solves.size)
        assertTrue(WebClearanceStore.isBrowserOnly("127.0.0.1"))
    }

    @Test
    fun `it is asked again too where the refusal has none of a check's marks, behind CloudflareKiller or not`() {
        val killer = OkHttpClient.Builder().addInterceptor(CloudflareKiller()).build()
        for (client in listOf(shared, killer)) {
            WebClearanceStore.clear()
            browser.solves.clear()
            browser.fetches.clear()
            lapsedWhereOnlyTheBrowserGetsThrough()
            site = { accessDenied }
            get("/a", client).use { assertEquals("from the page", it.body.string()) }
            assertEquals(1, browser.solves.size)
            assertEquals(2, browser.fetches.size)
        }
    }

    @Test
    fun `a page asked again answers with whatever the site says, a 404 too`() {
        lapsedWhereOnlyTheBrowserGetsThrough()
        site = { accessDenied }
        browser.page = { request ->
            if (browser.solves.isEmpty()) null else PageResponse(404, request.url, emptyMap(), "no such film")
        }
        get("/a").use {
            assertEquals(404, it.code)
            assertEquals("no such film", it.body.string())
        }
    }

    @Test
    fun `such a refusal of another host that a redirect led to is its own answer`() {
        WebClearanceStore.setSites(mapOf("old.test" to WebClearance(emptyMap(), "Browser/1.0", browserOnly = true)))
        redirect = { host, path -> if (host.startsWith("old.test")) 302 to at("files.test", path) else null }
        site = { accessDenied }
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().use { assertEquals(403, it.code) }
        assertEquals(0, browser.solves.size)
    }

    /** A video's client, with [extension]s between the mark and the rest. */
    private fun video(vararg extension: Interceptor) = OkHttpClient.Builder().addInterceptor(ClearanceInterceptor.ForVideo)
        .apply { extension.forEach(::addInterceptor) }.dns { listOf(java.net.InetAddress.getByName("127.0.0.1")) }
        .addInterceptor(ClearanceInterceptor).build()

    @Test
    fun `a video's request asks the site first, and a page only after a check, which costs no solve once the host is known`() {
        onlyTheBrowserGetsThrough()
        // An extension that builds its requests from nothing takes no mark away.
        val video = video(Interceptor { it.proceed(Request.Builder().url(it.request().url).build()) })
        // The first finds out that only a page gets through.
        get("/a.m3u8", video).use { assertEquals("from the page", it.body.string()) }
        assertEquals(listOf(2, 1, 1), listOf(hosts.size, browser.solves.size, browser.fetches.size))
        get("/a.m3u8", video).use { assertEquals("from the page", it.body.string()) }
        assertEquals(listOf(3, 1, 2), listOf(hosts.size, browser.solves.size, browser.fetches.size))
        site = { Answer(200, "the site's", null) }
        get("/a.ts", video).use { assertEquals("the site's", it.body.string()) }
        assertEquals(listOf(4, 1, 2), listOf(hosts.size, browser.solves.size, browser.fetches.size))
        // Any other request goes to the page at once, as before.
        get("/a").use { assertEquals("from the page", it.body.string()) }
        assertEquals(listOf(4, 1, 3), listOf(hosts.size, browser.solves.size, browser.fetches.size))
        site = { challenge }
        browser.page = { null }
        get("/a.ts", video).use { assertTrue(it.body.string().contains("_cf_chl_opt"), "the check itself, when no page can ask") }
        // The app is asked once, in case the clearance has lapsed, and the page once more only with an earned one.
        assertEquals(listOf(5, 2, 5), listOf(hosts.size, browser.solves.size, browser.fetches.size))
        browser.clearance = WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0", earned = false)
        get("/a.ts", video).use { assertEquals(403, it.code) }
        assertEquals(listOf(6, 3, 6), listOf(hosts.size, browser.solves.size, browser.fetches.size))
    }

    @Test
    fun `a clearance that lapses in the middle of a film is earned again, and the page asked once more`() {
        lapsedWhereOnlyTheBrowserGetsThrough()
        get("/film/a.ts?t=1", video()).use { assertEquals("from the page", it.body.string()) }
        assertEquals(listOf(1, 1, 2), listOf(hosts.size, browser.solves.size, browser.fetches.size))
        assertEquals(listOf(url("/")), browser.solves, "a segment is no page to show a check on")
        assertEquals(listOf(false), browser.pages)
        get("/b.ts", video()).use { assertEquals("from the page", it.body.string()) }
        assertEquals(listOf(2, 1, 3), listOf(hosts.size, browser.solves.size, browser.fetches.size))
    }

    @Test
    fun `where only the browser gets through, a refusal with none of a check's marks sends a video to the page too`() {
        onlyTheBrowserGetsThrough()
        WebClearanceStore.setSites(mapOf("127.0.0.1" to WebClearance(emptyMap(), "Browser/1.0", browserOnly = true)))
        site = { accessDenied }
        for (client in listOf(shared, video())) get("/a.m3u8", client).use { assertEquals("from the page", it.body.string()) }
        assertEquals(0, browser.solves.size)
        // What the page meets is the site's answer, in whatever letters.
        browser.page = { request -> PageResponse(404, request.url, emptyMap(), "\uFFFD\uFFFD") }
        get("/gone.ts", video()).use { assertEquals(404, it.code) }
    }

    @Test
    fun `an answer its page broke fails a video's request, and no other`() {
        onlyTheBrowserGetsThrough()
        for (broken in listOf("G@\u0000\u0010", "k\uFFFDy\u007F")) {
            browser.page = { request -> PageResponse(200, request.url, emptyMap(), broken) }
            // The first finds out that only a page gets through; the second goes there after its check.
            repeat(2) { assertFailsWith<IOException> { get("/a.ts", video()) } }
            get("/a").use { assertEquals(broken, it.body.string()) }
        }
    }

    @Test
    fun `behind CloudflareKiller too a video's site is asked first, and an answer its page broke is no sign that its new domain is gone`() {
        val video = video(CloudflareKiller())
        WebClearanceStore.setMoves(mapOf("old.test" to at("new.test", "/")))
        WebClearanceStore.setSites(mapOf("new.test" to WebClearance(emptyMap(), "Browser/1.0", browserOnly = true)))
        browser.page = { request -> PageResponse(200, request.url, emptyMap(), "G@\u0000\u0010") }
        fun ask() = video.newCall(Request.Builder().url(at("old.test", "/a.ts")).build()).execute()
        ask().use { assertEquals("ok", it.body.string()) }
        assertEquals(0, browser.fetches.size)
        // Marked as a check, and as the killer alone reads it.
        for (refusal in listOf(challenge, Answer(403, "Access Denied"))) {
            site = { refusal }
            assertFailsWith<IOException> { ask() }
        }
        assertEquals(List(3) { "new.test:${server.address.port}" }, hosts)
        assertEquals(listOf(0, 2), listOf(browser.solves.size, browser.fetches.size))
        assertEquals(emptyList(), events)
    }

    @Test
    fun `when the page can't send it either, the challenge comes back, and the page is asked once`() {
        onlyTheBrowserGetsThrough()
        browser.page = { null }
        get("/a").use {
            assertEquals(403, it.code)
            assertTrue(it.body.string().contains("_cf_chl_opt"))
        }
        assertEquals(1, browser.fetches.size)
        // Marked now: the page first, then the usual way, and the page once more, as the browser earned a clearance.
        get("/a").use { assertEquals(403, it.code) }
        assertEquals(3, browser.fetches.size)
        // One the app held says nothing new: no second ask for this request.
        browser.clearance = WebClearance(mapOf("cf_clearance" to "ok"), "Browser/1.0", earned = false)
        get("/a").use { assertEquals(403, it.code) }
        assertEquals(4, browser.fetches.size)
    }

    @Test
    fun `a body that isn't text is never sent from a page`() {
        onlyTheBrowserGetsThrough()
        val upload = MultipartBody.Builder().setType(MultipartBody.FORM)
            .addFormDataPart("file", "a.bin", byteArrayOf(1, 2, 3).toRequestBody("application/octet-stream".toMediaType()))
            .build()
        shared.newCall(Request.Builder().url(url("/upload")).post(upload).build()).execute().use {
            assertEquals(403, it.code)
        }
        assertEquals(0, browser.fetches.size)
    }

    @Test
    fun `a form is sent from the page as text`() {
        onlyTheBrowserGetsThrough()
        val form = "q=naruto".toRequestBody("application/x-www-form-urlencoded".toMediaType())
        shared.newCall(Request.Builder().url(url("/search")).post(form).build()).execute().use {
            assertEquals("from the page", it.body.string())
        }
        assertEquals("POST", browser.fetches.single().method)
        assertEquals("q=naruto", browser.fetches.single().body)
    }

    @Test
    fun `CloudflareKiller behind the shared interceptor makes one solve and one page request`() {
        onlyTheBrowserGetsThrough()
        val both = shared.newBuilder().addInterceptor(CloudflareKiller()).build()
        get("/a", both).use { assertEquals("from the page", it.body.string()) }
        assertEquals(1, browser.solves.size)
        assertEquals(1, browser.fetches.size)
    }

    @Test
    fun `CloudflareKiller on its own leaves block pages alone`() {
        site = { block }
        val killer = OkHttpClient.Builder().addInterceptor(CloudflareKiller()).build()
        get("/a", killer).use { assertEquals(403, it.code) }
        assertEquals(0, browser.solves.size)
    }

    private class FakeBrowser : WebViewHost {
        var clearance: WebClearance? = null
        var page: (PageRequest) -> PageResponse? = { null }
        val solves = mutableListOf<String>()

        /** Whether each solve was for a page load. */
        val pages = mutableListOf<Boolean>()

        /** The clearance each solve was told the check refused. */
        val failed = mutableListOf<WebClearance?>()

        /** What happens elsewhere while a solve runs. */
        var onSolve: () -> Unit = {}

        /** The answer to each solve, by the clearance it names as refused; [clearance] when unset. */
        var answer: ((failed: WebClearance?) -> WebClearance?)? = null
        val fetches = mutableListOf<PageRequest>()

        override fun solveCloudflare(url: String, failed: WebClearance?, isPage: Boolean): WebClearance? {
            solves += url
            pages += isPage
            this.failed += failed
            onSolve()
            val answer = answer
            return if (answer != null) answer(failed) else clearance
        }

        override fun fetchInPage(request: PageRequest): PageResponse? {
            fetches += request
            return page(request)
        }
    }

    @Test
    fun `a site that moved for good is reported, and its check solved where it ended`() {
        clearanceWorks()
        redirect = { host, path -> if (host.startsWith("old.test")) 301 to at("new.test", path) else null }
        anyHost.newCall(Request.Builder().url(at("old.test", "/s?q=1")).build()).execute().use {
            assertEquals(200, it.code)
        }
        assertEquals(listOf(at("new.test", "/s?q=1")), browser.solves)
        val moved = events.single { it.contains("siteMoved") }
        assertTrue(moved.contains(at("old.test", "/s?q=1")))
        assertTrue(moved.contains(at("new.test", "/s?q=1")))
    }

    @Test
    fun `a permanent redirect to an answer that is no check is not reported as a move`() {
        // GitHub's raw host sends a repository's address to github.com, path kept, for good.
        redirect = { host, path -> if (host.startsWith("old.test")) 301 to at("new.test", path) else null }
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().use {
            assertEquals(200, it.code)
        }
        assertTrue(events.none { it.contains("siteMoved") })
    }

    @Test
    fun `a temporary redirect is not reported as a move`() {
        redirect = { host, path -> if (host.startsWith("old.test")) 302 to at("new.test", path) else null }
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().close()
        assertTrue(events.none { it.contains("siteMoved") })
    }

    @Test
    fun `a request to a site that moved goes straight to where it went`() {
        WebClearanceStore.setMoves(mapOf("old.test" to "http://new.test:${server.address.port}"))
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().use {
            assertEquals(200, it.code)
        }
        assertEquals(listOf("new.test:${server.address.port}"), hosts)
    }

    @Test
    fun `a POST a redirect turned into a GET is retried as that GET`() {
        clearanceWorks()
        redirect = { host, path -> if (host.startsWith("old.test")) 302 to at("new.test", path) else null }
        val form = "q=1".toRequestBody("application/x-www-form-urlencoded".toMediaType())
        anyHost.newCall(Request.Builder().url(at("old.test", "/s")).post(form).build()).execute().use {
            assertEquals(200, it.code)
        }
        assertEquals(listOf("POST", "GET", "GET"), methods)
        assertEquals(listOf(true), browser.pages, "the site answered a page load")
    }

    @Test
    fun `a move is its host's alone`() {
        WebClearanceStore.setMoves(mapOf("old.test" to "http://new.test:${server.address.port}"))
        anyHost.newCall(Request.Builder().url(at("api.old.test", "/a")).build()).execute().close()
        assertEquals(listOf("api.old.test:${server.address.port}"), hosts)
    }

    @Test
    fun `a site that moves again is reported from the address the extension asked for`() {
        clearanceWorks()
        WebClearanceStore.setMoves(mapOf("old.test" to "http://new.test:${server.address.port}"))
        redirect = { host, path -> if (host.startsWith("new.test")) 301 to at("newer.test", path) else null }
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().close()
        val moved = events.single { it.contains("siteMoved") }
        assertTrue(moved.contains(at("old.test", "/a")))
        assertTrue(moved.contains(at("newer.test", "/a")))
    }

    @Test
    fun `a move whose new domain doesn't answer is dropped, and the old address asked`() {
        val closed = java.net.ServerSocket(0).use { it.localPort }
        WebClearanceStore.setMoves(mapOf("old.test" to "http://new.test:$closed"))
        anyHost.newCall(Request.Builder().url(at("old.test", "/a")).build()).execute().use {
            assertEquals(200, it.code)
        }
        assertEquals(listOf("old.test:${server.address.port}"), hosts)
        assertTrue(events.any { it.contains("siteMoveDropped") && it.contains(at("old.test", "/a")) })
        anyHost.newCall(Request.Builder().url(at("old.test", "/b")).build()).execute().close()
        assertEquals(2, hosts.count { it.startsWith("old.test") })
    }
}
