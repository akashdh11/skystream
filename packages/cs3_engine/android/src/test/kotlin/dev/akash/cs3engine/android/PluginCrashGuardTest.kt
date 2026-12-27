package dev.akash.cs3engine.android

import android.os.Handler
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import com.fasterxml.jackson.databind.JsonNode
import dev.akash.cs3engine.Engine
import dev.akash.cs3engine.Json
import dev.akash.cs3engine.PluginLoader
import dev.akash.cs3engine.PreparedPlugin
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.host.RestartRequested
import dev.akash.testplugins.CrashingPlugin
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import java.io.File
import java.net.UnknownHostException
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertSame
import kotlin.test.assertTrue

// Robolectric: the engine a test makes is Android's own, with the library's Android classes.
@RunWith(RobolectricTestRunner::class)
class PluginCrashGuardTest {
    private val heard = mutableListOf<Throwable>()
    private val logged = mutableListOf<String>()
    private val failed = mutableListOf<Pair<Throwable, Boolean>>()

    init {
        HostHooks.restartRequested = { heard += it }
        HostHooks.log = { logged += it }
        HostHooks.pluginFailed = { error, onMainThread -> failed += error to onMainThread }
    }

    @After
    fun reset() {
        HostHooks.restartRequested = {}
        HostHooks.pluginCrashed = {}
        HostHooks.pluginFailed = { _, _ -> }
        HostHooks.event = {}
        HostHooks.log = { System.err.println("[cs3] $it") }
    }

    /** Plugin classes come from the test's own class path. */
    private object TestLoader : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(PluginCrashGuardTest::class.java.classLoader!!)
    }

    private fun cs3(className: String): File {
        val file = File.createTempFile("crash-guard", ".cs3").apply { deleteOnExit() }
        ZipOutputStream(file.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("manifest.json"))
            zip.write("""{"name":"Test","pluginClassName":"$className","version":1}""".toByteArray())
            zip.closeEntry()
        }
        return file
    }

    private fun params(vararg pairs: Pair<String, Any?>): JsonNode = Json.mapper.valueToTree(mapOf(*pairs))

    @Test
    fun `what is logged of a crash holds its places in the code and none of its messages`() {
        val key = "Zq7vYtPw"
        val cause = IllegalStateException("https://a.example/$key/x answered 403")
        val error = RuntimeException("token=$key", cause)
        val says = PluginCrashGuard.placesOf(error)
        assertFalse(says.contains(key), says)
        assertTrue(says.startsWith("java.lang.RuntimeException\n\tat ${error.stackTrace.first()}"), says)
        assertTrue(says.contains("\ncaused by java.lang.IllegalStateException\n\tat ${cause.stackTrace.first()}"), says)
        // Two errors that name each other as their cause end.
        val circle = RuntimeException("a")
        circle.initCause(RuntimeException("b", circle))
        assertTrue(PluginCrashGuard.placesOf(circle).isNotEmpty())
    }

    @Test
    fun `a restart reaching the main loop reloads the extension, wherever it came from`() {
        val restart = RestartRequested()
        assertTrue(PluginCrashGuard.handle(restart) { null })
        assertSame(restart, heard.single())
    }

    @Test
    fun `a restart its guard already reported reaches the main loop quietly`() {
        assertTrue(PluginCrashGuard.handle(RestartRequested().apply { reported = true }) { null })
        assertTrue(heard.isEmpty())
    }

    @Test
    fun `a plugin's crash is logged, survived and reported, and the app's own still crashes it`() {
        val crashes = mutableListOf<Throwable>()
        HostHooks.pluginCrashed = { crashes += it }
        val boom = IllegalStateException("boom")
        assertTrue(PluginCrashGuard.handle(boom) { "Test.cs3" })
        assertTrue(logged.single().startsWith("Test.cs3 crashed on the main thread"))
        assertSame(boom, crashes.single())
        assertEquals(listOf<Pair<Throwable, Boolean>>(boom to true), failed, "the main thread's, as the app hears it")
        assertFalse(PluginCrashGuard.handle(IllegalStateException("ours")) { null })
        assertEquals(0, heard.size)
        assertEquals(1, failed.size)
    }

    @Test
    fun `a plugin thread's error goes through the new hook to the app as an event, and not to the app's own handler`() {
        val sent = mutableListOf<String>()
        HostHooks.event = { sent += it }
        // The app's own handler, which would end the app.
        val reached = mutableListOf<Throwable>()
        val previous = Thread.UncaughtExceptionHandler { _, error -> reached += error }
        // As Cs3EnginePlugin makes it, which wires the hook to the app's events.
        val engine = Engine(TestLoader, { ApplicationProvider.getApplicationContext() }, "android")
        val file = cs3(CrashingPlugin::class.java.name)
        // Left loaded: its class loader is the test's own, which an unload would close.
        runBlocking { engine.execute("loadPlugin", params("path" to file.path)) }
        val main = Looper.getMainLooper().thread
        PluginCrashGuard.uncaught(Thread("its worker"), CrashingPlugin.outOfMemory(), main, engine::pluginIn, previous)
        assertTrue(reached.isEmpty())
        val event = Json.mapper.readTree(sent.single())
        assertEquals("outOfMemory", event["event"].asText())
        assertEquals(file.absolutePath, event["plugin"].asText())
        assertEquals("thread", event["where"].asText())
        assertTrue(event["maxMemoryMb"].asLong() > 0)
        assertTrue(logged.any { it.startsWith("${file.name} crashed on thread its worker") }, logged.toString())
        // The app's own thread's error, and any on the main thread outside the guard's loop, still go to its handler: the app crashes.
        val ours = IllegalStateException("ours")
        PluginCrashGuard.uncaught(Thread("the app's"), ours, main, { null }, previous)
        val onMain = CrashingPlugin.outOfMemory()
        PluginCrashGuard.uncaught(main, onMain, main, engine::pluginIn, previous)
        assertEquals(listOf<Throwable>(ours, onMain), reached)
        assertEquals(1, sent.size)
    }

    @Test
    fun `an extension's coroutine that fails on the main thread doesn't take the app down, and the app's own does`() {
        val main = Looper.getMainLooper().thread
        val crashes = mutableListOf<Throwable>()
        HostHooks.pluginCrashed = { crashes += it }
        val reached = mutableListOf<Throwable>()
        val before = Thread.getDefaultUncaughtExceptionHandler()
        val boom = IllegalStateException("boom")
        val ours = IllegalStateException("ours")
        val pluginIn = { error: Throwable -> "Test.cs3".takeIf { error === boom } }
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            PluginCrashGuard.uncaught(thread, error, main, pluginIn, { _, it -> reached += it }, loopsOn = true)
        }
        try {
            var goesOn = false
            MainScope().launch { throw boom }
            Handler(Looper.getMainLooper()).post { goesOn = true }
            shadowOf(Looper.getMainLooper()).idle()
            assertTrue(goesOn, "the loop it failed in went on")
            assertTrue(reached.isEmpty())
            assertSame(boom, crashes.single(), "its open screen ends")
            assertEquals(listOf<Pair<Throwable, Boolean>>(boom to true), failed)
            MainScope().launch { throw ours }
            shadowOf(Looper.getMainLooper()).idle()
            assertSame(ours, reached.single())

            // Without a network: the stack is the network library's alone. As the same error it ends a thread of the app's.
            val lost = UnknownHostException("films.example").apply { stackTrace = emptyArray() }
            MainScope().launch { throw lost }
            shadowOf(Looper.getMainLooper()).idle()
            assertSame(ours, reached.single())
            assertTrue(logged.last().startsWith("a request failed"), logged.last())
            assertFalse(logged.last().contains("films.example"))
            val ending = UnknownHostException()
            PluginCrashGuard.uncaught(Thread("the app's"), ending, main, pluginIn, { _, it -> reached += it }, loopsOn = true)
            assertEquals(listOf<Throwable>(ours, ending), reached)
        } finally {
            Thread.setDefaultUncaughtExceptionHandler(before)
        }
    }
}
