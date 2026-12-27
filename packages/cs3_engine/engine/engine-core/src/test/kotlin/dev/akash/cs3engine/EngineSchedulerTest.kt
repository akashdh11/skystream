package dev.akash.cs3engine

import android.content.Context
import com.fasterxml.jackson.databind.JsonNode
import com.lagradost.cloudstream3.APIHolder
import com.lagradost.cloudstream3.plugins.PluginManager
import com.lagradost.cloudstream3.utils.extractorApis
import dev.akash.cs3engine.host.HostHooks
import dev.akash.testplugins.BlockingLoadPlugin
import dev.akash.testplugins.SchedulerApi
import dev.akash.testplugins.SchedulerPlugin
import dev.akash.testplugins.UnreadableOutOfMemory
import dev.akash.testplugins.Unwritable
import dev.akash.testplugins.UnwritableOutOfMemory
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import java.io.File
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFails
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/**
 * What the app's scheduler asks of the engine (plan 2F): ending a call it gave up on (`cancel`), the heap's figures
 * (`hello`, `memory`, `gc`), an out-of-memory error told apart wherever it happens, and an answer for every request.
 */
class EngineSchedulerTest {
    private val sent = Collections.synchronizedList(mutableListOf<JsonNode>())
    private val events = HostHooks.event
    private val context = Context()

    @BeforeTest
    fun listen() {
        HostHooks.event = { sent.add(Json.mapper.readTree(it)) }
        SchedulerApi.started = CompletableDeferred()
        SchedulerApi.ended = CompletableDeferred()
        SchedulerApi.lateBlocking = CountDownLatch(1)
        SchedulerApi.lateRelease = CountDownLatch(1)
        BlockingLoadPlugin.gate.set(null)
        BlockingLoadPlugin.loading = CountDownLatch(1)
        BlockingLoadPlugin.instances.clear()
        BlockingLoadPlugin.unloaded.clear()
    }

    @AfterTest
    fun restore() {
        HostHooks.event = events
    }

    /** Plugin classes come from the test's own class path. */
    private object TestLoader : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(EngineSchedulerTest::class.java.classLoader)
    }

    /** As [TestLoader], except that dropping what it keeps of a class loader fails: a cleanup that throws. */
    private object FailingForget : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(EngineSchedulerTest::class.java.classLoader)

        override fun forget(classLoader: ClassLoader) = throw IllegalStateException("the cleanup failed")
    }

    /** As [TestLoader], after a conversion that runs until [release]: a large plugin's first load on iOS. */
    private class SlowConversion : PluginLoader {
        val converting = CountDownLatch(1)
        val release = CountDownLatch(1)
        val converted = CountDownLatch(1)
        val conversions = AtomicInteger()

        override fun convert(file: File) {
            conversions.incrementAndGet()
            converting.countDown()
            release.await()
            converted.countDown()
        }

        override fun prepare(file: File) = PreparedPlugin(EngineSchedulerTest::class.java.classLoader)
    }

    private fun cs3(className: String): File {
        val file = File.createTempFile("engine-scheduler", ".cs3").apply { deleteOnExit() }
        ZipOutputStream(file.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("manifest.json"))
            zip.write("""{"name":"Test","pluginClassName":"$className","version":1}""".toByteArray())
            zip.closeEntry()
        }
        return file
    }

    private fun params(vararg pairs: Pair<String, Any?>): JsonNode = Json.mapper.valueToTree(mapOf(*pairs))

    /** An engine with [SchedulerPlugin] loaded, and the plugin's file. */
    private suspend fun loaded(noLinksLimitMs: Long = Engine.NO_LINKS_LIMIT_MS): Pair<Engine, File> {
        val engine = Engine(TestLoader, { context }, "test", noLinksLimitMs = noLinksLimitMs)
        val file = cs3(SchedulerPlugin::class.java.name)
        engine.execute("loadPlugin", params("path" to file.path))
        return engine to file
    }

    /** Request [method] as the app does, with [id]: the whole answer. */
    private suspend fun Engine.ask(id: Any?, method: String, vararg params: Pair<String, Any?>): JsonNode =
        Json.mapper.readTree(respond(Json.mapper.writeValueAsString(mapOf("id" to id, "method" to method, "params" to mapOf(*params)))))

    @Suppress("UNCHECKED_CAST")
    private suspend fun Engine.answer(method: String, vararg pairs: Pair<String, Any?>) = execute(method, params(*pairs)) as Map<String, Any?>

    private fun sent(type: String): List<JsonNode> = synchronized(sent) { sent.filter { it["event"].asText() == type } }

    /** Whether anything [plugin] registered is still in CloudStream's lists. */
    private fun registered(plugin: BlockingLoadPlugin): Boolean =
        APIHolder.allProviders.withLock { APIHolder.allProviders.any { it === plugin.api } } ||
            extractorApis.withLock { extractorApis.any { it === plugin.extractor || it === plugin.lateExtractor } }

    @Test
    fun `cancel ends a call that waits, which still answers - cancelled`() = runBlocking {
        val (engine, file) = loaded()
        for (id in listOf<Any>(41, "a search")) {
            SchedulerApi.started = CompletableDeferred()
            SchedulerApi.ended = CompletableDeferred()
            val search = async(Dispatchers.Default) { engine.ask(id, "search", "provider" to "Test scheduler", "query" to "wait") }
            withTimeout(5_000) { SchedulerApi.started.await() }
            assertEquals(true, engine.ask(42, "cancel", "id" to id)["result"]["cancelled"].asBoolean())
            val answer = withTimeout(5_000) { search.await() }
            assertEquals(id.toString(), answer["id"].asText())
            assertEquals("Cancelled", answer["error"]["type"].asText())
            // The extension's code is cancelled too, not left running.
            withTimeout(5_000) { SchedulerApi.ended.await() }
            // It has answered: nothing left to cancel.
            assertEquals(false, engine.ask(43, "cancel", "id" to id)["result"]["cancelled"].asBoolean())
        }
        assertEquals(false, engine.ask(44, "cancel", "id" to 999)["result"]["cancelled"].asBoolean(), "an id it never saw")
        assertEquals(false, engine.ask(45, "cancel")["result"]["cancelled"].asBoolean(), "no id")
        engine.answer("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `a load the app cancels answers at once, and what it registered goes once it finishes`() = runBlocking {
        val engine = Engine(TestLoader, { context }, "test")
        val file = cs3(BlockingLoadPlugin::class.java.name)
        val gate = CountDownLatch(1)
        BlockingLoadPlugin.gate.set(gate)
        try {
            val load = async(Dispatchers.Default) { engine.ask(51, "loadPlugin", "path" to file.path) }
            assertTrue(BlockingLoadPlugin.loading.await(5, TimeUnit.SECONDS))
            assertEquals(true, engine.ask(52, "cancel", "id" to 51)["result"]["cancelled"].asBoolean())
            // Its load still blocks: the request doesn't wait for it.
            assertEquals("Cancelled", withTimeout(5_000) { load.await() }["error"]["type"].asText())
            val abandoned = BlockingLoadPlugin.instances.single()
            gate.countDown()
            // Once it finishes, what it registered goes, before it blocked and after.
            withTimeout(5_000) { while (abandoned !in BlockingLoadPlugin.unloaded || registered(abandoned)) delay(10) }
            assertEquals(0, engine.answer("hello")["plugins"])
        } finally {
            gate.countDown()
        }
        Unit
    }

    @Test
    fun `a load of the file after an abandoned one keeps what it registered when the abandoned one finishes`() = runBlocking {
        val engine = Engine(TestLoader, { context }, "test")
        val file = cs3(BlockingLoadPlugin::class.java.name)
        val gate = CountDownLatch(1)
        BlockingLoadPlugin.gate.set(gate)
        try {
            val first = async(Dispatchers.Default) { engine.ask(61, "loadPlugin", "path" to file.path) }
            assertTrue(BlockingLoadPlugin.loading.await(5, TimeUnit.SECONDS))
            assertEquals(true, engine.ask(62, "cancel", "id" to 61)["result"]["cancelled"].asBoolean())
            assertEquals("Cancelled", withTimeout(5_000) { first.await() }["error"]["type"].asText())
            // The next load doesn't wait for the abandoned one, which still blocks, and counts only what it registered.
            val second = engine.ask(63, "loadPlugin", "path" to file.path)["result"]
            assertEquals(1, second["providers"].size(), second.toString())
            assertEquals(1, second["extractors"].asInt(), second.toString())
            val (abandoned, current) = BlockingLoadPlugin.instances.toList()
            gate.countDown()
            // The abandoned load finishes: what it registered goes, before it blocked and after; the current load's stays.
            withTimeout(5_000) { while (abandoned !in BlockingLoadPlugin.unloaded || registered(abandoned)) delay(10) }
            assertTrue(APIHolder.allProviders.withLock { APIHolder.allProviders.any { it === current.api } })
            assertTrue(extractorApis.withLock { extractorApis.any { it === current.extractor } })
            assertSame(current, PluginManager.plugins[file.absolutePath])
            assertEquals(1, engine.answer("hello")["plugins"])
            engine.answer("unloadPlugin", "path" to file.path)
            assertFalse(registered(current))
        } finally {
            gate.countDown()
        }
        Unit
    }

    @Test
    fun `a late cleanup waits for a running load of another plugin, then removes its own registrations only`() = runBlocking {
        val engine = Engine(TestLoader, { context }, "test")
        val file = cs3(BlockingLoadPlugin::class.java.name)
        val otherFile = cs3(BlockingLoadPlugin::class.java.name)
        val abandonedGate = CountDownLatch(1)
        val otherGate = CountDownLatch(1)
        BlockingLoadPlugin.gate.set(abandonedGate)
        try {
            val first = async(Dispatchers.Default) { engine.ask(111, "loadPlugin", "path" to file.path) }
            assertTrue(BlockingLoadPlugin.loading.await(5, TimeUnit.SECONDS))
            assertEquals(true, engine.ask(112, "cancel", "id" to 111)["result"]["cancelled"].asBoolean())
            assertEquals("Cancelled", withTimeout(5_000) { first.await() }["error"]["type"].asText())
            // Another plugin's load, which blocks while it holds the load lock.
            BlockingLoadPlugin.loading = CountDownLatch(1)
            BlockingLoadPlugin.gate.set(otherGate)
            val running = async(Dispatchers.Default) { engine.ask(113, "loadPlugin", "path" to otherFile.path) }
            assertTrue(BlockingLoadPlugin.loading.await(5, TimeUnit.SECONDS))
            val (abandoned, other) = BlockingLoadPlugin.instances.toList()
            abandonedGate.countDown()
            // The abandoned load finishes: its plugin hears it's going, and its removals wait for the running load.
            withTimeout(5_000) { while (abandoned !in BlockingLoadPlugin.unloaded) delay(10) }
            delay(200)
            assertTrue(registered(abandoned), "its removals waited for the running load")
            otherGate.countDown()
            assertTrue(withTimeout(5_000) { running.await() }.has("result"))
            withTimeout(5_000) { while (registered(abandoned)) delay(10) }
            assertTrue(APIHolder.allProviders.withLock { APIHolder.allProviders.any { it === other.api } })
            assertTrue(extractorApis.withLock { extractorApis.any { it === other.extractor || it === other.lateExtractor } })
            assertSame(other, PluginManager.plugins[otherFile.absolutePath])
            assertEquals(1, engine.answer("hello")["plugins"])
            engine.answer("unloadPlugin", "path" to otherFile.path)
        } finally {
            abandonedGate.countDown()
            otherGate.countDown()
        }
        Unit
    }

    @Test
    fun `a late cleanup that fails is logged, and reaches no thread's uncaught handler`() = runBlocking {
        val engine = Engine(FailingForget, { context }, "test")
        val file = cs3(BlockingLoadPlugin::class.java.name)
        val gate = CountDownLatch(1)
        BlockingLoadPlugin.gate.set(gate)
        val uncaught = Collections.synchronizedList(mutableListOf<Throwable>())
        val logs = Collections.synchronizedList(mutableListOf<String>())
        val handler = Thread.getDefaultUncaughtExceptionHandler()
        val log = HostHooks.log
        // On Android this is the crash guard, which ends the app for an error that names no extension.
        Thread.setDefaultUncaughtExceptionHandler { _, error -> uncaught += error }
        HostHooks.log = { logs += it }
        try {
            val load = async(Dispatchers.Default) { engine.ask(121, "loadPlugin", "path" to file.path) }
            assertTrue(BlockingLoadPlugin.loading.await(5, TimeUnit.SECONDS))
            assertEquals(true, engine.ask(122, "cancel", "id" to 121)["result"]["cancelled"].asBoolean())
            assertEquals("Cancelled", withTimeout(5_000) { load.await() }["error"]["type"].asText())
            gate.countDown()
            withTimeout(5_000) {
                while (uncaught.isEmpty() && synchronized(logs) { logs.none { "the cleanup failed" in it } }) delay(10)
            }
            assertTrue(uncaught.isEmpty(), "it reached an uncaught handler: $uncaught")
            assertTrue(synchronized(logs) { logs.any { "the cleanup failed" in it } }, logs.toString())
        } finally {
            gate.countDown()
            Thread.setDefaultUncaughtExceptionHandler(handler)
            HostHooks.log = log
        }
        Unit
    }

    @Test
    fun `a first load the app cancels answers before its slow conversion ends, which runs on for the next load`() = runBlocking {
        val loader = SlowConversion()
        val engine = Engine(loader, { context }, "test")
        val file = cs3(SchedulerPlugin::class.java.name)
        try {
            val first = async(Dispatchers.Default) { engine.ask(71, "loadPlugin", "path" to file.path) }
            assertTrue(loader.converting.await(5, TimeUnit.SECONDS))
            // Another load of the file meanwhile (begun here, up to its first wait) waits for that conversion.
            val second = async(Dispatchers.Default, start = CoroutineStart.UNDISPATCHED) {
                engine.ask(73, "loadPlugin", "path" to file.path)
            }
            assertEquals(true, engine.ask(72, "cancel", "id" to 71)["result"]["cancelled"].asBoolean())
            assertEquals("Cancelled", withTimeout(5_000) { first.await() }["error"]["type"].asText())
            assertEquals(1L, loader.converted.count, "the conversion runs on")
            loader.release.countDown()
            assertTrue(loader.converted.await(5, TimeUnit.SECONDS))
            assertEquals("Test scheduler", withTimeout(5_000) { second.await() }["result"]["providers"][0]["name"].asText())
            assertEquals(1, loader.conversions.get(), "one conversion, for both loads")
            engine.answer("unloadPlugin", "path" to file.path)
        } finally {
            loader.release.countDown()
        }
        Unit
    }

    @Test
    fun `an out-of-memory error from plugin code that runs on after its call ended is heard all the same`() = runBlocking {
        val (engine, file) = loaded()
        try {
            // A search the app cancels while its code blocks its thread, which the cancel doesn't reach.
            val search = async(Dispatchers.Default) { engine.ask(81, "search", "provider" to "Test scheduler", "query" to "late") }
            assertTrue(SchedulerApi.lateBlocking.await(5, TimeUnit.SECONDS))
            assertEquals(true, engine.ask(82, "cancel", "id" to 81)["result"]["cancelled"].asBoolean())
            assertEquals("Cancelled", withTimeout(5_000) { search.await() }["error"]["type"].asText())
            assertTrue(sent("outOfMemory").isEmpty())
            SchedulerApi.lateRelease.countDown()
            withTimeout(5_000) { while (sent("outOfMemory").isEmpty()) delay(10) }
            val searched = sent("outOfMemory").single()
            assertEquals(file.absolutePath, searched["plugin"].asText())
            assertEquals("call", searched["where"].asText())
            // Links that time out while their code blocks: the same, once it ends.
            SchedulerApi.lateBlocking = CountDownLatch(1)
            SchedulerApi.lateRelease = CountDownLatch(1)
            val links = engine.answer("loadLinks", "provider" to "Test scheduler", "data" to "late", "timeoutMs" to 200)
            assertEquals(false, links["completed"])
            assertEquals(1, sent("outOfMemory").size)
            SchedulerApi.lateRelease.countDown()
            withTimeout(5_000) { while (sent("outOfMemory").size < 2) delay(10) }
            val linked = sent("outOfMemory").last()
            assertEquals(file.absolutePath, linked["plugin"].asText())
            assertEquals("call", linked["where"].asText())
            engine.answer("unloadPlugin", "path" to file.path)
        } finally {
            SchedulerApi.lateRelease.countDown()
        }
        Unit
    }

    @Test
    fun `reporting an out-of-memory error never fails, even when its extension can't be found`() = runBlocking {
        val (engine, file) = loaded()
        // Its stack can't be read: reported all the same, with no extension, and the reporter carries on.
        HostHooks.pluginFailed(UnreadableOutOfMemory(), false)
        val reported = sent("outOfMemory").single()
        assertTrue(reported["plugin"].isNull)
        assertEquals("thread", reported["where"].asText())
        engine.answer("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `an out-of-memory error in a call says so, and the app hears of it with the extension`() = runBlocking {
        val (engine, file) = loaded()
        val error = engine.ask(7, "search", "provider" to "Test scheduler", "query" to "oom")["error"]
        assertEquals("java.lang.OutOfMemoryError", error["type"].asText())
        assertEquals(true, error["outOfMemory"].asBoolean())
        assertEquals(Runtime.getRuntime().maxMemory() / MB, error["maxMemoryMb"].asLong())
        assertTrue(error["maxMemoryMb"].asLong() > 0)
        val reported = sent("outOfMemory").single()
        assertEquals(setOf("event", "plugin", "where", "maxMemoryMb", "usedMemoryMb"), reported.fieldNames().asSequence().toSet())
        assertEquals(file.absolutePath, reported["plugin"].asText())
        assertEquals("call", reported["where"].asText())
        assertEquals(Runtime.getRuntime().maxMemory() / MB, reported["maxMemoryMb"].asLong())
        assertTrue(reported["usedMemoryMb"].asLong() in 1..reported["maxMemoryMb"].asLong())
        // Any other error is as it was: no mark, and nothing to hear.
        val other = engine.ask(8, "search", "provider" to "nobody", "query" to "x")["error"]
        assertEquals("java.lang.IllegalArgumentException", other["type"].asText())
        assertFalse(other.has("outOfMemory"))
        assertEquals(1, sent("outOfMemory").size)
        engine.answer("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `an extension's thread that runs out of memory is reported, as is its code on the main thread`() = runBlocking {
        val before = Thread.getDefaultUncaughtExceptionHandler()
        // What the hosts' handlers do with an extension's thread that dies (Android's crash guard, the JVM engines').
        Thread.setDefaultUncaughtExceptionHandler { _, error -> HostHooks.pluginFailed(error, false) }
        try {
            val (engine, file) = loaded()
            engine.answer("search", "provider" to "Test scheduler", "query" to "thread")
            SchedulerApi.thread!!.join(5_000)
            val thread = sent("outOfMemory").single()
            assertEquals(file.absolutePath, thread["plugin"].asText())
            assertEquals("thread", thread["where"].asText())
            assertTrue(thread["maxMemoryMb"].asLong() > 0)
            // Its main-thread code, as the hosts' main loops report it; an error that isn't one goes unheard.
            HostHooks.pluginFailed(SchedulerApi.outOfMemory(), true)
            HostHooks.pluginFailed(IllegalStateException("not out of memory"), true)
            val main = sent("outOfMemory").drop(1).single()
            assertEquals(file.absolutePath, main["plugin"].asText())
            assertEquals("main", main["where"].asText())
            engine.answer("unloadPlugin", "path" to file.path)
        } finally {
            Thread.setDefaultUncaughtExceptionHandler(before)
        }
        Unit
    }

    @Test
    fun `links found before an error answer with the error's type`() = runBlocking {
        val (engine, file) = loaded()
        val broken = engine.answer("loadLinks", "provider" to "Test scheduler", "data" to "oom")
        assertEquals(1, (broken["links"] as List<*>).size)
        assertEquals(false, broken["completed"])
        assertEquals("Java heap space", broken["error"])
        assertEquals("java.lang.OutOfMemoryError", broken["errorType"])
        val whole = engine.answer("loadLinks", "provider" to "Test scheduler", "data" to "film")
        assertEquals(true, whole["completed"])
        assertNull(whole["error"])
        assertNull(whole["errorType"])
        engine.answer("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `a links call that has found some ends with its time, and one that has found none goes on until it has`() = runBlocking {
        val (engine, file) = loaded(noLinksLimitMs = 2_000)
        suspend fun links(data: String) =
            engine.answer("loadLinks", "provider" to "Test scheduler", "data" to data, "timeoutMs" to 150)
        val some = links("hangs")
        assertEquals(1, (some["links"] as List<*>).size)
        assertEquals(false, some["completed"])
        assertTrue(some["ms"] as Long in 150..1_500, "${some["ms"]}")
        val late = links("slow")
        assertEquals(1, (late["links"] as List<*>).size)
        assertEquals(true, late["completed"])
        val none = links("nothing")
        assertEquals(0, (none["links"] as List<*>).size)
        assertEquals(false, none["completed"])
        assertTrue(none["ms"] as Long in 2_000..3_500, "${none["ms"]}")
        // One that finds its first late, and goes on: what comes in the next 3 seconds comes along.
        val first = links("slow hangs")
        assertEquals(1, (first["links"] as List<*>).size)
        assertEquals(false, first["completed"])
        assertTrue(first["ms"] as Long in 3_400..6_000, "${first["ms"]}")
        engine.answer("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `an extension's own time that runs out inside a links call is its failure, and its links stay`() = runBlocking {
        val (engine, file) = loaded()
        val some = engine.answer("loadLinks", "provider" to "Test scheduler", "data" to "own time")
        assertEquals(1, (some["links"] as List<*>).size)
        assertEquals(false, some["completed"])
        assertTrue((some["errorType"] as String).endsWith("TimeoutCancellationException"), "${some["errorType"]}")
        engine.answer("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `an extension's own limit counts, within reason`() {
        assertEquals(20_000, CallLimits.own { 20_000 })
        assertEquals(5_000, CallLimits.own { 1 })
        assertEquals(90_000, CallLimits.own { 600_000 })
        assertNull(CallLimits.own { null })
        // Built against an older library, or failing: as one that names none.
        assertNull(CallLimits.own { throw NoSuchMethodError() })
    }

    @Test
    fun `hello and memory carry the heap's figures in whole megabytes, and gc answers them`() = runBlocking {
        val engine = Engine(TestLoader, { context }, "test")
        val hello = engine.answer("hello")
        assertEquals("0.4.0", hello["engine"])
        assertEquals(Runtime.getRuntime().maxMemory() / MB, hello["maxMemoryMb"])
        assertTrue((hello["usedMemoryMb"] as Long) in 1..(hello["maxMemoryMb"] as Long))
        for (method in listOf("memory", "gc")) {
            val memory = engine.answer(method)
            assertEquals(setOf("maxMemoryMb", "totalMemoryMb", "usedMemoryMb"), memory.keys, method)
            val max = memory["maxMemoryMb"] as Long
            val total = memory["totalMemoryMb"] as Long
            val used = memory["usedMemoryMb"] as Long
            assertEquals(Runtime.getRuntime().maxMemory() / MB, max, method)
            assertTrue(used in 1..total && total <= max, "$method: $memory")
        }
    }

    @Test
    fun `a request whose error can't be written still answers, with its id`() = runBlocking {
        val (engine, file) = loaded()
        val request = """{"id":7,"method":"search","params":{"provider":"Test scheduler","query":"unwritable"}}"""
        // The extension's error can't be written, so respond can't answer: as on a second out-of-memory error while
        // writing the first. The host answers in its place.
        val failure = assertFails { engine.respond(request) }
        val answer = Json.mapper.readTree(Engine.answerFailure(request, failure))
        assertEquals(7, answer["id"].asInt())
        assertEquals(failure.javaClass.name, answer["error"]["type"].asText())
        // Nor that one's, at worst: the answer is preformatted, and still carries the id (a string one, quoted).
        val preformatted = Json.mapper.readTree(Engine.answerFailure("""{"method":"search","id":"a\"b"}""", Unwritable()))
        assertEquals("a\"b", preformatted["id"].asText())
        assertEquals(Unwritable::class.java.name, preformatted["error"]["type"].asText())
        assertTrue(preformatted["error"]["message"].isTextual)
        assertFalse(preformatted["error"].has("outOfMemory"))
        val outOfMemory = Json.mapper.readTree(Engine.answerFailure(request, UnwritableOutOfMemory()))
        assertEquals(7, outOfMemory["id"].asInt())
        assertEquals(true, outOfMemory["error"]["outOfMemory"].asBoolean())
        assertEquals(Runtime.getRuntime().maxMemory() / MB, outOfMemory["error"]["maxMemoryMb"].asLong())
        // A request that isn't JSON has no id to carry.
        assertTrue(Json.mapper.readTree(Engine.answerFailure("not json", Unwritable()))["id"].isNull)
        engine.answer("unloadPlugin", "path" to file.path)
        Unit
    }

    @Test
    fun `a preformatted answer writes an id that isn't a finite number as null`() {
        val answer = Json.mapper.readTree(Engine.answerFailure("""{"id":1e400,"method":"hello"}""", Unwritable()))
        assertTrue(answer["id"].isNull)
        assertEquals(Unwritable::class.java.name, answer["error"]["type"].asText())
        // A finite one is kept.
        assertEquals(2.5, Json.mapper.readTree(Engine.answerFailure("""{"id":2.5}""", Unwritable()))["id"].asDouble())
    }

    private companion object {
        const val MB = 1024L * 1024
    }
}
