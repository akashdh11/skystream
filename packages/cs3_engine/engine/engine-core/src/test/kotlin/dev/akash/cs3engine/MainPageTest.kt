package dev.akash.cs3engine

import android.content.Context
import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.databind.node.BooleanNode
import com.lagradost.cloudstream3.MainAPI
import dev.akash.testplugins.HomePlugin
import dev.akash.testplugins.SequentialHomeApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import java.io.File
import java.util.concurrent.atomic.AtomicInteger
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/** What a provider's home answers, as the app reads it. */
class MainPageTest {
    private val ids = AtomicInteger()

    /** Plugin classes come from the test's own class path. */
    private object TestLoader : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(MainPageTest::class.java.classLoader)
    }

    private fun cs3(className: String): File {
        val file = File.createTempFile("main-page", ".cs3").apply { deleteOnExit() }
        ZipOutputStream(file.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("manifest.json"))
            zip.write("""{"name":"Test","pluginClassName":"$className","version":1}""".toByteArray())
            zip.closeEntry()
        }
        return file
    }

    /** Request [method] as the app does: its result. */
    private suspend fun Engine.ask(method: String, vararg params: Pair<String, Any?>): JsonNode {
        val answer = answer(method, *params)
        return assertNotNull(answer["result"], "$answer")
    }

    private suspend fun Engine.answer(method: String, vararg params: Pair<String, Any?>): JsonNode {
        val request = mapOf("id" to ids.incrementAndGet(), "method" to method, "params" to mapOf(*params))
        return Json.mapper.readTree(respond(Json.mapper.writeValueAsString(request)))
    }

    @Test
    fun `each section says whether its list is one of wide pictures, whatever its page was asked for with`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = cs3(HomePlugin::class.java.name)
        engine.ask("loadPlugin", "path" to file.path)
        for (page in listOf("Asked for ordinary ones", "Asked for wide ones")) {
            val sections = engine.ask("mainPage", "provider" to "Test home", "section" to page)["sections"]
            assertEquals(listOf("Wide", "Ordinary"), sections.map { it["name"].asText() }, page)
            assertEquals(listOf(BooleanNode.TRUE, BooleanNode.FALSE), sections.map { it["horizontalImages"] }, page)
        }
        engine.ask("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `a section's page is the one asked for, and says whether another follows`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = cs3(HomePlugin::class.java.name)
        engine.ask("loadPlugin", "path" to file.path)
        suspend fun page(page: Int, section: String?): List<Triple<String, String, JsonNode>> {
            val asked = listOfNotNull("provider" to "Test paged home", "page" to page, section?.let { "section" to it })
            return engine.ask("mainPage", *asked.toTypedArray())["sections"].map {
                Triple(it["name"].asText(), it["items"].single()["name"].asText(), it["hasNext"])
            }
        }
        assertEquals(listOf(Triple("Latest", "Latest 1", BooleanNode.TRUE)), page(1, "Latest"))
        assertEquals(listOf(Triple("Latest", "Latest 3", BooleanNode.FALSE)), page(3, "Latest"))
        // All of them at once: each has its own answer's word.
        assertEquals(
            listOf(Triple("Latest", "Latest 2", BooleanNode.TRUE), Triple("Popular", "Popular 2", BooleanNode.FALSE)),
            page(2, null),
        )
        engine.ask("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `sections asked for side by side go one after the other where the extension says so`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = cs3(HomePlugin::class.java.name)
        engine.ask("loadPlugin", "path" to file.path)
        SequentialHomeApi.most.set(0)
        SequentialHomeApi.starts.clear()
        suspend fun section(name: String) =
            engine.ask("mainPage", "provider" to "Test sequential home", "plugin" to file.path, "section" to name)["sections"].single()
        val names = listOf("A", "B", "C").map { async(Dispatchers.Default) { section(it)["name"].asText() } }.awaitAll()
        assertEquals(listOf("A", "B", "C"), names)
        assertEquals(1, SequentialHomeApi.most.get())
        // 30 ms each takes, and the 60 it wants between them.
        SequentialHomeApi.starts.zipWithNext { one, next -> assertTrue(next - one >= 85, "$one, then $next") }
        // It goes by another name now: the app still knows it by the one it loaded with.
        assertEquals("A", section("A")["name"].asText())
        assertEquals("A", engine.ask("mainPage", "provider" to "Test sequential home", "section" to "A")["sections"].single()["name"].asText())
        engine.ask("unloadPlugin", "path" to file.path)
        assertTrue(engine.answer("mainPage", "provider" to "Test sequential home").has("error"))
    }

    @Test
    fun `a provider's later pages keep the pause that it wants between them, and its first ones don't wait`() = runBlocking {
        val api = object : MainAPI() {
            override var sequentialMainPageScrollDelay = 80L
        }
        val turns = HomeTurns()
        val starts = mutableListOf<Long>()
        for (page in listOf(2, 3, 1)) turns.take(api, page) { starts += System.nanoTime() / 1_000_000 }
        assertTrue(starts[1] - starts[0] >= 75, "$starts")
        assertTrue(starts[2] - starts[1] < 75, "$starts")
    }

    @Test
    fun `an extension can tell that home rows go on here`() {
        Engine(TestLoader, { Context() }, "test")
        assertEquals("true", System.getProperty("cs3engine.homePaging"))
    }
}
