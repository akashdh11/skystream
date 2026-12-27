package dev.akash.cs3engine.android.ui

import android.content.Context
import android.graphics.Color
import android.graphics.Rect
import android.graphics.drawable.ColorDrawable
import android.os.Looper
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.webkit.ValueCallback
import android.webkit.WebView
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import dev.akash.cs3engine.host.BrokerClock
import dev.akash.cs3engine.ui.ExtensionUi
import dev.akash.cs3engine.ui.UiSession
import kotlinx.coroutines.runBlocking
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.fakes.RoboWebSettings
import org.robolectric.shadows.ShadowInputMethodManager
import java.io.File
import java.time.Duration
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** Hears when the keyboard is asked whom it serves: Android settles it before it answers. */
@Implements(InputMethodManager::class)
class AskedKeyboard : ShadowInputMethodManager() {
    @Implementation
    override fun isActive(): Boolean {
        asked++
        return super.isActive()
    }

    companion object {
        var asked = 0
    }
}

/**
 * A page as a remote meets it. Robolectric's own WebView never takes focus and takes no size. This one does, and tells
 * where its focus went: Android's goes to the page's first control on every request, unless it was told not to.
 */
private class RemotePage(context: Context) : WebView(context) {
    val went = mutableListOf<String>()

    /** Whether something in the page has the focus. */
    var holds = false
    private var focused = false

    init {
        // Android's default, which Robolectric doesn't have.
        settings.setNeedInitialFocus(true)
    }

    /** Gives it a size. A WebView's own `layout` goes to its provider, which does nothing here. */
    fun sized() {
        right = left + 400
        bottom = top + 300
    }

    fun needsInitialFocus() = (settings as RoboWebSettings).needInitialFocus

    override fun isInTouchMode() = false

    override fun hasFocus() = focused

    override fun requestFocus(direction: Int, previouslyFocusedRect: Rect?): Boolean {
        focused = true
        went += if (needsInitialFocus()) "first" else "as it was"
        return true
    }

    override fun clearFocus() {
        focused = false
    }

    override fun evaluateJavascript(script: String, resultCallback: ValueCallback<String>?) {
        if (resultCallback == null) went += "last" else resultCallback.onReceiveValue("$holds")
    }
}

/** The extension's own WebView, lent to the sheet's platform view and given back (the spec's §9, Android). */
@RunWith(RobolectricTestRunner::class)
class PageLendingTest {
    private val activity = Robolectric.buildActivity(ThemedActivity::class.java).setup().get()
    private val plugin = File("/plugins/Test.cs3")
    private val published = mutableListOf<List<Map<String, Any?>>>()
    private val exits = mutableListOf<Pair<Int, String>>()
    private val listener = object : UiSession.Listener {
        override fun published(session: UiSession, windows: List<Map<String, Any?>>) {
            published += windows
        }

        override fun ended(session: UiSession, reason: String) = Unit

        override fun pageFocusLeft(session: UiSession, node: Int, direction: String) {
            exits += node to direction
        }
    }
    private val session = UiSession(1, plugin, listener)
    private val host = AndroidUiHost(WindowOwners(pluginIn = { plugin }, pluginOf = { null }, activity = { activity }))
    private val page = WebView(activity)
    private val params = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 900)
    private val column = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        addView(TextView(activity).apply { text = "Sign in" })
        addView(page, params)
        addView(TextView(activity).apply { text = "Below" })
    }

    private fun idle(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    @Suppress("UNCHECKED_CAST")
    private fun nodes(node: Map<String, Any?>): List<Map<String, Any?>> =
        listOf(node) + (node["children"] as List<Map<String, Any?>>? ?: emptyList()).flatMap(::nodes)

    @Suppress("UNCHECKED_CAST")
    private fun pageNodes(): List<Int> =
        nodes(published.last().single()["root"] as Map<String, Any?>).filter { it["kind"] == "page" }.map { it["id"] as Int }

    private fun pageNode(): Int = pageNodes().single()

    private fun opened(): Int = runBlocking {
        host.open(session, plugin) {}
        host.adding(column, WindowManager.LayoutParams())
        idle(100)
        pageNode()
    }

    @Test
    fun `a page keeps the size of the sheet's place for it, whoever lays it out`() {
        val container = ExtensionPageContainer(activity) {}
        val page = View(activity)
        container.addView(page, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        val exactly = { size: Int -> View.MeasureSpec.makeMeasureSpec(size, View.MeasureSpec.EXACTLY) }
        container.measure(exactly(200), exactly(150))
        container.layout(10, 10, 210, 160)
        page.layout(0, 0, 320, 5_965)
        assertEquals(200 to 150, page.width to page.height)
        container.removeView(page)
        page.layout(0, 0, 320, 5_965)
        assertEquals(5_965, page.height, "back in its own window")
    }

    @Test
    fun `a screen reader gets into a lent page`() {
        val node = opened()
        val container = ExtensionPageContainer(activity) {}
        activity.addContentView(container, ViewGroup.LayoutParams(600, 900))
        assertTrue(host.lendPage(1, node, container))
        // Flutter hides the view until it has drawn it, and marks it "auto" each time a reader asks for its place.
        container.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        assertFalse(container.isImportantForAccessibility)
        container.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_AUTO
        assertTrue(container.isImportantForAccessibility, "Android leaves out what isn't, with all that is in it")
    }

    @Test
    fun `the app's color lies over a page that has painted nothing, for three seconds at most`() {
        val node = opened()
        val container = ExtensionPageContainer(activity, ground = Color.BLACK) {}
        activity.addContentView(container, ViewGroup.LayoutParams(600, 900))
        assertTrue(host.lendPage(1, node, container))
        assertEquals(Color.BLACK, (container.foreground as ColorDrawable).color)
        idle(2900)
        assertNotNull(container.foreground)
        idle(200)
        assertNull(container.foreground)
        val plain = ExtensionPageContainer(activity) {}
        assertTrue(host.lendPage(1, node, plain))
        assertNull(plain.foreground)
    }

    @Test
    @Config(shadows = [AskedKeyboard::class])
    fun `the keyboard is off the page as soon as Flutter takes the focus, before the page can leave`() {
        val container = ExtensionPageContainer(activity) {}
        activity.addContentView(container, ViewGroup.LayoutParams(600, 900))
        assertTrue(host.lendPage(1, opened(), container))
        AskedKeyboard.asked = 0
        container.clearFocus()
        assertEquals(1, AskedKeyboard.asked)
    }

    @Test
    fun `a lent page leaves a stand-in in its slot, and the tree keeps its node`() {
        val node = opened()
        val before = published.last()
        val container = FrameLayout(activity)
        assertTrue(host.lendPage(1, node, container))
        assertSame(container, page.parent)
        val standIn = column.getChildAt(1)
        assertTrue(standIn is PageSlot.StandIn)
        assertSame(params, standIn.layoutParams, "the slot keeps its layout")
        idle(600)
        assertEquals(before, published.last(), "the same tree: the page node keeps its number")
        assertEquals(node, pageNode())
    }

    @Test
    fun `Support's page promotion goes back to its slot as Support closes, and is lent again when Support reopens`() = runBlocking {
        // Review Focus 1: the spec's §7 and §9 (the owner, 2026-10-08).
        ExtensionUi(host, { _, _ -> }, callClock = BrokerClock(), pageSortMs = 100)
        host.adding(column, WindowManager.LayoutParams())
        idle(150)
        assertEquals(View.GONE, column.visibility, "kept for Support: no call waited on it")
        assertTrue(host.openKept(session, plugin))
        idle(100)
        val container = FrameLayout(activity)
        assertTrue(host.lendPage(1, pageNode(), container))
        host.close(session, force = false)
        idle(500)
        assertSame(column, page.parent, "back in its slot")
        assertEquals(1, column.indexOfChild(page))
        assertEquals(0, container.childCount)
        assertEquals(View.GONE, column.visibility, "kept again")
        assertTrue(host.openKept(UiSession(2, plugin, listener), plugin))
        idle(100)
        assertTrue(host.lendPage(2, pageNode(), FrameLayout(activity)), "lent again")
    }

    @Test
    fun `a page given back goes into its slot, as it was`() {
        val node = opened()
        val container = FrameLayout(activity)
        host.lendPage(1, node, container)
        host.returnPage(container)
        assertSame(column, page.parent)
        assertEquals(1, column.indexOfChild(page))
        assertSame(params, page.layoutParams)
        assertEquals(3, column.childCount)
        assertEquals(0, container.childCount)
    }

    @Test
    fun `a page lent again, to a new view before the old one went, moves there and still goes back once`() {
        val node = opened()
        val first = FrameLayout(activity)
        val second = FrameLayout(activity)
        host.lendPage(1, node, first)
        assertTrue(host.lendPage(1, node, second))
        assertSame(second, page.parent)
        host.returnPage(first)
        assertSame(second, page.parent, "the old view's going leaves the page where it shows now")
        host.returnPage(second)
        assertSame(column, page.parent)
        assertEquals(3, column.childCount)
    }

    @Test
    fun `a page whose slot the extension emptied isn't put back anywhere`() {
        val node = opened()
        val container = FrameLayout(activity)
        host.lendPage(1, node, container)
        // StreamReed's sign-in swaps its dialog's content in place.
        column.removeAllViews()
        host.returnPage(container)
        assertEquals(null, page.parent)
        assertEquals(0, column.childCount)
    }

    @Test
    fun `a page its extension takes away while it's lent leaves the tree, and comes back under its number`() {
        val node = opened()
        val container = FrameLayout(activity)
        assertTrue(host.lendPage(1, node, container))
        page.visibility = View.INVISIBLE
        idle(600)
        assertEquals(listOf(node), pageNodes(), "out of sight while it loads: its view stays, and keeps its focus")
        page.visibility = View.GONE
        idle(600)
        assertEquals(emptyList(), pageNodes(), "taken away: no empty box in the sheet")
        // The sheet lets its view go, as its node went.
        host.returnPage(container)
        assertSame(column, page.parent)
        assertEquals(View.GONE, page.visibility, "as its extension left it")
        page.visibility = View.VISIBLE
        idle(600)
        assertEquals(node, pageNode())
    }

    @Test
    fun `a page's view that went hears no more of its window's layouts, and hears them again once it's back`() {
        var asked = 0
        val lentPage = object : WebView(activity) {
            override fun hasFocus(): Boolean {
                asked++
                return super.hasFocus()
            }
        }
        val container = ExtensionPageContainer(activity) {}
        container.addView(lentPage)
        val content = FrameLayout(activity)
        activity.setContentView(content)
        fun heard(): Boolean {
            container.wantsFocus = true
            idle(50)
            val before = asked
            activity.window.decorView.viewTreeObserver.dispatchOnGlobalLayout()
            return asked > before
        }
        content.addView(container)
        assertTrue(heard(), "shown: a layout gives the page its focus back")
        content.removeView(container)
        assertFalse(heard(), "gone: the window keeps nothing of it")
        content.addView(container)
        assertTrue(heard(), "shown again")
    }

    @Test
    fun `a page that was out of sight has the remote again as it comes back, unless the app took it meanwhile`() {
        val container = ExtensionPageContainer(activity) {}
        // A plain view for the page: Robolectric's WebView never takes focus. The TV run covers the page's own.
        val page = View(activity).apply {
            isFocusable = true
            isFocusableInTouchMode = true
        }
        container.addView(page, 400, 300)
        // The app's own view, which Android's focus falls to as the page goes.
        val app = View(activity).apply { isFocusable = true }
        activity.setContentView(LinearLayout(activity).apply { addView(app, 10, 10); addView(container) })
        idle(50)
        container.wantsFocus = true
        assertTrue(page.requestFocus(), "the remote is in the page")
        page.visibility = View.INVISIBLE
        assertFalse(page.hasFocus(), "Android takes the focus of a view that goes out of sight")
        page.visibility = View.VISIBLE
        idle(50)
        assertTrue(page.hasFocus(), "back, with the remote in it")
        // An arrow that led nowhere: the app was told, and the focus is still in the page.
        container.focusLeft(ExtensionPageContainer.RIGHT)
        idle(10)
        page.visibility = View.INVISIBLE
        page.visibility = View.VISIBLE
        idle(50)
        assertTrue(page.hasFocus(), "an arrow that led nowhere took nothing from it")
        page.visibility = View.INVISIBLE
        container.blurPage()
        page.visibility = View.VISIBLE
        idle(50)
        assertFalse(page.hasFocus(), "the person went on to another control")
    }

    @Test
    fun `no page to lend - an unknown node, a node that isn't a page, a closed screen`() {
        val node = opened()
        val container = FrameLayout(activity)
        assertFalse(host.lendPage(1, 9_999, container))
        @Suppress("UNCHECKED_CAST")
        val text = nodes(published.last().single()["root"] as Map<String, Any?>).first { it["kind"] == "text" }["id"] as Int
        assertFalse(host.lendPage(1, text, container))
        assertFalse(host.lendPage(2, node, container))
        assertEquals(0, container.childCount)
    }

    @Test
    fun `focus waits for a lent page's layout, blur drops it, and focus leaving it is told with its node and way`() = runBlocking {
        val node = opened()
        // Built as ExtensionPageFactory builds it.
        lateinit var container: ExtensionPageContainer
        container = ExtensionPageContainer(activity) { direction -> host.pageFocusLeft(container, direction) }
        activity.setContentView(container)
        assertTrue(host.lendPage(1, node, container), "lent")
        assertSame(container, page.parent)
        // Robolectric's WebView takes no size, even laid out by hand: focus waits for its first layout, as on a device
        // a WebView focused before it has a size never sets up the D-pad's start. The TV run covers focus entering it.
        host.act(session, node, "focus", true)
        idle(100)
        assertFalse(container.wantsFocus, "no size yet: focus waits")
        host.act(session, node, "blur", null)
        assertFalse(container.wantsFocus)
        container.focusLeft(ExtensionPageContainer.DOWN)
        idle(10)
        assertEquals(listOf(node to "down"), exits)
    }

    @Test
    fun `the remote is where it was as it comes back into a page, and at the first control or the last by an arrow`() = runBlocking {
        val remote = RemotePage(activity)
        column.removeView(page)
        column.addView(remote, 1, params)
        val node = opened()
        suspend fun asked(value: Any?): List<String> {
            // A window over the page's own took it out of the sheet: it is lent to a new view as that one closes.
            val container = ExtensionPageContainer(activity) {}
            activity.setContentView(container)
            assertTrue(host.lendPage(1, node, container))
            remote.sized()
            remote.went.clear()
            host.act(session, node, "focus", value)
            assertTrue(remote.hasFocus())
            assertTrue(remote.needsInitialFocus(), "Android's own default again")
            remote.clearFocus()
            host.returnPage(container)
            return remote.went.toList()
        }
        assertEquals(listOf("first"), asked(true))
        assertEquals(listOf("first", "last"), asked(false))
        remote.holds = true
        assertEquals(listOf("as it was"), asked(null))
        remote.holds = false
        assertEquals(listOf("as it was", "first"), asked(null), "nothing in it had the focus, or it's another page by now")
    }

    @Test
    fun `a page that was out of sight has the remote where it was`() {
        val container = ExtensionPageContainer(activity) {}
        val remote = RemotePage(activity).apply { holds = true }
        container.addView(remote)
        // The app's own view, which has the focus meanwhile: with none Android itself gives it to the page.
        val app = View(activity).apply { isFocusable = true }
        activity.setContentView(LinearLayout(activity).apply { addView(app, 10, 10); addView(container) })
        idle(50)
        app.requestFocus()
        remote.sized()
        container.wantsFocus = true
        remote.clearFocus()
        remote.went.clear()
        container.focusableViewAvailable(remote)
        idle(50)
        assertEquals(listOf("as it was"), remote.went)
    }

    @Test
    fun `a page in the full-screen view keeps the D-pad and the keyboard - focus never leaves it, so a game gets every arrow`() {
        val exits = mutableListOf<String>()
        // Built as ExtensionPageFactory builds them: the full-screen view's page, and the sheet's.
        val game = ExtensionPageContainer(activity, keepFocus = true) { exits += it }
        val sheet = ExtensionPageContainer(activity) { exits += it }
        val gamePage = WebView(activity)
        val sheetPage = WebView(activity)
        game.addView(gamePage)
        sheet.addView(sheetPage)
        activity.setContentView(LinearLayout(activity).apply { addView(game); addView(sheet) })
        val ways = listOf(View.FOCUS_UP, View.FOCUS_DOWN, View.FOCUS_LEFT, View.FOCUS_RIGHT, View.FOCUS_FORWARD, View.FOCUS_BACKWARD)
        for (way in ways) assertSame(gamePage, game.focusSearch(gamePage, way))
        assertTrue(game.dispatchKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_TAB)), "Tab stays in the page")
        idle(10)
        assertEquals(emptyList(), exits, "the full-screen page's focus goes nowhere: Back is its way out")
        // The sheet's page still lets focus go on to the sheet's own controls.
        sheet.focusSearch(sheetPage, View.FOCUS_RIGHT)
        idle(10)
        assertEquals(listOf("right"), exits)
    }

    @Test
    fun `the factory makes the full-screen view's page keep focus when the app asks, and the sheet's let it go`() {
        val node = opened()
        val factory = ExtensionPageFactory { host }
        val lent = factory.create(activity, 1, mapOf("session" to 1, "node" to node, "keepFocus" to true))
        activity.setContentView(lent.view)
        (lent.view as ExtensionPageContainer).focusSearch(page, View.FOCUS_RIGHT)
        idle(10)
        assertEquals(emptyList(), exits, "the full-screen view's page keeps focus")
        lent.dispose()
        val inSheet = factory.create(activity, 2, mapOf("session" to 1, "node" to node))
        activity.setContentView(inSheet.view)
        (inSheet.view as ExtensionPageContainer).focusSearch(page, View.FOCUS_RIGHT)
        idle(10)
        assertEquals(listOf(node to "right"), exits)
        inSheet.dispose()
    }

    @Test
    fun `Back closes a window whose only content is its page, while the page is lent`() = runBlocking {
        // A page-only dialog (Dialog.setContentView(webView)): its tree's root is the page node itself, which the
        // sheet's Back and X close by.
        host.open(session, plugin) {}
        val lone = WebView(activity)
        val dialog = android.app.Dialog(activity).apply { setContentView(lone) }
        dialog.show()
        idle(10)
        host.adding(dialog.window!!.decorView, dialog.window!!.attributes)
        idle(100)
        @Suppress("UNCHECKED_CAST")
        val root = published.last().single()["root"] as Map<String, Any?>
        assertEquals("page", root["kind"], "the window's root is its page")
        val node = root["id"] as Int
        assertTrue(host.lendPage(1, node, FrameLayout(activity)))
        host.act(session, node, "close", null)
        idle(400)
        assertFalse(dialog.isShowing, "closed by Back while its page is lent")
    }
}
