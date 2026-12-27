package dev.akash.cs3engine.jvm

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import com.lagradost.cloudstream3.app
import com.sun.net.httpserver.HttpServer
import dev.akash.cs3engine.Engine
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.stubs.MainThread
import dev.akash.cs3engine.stubs.Platform
import dev.akash.cs3engine.stubs.Ui
import dev.akash.cs3engine.video.VideoInterceptors
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import okhttp3.Request
import java.io.File
import java.net.InetSocketAddress
import java.util.Collections
import kotlin.io.path.createTempDirectory
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull

/**
 * The test extension's links for the player's device tests (plan NP-05): an address it fetches itself, with CloudStream's
 * client, and the interceptor it gives for one under a folder `signed`. The extension is the built one, so this also
 * shows that an extension's code finds the engine's OkHttp in both.
 */
class EngineLinksTest {
    private val mapper = jacksonObjectMapper()
    private var nextId = 0
    private lateinit var server: HttpServer

    /** What the server was asked for: each request's path, and its signatures. */
    private val requests = Collections.synchronizedList(mutableListOf<Pair<String, List<String>>>())

    @BeforeTest
    fun serve() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0).apply {
            createContext("/") { exchange ->
                requests += exchange.requestURI.toString() to exchange.requestHeaders["X-Sky-Signature"].orEmpty()
                exchange.sendResponseHeaders(if (exchange.requestURI.path.endsWith("/missing.m3u8")) 404 else 200, -1)
                exchange.close()
            }
            start()
        }
    }

    @AfterTest
    fun restore() {
        server.stop(0)
        VideoInterceptors.clear()
        HostHooks.event = {}
        Platform.install(null)
        Ui.setListener(null)
        MainThread.setAfterTask(null)
        Ui.windows().forEach { Ui.dismissed(it.owner) }
    }

    private fun Engine.call(method: String, vararg params: Pair<String, Any?>): JsonNode {
        val request = mapper.writeValueAsString(mapOf("id" to ++nextId, "method" to method, "params" to mapOf(*params)))
        val response = mapper.readTree(runBlocking { withTimeout(20_000) { respond(request) } })
        check(response.has("result")) { "$method failed: $response" }
        return response["result"]
    }

    /** A JVM engine, as the desktops and iOS make it, with the test extension loaded; and the extension's file. */
    private fun loaded(): Pair<Engine, File> {
        val dataDir = createTempDirectory("engine-links").toFile()
        val engine = JvmEngine.create(dataDir, "test")
        val fixture = File(javaClass.getResource("/SkyStreamTest.cs3")!!.toURI())
        val plugin = File(dataDir, "plugins/SkyStreamTest.cs3").apply { parentFile.mkdirs(); fixture.copyTo(this) }
        engine.call("loadPlugin", "path" to plugin.path)
        return engine to plugin
    }

    /** The links the extension gives for [path] on the server, to be fetched first. */
    private fun Engine.links(plugin: File, path: String): List<JsonNode> {
        val data = "http://127.0.0.1:${server.address.port}$path#fetch"
        return call("loadLinks", "provider" to "SkyStream Test A", "plugin" to plugin.path, "data" to data)["links"].toList()
    }

    @Test
    fun `an address under signed is fetched and is the one link, with an interceptor that signs each request`() {
        val (engine, plugin) = loaded()
        val link = engine.links(plugin, "/signed/live.m3u8").single()
        val address = "http://127.0.0.1:${server.address.port}/signed/live.m3u8"
        assertEquals(listOf(address, "M3U8", "SkyStream Test A"), listOf("url", "type", "source").map { link[it].asText() })
        assertEquals(listOf("/signed/live.m3u8" to emptyList<String>()), requests.toList(), "the extension's own request")

        val handle = assertNotNull(link["interceptor"], "$link").asText()
        assertEquals(plugin, VideoInterceptors.pluginOf(handle))
        val client = app.baseClient.newBuilder().addInterceptor(assertNotNull(VideoInterceptors.interceptorFor(handle))).build()
        // A header of the same name doesn't add up: the origin wants the signature exactly once.
        client.newCall(Request.Builder().url(address).header("X-Sky-Signature", "another").build()).execute().close()
        assertEquals("/signed/live.m3u8" to listOf("signed"), requests.last())
    }

    @Test
    fun `an address elsewhere has no interceptor, nor has a file that is only called signed`() {
        val (engine, plugin) = loaded()
        for (path in listOf("/plain/live.m3u8", "/plain/signed", "/plain/live.m3u8?in=/signed/")) {
            val link = engine.links(plugin, path).single()
            assertEquals("http://127.0.0.1:${server.address.port}$path", link["url"].asText())
            assertFalse(link.has("interceptor"), "$link")
        }
    }

    @Test
    fun `an address that doesn't answer 200 is no link`() {
        val (engine, plugin) = loaded()
        assertEquals(emptyList(), engine.links(plugin, "/signed/missing.m3u8"))
        assertEquals(listOf("/signed/missing.m3u8"), requests.map { it.first })
    }
}
