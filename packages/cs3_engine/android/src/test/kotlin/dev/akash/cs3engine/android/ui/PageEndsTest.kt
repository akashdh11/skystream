package dev.akash.cs3engine.android.ui

import android.os.Looper
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import dev.akash.cs3engine.host.BrokerClock
import dev.akash.cs3engine.ui.ExtensionUi
import dev.akash.cs3engine.ui.UiSession
import kotlinx.coroutines.runBlocking
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.util.ReflectionHelpers
import java.io.File
import java.time.Duration
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** An extension's page and the end of the process that runs all pages, which a page can keep for good. */
@RunWith(RobolectricTestRunner::class)
class PageEndsTest {
    private val activity = Robolectric.buildActivity(ThemedActivity::class.java).setup().get()
    private val plugin = File("/plugins/Test.cs3")
    private val published = mutableListOf<List<Map<String, Any?>>>()
    private val ends = mutableListOf<String>()
    private val listener = object : UiSession.Listener {
        override fun published(session: UiSession, windows: List<Map<String, Any?>>) {
            published += windows
        }

        override fun ended(session: UiSession, reason: String) {
            ends += reason
        }
    }
    private val session = UiSession(1, plugin, listener)

    /** The pages that were to be watched, each with whether that is still wanted. */
    private val watched = mutableListOf<Pair<WebView, () -> Boolean>>()

    /** How many WebViews the app has, if Android says so. */
    private var there: Long? = 1L
    private val host = AndroidUiHost(
        WindowOwners(pluginIn = { plugin }, pluginOf = { null }, activity = { activity }),
        watch = { page, isWanted -> watched += page to isWanted },
        pagesThere = { there },
    )
    private val own = object : WebViewClient() {}
    private val page = WebView(activity).apply { webViewClient = own }
    private val column = LinearLayout(activity).apply {
        addView(TextView(activity).apply { text = "Sign in" })
        addView(page, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 900))
    }

    private val gone = object : RenderProcessGoneDetail() {
        override fun didCrash() = false
        override fun rendererPriorityAtExit() = 0
    }

    @Before
    fun hook() {
        // Each test has a window manager of its own, which the hook doesn't know.
        ReflectionHelpers.setField(WindowHook, "installed", false)
        assertTrue(WindowHook.install(host))
        ExtensionUi(host, { _, _ -> }, callClock = BrokerClock(), pageSortMs = 100)
    }

    private fun idle(ms: Long = 1000) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    private fun open() = runBlocking {
        host.open(session, plugin) { activity.windowManager.addView(column, WindowManager.LayoutParams()) }
        idle()
    }

    @Suppress("UNCHECKED_CAST")
    private fun pageNode(): Int {
        fun nodes(node: Map<String, Any?>): List<Map<String, Any?>> =
            listOf(node) + (node["children"] as List<Map<String, Any?>>? ?: emptyList()).flatMap(::nodes)
        return nodes(published.last().single()["root"] as Map<String, Any?>).single { it["kind"] == "page" }["id"] as Int
    }

    @Test
    fun `a page that stays as its window closes is watched, once`() {
        open()
        assertTrue(watched.isEmpty())
        runBlocking { host.close(session, force = true) }
        idle()
        val (left, isWanted) = watched.single()
        assertSame(page, left)
        assertTrue(isWanted())
    }

    @Test
    fun `a page a person sees is watched until something has come, and not while it works`() {
        open()
        val container = FrameLayout(activity)
        assertTrue(host.lendPage(session.id, pageNode(), container))
        val (lent, isWanted) = watched.single()
        assertSame(page, lent)
        assertTrue(isWanted())
        shadowOf(page).pushEntryToHistory("https://films.example/")
        assertFalse(isWanted())

        host.returnPage(container)
        assertTrue(host.lendPage(session.id, pageNode(), container))
        assertEquals(1, watched.size)
    }

    @Test
    fun `the process may not end while there is a page that nobody knows, or may be one`() {
        open()
        there = 2
        assertFalse(host.pagesMayEnd(emptyList()))
        assertSame(own, page.webViewClient)
        // The watch's own.
        assertTrue(host.pagesMayEnd(listOf(WebView(activity))))
        there = null
        assertFalse(host.pagesMayEnd(emptyList()))
    }

    @Test
    fun `as it ends the app stays, and the window of the page goes`() {
        open()
        assertTrue(host.pagesMayEnd(emptyList()))
        assertTrue(page.webViewClient.onRenderProcessGone(page, gone))
        idle()
        assertEquals(listOf("error"), ends)
        assertNull(column.parent)
        assertFalse(column.isAttachedToWindow)
        assertTrue(shadowOf(page).wasDestroyCalled())
    }

    @Test
    fun `a page that an extension put into the app's own window goes, and SkyStream's own there stays`() {
        val place = FrameLayout(activity)
        activity.addContentView(place, ViewGroup.LayoutParams(100, 100))
        val theirs = WebView(activity).apply { webViewClient = own }
        val ours = WebView(activity).apply { webViewClient = own }
        listOf(theirs, ours).forEach(place::addView)
        there = 2
        assertTrue(host.pagesMayEnd(listOf(ours)))
        assertSame(own, ours.webViewClient)
        assertTrue(theirs.webViewClient.onRenderProcessGone(theirs, gone))
        idle()
        assertNull(theirs.parent)
        assertTrue(shadowOf(theirs).wasDestroyCalled())
        assertSame(place, ours.parent)
    }

    @Test
    fun `a page left behind isn't looked for while a screen is open`() {
        open()
        runBlocking { host.close(session, force = true) }
        idle()
        val (_, isWanted) = watched.single()
        assertTrue(isWanted())
        val next = UiSession(2, plugin, listener)
        runBlocking { host.open(next, plugin) {} }
        assertFalse(isWanted())
        runBlocking { host.close(next, force = true) }
        idle()
        assertTrue(isWanted())
    }

    @Test
    fun `so does one that is kept for its extension's button`() {
        activity.windowManager.addView(column, WindowManager.LayoutParams())
        idle()
        assertTrue(column.isAttachedToWindow)
        assertTrue(host.pagesMayEnd(emptyList()))
        assertTrue(page.webViewClient.onRenderProcessGone(page, gone))
        idle()
        assertFalse(column.isAttachedToWindow)
    }
}
