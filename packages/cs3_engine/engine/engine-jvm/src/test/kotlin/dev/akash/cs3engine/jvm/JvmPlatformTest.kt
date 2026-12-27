package dev.akash.cs3engine.jvm

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.host.RestartRequested
import dev.akash.cs3engine.stubs.Exits
import dev.akash.cs3engine.stubs.Platform
import java.io.File
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertSame
import kotlin.test.assertTrue

class JvmPlatformTest {
    private val plugin = File("/plugins/Test.cs3")
    /** The extension whose code is calling: the platform asks the engine; here, the test says. */
    private var calling: File? = plugin
    private val notices = mutableListOf<Triple<String, File?, Map<String, Any?>>>()
    private val restarts = mutableListOf<Throwable>()
    private val crashes = mutableListOf<Throwable>()
    private val failed = mutableListOf<Pair<Throwable, Boolean>>()
    private val context = Context()
    private val platform = JvmPlatform(pluginIn = { calling }, notice = { type, from, fields -> notices += Triple(type, from, fields) })

    @BeforeTest
    fun install() {
        Platform.install(platform)
        HostHooks.restartRequested = { restarts += it }
        HostHooks.pluginCrashed = { crashes += it }
        HostHooks.pluginFailed = { error, onMainThread -> failed += error to onMainThread }
    }

    @AfterTest
    fun uninstall() {
        Platform.install(null)
        HostHooks.restartRequested = {}
        HostHooks.pluginCrashed = {}
        HostHooks.pluginFailed = { _, _ -> }
    }

    private fun restartIntent() =
        Intent.makeRestartActivityTask(context.packageManager.getLaunchIntentForPackage(context.packageName)!!.component)

    @Test
    fun `an extension's restart is reported and stops its code, and the engine's own is let be`() {
        val error = assertFailsWith<RestartRequested> { context.startActivity(restartIntent()) }
        assertTrue(error.reported, "told before it's thrown: an extension catching Throwable can't hide it")
        assertEquals(listOf<Throwable>(error), restarts)
        calling = null
        context.startActivity(restartIntent())
        assertEquals(1, restarts.size)
    }

    @Test
    fun `links, shares, copies and toasts go to the app, with their extension`() {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com/help")))
        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_TEXT, "a token"), "Share"))
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("token", "abc"))
        Toast.makeText(context, "Saved", Toast.LENGTH_SHORT).show()
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=x")))
        assertEquals(
            listOf<Triple<String, File?, Map<String, Any?>>>(
                Triple("openUrl", plugin, mapOf<String, Any?>("url" to "https://example.com/help")),
                Triple("copy", plugin, mapOf<String, Any?>("text" to "a token")),
                Triple("copy", plugin, mapOf<String, Any?>("text" to "abc")),
                Triple("toast", plugin, mapOf<String, Any?>("text" to "Saved")),
            ),
            notices,
            "a store link, which nothing here opens, is only logged",
        )
    }

    @Test
    fun `an exit is a restart, and an extension's crash on the main thread ends its screen`() {
        assertFailsWith<RestartRequested> { Exits.exit(0) }
        assertEquals(1, restarts.size)
        val crash = IllegalStateException("boom")
        platform.uncaught(crash)
        assertEquals(listOf<Throwable>(crash), crashes)
        calling = null
        platform.uncaught(IllegalStateException("the engine's own"))
        assertEquals(1, crashes.size, "the engine's own failure is only logged")
        val later = RestartRequested()
        platform.uncaught(later)
        assertSame(later, restarts.last(), "a restart from a later task (an alert's button) is reported there")
    }

    @Test
    fun `an extension's crash on the main thread is reported as the main thread's`() {
        val crash = OutOfMemoryError("Java heap space")
        platform.uncaught(crash)
        assertEquals(listOf<Pair<Throwable, Boolean>>(crash to true), failed)
        assertEquals(listOf<Throwable>(crash), crashes, "its screen ends too")
        calling = null
        platform.uncaught(IllegalStateException("the engine's own"))
        assertEquals(1, failed.size, "the engine's own failure is only logged")
    }

    @Test
    fun `an extension's thread that dies is logged and reported, and any other is left to the JVM`() {
        val logs = mutableListOf<String>()
        val log = HostHooks.log
        HostHooks.log = { logs += it }
        try {
            val dead = OutOfMemoryError("Java heap space")
            assertTrue(platform.threadDied(Thread("its worker"), dead))
            assertEquals(listOf<Pair<Throwable, Boolean>>(dead to false), failed)
            assertTrue(logs.single().startsWith("Test.cs3 crashed on thread its worker"), logs.toString())
            val restart = RestartRequested()
            assertTrue(platform.threadDied(Thread("its worker"), restart), "a restart on its own thread reloads it")
            assertEquals(listOf<Throwable>(restart), restarts)
            calling = null
            assertFalse(platform.threadDied(Thread("the engine's"), IllegalStateException("the engine's own")))
            assertEquals(1, failed.size)
        } finally {
            HostHooks.log = log
        }
    }

    @Test
    fun `a report that fails is swallowed - the screen still ends, and the thread's death is still logged`() {
        // Not an out-of-memory error: one escaping the test would stop the whole run (JUnit treats it as unrecoverable).
        HostHooks.pluginFailed = { _, _ -> throw IllegalStateException("the report failed") }
        val logs = mutableListOf<String>()
        val log = HostHooks.log
        HostHooks.log = { logs += it }
        try {
            val crash = IllegalStateException("boom")
            platform.uncaught(crash)
            assertEquals(listOf<Throwable>(crash), crashes, "its screen ends")
            assertTrue(platform.threadDied(Thread("its worker"), IllegalStateException("its own")))
            assertEquals(2, logs.size, logs.toString())
        } finally {
            HostHooks.log = log
        }
    }
}
