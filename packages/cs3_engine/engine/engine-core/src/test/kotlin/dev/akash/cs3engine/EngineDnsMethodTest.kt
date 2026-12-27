package dev.akash.cs3engine

import android.content.Context
import com.fasterxml.jackson.databind.JsonNode
import com.lagradost.cloudstream3.app
import com.lagradost.cloudstream3.insecureApp
import com.sun.net.httpserver.HttpServer
import dev.akash.cs3engine.host.ClearanceInterceptor
import dev.akash.cs3engine.host.EngineDns
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.host.NewPipeDownloader
import kotlinx.coroutines.runBlocking
import org.schabi.newpipe.extractor.downloader.Request
import java.io.File
import java.net.InetSocketAddress
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * DNS over HTTPS by the engine's methods (plan NP-05, Task 15A): `setDns`, `dnsReply`, and the clients that ask the app.
 * How a lookup goes is `EngineDnsTest`'s.
 */
class EngineDnsMethodTest {
    /** Plugin classes come from the test's own class path. */
    private object TestLoader : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(EngineDnsMethodTest::class.java.classLoader)
    }

    private val engine = Engine(TestLoader, { Context() }, "test")
    private val events = HostHooks.event
    private lateinit var server: HttpServer

    /** The hosts the app was asked for. */
    private val asked = CopyOnWriteArrayList<String>()

    /** What the app's `dnsReply` says, next to the question's `rid`. */
    private var answer = mapOf<String, Any?>("address" to "127.0.0.1")

    @BeforeTest
    fun start() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/") { exchange ->
            val body = "from ${exchange.requestHeaders.getFirst("Host").substringBefore(':')}".toByteArray()
            exchange.sendResponseHeaders(200, body.size.toLong())
            exchange.responseBody.use { it.write(body) }
        }
        server.start()
        HostHooks.event = { json ->
            val event = Json.mapper.readTree(json)
            if (event.path("event").asText() == "dnsRequest") {
                asked += event.path("host").asText()
                assertEquals(true, ask("dnsReply", answer + ("rid" to event.path("rid").asLong())))
            }
        }
    }

    @AfterTest
    fun stop() {
        EngineDns.set(false)
        HostHooks.event = events
        server.stop(0)
    }

    private fun ask(method: String, params: Map<String, Any?>): Any? =
        runBlocking { engine.execute(method, Json.mapper.valueToTree<JsonNode>(params)) }

    private fun at(host: String) = "http://$host:${server.address.port}/"

    /** Where a lookup finds a host that is itself an address: the system's DNS reads that one without the network. */
    private fun find(): String = EngineDns.lookup("127.0.0.1").single().hostAddress

    @Test
    fun `the engine's three clients ask the app where a host is`() {
        ask("setDns", mapOf("on" to true))
        runBlocking {
            assertEquals("from app.test", app.get(at("app.test")).text)
            assertEquals("from insecure.test", insecureApp.get(at("insecure.test")).text)
        }
        val request = Request.newBuilder().get(at("newpipe.test")).build()
        assertEquals("from newpipe.test", NewPipeDownloader.execute(request).responseBody())
        assertEquals(listOf("app.test", "insecure.test", "newpipe.test"), asked)
    }

    @Test
    fun `setDns turns it on and off, and forgets what the app said, also when it stays on`() {
        assertEquals(mapOf("on" to false), ask("setDns", mapOf("on" to false)))
        find()
        assertEquals(0, asked.size)
        for (questions in 1..2) {
            assertEquals(mapOf("on" to true), ask("setDns", mapOf("on" to true)))
            repeat(2) { find() }
            assertEquals(questions, asked.size)
        }
        ask("setDns", emptyMap())
        find()
        assertEquals(2, asked.size, "without its word it is off")
    }

    @Test
    fun `dnsReply says where the host is, and without an address leaves it to the system's DNS`() {
        for ((said, found) in listOf(
            mapOf("address" to "127.0.0.2") to "127.0.0.2",
            emptyMap<String, Any?>() to "127.0.0.1",
            mapOf("address" to null) to "127.0.0.1",
            mapOf("address" to 2130706434) to "127.0.0.1",
        )) {
            ask("setDns", mapOf("on" to true))
            answer = said
            assertEquals(found, find(), "$said")
        }
    }

    @Test
    fun `a request made again passes the bot checks no second time`() {
        // Their own catch would take the failure for a site that moved and is gone (EngineDnsTest has the rest).
        for (client in listOf(app.baseClient, insecureApp.baseClient)) {
            assertTrue(client.interceptors.lastIndexOf(ClearanceInterceptor) < client.interceptors.lastIndex)
        }
    }
}
