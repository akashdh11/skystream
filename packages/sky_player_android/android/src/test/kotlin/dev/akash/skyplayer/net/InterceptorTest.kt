package dev.akash.skyplayer.net

import androidx.media3.datasource.HttpDataSource
import java.io.File
import java.io.IOException
import java.util.concurrent.CompletableFuture
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import okhttp3.Cache
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.Dispatcher
import okhttp3.EventListener
import okhttp3.HttpUrl
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A source with an interceptor of an extension: it sees every request, and nothing of its work is lost. */
@RunWith(RobolectricTestRunner::class)
internal class InterceptorTest {
    @get:Rule
    val bench = NetworkBench()

    private val origin get() = bench.origin

    private val headers = mapOf("Referer" to "https://site.example/", "Cookie" to "token=t", "Authorization" to "own")

    private fun open(source: SkySource = sourceOf(origin.at("/film"), StreamKind.HLS, headers, handle = "x:1")) =
        bench.open(source)

    private fun intercept(interceptor: Interceptor) {
        bench.interceptBy { interceptor }
    }

    @Test
    fun `it is asked for once, and sees every request of the open`() {
        val askedFor = CopyOnWriteArrayList<String>()
        val seen = CopyOnWriteArrayList<String>()
        bench.interceptBy { handle ->
            askedFor += handle
            Interceptor {
                seen += it.request().url.encodedPath
                it.proceed(it.request().newBuilder().header("X-Signed", "1").build())
            }
        }
        val network = open()
        // Now, and not when the first request is due.
        assertEquals(listOf("x:1"), askedFor)
        val factories = listOf(
            "/list" to network.source(Role.PLAYLIST),
            "/1.ts" to network.source(Role.MEDIA),
            "/key" to network.source(Role.KEY),
            "/licence" to network.source(Role.LICENCE),
            "/film" to network.file(),
            "/subs" to network.subtitle(SkySubtitle(origin.at("/subs"), requestHeaders(), null, null, null, null)),
        )
        for ((path, factory) in factories) {
            origin.serve(path, path.toByteArray())
            assertEquals(path, factory.read(origin.at(path)))
            assertEquals("1", origin.askedFor(path).single().one("X-Signed"))
        }
        assertEquals(factories.map { it.first }, seen)
        assertEquals(listOf("x:1"), askedFor)
    }

    @Test
    fun `a handle nobody knows any more fails the open`() {
        assertThrows(InterceptorGone::class.java) { open() }
        bench.interceptBy { null }
        assertThrows(InterceptorGone::class.java) { open() }
        for (fault in listOf<(String) -> Throwable>(::IllegalStateException, ::NoSuchMethodError)) {
            bench.interceptBy { throw fault(it) }
            val gone = assertThrows(InterceptorGone::class.java) { open() }
            assertFalse(gone.stackTraceToString().contains("x:1"))
        }
        assertEquals(emptyList<String>(), origin.asked.map { it.target })
    }

    @Test
    fun `its cookie, the source's and the server's come out in one header`() {
        intercept { it.proceed(it.request().newBuilder().addHeader("Cookie", "clearance=mine").build()) }
        origin.serve(
            "/list", "list".toByteArray(),
            "Set-Cookie" to "sid=1; Path=/", "Set-Cookie" to "clearance=server; Path=/",
        )
        origin.redirect("/1.ts", "/moved.ts", "Set-Cookie" to "pass=1; Path=/")
        origin.serve("/moved.ts", "segment".toByteArray())

        val network = open()
        network.source(Role.PLAYLIST).read(origin.at("/list"))
        assertEquals("segment", network.source(Role.MEDIA).read(origin.at("/1.ts")))
        assertEquals("token=t; clearance=mine", origin.askedFor("/list").single().one("Cookie"))
        assertEquals("token=t; clearance=mine; sid=1", origin.askedFor("/1.ts").single().one("Cookie"))
        assertEquals("token=t; clearance=mine; sid=1; pass=1", origin.askedFor("/moved.ts").single().one("Cookie"))
    }

    @Test
    fun `it may put a cookie in place of the source's`() {
        intercept { it.proceed(it.request().newBuilder().header("Cookie", "token=signed").build()) }
        origin.serve("/film", "film".toByteArray(), "Set-Cookie" to "token=server; Path=/")
        val file = open().file()
        file.read(origin.at("/film"))
        file.read(origin.at("/film"))
        assertEquals(listOf("token=signed", "token=signed"), origin.askedFor("/film").map { it.one("Cookie") })
    }

    @Test
    fun `it may change the address, and the cookies follow the new one`() {
        intercept {
            val url = it.request().url.newBuilder().host("signed.example").addQueryParameter("sign", "1").build()
            it.proceed(it.request().newBuilder().url(url).build())
        }
        origin.serve("/film", "film".toByteArray(), "Set-Cookie" to "sid=1; Path=/")
        val file = open().file()
        file.read(origin.at("/film"))
        assertEquals("film", file.read(origin.at("/film")))
        val request = origin.askedFor("/film").last()
        assertEquals("/film?sign=1", request.target)
        assertEquals("signed.example:${origin.port}", request.one("Host"))
        assertEquals("token=t; sid=1", request.one("Cookie"))
    }

    @Test
    fun `an authorization it takes away stays away, one of its own stays with its host`() {
        origin.redirect("/film", origin.at("/film.ts", host = "cdn.example"))
        origin.serve("/film.ts", "film".toByteArray())

        intercept { it.proceed(it.request().newBuilder().removeHeader("Authorization").build()) }
        open().file().read(origin.at("/film"))
        assertEquals(listOf(null, null), origin.asked.map { it.one("Authorization") })

        origin.asked.clear()
        intercept { it.proceed(it.request().newBuilder().header("Authorization", "signed").build()) }
        open().file().read(origin.at("/film"))
        assertEquals(listOf("signed", null), origin.asked.map { it.one("Authorization") })
    }

    @Test
    fun `one that breaks fails its request, and not the app`() {
        val uncaught = CopyOnWriteArrayList<Throwable>()
        val before = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { _, e -> uncaught += e }
        try {
            val faults = listOf(IllegalStateException("hidden"), NoSuchMethodError("hidden"), IOException("no line"))
            for (fault in faults) {
                intercept { throw fault }
                val failed = assertThrows(HttpDataSource.HttpDataSourceException::class.java) {
                    open().file().read(origin.at("/film"))
                }
                assertFalse(failed.stackTraceToString().contains("hidden"))
                val name = if (fault is IOException) "no line" else fault.javaClass.name
                assertTrue(failed.stackTraceToString().contains(name))
            }
            // OkHttp's thread has had the time to die of it, if it does.
            origin.serve("/film", "film".toByteArray())
            intercept { it.proceed(it.request()) }
            assertEquals("film", open().file().read(origin.at("/film")))
        } finally {
            Thread.setDefaultUncaughtExceptionHandler(before)
        }
        assertEquals(emptyList<Throwable>(), uncaught)
    }

    @Test
    fun `the app's own interceptors stay in front of it`() {
        bench.appClient = OkHttpClient.Builder().dns(Origin.names)
            .addInterceptor { it.proceed(it.request().newBuilder().header("X-App", "1").build()) }
            .build()
        var seen: String? = null
        intercept {
            seen = it.request().header("X-App")
            it.proceed(it.request())
        }
        origin.serve("/film", "film".toByteArray())
        open().file().read(origin.at("/film"))
        assertEquals("1", seen)
    }

    @Test
    fun `it may ask for something itself while its request waits`() {
        // The app's client does one thing at a time.
        bench.appClient = OkHttpClient.Builder().dns(Origin.names)
            .dispatcher(Dispatcher().apply { maxRequests = 1 })
            .build()
        origin.serve("/token", "signed".toByteArray())
        origin.serve("/film", "film".toByteArray())
        intercept {
            val token = Token()
            bench.appClient.newCall(Request.Builder().url(origin.at("/token")).build()).enqueue(token)
            val signed = it.request().newBuilder().header("X-Token", token.get(5, TimeUnit.SECONDS)).build()
            it.proceed(signed)
        }
        assertEquals("film", open().file().read(origin.at("/film")))
        assertEquals("signed", origin.askedFor("/film").single().one("X-Token"))
    }

    private class Token : CompletableFuture<String>(), Callback {
        override fun onFailure(call: Call, e: IOException) {
            completeExceptionally(e)
        }

        override fun onResponse(call: Call, response: Response) {
            complete(response.body.string())
        }
    }

    @Test
    fun `the app's client lends its connections, not its cookies, its cache, its limits or its listener`() {
        val jar = object : CookieJar {
            override fun loadForRequest(url: HttpUrl) = listOf(checkNotNull(Cookie.parse(url, "jar=1")))

            override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) = Unit
        }
        bench.appClient = OkHttpClient.Builder().dns(Origin.names)
            .cookieJar(jar)
            .cache(Cache(File(bench.context.cacheDir, "http"), 1_000_000))
            .callTimeout(200, TimeUnit.MILLISECONDS)
            .readTimeout(200, TimeUnit.MILLISECONDS)
            .followRedirects(false)
            .eventListener(object : EventListener() {
                override fun callStart(call: Call) = throw AssertionError("It hears of ${call.request().url}")
            })
            .build()
        origin.redirect("/moved", "/list")
        origin.on("/list") {
            MockResponse.Builder().body("list").addHeader("Cache-Control", "max-age=1000")
                .headersDelay(400, TimeUnit.MILLISECONDS)
                .build()
        }
        intercept { it.proceed(it.request()) }
        val playlist = open().source(Role.PLAYLIST)
        repeat(2) { assertEquals("list", playlist.read(origin.at("/moved"))) }
        assertEquals(listOf("token=t", "token=t"), origin.askedFor("/list").map { it.one("Cookie") })
    }

    @Test
    fun `a subtitle goes with its own headers only`() {
        origin.redirect("/list", "/list.m3u8", "Set-Cookie" to "sid=1; Path=/")
        origin.serve("/list.m3u8", "list".toByteArray())
        origin.serve("/subs", "subs".toByteArray())
        intercept { it.proceed(it.request().newBuilder().header("X-Signed", "1").build()) }
        val network = open()
        network.source(Role.PLAYLIST).read(origin.at("/list"))
        val subtitle = SkySubtitle(origin.at("/subs"), requestHeaders(mapOf("X-Sub" to "1")), null, null, null, null)
        assertEquals("subs", network.subtitle(subtitle).read(subtitle.uri))

        val request = origin.askedFor("/subs").single()
        assertEquals("1", request.one("X-Sub"))
        assertEquals("1", request.one("X-Signed"))
        assertEquals(DEFAULT_USER_AGENT, request.one("User-Agent"))
        assertNull(request.one("Referer"))
        assertNull(request.one("Authorization"))
        // The server's, since it belongs there. The source's own doesn't.
        assertEquals("sid=1", request.one("Cookie"))
    }

    @Test
    fun `a subtitle beside a plain source, and one beside a file on the device`() {
        origin.serve("/subs", "subs".toByteArray())
        val subtitle = SkySubtitle(origin.at("/subs"), requestHeaders(mapOf("X-Sub" to "1")), null, null, null, null)
        for (isLocal in listOf(false, true)) {
            bench.cronet = { FakeCronet() }
            val network = open(sourceOf("/storage/film.mkv", isLocal = isLocal))
            assertEquals("subs", network.subtitle(subtitle).read(subtitle.uri))
            assertEquals("1", origin.askedFor("/subs").last().one("X-Sub"))
        }
    }
}
