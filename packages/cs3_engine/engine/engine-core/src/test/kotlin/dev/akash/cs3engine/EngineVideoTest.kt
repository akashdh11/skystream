package dev.akash.cs3engine

import android.content.Context
import com.fasterxml.jackson.databind.JsonNode
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.video.VideoEndpoint
import dev.akash.cs3engine.video.VideoInterceptors
import dev.akash.testplugins.InterceptorApi
import dev.akash.testplugins.InterceptorPlugin
import dev.akash.testplugins.OtherInterceptorPlugin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import okhttp3.Interceptor
import java.io.File
import java.util.Collections
import java.util.concurrent.TimeUnit
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertContains
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** The handles `loadLinks` puts into its links for the interceptors their providers give ([VideoInterceptors]). */
class EngineVideoTest {
    private val events = HostHooks.event
    private val log = HostHooks.log
    private val sent = Collections.synchronizedList(mutableListOf<JsonNode>())
    private val logged = Collections.synchronizedList(mutableListOf<String>())

    /** What each test's engine loaded: providers are the process's, so they go with the test. */
    private val loaded = mutableListOf<Pair<Engine, File>>()

    @BeforeTest
    fun listen() {
        HostHooks.event = { sent.add(Json.mapper.readTree(it)) }
        HostHooks.log = { logged.add(it) }
        InterceptorPlugin.loaded.clear()
        VideoInterceptors.clear()
    }

    @AfterTest
    fun restore() {
        InterceptorPlugin.loaded.forEach { it.release.countDown() }
        runBlocking { for ((engine, file) in loaded) engine.ask("unloadPlugin", "path" to file.path) }
        VideoInterceptors.clear()
        HostHooks.event = events
        HostHooks.log = log
    }

    /** Plugin classes come from the test's own class path. */
    private object TestLoader : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(EngineVideoTest::class.java.classLoader)
    }

    private fun cs3(className: String): File {
        val file = File.createTempFile("engine-video", ".cs3").apply { deleteOnExit() }
        ZipOutputStream(file.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("manifest.json"))
            zip.write("""{"name":"Test","pluginClassName":"$className","version":1}""".toByteArray())
            zip.closeEntry()
        }
        return file
    }

    /** Request [method] as the app does: all of its answer. */
    private suspend fun Engine.answer(method: String, vararg params: Pair<String, Any?>): JsonNode {
        val request = mapOf("id" to 1, "method" to method, "params" to mapOf(*params))
        return Json.mapper.readTree(respond(Json.mapper.writeValueAsString(request)))
    }

    /** Its result. */
    private suspend fun Engine.ask(method: String, vararg params: Pair<String, Any?>): JsonNode {
        val answer = answer(method, *params)
        return assertNotNull(answer["result"], "$answer")
    }

    /** Loads a file of its own with [plugin] in it. */
    private suspend fun Engine.load(plugin: Class<*> = InterceptorPlugin::class.java): File {
        val file = cs3(plugin.name)
        ask("loadPlugin", "path" to file.path)
        loaded += this to file
        return file
    }

    /** The links [file]'s provider gives for [words] ([InterceptorApi]), as the app reads them. */
    private suspend fun Engine.links(file: File, words: String): List<JsonNode> {
        val answer = ask("loadLinks", "provider" to "Test interceptors", "plugin" to file.path, "data" to words)
        assertEquals(words.split(' '), answer["links"].map { it["name"].asText() }, "all of them, in their order")
        assertEquals(true, answer["completed"].asBoolean())
        return answer["links"].toList()
    }

    private fun handles(links: List<JsonNode>): List<String?> = links.map { it["interceptor"]?.asText() }

    /** The only link's handle. */
    private fun handle(links: List<JsonNode>): String = assertNotNull(handles(links).single(), "no handle in ${links.single()}")

    /** The number the next handle gets: two of these tell whether one was given in between. */
    private fun number(): Long {
        val handle = VideoInterceptors.register(Interceptor { it.proceed(it.request()) }, null)
        return handle.substringAfterLast('.').toLong()
    }

    /** What the engine logged about interceptors. */
    private fun why(): List<String> = synchronized(logged) { logged.filter { "interceptor" in it } }

    @Test
    fun `a provider's own link has a handle, and every other link arrives without one`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val links = engine.links(file, "own none throws elsewhere magnet plain")
        assertEquals(listOf(true, false, false, false, false, true), links.map { it.has("interceptor") })
        val (own, plain) = handles(links).filterNotNull()
        assertTrue(own != plain)
        for (handle in listOf(own, plain)) {
            assertSame(InterceptorPlugin.loaded.single().interceptor, VideoInterceptors.interceptorFor(handle))
            assertEquals(file, VideoInterceptors.pluginOf(handle))
        }
        // The rest of the link is as it was.
        assertEquals(
            listOf("Test interceptors", "https://skystream.invalid/own.m3u8", "M3U8"),
            listOf("source", "url", "type").map { links[0][it].asText() },
        )
        // Why one went without is the error's type: not its text, which holds the address, and no handle.
        assertContains(why().single(), "java.lang.IllegalStateException")
        for (secret in listOf("skystream", "nothing for", "cs3:")) assertFalse(secret in why().single(), why().single())
    }

    @Test
    fun `a header its provider sets on a link when it is asked goes along, with an interceptor and without`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val links = engine.links(file, "marks marksnone own")
        assertEquals(listOf(true, false, true), links.map { it.has("interceptor") })
        assertEquals(listOf("yes", "yes", null), links.map { it["headers"]["X-Asked"]?.asText() })
    }

    @Test
    fun `links that came before their call hung or failed have their handles too`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        for ((end, error) in listOf("stalls" to null, "fails" to "java.lang.IllegalStateException")) {
            val params = arrayOf("provider" to "Test interceptors", "plugin" to file.path, "data" to "own $end", "timeoutMs" to 1_000)
            val answer = engine.ask("loadLinks", *params)
            assertEquals(false to error, answer["completed"].asBoolean() to answer["errorType"].textValue())
            val handle = handle(answer["links"].toList())
            assertSame(InterceptorPlugin.loaded.single().interceptor, VideoInterceptors.interceptorFor(handle), end)
        }
    }

    @Test
    fun `a call cancelled while an interceptor is asked for ends at once, and no later link is asked about`() = runBlocking {
        // So long a limit that only the cancel can end it.
        val engine = Engine(TestLoader, { Context() }, "test", interceptorLimitMs = 60_000)
        val file = engine.load()
        val api = InterceptorPlugin.loaded.single()
        val call = async(Dispatchers.Default) {
            engine.answer("loadLinks", "provider" to "Test interceptors", "plugin" to file.path, "data" to "hangs own")
        }
        try {
            assertTrue(api.hanging.await(5, TimeUnit.SECONDS))
            engine.respond("""{"id": 2, "method": "cancel", "params": {"id": 1}}""")
            assertEquals("Cancelled", withTimeout(10_000) { call.await() }["error"]["type"].asText())
            assertEquals(1L, api.release.count, "it still hangs")
        } finally {
            api.release.countDown()
        }
        assertTrue(api.answered.await(5, TimeUnit.SECONDS))
        delay(200)
        assertEquals(listOf("hangs"), api.asked.toList())
    }

    @Test
    fun `a provider that never answers costs the limit once, and later answers count for nothing`() = runBlocking {
        assertEquals(3_000L, Engine.INTERCEPTOR_LIMIT_MS)
        // Long enough for the first link on a loaded machine, too.
        val engine = Engine(TestLoader, { Context() }, "test", interceptorLimitMs = 2_000)
        val file = engine.load()
        val links = engine.links(file, "own hangs hangs own")
        val api = InterceptorPlugin.loaded.single()
        assertEquals(1L, api.release.count, "it still hangs: the engine gave up on it")
        assertEquals(listOf(true, false, false, false), links.map { it.has("interceptor") })
        assertEquals(listOf("own", "hangs"), api.asked.toList(), "asked once for all that hang")
        assertContains(why().single(), "java.util.concurrent.TimeoutException")

        val before = number()
        api.release.countDown()
        assertTrue(api.answered.await(5, TimeUnit.SECONDS))
        delay(200)
        assertEquals(before + 1, number(), "no handle for the late answer")
        assertEquals(listOf("own", "hangs"), api.asked.toList(), "and no link asked about after it")
    }

    @Test
    fun `of two extensions with a provider of one name, each link has its own one's interceptor`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val files = List(2) { engine.load() }
        val handles = files.map { file -> handle(engine.links(file, "own")) }
        for ((i, handle) in handles.withIndex()) {
            assertSame(InterceptorPlugin.loaded[i].interceptor, VideoInterceptors.interceptorFor(handle))
            assertEquals(files[i], VideoInterceptors.pluginOf(handle))
        }
    }

    @Test
    fun `a link that names another extension's provider has that one's interceptor, and is that extension's`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val other = engine.load(OtherInterceptorPlugin::class.java)
        val handle = handle(engine.links(file, "other"))
        assertSame(OtherInterceptorPlugin.loaded!!.interceptor, VideoInterceptors.interceptorFor(handle))
        assertEquals(other, VideoInterceptors.pluginOf(handle))
    }

    @Test
    fun `unloading an extension drops its handles, and no other's`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val files = List(2) { engine.load() }
        val handles = files.map { file -> handle(engine.links(file, "own")) }
        engine.ask("unloadPlugin", "path" to files[0].path)
        assertEquals(listOf(false, true), handles.map(VideoInterceptors::knows))
    }

    @Test
    fun `an extension unloaded while it is asked gets no handle`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val api = InterceptorPlugin.loaded.single()
        val before = number()
        val links = async(Dispatchers.Default) { engine.links(file, "hangs") }
        assertTrue(api.hanging.await(5, TimeUnit.SECONDS))
        engine.ask("unloadPlugin", "path" to file.path)
        api.release.countDown()
        assertEquals(listOf(null), handles(links.await()))
        assertEquals(before + 1, number(), "nothing would forget that handle any more")
        assertContains(why().single(), "java.lang.IllegalStateException", message = "it doesn't go without in silence")
    }

    @Test
    fun `of a long answer only as many links are asked about as the app takes`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val handles = handles(engine.links(file, List(210) { "own" }.joinToString(" ")))
        assertEquals(List(200) { true } + List(10) { false }, handles.map { it != null })
        assertEquals(200, InterceptorPlugin.loaded.single().asked.size)
        assertTrue(handles.filterNotNull().all(VideoInterceptors::knows))
    }

    @Test
    fun `a stream that asks for nothing keeps its handle through five long answers`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val playing = handle(engine.links(file, "own"))
        repeat(5) {
            assertEquals(200, handles(engine.links(file, List(200) { "own" }.joinToString(" "))).filterNotNull().size)
        }
        assertSame(InterceptorPlugin.loaded.single().interceptor, VideoInterceptors.interceptorFor(playing))
    }

    @Test
    fun `video names the extension a handle belongs to, and starts nothing by itself`() = runBlocking {
        val before = VideoEndpoint.current
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val handle = handle(engine.links(file, "own"))
        val expected = Json.mapper.valueToTree<JsonNode>(mapOf("plugin" to file.path))
        assertEquals(expected, engine.ask("video", "handle" to handle))
        assertEquals(expected, engine.ask("video", "handle" to handle, "endpoint" to false))
        assertSame(before, VideoEndpoint.current)
    }

    @Test
    fun `video with endpoint starts the endpoint too, and tells where it is`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val handle = handle(engine.links(file, "own"))
        val answer = engine.ask("video", "handle" to handle, "endpoint" to true)
        val endpoint = assertNotNull(VideoEndpoint.current)
        assertEquals(
            Json.mapper.readTree("""{"plugin": "${file.path}", "port": ${endpoint.port}, "token": "${endpoint.token}"}"""),
            Json.mapper.readTree("$answer"),
        )
        assertTrue(endpoint.answers())
        assertEquals(answer, engine.ask("video", "handle" to handle, "endpoint" to true), "it goes on running")
        endpoint.close()
        val other = engine.ask("video", "handle" to handle, "endpoint" to true)
        assertFalse(answer["token"] == other["token"], "another took its place")
        VideoEndpoint.current!!.close()
    }

    @Test
    fun `video about a handle nobody knows is an error, and starts nothing`() = runBlocking {
        val before = VideoEndpoint.current
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        val handle = handle(engine.links(file, "own"))
        engine.ask("unloadPlugin", "path" to file.path)
        for ((unknown, message) in listOf(
            handle to "unknown video handle", "cs3:00000000.1" to "unknown video handle", "" to "unknown video handle",
            null to "missing string param 'handle'",
        )) {
            val error = assertNotNull(engine.answer("video", "handle" to unknown, "endpoint" to true)["error"], "$unknown")
            assertEquals("java.lang.IllegalArgumentException: $message", "${error["type"].asText()}: ${error["message"].asText()}")
        }
        assertSame(before, VideoEndpoint.current)
    }

    @Test
    fun `a provider that runs out of memory when it is asked is heard, as in any call`() = runBlocking {
        val engine = Engine(TestLoader, { Context() }, "test")
        val file = engine.load()
        assertEquals(listOf(false, true), engine.links(file, "oom own").map { it.has("interceptor") })
        val event = synchronized(sent) { sent.single { it["event"].asText() == "outOfMemory" } }
        assertEquals(file.path to "call", event["plugin"].asText() to event["where"].asText())
        assertContains(why().single(), "java.lang.OutOfMemoryError")
    }
}
