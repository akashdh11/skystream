package dev.akash.cs3engine.android.ui

import android.content.Context
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.JsPromptResult
import android.webkit.JsResult
import android.webkit.WebView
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
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implements
import org.robolectric.util.ReflectionHelpers
import java.io.File
import java.lang.reflect.Proxy
import java.time.Duration
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Android's own answer to a page: Robolectric's stand-in for it tells the page nothing of a no. */
@Implements(JsResult::class)
class RealJsResult

/**
 * What an extension's page asks by `alert` and its like when the page's client leaves it to Android: Android's own dialog,
 * shown by its own code here (`JsDialogHelper`), through the hook that sees every window.
 */
@RunWith(RobolectricTestRunner::class)
@Config(shadows = [RealJsResult::class])
class PageDialogTest {
    private val activity = Robolectric.buildActivity(ThemedActivity::class.java).setup().get()
    private val plugin = File("/plugins/Test.cs3")

    /** Another extension, and whose code is on the stack now. */
    private val games = File("/plugins/Games.cs3")
    private var running = plugin
    private val published = mutableListOf<List<Map<String, Any?>>>()
    private val ended = mutableListOf<String>()
    private val listener = object : UiSession.Listener {
        override fun published(session: UiSession, windows: List<Map<String, Any?>>) {
            published += windows
        }

        override fun ended(session: UiSession, reason: String) {
            ended += reason
        }
    }
    private val session = UiSession(1, plugin, listener)

    /** The extension's code is on the stack of every window but Android's own for a page. */
    private val host = AndroidUiHost(
        WindowOwners(
            pluginIn = { stack -> running.takeIf { stack.stackTrace.none { it.className == HELPER } } },
            pluginOf = { null },
            activity = { activity },
        ),
        pagesThere = { 1L },
    )
    private val page = WebView(activity)
    private val column = LinearLayout(activity).apply {
        addView(TextView(activity).apply { text = "Sign in" })
        addView(page, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 900))
    }

    /** What the page was answered, in order, and with which words. */
    private val answers = mutableListOf<Boolean>()
    private val words = mutableListOf<String?>()

    @Before
    fun hook() {
        // Each test has a window manager of its own, which the hook doesn't know.
        ReflectionHelpers.setField(WindowHook, "installed", false)
        assertTrue(WindowHook.install(host))
        // The engine's pop-up rules, there for as long as the engine runs.
        ExtensionUi(host, { _, _ -> }, callClock = BrokerClock(), pageSortMs = 100)
    }

    private fun idle(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    /** The page asks [text], by `alert` or as [type], and [then] goes on once it's answered, as its script does. */
    private fun alert(text: String, site: String = "https://films.example/", type: Int = ALERT, then: () -> Unit = {}) {
        val receiver = Class.forName("android.webkit.JsResult\$ResultReceiver")
        var isAnswered = false
        val heard = Proxy.newProxyInstance(receiver.classLoader, arrayOf(receiver)) { _, _, args ->
            // The page hears its first answer alone.
            if (isAnswered) return@newProxyInstance null
            isAnswered = true
            val result = args[0] as JsResult
            answers += JsResult::class.java.getMethod("getResult").invoke(result) as Boolean
            words += JsPromptResult::class.java.getMethod("getStringResult").invoke(result) as String?
            then()
        }
        val result = JsPromptResult::class.java.getConstructor(receiver).newInstance(heard)
        val helper = Class.forName(HELPER)
        helper.getConstructor(JsPromptResult::class.java, Int::class.java, String::class.java, String::class.java, String::class.java)
            .newInstance(result, type, "", text, site)
            .let { helper.getMethod("showDialog", Context::class.java).invoke(it, activity) }
    }

    /** `while (true) alert(text)`: each answer brings the next, a moment later. */
    private fun alertForEver(text: String) {
        alert(text) { android.os.Handler(Looper.getMainLooper()).post { alertForEver(text) } }
    }

    /** The windows Android has, but for the activity's own. */
    private fun windows(): List<View> {
        val global = Class.forName("android.view.WindowManagerGlobal")
        val views = global.getDeclaredField("mViews").apply { isAccessible = true }
        @Suppress("UNCHECKED_CAST")
        return (views.get(global.getMethod("getInstance").invoke(null)) as List<View>).filter { it !== activity.window.decorView }
    }

    private fun isHidden(root: View) = Hiding.isHidden(root.layoutParams as WindowManager.LayoutParams)

    @Suppress("UNCHECKED_CAST")
    private fun nodes(node: Map<String, Any?>): List<Map<String, Any?>> =
        listOf(node) + (node["children"] as List<Map<String, Any?>>? ?: emptyList()).flatMap(::nodes)

    @Suppress("UNCHECKED_CAST")
    private fun nodesOf(window: Int) = nodes(published.last()[window]["root"] as Map<String, Any?>)

    /** The pages that extensions hold. The app remembers them weakly: one that nobody holds can't ask any more. */
    private val held = mutableListOf<WebView>()

    /** A page of [owner]'s that was shown at [address] in a screen of its own, which was closed; the extension holds it. */
    private suspend fun left(owner: File, address: String?): WebView {
        val page = WebView(activity).also { held += it }
        val window = LinearLayout(activity).apply { addView(page) }
        running = owner
        host.open(UiSession(2, owner, listener), owner) {}
        activity.windowManager.addView(window, WindowManager.LayoutParams())
        idle(100)
        activity.windowManager.removeViewImmediate(window)
        idle(1000)
        running = plugin
        assertEquals(listOf("closed"), ended)
        ended.clear()
        if (address != null) page.loadUrl(address)
        return page
    }

    /** Opens the screen with the page in it, lent to the sheet as the app does. */
    private suspend fun open() {
        host.open(session, plugin) {}
        activity.windowManager.addView(column, WindowManager.LayoutParams())
        idle(100)
        val node = nodesOf(0).single { it["kind"] == "page" }["id"] as Int
        assertTrue(host.lendPage(1, node, FrameLayout(activity)))
        idle(100)
    }

    @Test
    fun `it is a window of the page's screen, hidden and read, and its button answers the page`() = runBlocking {
        open()
        alert("Wrong password")
        idle(100)
        assertTrue(windows().all(::isHidden), "nothing over the app")
        assertEquals(2, published.last().size)
        assertTrue(nodesOf(1).any { it["text"] == "Wrong password" })
        assertFalse(host.pagesMayEnd(emptyList()), "all pages wait for the person")
        val ok = nodesOf(1).single { it["kind"] == "button" }["id"] as Int
        host.act(session, ok, "click", null)
        idle(1000)
        assertEquals(listOf(true), answers)
        assertEquals(1, published.last().size, "back to the page")
        assertTrue(ended.isEmpty())
    }

    @Test
    fun `what a person types is the page's answer`() = runBlocking {
        open()
        alert("Which name?", type = PROMPT)
        idle(100)
        host.act(session, nodesOf(1).single { it["kind"] == "field" }["id"] as Int, "text", "Nimbus")
        val ok = nodesOf(1).first { it["kind"] == "button" && it["text"].toString().equals("OK", ignoreCase = true) }
        host.act(session, ok["id"] as Int, "click", null)
        idle(1000)
        assertEquals(listOf(true), answers)
        assertEquals(listOf<String?>("Nimbus"), words)
        assertEquals(1, published.last().size)
    }

    @Test
    fun `a page that its extension took out of the window asks in its screen while the sheet shows it`() = runBlocking {
        page.loadUrl("https://films.example/sign-in")
        open()
        // Where the sheet has it, in the activity's own window.
        val sheet = FrameLayout(activity)
        activity.addContentView(sheet, ViewGroup.LayoutParams(100, 100))
        host.lendPage(1, nodesOf(0).single { it["kind"] == "page" }["id"] as Int, sheet)
        column.removeViewAt(1)
        idle(100)
        assertTrue(page.parent === sheet)
        alert("Wrong password")
        idle(100)
        assertEquals(2, published.last().size)
        assertTrue(windows().all(::isHidden))
    }

    @Test
    fun `Back answers it no, and the page's screen stays`() = runBlocking {
        open()
        alert("Wrong password")
        idle(100)
        host.act(session, nodesOf(1).first()["id"] as Int, "close", null)
        idle(1000)
        assertEquals(listOf(false), answers)
        assertEquals(1, published.last().size)
        assertTrue(ended.isEmpty())
    }

    @Test
    fun `a page that asks without end keeps nobody - its screen closes, and nothing is shown after it`() = runBlocking {
        open()
        alertForEver("Again")
        idle(100)
        assertEquals(2, published.last().size)
        host.close(session, force = false)
        repeat(20) {
            idle(50)
            assertTrue(windows().all(::isHidden), "nothing over the app")
        }
        assertEquals(listOf("closed"), ended)
        assertFalse(answers.any { it }, "never a yes that nobody gave")
        val answered = answers.size
        assertTrue(answered in 2..30, "$answered: a loop gets its answers more slowly")
        idle(5000)
        assertTrue(answers.size - answered in 3..7, "${answers.size - answered}: each is answered, and no other page waits for good")
        assertTrue(windows().size <= 1 && windows().all(::isHidden))
    }

    @Test
    fun `with another extension's page about, the site in Android's title says whose it is, and a doubt is a no`() = runBlocking {
        val left = left(games, "https://games.example/play")
        page.loadUrl("https://films.example/sign-in")
        open()
        alert("Wrong password")
        idle(100)
        assertEquals(2, published.last().size, "the open page's own site")
        host.act(session, nodesOf(1).first()["id"] as Int, "close", null)
        idle(1000)
        alert("From https://films.example: your password?", site = "https://games.example/play")
        idle(1000)
        assertEquals(1, published.last().size, "the site is the other's, whatever it writes")
        for (address in listOf("https://films.example.games.example/", "games:https://films.example/")) {
            alert("Your password?", site = address)
            idle(1000)
            assertEquals(1, published.last().size, "a site that only looks like it: $address")
        }
        left.loadUrl("https://films.example/other")
        alert("Which of the two?")
        idle(1000)
        assertEquals(1, published.last().size, "both are at that site")
        assertEquals(List(5) { false }, answers)
    }

    @Test
    fun `an open page that its extension wrote itself, at no site, still asks`() = runBlocking {
        page.loadData("<p>Which server?</p>", "text/html", null)
        open()
        alert("Which server?", site = "data:text/html,")
        idle(100)
        assertTrue(nodesOf(1).any { it["text"] == "Which server?" })
    }

    @Test
    fun `an extension's page opened a second time asks as the first did, at a site and at none`() = runBlocking {
        for (address in listOf("https://films.example/sign-in", null)) {
            left(plugin, address)
        }
        page.loadUrl("https://films.example/sign-in")
        open()
        for (site in listOf("https://films.example/sign-in", "data:text/html,")) {
            alert("Wrong password", site = site)
            idle(100)
            assertEquals(2, published.last().size, site)
            host.act(session, nodesOf(1).single { it["kind"] == "button" }["id"] as Int, "click", null)
            idle(1000)
        }
        assertEquals(listOf(true, true), answers)
    }

    @Test
    fun `at no site, with another extension's page about, nobody can say who asks, and the answer is no`() = runBlocking {
        left(games, "https://games.example/play")
        open()
        alert("Your password?", site = "data:text/html,")
        idle(1000)
        assertEquals(1, published.last().size)
        assertEquals(listOf(false), answers)
    }

    @Test
    fun `what one of SkyStream's own pages asks shows as Android draws it`() = runBlocking {
        val own = WebView(activity).apply { loadUrl("https://accounts.example/") }
        activity.addContentView(FrameLayout(activity).apply { addView(own) }, ViewGroup.LayoutParams(100, 100))
        left(games, "https://games.example/play")
        alert("Leave without saving?", site = "https://accounts.example/")
        idle(1000)
        assertEquals(1, windows().size)
        assertFalse(isHidden(windows().single()))
        assertTrue(answers.isEmpty(), "a person answers it")
        assertFalse(host.pagesMayEnd(emptyList()), "all pages wait for the person")
        Dialogs.of(windows().single())!!.cancel()
        idle(100)
        assertTrue(host.pagesMayEnd(emptyList()))

        // Not so a page of an extension's while one of ours is about, at its own site or at none, where it could pass for
        // ours; nor the one in an open screen, at the same site too.
        for (site in listOf("https://games.example/play", "data:text/html,")) {
            alert("Your password?", site = site)
            assertTrue(windows().all(::isHidden), site)
            idle(1000)
            assertTrue(windows().isEmpty(), site)
        }
        page.loadUrl("https://accounts.example/films")
        open()
        alert("Wrong password", site = "https://accounts.example/")
        idle(100)
        assertEquals(2, published.last().size)
        assertTrue(windows().all(::isHidden))
    }

    @Test
    fun `with an extension's screen open, one of SkyStream's own pages at another site still asks for itself`() = runBlocking {
        val own = WebView(activity).apply { loadUrl("https://accounts.example/") }
        activity.addContentView(FrameLayout(activity).apply { addView(own) }, ViewGroup.LayoutParams(100, 100))
        page.loadUrl("https://films.example/sign-in")
        open()
        alert("Leave without saving?", site = "https://accounts.example/")
        idle(1000)
        assertEquals(1, published.last().size)
        assertEquals(1, windows().count { !isHidden(it) })
        assertTrue(answers.isEmpty(), "a person answers it")
    }

    @Test
    fun `what names no site never passes for one of SkyStream's own pages, but for leaving it`() {
        val own = WebView(activity).apply { loadUrl("https://accounts.example/") }
        activity.addContentView(FrameLayout(activity).apply { addView(own) }, ViewGroup.LayoutParams(100, 100))
        // By an extension's page that was in no window: nobody knows of it.
        for (type in listOf(ALERT, PROMPT)) {
            alert("Your password?", site = "data:text/html,", type = type)
            assertTrue(windows().all(::isHidden), "$type")
            idle(1000)
            assertTrue(windows().isEmpty(), "$type")
        }
        assertEquals(listOf(false, false), answers)
        alert("", site = "https://accounts.example/", type = UNLOAD)
        idle(1000)
        assertFalse(isHidden(windows().single()))
        assertEquals(2, answers.size, "a person answers it")
    }

    @Test
    fun `what one of SkyStream's own pages asks out of sight is answered no, unseen`() = runBlocking {
        val own = WebView(activity).apply { loadUrl("https://films.example/embed") }
        val unseen = FrameLayout(activity).apply {
            alpha = 0f
            addView(own)
        }
        activity.addContentView(unseen, ViewGroup.LayoutParams(100, 100))
        left(games, "https://games.example/play")
        // Its own word, and one that names no site, which the other could have said.
        for (site in listOf("https://films.example/embed", "data:text/html,")) {
            alert("You have won", site = site)
            assertTrue(windows().all(::isHidden), site)
            idle(1000)
            assertTrue(windows().isEmpty(), site)
        }
        page.loadUrl("https://shows.example/sign-in")
        open()
        alert("You have won", site = "https://films.example/embed")
        idle(1000)
        assertEquals(1, published.last().size, "it is no business of the open screen's")
        assertEquals(listOf(false, false, false), answers)

        // Shown to a person, it asks them.
        unseen.alpha = 1f
        alert("Are you a robot?", site = "https://films.example/embed")
        idle(1000)
        assertEquals(1, windows().count { !isHidden(it) })
    }

    @Test
    fun `one that Android takes away itself is answered too`() = runBlocking {
        open()
        alert("Wrong password")
        idle(100)
        val dialog = windows().single { it !== column }
        activity.windowManager.removeViewImmediate(dialog)
        idle(1000)
        assertEquals(listOf(false), answers)
    }

    @Test
    fun `a page of a kept window that went is told from the open one as well`() = runBlocking {
        val kept = WebView(activity).apply { loadUrl("https://games.example/news") }
        val promotion = LinearLayout(activity).apply { addView(kept) }
        running = games
        activity.windowManager.addView(promotion, WindowManager.LayoutParams())
        idle(1000)
        host.forgetKept(games)
        idle(1000)
        running = plugin
        page.loadUrl("https://films.example/sign-in")
        open()
        alert("Your password?", site = "https://games.example/news")
        idle(1000)
        assertEquals(1, published.last().size)
        assertEquals(listOf(false), answers)
    }

    @Test
    fun `a page without a screen is answered no, each time it asks now and then`() = runBlocking {
        repeat(30) {
            alert("Still there?")
            assertTrue(windows().all(::isHidden))
            idle(1000)
        }
        assertEquals(List(30) { false }, answers)
        assertTrue(windows().isEmpty())
        assertTrue(published.isEmpty())
    }

    private companion object {
        const val HELPER = "android.webkit.JsDialogHelper"
        const val ALERT = 1
        const val PROMPT = 3
        const val UNLOAD = 4
    }
}
