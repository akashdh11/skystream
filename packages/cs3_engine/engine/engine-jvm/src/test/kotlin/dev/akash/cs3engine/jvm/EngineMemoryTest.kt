package dev.akash.cs3engine.jvm

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import dev.akash.cs3engine.Engine
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.stubs.MainThread
import dev.akash.cs3engine.stubs.Platform
import dev.akash.cs3engine.stubs.Ui
import kotlinx.coroutines.runBlocking
import java.io.File
import java.util.Collections
import kotlin.io.path.createTempDirectory
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** The JVM engine's out-of-memory signal off the call path, and the test extension's longest answer (plan 2F). */
class EngineMemoryTest {
    private val mapper = jacksonObjectMapper()
    private var nextId = 0
    private val events = Collections.synchronizedList(mutableListOf<JsonNode>())

    @AfterTest
    fun restore() {
        HostHooks.event = {}
        Platform.install(null)
        Ui.setListener(null)
        MainThread.setAfterTask(null)
        Ui.windows().forEach { Ui.dismissed(it.owner) }
    }

    private fun Engine.call(method: String, vararg params: Pair<String, Any?>): JsonNode {
        val request = mapper.writeValueAsString(mapOf("id" to ++nextId, "method" to method, "params" to mapOf(*params)))
        val response = mapper.readTree(runBlocking { respond(request) })
        check(response.has("result")) { "$method failed: $response" }
        return response["result"]
    }

    /** A JVM engine, as the desktops and iOS make it, with the test extension loaded; and the extension's file. */
    private fun loaded(): Pair<Engine, File> {
        val dataDir = createTempDirectory("engine-memory").toFile()
        HostHooks.event = { events.add(mapper.readTree(it)) }
        val engine = JvmEngine.create(dataDir, "test")
        val fixture = File(javaClass.getResource("/SkyStreamTest.cs3")!!.toURI())
        val plugin = File(dataDir, "plugins/SkyStreamTest.cs3").apply { parentFile.mkdirs(); fixture.copyTo(this) }
        engine.call("loadPlugin", "path" to plugin.path)
        return engine to plugin
    }

    private fun outOfMemory() = synchronized(events) { events.filter { it["event"].asText() == "outOfMemory" } }

    /** Dies of [error] on a thread of its own, which goes to the default handler. */
    private fun dieOf(error: Throwable, name: String) = Thread({ throw error }, name).apply { start(); join(5_000) }

    @Test
    fun `an extension's thread that runs out of memory is reported with its extension, and another thread isn't`() {
        val (_, plugin) = loaded()
        // As a thread the extension started: its stack runs through the extension's code.
        dieOf(heapSpace(StackTraceElement("dev.akash.cs3test.TestProvider", "search", "TestProvider.kt", 42)), "SkyStreamTest's")
        val reported = outOfMemory().single()
        assertEquals(plugin.absolutePath, reported["plugin"].asText())
        assertEquals("thread", reported["where"].asText())
        assertTrue(reported["maxMemoryMb"].asLong() > 0)
        // No extension's: the JVM prints it, as it did before the engine had a handler.
        dieOf(heapSpace(StackTraceElement("java.lang.Thread", "run", "Thread.java", 1)), "no extension's")
        assertEquals(1, outOfMemory().size)
    }

    @Test
    fun `the test extension's big search answers 3,000 items with 200-character names`() {
        val (engine, plugin) = loaded()
        val items = engine.call("search", "provider" to "SkyStream Test A", "query" to "big", "plugin" to plugin.path)["items"]
        assertEquals(3_000, items.size())
        assertTrue(items.all { it["name"].asText().length == 200 })
        assertEquals(3_000, items.map { it["url"].asText() }.toSet().size)
    }

    private fun heapSpace(frame: StackTraceElement) = OutOfMemoryError("Java heap space").apply { stackTrace = arrayOf(frame) }
}
