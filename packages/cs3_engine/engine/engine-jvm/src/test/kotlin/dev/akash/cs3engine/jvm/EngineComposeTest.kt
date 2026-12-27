package dev.akash.cs3engine.jvm

import com.fasterxml.jackson.databind.JsonNode
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import dev.akash.cs3engine.Engine
import dev.akash.cs3engine.PluginLoader
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.stubs.FilePreferences
import dev.akash.cs3engine.stubs.MainThread
import dev.akash.cs3engine.stubs.Placeholder
import dev.akash.cs3engine.stubs.Platform
import dev.akash.cs3engine.stubs.Ui
import kotlinx.coroutines.runBlocking
import java.io.File
import java.lang.ref.WeakReference
import java.util.concurrent.CopyOnWriteArrayList
import java.util.zip.ZipFile
import kotlin.io.path.createTempDirectory
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotSame
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** Extensions whose settings screen is drawn with Compose: what they get, what the others don't, and the screen through the protocol. */
class EngineComposeTest {
    private val mapper = jacksonObjectMapper()
    private val events = CopyOnWriteArrayList<JsonNode>()
    private val root = createTempDirectory("engine-compose").toFile()
    private val jars = File(System.getProperty("compose.jars")).listFiles()!!.toList()
    private var nextId = 0

    @AfterTest
    fun restore() {
        HostHooks.event = {}
        Platform.install(null)
        Ui.setListener(null)
        MainThread.setAfterTask(null)
        Ui.windows().forEach { Ui.dismissed(it.owner) }
    }

    /** A copy of one of the test extensions. */
    private fun extension(name: String, copy: String = name) =
        File(root, "plugins/$copy.cs3").also { File(javaClass.getResource("/$name.cs3")!!.toURI()).copyTo(it) }

    private fun Engine.call(method: String, vararg params: Pair<String, Any?>): JsonNode {
        val request = mapper.writeValueAsString(mapOf("id" to ++nextId, "method" to method, "params" to mapOf(*params)))
        val response = mapper.readTree(runBlocking { respond(request) })
        check(response.has("result")) { "$method failed: $response" }
        return response["result"]
    }

    private fun await(what: String, test: (JsonNode) -> Boolean): JsonNode {
        val until = System.currentTimeMillis() + 10_000
        while (System.currentTimeMillis() < until) {
            events.lastOrNull(test)?.let { return it }
            Thread.sleep(20)
        }
        error("not $what; the last: ${events.lastOrNull()}")
    }

    /** The windows of [session] as they were last sent, once [test] accepts them. */
    private fun windows(session: Int, what: String, test: (JsonNode) -> Boolean): JsonNode =
        await(what) { it["event"].asText() == "ui" && it["session"].asInt() == session && test(it["windows"]) }["windows"]

    private fun nodes(node: JsonNode): List<JsonNode> = listOf(node) + (node["children"]?.flatMap(::nodes) ?: emptyList())

    private fun all(windows: JsonNode) = windows.flatMap { nodes(it["root"]) }

    private fun says(windows: JsonNode, text: String) = all(windows).any { it["text"]?.asText() == text }

    @Test
    fun `a screen drawn with Compose opens, is used, ends, and leaves nothing of its extension`() {
        HostHooks.event = { events.add(mapper.readTree(it)) }
        val plugins = JvmPluginLoader(File(root, "converted")) { jars }
        val loaders = ArrayList<WeakReference<ClassLoader>>()
        val engine = JvmEngine.create(
            root,
            "test",
            object : PluginLoader by plugins {
                override fun prepare(file: File) = plugins.prepare(file).also { loaders += WeakReference(it.classLoader) }
            },
        )
        val plugin = extension("SkyStreamTestCompose")
        use(engine, plugin)
        engine.call("unloadPlugin", "path" to plugin.path)
        events.clear()
        for (i in 0 until 50) {
            System.gc()
            if (loaders.single().get() == null) return
            Thread.sleep(50)
        }
        error("the extension is still in memory")
    }

    private fun use(engine: Engine, plugin: File) {
        assertTrue(engine.call("loadPlugin", "path" to plugin.path)["hasSettings"].asBoolean())
        val session = engine.call("openSettings", "path" to plugin.path)["session"].asInt()
        val sheet = windows(session, "open") { it.size() == 1 && says(it, "Compose settings") }
        assertEquals("sheet", sheet[0]["kind"].asText())
        assertEquals(setOf("switch", "checkbox", "radio", "slider", "field", "button", "iconButton"), all(sheet).map { it["kind"].asText() }.toSet() - setOf("column", "row", "text"))
        fun act(windows: JsonNode, action: String, value: Any? = null, test: (JsonNode) -> Boolean) {
            engine.call("uiAction", "session" to session, "node" to all(windows).first(test)["id"].asInt(), "action" to action, "value" to value)
        }
        val before = FilePreferences.get("skystream_test_compose").getBoolean("dark_page", false)
        assertFalse(before)
        act(sheet, "check", true) { it["kind"].asText() == "switch" && !it["checked"].asBoolean() }
        windows(session, "darker") { says(it, "Posters are darker now.") }
        assertTrue(FilePreferences.get("skystream_test_compose").getBoolean("dark_page", false))
        act(sheet, "click") { it["text"]?.asText() == "Reset" }
        val asked = windows(session, "asked") { it.size() == 2 }
        assertTrue(says(asked, "Reset everything?"))
        act(asked, "click") { it["text"]?.asText() == "Reset all" }
        val after = windows(session, "reset") { it.size() == 1 && says(it, "Reset") }
        assertFalse(after[0].has("takesBack"))
        act(after, "click") { it["tappable"]?.asBoolean() == true && nodes(it).any { inner -> inner["text"]?.asText() == "📁 More" } }
        val inner = windows(session, "a page inside") { says(it, "A page inside the page") && it[0].has("takesBack") }
        engine.call("uiAction", "session" to session, "node" to inner[0]["root"]["id"].asInt(), "action" to "close")
        val back = windows(session, "back") { says(it, "Compose settings") && it[0]["stepsBack"]?.asInt() == 1 }
        assertFalse(back[0].has("takesBack"))
        act(back, "click") { it["kind"].asText() == "iconButton" && it["label"].asText() == "✕" }
        await("closed") { it["event"].asText() == "uiClosed" && it["session"].asInt() == session }
    }

    @Test
    fun `only an extension with such a screen gets Compose, and all of them the same`() {
        var asked = 0
        val plugins = JvmPluginLoader(File(root, "converted")) { jars.also { asked++ } }
        val mark = "androidx.compose.runtime.internal.StabilityInferred"
        val other = plugins.prepare(extension("SkyStreamTest")).classLoader
        assertTrue(Placeholder.isMadeUp(other.loadClass(mark)))
        assertEquals(0, asked)

        val one = plugins.prepare(extension("SkyStreamTestCompose")).classLoader
        assertEquals(0, asked, "not before it names something of Compose's")
        val two = plugins.prepare(extension("SkyStreamTestCompose", "Another")).classLoader
        for (name in listOf(mark, "androidx.compose.ui.platform.ComposeView", "androidx.activity.compose.BackHandlerKt")) {
            assertFalse(Placeholder.isMadeUp(one.loadClass(name)), name)
            assertSame(one.loadClass(name), two.loadClass(name))
        }
        assertEquals(1, asked)
        // What it doesn't have is made up, as every name that the engine lacks.
        assertTrue(Placeholder.isMadeUp(one.loadClass("androidx.compose.ui.NothingOfTheKind")))
        assertNotSame(one.loadClass("dev.akash.cs3test.ComposePlugin"), two.loadClass("dev.akash.cs3test.ComposePlugin"))
        // A view of Compose's is one of the engine's.
        assertSame(android.view.ViewGroup::class.java, generateSequence<Class<*>>(one.loadClass("androidx.compose.ui.platform.ComposeView")) { it.superclass }.first { it.name.startsWith("android.view.") })
    }

    @Test
    fun `an engine without Compose's jars makes the names up`() {
        val loader = JvmPluginLoader(File(root, "converted")) { emptyList() }.prepare(extension("SkyStreamTestCompose")).classLoader
        assertTrue(Placeholder.isMadeUp(loader.loadClass("androidx.compose.ui.platform.ComposeView")))
        assertEquals(emptyList(), ComposeLoader.jars(), "the tests run from classes, beside which there are none")
    }

    @Test
    fun `the names in a DEX file are found, first and last too, and no others`() {
        val dex = ZipFile(extension("SkyStreamTestCompose")).use { zip -> zip.getInputStream(zip.getEntry("classes.dex")).readBytes() }
        val names = com.googlecode.d2j.reader.DexFileReader(dex).classNames
        assertTrue(names.size > 20)
        for (name in names) {
            assertTrue(ComposeLoader.names(dex, name), name)
            assertFalse(ComposeLoader.names(dex, name.dropLast(1)), "a part of $name")
            assertFalse(ComposeLoader.names(dex, "$name;"), "more than $name")
        }
        assertFalse(ComposeLoader.names(dex, "!"))
        assertFalse(ComposeLoader.names(dex, "~~~~"))
        val raw = File(root, "classes.dex").apply { writeBytes(dex) }
        val broken = File(root, "broken.dex").apply { writeBytes(dex.copyOf(200)) }
        assertTrue(ComposeLoader.isFor(listOf(raw)))
        assertFalse(ComposeLoader.isFor(listOf(broken, File(root, "none.cs3"), extension("SkyStreamTest"))))
        assertNull(ComposeLoader(jars, javaClass.classLoader).find("androidx.compose.ui.NothingOfTheKind"))
    }
}
