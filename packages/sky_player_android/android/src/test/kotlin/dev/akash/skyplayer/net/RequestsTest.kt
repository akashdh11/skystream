package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.drm.ExoMediaDrm
import androidx.media3.exoplayer.drm.HttpMediaDrmCallback
import mockwebserver3.MockResponse
import okhttp3.Interceptor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What a server sees of a stream. Every way to it has to pass the same. */
internal abstract class RequestsTest(private val stack: NetworkStack, private val handle: String? = null) {
    @get:Rule
    val bench = NetworkBench()

    private val origin get() = bench.origin

    private val headers = mapOf(
        "Referer" to "https://site.example/watch",
        "Origin" to "https://site.example",
        "Authorization" to "Bearer made-up",
        "Cookie" to "token=t",
        "X-Custom" to "1",
        "User-Agent" to "Player/1",
    )
    private val licence = mapOf("authorization" to "Bearer licence", "X-Licence" to "1")

    private fun open(
        kind: StreamKind = StreamKind.HLS,
        headers: Map<String, String> = this.headers,
        licenceHeaders: Map<String, String> = emptyMap(),
    ): SourceNetwork {
        if (stack == NetworkStack.CRONET) {
            val engine = FakeCronet()
            bench.cronet = { engine }
        }
        if (handle != null) bench.interceptBy { Interceptor { it.proceed(it.request()) } }
        val network = bench.open(sourceOf(origin.at("/film"), kind, headers, licenceHeaders, handle = handle))
        assertEquals(stack, network.stack)
        return network
    }

    @Test
    fun `every header goes with every request, each once`() {
        val network = open()
        val factories = mapOf(
            "/playlist" to network.source(Role.PLAYLIST),
            "/media" to network.source(Role.MEDIA),
            "/key" to network.source(Role.KEY),
            "/licence" to network.source(Role.LICENCE),
            "/file" to network.file(),
        )
        for ((path, factory) in factories) {
            origin.serve(path, path.toByteArray())
            assertEquals(path, factory.read(origin.at(path)))
            // And on, from where it broke off.
            assertEquals(path.drop(2), factory.read(origin.at(path), position = 2))
            assertEquals(2, origin.askedFor(path).size)
            // A licence server without headers of its own gets no login of the source's.
            val logins = if (path == "/licence") setOf("Authorization", "Cookie") else emptySet()
            for (request in origin.askedFor(path)) {
                for ((name, value) in headers) {
                    assertEquals("$name of $path", value.takeIf { name !in logins }, request.one(name))
                }
            }
        }
    }

    @Test
    fun `every header goes on through redirects, to other hosts too`() {
        origin.redirect("/film", origin.at("/second", host = "other.example"))
        origin.redirect("/second", "/third", code = 307)
        origin.redirect("/third", origin.at("/film.ts", host = "cdn.example"), code = 301)
        origin.serve("/film.ts", "film".toByteArray())

        assertEquals("ilm", open().source(Role.MEDIA).read(origin.at("/film"), position = 1))
        for (path in listOf("/film", "/second", "/third", "/film.ts")) {
            val request = origin.askedFor(path).single()
            for ((name, value) in headers - "Authorization") {
                assertEquals("$name of $path", value, request.one(name))
            }
            assertEquals("bytes=1-", request.one("Range"))
        }
        assertEquals("cdn.example:${origin.port}", origin.askedFor("/film.ts").single().one("Host"))
    }

    @Test
    fun `a login stays with its origin, and doesn't come back from another`() {
        val otherPort = Origin()
        origin.redirect("/film", "/moved")
        origin.serve("/back", "film".toByteArray())
        for (stranger in listOf(origin.at("/there", host = "other.example"), otherPort.at("/there"))) {
            val asked = origin.asked + otherPort.asked
            origin.redirect("/moved", stranger)
            for (server in listOf(origin, otherPort)) server.redirect("/there", origin.at("/back"))
            assertEquals("film", open().file().read(origin.at("/film")))

            val logins = (origin.asked + otherPort.asked - asked.toSet())
                .associate { it.url.encodedPath to it.one("Authorization") }
            val login = headers["Authorization"]
            assertEquals(mapOf("/film" to login, "/moved" to login, "/back" to null, "/there" to null), logins)
        }
        otherPort.close()
    }

    @Test
    fun `a playlist's parts get no login where only a redirect of it led, and no server that is named there`() {
        val (moved, named, there, hidden) = listOf("moved", "named", "there", "hidden").map { "$it.example" }
        val text = "#EXTM3U\n1.ts\n${origin.at("/1.ts", host = named)}\n"
        origin.serve("/list", text.toByteArray())
        origin.redirect("/quality", origin.at("/far/quality", host = moved))
        val parts = "#EXT-X-KEY:METHOD=AES-128,URI=\"//${there.uppercase()}:${origin.port}/key\"\n" +
            "<BaseURL>${origin.at("", host = hidden)}</BaseURL>\n" +
            "${origin.at("/1.ts")}\n${origin.at("/1.ts", host = named)}"
        origin.serve("/far/quality", parts.toByteArray())
        origin.serve("/part", "part".toByteArray())

        val network = open()
        val lists = network.source(Role.PLAYLIST)
        assertEquals(text, lists.read(origin.at("/list")))
        // Until a redirect has led there it is a server like any other.
        assertEquals("part", network.source(Role.MEDIA).read(origin.at("/part", host = moved)))
        assertEquals(parts, lists.read(origin.at("/quality")))
        for (role in listOf(Role.MEDIA, Role.KEY, Role.PLAYLIST)) {
            // One data source, as a loader of Media3 has it for all of its requests.
            val source = network.source(role).createDataSource()
            val before = origin.asked.size
            for (host in listOf(moved, "films.example", there, named, hidden, "films.example")) {
                assertEquals("part", source.read(origin.at("/part", host)))
            }
            val asked = origin.asked.drop(before)
            val login = headers["Authorization"]
            assertEquals("$role", listOf(null, login, null, login, null, login), asked.map { it.one("Authorization") })
            for ((name, value) in headers - "Authorization") assertTrue(name, asked.all { it.one(name) == value })
        }
        // What the one that was asked first says next counts as before, and another open knows nothing of all this.
        assertEquals(headers["Authorization"], origin.askedFor("/part").first().one("Authorization"))
        open().source(Role.MEDIA).read(origin.at("/part", host = moved))
        assertEquals(headers["Authorization"], origin.asked.last().one("Authorization"))
    }

    @Test
    fun `behind such a redirect what a playlist names in another way gets no login either`() {
        val moved = "moved.example"
        // Media3 finds the first two, and OkHttp the server in the third.
        val far = """{"HOST":"c.example"} NAME="h",VALUE="c.example" https:/c.example:${origin.port}/1.ts"""
        // The first only says it in its query, and is led there.
        val list = "/go?to=${origin.at("/far", host = moved)}\n${origin.at("/1.ts", "own.example")}"
        origin.serve("/list", list.toByteArray())
        origin.redirect("/go", origin.at("/far", host = moved))
        origin.serve("/far", far.toByteArray())
        origin.serve("/part", "part".toByteArray())

        val network = open()
        val lists = network.source(Role.PLAYLIST)
        lists.read(origin.at("/list"))
        lists.read(origin.at("/go"))
        val hosts = listOf(moved, "c.example", "own.example", "films.example")
        for (host in hosts) network.source(Role.MEDIA).read(origin.at("/part", host))
        val login = headers["Authorization"]
        assertEquals(listOf(null, null, login, login), origin.askedFor("/part").map { it.one("Authorization") })
    }

    @Test
    fun `the way may lead from http to https and back`() {
        val secure = Origin(isSecure = true)
        origin.redirect("/film", secure.at("/hop"))
        secure.redirect("/hop", origin.at("/film.ts"))
        origin.serve("/film.ts", "film".toByteArray())
        assertEquals("film", open().file().read(origin.at("/film")))
        assertEquals(1, secure.asked.size)
        secure.close()
    }

    @Test
    fun `the engine's own headers are its own`() {
        origin.serve("/file", "0123456789".toByteArray())
        val network = open(
            headers = mapOf(
                "Range" to "bytes=1-2",
                "If-Range" to "x",
                "If-None-Match" to "x",
                "Content-Length" to "3",
                "Connection" to "close",
                "Accept-Encoding" to "br",
            ),
        )
        assertEquals("3456", network.file().read(origin.at("/file"), position = 3, length = 4))
        val request = origin.askedFor("/file").single()
        assertEquals("bytes=3-6", request.one("Range"))
        assertEquals("films.example:${origin.port}", request.one("Host"))
        assertEquals("identity", request.one("Accept-Encoding"))
        assertEquals(DEFAULT_USER_AGENT, request.one("User-Agent"))
        assertNotEquals("close", request.one("Connection"))
        for (name in listOf("If-Range", "If-None-Match", "Content-Length")) assertNull(name, request.one(name))
    }

    @Test
    fun `a cookie the playlist sets goes with its segments and its key, beside the source's own`() {
        origin.serve("/list.m3u8", "#EXTM3U".toByteArray(), "Set-Cookie" to "sid=1; Path=/")
        origin.serve("/1.ts", "segment".toByteArray())
        origin.serve("/key", "key".toByteArray())

        val network = open()
        network.source(Role.PLAYLIST).read(origin.at("/list.m3u8"))
        network.source(Role.MEDIA).read(origin.at("/1.ts"))
        network.source(Role.KEY).read(origin.at("/key"))
        assertEquals("token=t", origin.askedFor("/list.m3u8").single().one("Cookie"))
        assertEquals("token=t; sid=1", origin.askedFor("/1.ts").single().one("Cookie"))
        assertEquals("token=t; sid=1", origin.askedFor("/key").single().one("Cookie"))
    }

    @Test
    fun `a cookie that only a redirect sets goes with its target`() {
        origin.on("/film.ts") { request ->
            if ("pass=1" in request.one("Cookie").orEmpty()) Origin.part("film".toByteArray(), request).build()
            else MockResponse(code = 403)
        }
        // In lower case is how it comes from a host that speaks HTTP/2.
        for (name in listOf("Set-Cookie", "set-cookie")) {
            origin.redirect("/film", "/film.ts", name to "pass=1; Path=/")
            for (own in listOf(headers, emptyMap())) {
                assertEquals("film", open(headers = own).file().read(origin.at("/film")))
                assertEquals("ilm", open(headers = own).file().read(origin.at("/film"), position = 1))
            }
        }
        assertEquals("token=t; pass=1", origin.askedFor("/film.ts").first().one("Cookie"))
    }

    @Test
    fun `a server's cookie stays with its host and its path, the source's own goes everywhere`() {
        origin.redirect(
            "/film", origin.at("/hop", host = "other.example"),
            "Set-Cookie" to "here=1; Path=/", "Set-Cookie" to "deep=1; Path=/deep",
        )
        origin.redirect("/hop", origin.at("/deep/film.ts"), "Set-Cookie" to "hop=1; Path=/")
        origin.serve("/deep/film.ts", "film".toByteArray())

        assertEquals("film", open().file().read(origin.at("/film")))
        assertEquals("token=t", origin.askedFor("/hop").single().one("Cookie"))
        assertEquals("token=t; deep=1; here=1", origin.askedFor("/deep/film.ts").single().one("Cookie"))
    }

    @Test
    fun `a server's cookie wins over the source's of that name`() {
        origin.serve("/list", "list".toByteArray(), "Set-Cookie" to "token=fresh; Path=/")
        origin.serve("/1.ts", "segment".toByteArray())
        val network = open()
        network.source(Role.PLAYLIST).read(origin.at("/list"))
        network.source(Role.MEDIA).read(origin.at("/1.ts"))
        network.source(Role.MEDIA).read(origin.at("/1.ts", host = "cdn.example"))
        assertEquals(listOf("token=fresh", "token=t"), origin.askedFor("/1.ts").map { it.one("Cookie") })
    }

    @Test
    fun `cookies end with their open`() {
        origin.serve("/film", "film".toByteArray(), "Set-Cookie" to "sid=1; Path=/")
        open().file().read(origin.at("/film"))
        open().file().read(origin.at("/film"))
        assertEquals(listOf("token=t", "token=t"), origin.askedFor("/film").map { it.one("Cookie") })
    }

    @Test
    fun `a licence is asked for with its own headers`() {
        origin.redirect("/licence", "/moved", code = 302)
        origin.serve("/moved", "licence".toByteArray())
        val network = open(licenceHeaders = licence + ("User-Agent" to "Licence/2"))
        val challenge = DataSpec.Builder()
            .setUri(origin.at("/licence"))
            .setHttpMethod(DataSpec.HTTP_METHOD_POST)
            .setHttpBody("challenge".toByteArray())
            .setHttpRequestHeaders(mapOf("Content-Type" to "application/octet-stream"))
            .build()
        assertEquals("licence", network.source(Role.LICENCE).createDataSource().read(challenge))

        val asked = origin.askedFor("/licence").single()
        assertEquals("POST", asked.method)
        assertEquals("challenge", asked.body?.utf8())
        assertEquals("application/octet-stream", asked.one("Content-Type"))
        val moved = origin.askedFor("/moved").single()
        assertEquals("GET", moved.method)
        assertNull(moved.one("Content-Type"))
        for (request in listOf(asked, moved)) {
            assertEquals("Bearer licence", request.one("Authorization"))
            assertEquals("1", request.one("X-Licence"))
            assertNull("the source's own", request.one("Referer"))
            assertEquals("Licence/2", request.one("User-Agent"))
        }
    }

    @Test
    fun `a licence request that is sent elsewhere stays one, without its login`() {
        origin.serve("/other", "licence".toByteArray())
        val network = open(licenceHeaders = licence)
        for (code in listOf(307, 308)) {
            origin.redirect("/licence", origin.at("/other", host = "other.example"), code = code)
            val challenge = ExoMediaDrm.KeyRequest("challenge".toByteArray(), "")
            val callback = HttpMediaDrmCallback(origin.at("/licence"), network.source(Role.LICENCE))
            assertEquals("licence", String(callback.executeKeyRequest(C.WIDEVINE_UUID, challenge).data))

            val request = origin.askedFor("/other").last()
            assertEquals("POST", request.method)
            assertEquals("challenge", request.body?.utf8())
            assertEquals("1", request.one("X-Licence"))
            assertNull(request.one("Authorization"))
        }
        val logins = origin.askedFor("/licence").map { it.one("Authorization") }
        assertEquals(listOf("Bearer licence", "Bearer licence"), logins)
    }

    @Test
    fun `a host that caps its ranges hears every header with each of them`() {
        origin.on("/film") { Origin.capped("0123456789".toByteArray(), it, most = 4).build() }
        assertEquals("123456789", open().file().read(origin.at("/film"), position = 1))
        assertEquals(listOf("bytes=1-", "bytes=5-", "bytes=9-"), origin.asked.map { it.one("Range") })
        for (request in origin.asked) {
            for ((name, value) in headers) assertEquals(name, value, request.one(name))
        }
    }

    @Test
    fun `the page that comes with a file's end is no part of the file`() {
        // Without a length: to know whether more comes, Media3 has to ask from where it ended.
        origin.on("/film") { request ->
            if (request.from() == null) Origin.withoutLength("film".toByteArray(), request)
            else Origin.part("film".toByteArray(), request).build()
        }
        val source = open(StreamKind.FILE).file().createDataSource()
        for (length in listOf(C.LENGTH_UNSET.toLong(), 3)) {
            // It stops before the end has come, as for a seek.
            source.open(DataSpec(Uri.parse(origin.at("/film"))))
            assertEquals(4, source.read(ByteArray(4), 0, 4))
            source.close()
            assertEquals("", source.read(origin.at("/film"), position = 4, length))
        }
    }

    @Test
    fun `a stream knows where it ended up`() {
        origin.redirect("/film", origin.at("/deep/list.m3u8", host = "cdn.example"))
        origin.serve("/deep/list.m3u8", "#EXTM3U".toByteArray())
        val source = open().source(Role.PLAYLIST).createDataSource()
        source.open(DataSpec(Uri.parse(origin.at("/film"))))
        // A playlist's relative addresses count from here.
        assertEquals(origin.at("/deep/list.m3u8", host = "cdn.example"), source.uri.toString())
        source.close()
    }

    @Test
    fun `an address that leads round in circles ends`() {
        origin.redirect("/film", "/film")
        assertThrows(HttpDataSource.HttpDataSourceException::class.java) {
            open().file().read(origin.at("/film"))
        }
        assertTrue(origin.asked.size in 20..22)
    }

    @Test
    fun `an answer that isn't a stream says so`() {
        origin.on("/film") { MockResponse(code = 403) }
        val refused = assertThrows(HttpDataSource.InvalidResponseCodeException::class.java) {
            open().file().read(origin.at("/film"), length = C.LENGTH_UNSET.toLong())
        }
        assertEquals(403, refused.responseCode)
    }
}

@RunWith(RobolectricTestRunner::class)
internal class OkHttpRequestsTest : RequestsTest(NetworkStack.OKHTTP)

/** An extension's interceptor that changes nothing takes nothing away. */
@RunWith(RobolectricTestRunner::class)
internal class InterceptedRequestsTest : RequestsTest(NetworkStack.OKHTTP, handle = "x:1")

@RunWith(RobolectricTestRunner::class)
internal class CronetRequestsTest : RequestsTest(NetworkStack.CRONET)
