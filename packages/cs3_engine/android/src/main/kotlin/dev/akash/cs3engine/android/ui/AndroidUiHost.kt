package dev.akash.cs3engine.android.ui

import android.app.Activity
import android.content.res.Resources
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.fragment.app.DialogFragment
import androidx.fragment.app.Fragment
import androidx.fragment.app.FragmentActivity
import androidx.fragment.app.FragmentManager
import dev.akash.cs3engine.android.Cs3Pages
import dev.akash.cs3engine.ui.EngineRefusal
import dev.akash.cs3engine.ui.ExtensionUiHost
import dev.akash.cs3engine.ui.KeptWindows
import dev.akash.cs3engine.ui.NodeIds
import dev.akash.cs3engine.ui.Popups
import dev.akash.cs3engine.ui.Sorting
import dev.akash.cs3engine.ui.StepsBack
import dev.akash.cs3engine.ui.UiActions
import dev.akash.cs3engine.ui.UiSession
import dev.akash.cs3engine.ui.UiTree
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Collections
import java.util.WeakHashMap
import kotlin.coroutines.resume

/**
 * Extension screens on Android. The windows an open screen's extension adds are kept invisible and
 * untouchable while their views stay live; they're read into trees for SkyStream's sheet and acted on
 * as a person would. Once the engine attaches its pop-up rules ([Popups]), a window of an extension with no
 * screen open is hidden as it's added too, then sorted on the main thread: shown in a screen of its own
 * while the person waits on the extension, else kept for the extension's Support button ([KeptWindows]), which
 * opens them ([openKept]) and gets them back when they close; a page only once no call of its extension waits on
 * it (one that does is cancelled as if closed). A page node's WebView is lent to the sheet's platform view while
 * it shows ([lendPage]), a stand-in keeping its slot. What a page asks by `alert` and its like, which Android shows a
 * dialog for, is a window of the page's screen as any other, and is answered unseen once that screen is on its way
 * out ([ofPage]). Main thread only: [open], [act] and [close] go there.
 */
internal class AndroidUiHost(
    private val owners: WindowOwners,
    private val main: Handler = Handler(Looper.getMainLooper()),
    /** An extension's own resources, when it has them loaded. */
    private val resourcesOf: (File) -> Resources? = { null },
    /** [Cs3Pages.watch]. */
    private val watch: (WebView, () -> Boolean) -> Unit = { page, isWanted -> Cs3Pages.watch(page, isWanted) },
    /** [Cs3Pages.count]. */
    private val pagesThere: () -> Long? = Cs3Pages::count,
) : ExtensionUiHost, WindowHook.Listener {
    private class Captured(
        val root: View,
        var params: WindowManager.LayoutParams,
        val session: UiSession,
        val number: Int,
        val kind: String,
        val owner: WindowOwners.Owner,
        /** Android's own dialog for what a page asks: the page waits until it's answered. */
        val asksForPage: Boolean = false,
    ) {
        val id = "w$number"

        /** Set once it stayed on Back: it isn't cancelable (a plain dialog doesn't say beforehand). */
        var staysOnBack = false

        val cancelable get() = !staysOnBack && (owner.fragment?.isCancelable ?: true)

        /** The Backs that were a step of its page: of a web page in its own history ([followStep]), or by a callback ([takesBack]). */
        val steps = StepsBack()

        val dialog get() = owner.fragment?.dialog ?: Dialogs.of(root)

        /** Whether a callback of its extension's takes Back now, which goes a step back by it: Compose's `BackHandler` is one. */
        val hasCallback get() = Dialogs.pageTakesBack(dialog)

        /** Whether its dialog is one of the extension's that does with Back what it likes: nobody can say afterwards what. */
        val overridesBack get() = Dialogs.overridesBack(dialog)

        /**
         * Set once its key listener left a Back alone and it stood all the same, as a dialog does that isn't cancelable:
         * the next one is the app's, until the person does something in the screen.
         */
        var leftAlone = false

        /** Whether Back is its page's to take, for the app: by a callback, its own Back, or a key listener, which hears it first. */
        val takesBack get() = hasCallback || overridesBack || (!leftAlone && Dialogs.hearsKeys(dialog))

        /** The furthest back that its pages came in this row of Backs, and when the last of these was. */
        var furthestBack = 0
        var lastBack = -STEP_MS
    }

    /**
     * [resources] are the extension's own, for the words its layouts left as raw references (UiTree). [support]:
     * Support opened it ([openKept]); closing it, or one of its windows, puts back what it took (the spec's §7).
     */
    private class Screen(val session: UiSession, resources: Resources?, val support: Boolean = false) {
        val compose = ComposeScreens()
        val tree = UiTree(NodeIds(), compose::drawn) { id -> resources?.getText(id) }
        val ids get() = tree.ids
        var last: List<Map<String, Any?>>? = null

        /** The roots Support took from the kept windows: only these go back; one that joined meanwhile closes as anywhere. */
        val fromKept = HashSet<View>()

        /** Set once it was asked to close, after which only a question keeps it ([close]): its pages ask nothing any more. */
        var closing = false

        /**
         * Set once a question of the extension's held up a close of this ([close]): the next one ends all of it, also
         * where that went by itself. Until the person does something in here again: that was their answer.
         */
        var wasHeld = false
    }

    /** A window kept out of sight for its extension's Support button: still attached, hidden and inert. */
    private class Parked(val root: View, var params: WindowManager.LayoutParams, val owner: WindowOwners.Owner)

    /**
     * A page that may ask something: [plugin]'s, or SkyStream's own (null). [window] holds it, in a screen that is open;
     * [isOursSeen] is one of SkyStream's own that a person sees.
     */
    private class Asker(val plugin: String?, val window: Captured? = null, val isOursSeen: Boolean = false)

    private val captured = ArrayList<Captured>()
    private val screens = HashMap<String, Screen>()
    private val scheduled = HashSet<Int>()
    private var nextWindow = 1
    private val kept = KeptWindows<Parked>()

    /** Windows hidden as they were added, waiting for [sort], with their extension: one removed meanwhile is never sorted. */
    private val sorting = HashMap<View, File>()

    /** Background pages parked for their second sort ([Sorting.Later]), with their owner: one removed or forgotten meanwhile is never sorted. */
    private val parkedPages = HashMap<View, WindowOwners.Owner>()

    /** Pages lent to the sheet's platform views (the spec's §9), by WebView: where each goes back to. */
    private val lent = HashMap<WebView, PageSlot>()

    /** Pages whose window went, and whose they are, for as long as they are held: they run on, and may still ask something. */
    private val leftBehind = WeakHashMap<WebView, File>()

    /** What SkyStream's own pages ask a person, drawn by Android, for as long as that is held: some have been answered. */
    private val asksOurs = Collections.newSetFromMap(WeakHashMap<View, Boolean>())

    /** How many of a page's dialogs were answered unseen one right after another ([refuse]), and when the last was. */
    private var refused = 0
    private var refusedAt = 0L

    // Set once, as the engine starts (on its thread); read on the main thread.
    @Volatile
    private var popups: Popups? = null

    override fun attach(popups: Popups) {
        this.popups = popups
    }

    override suspend fun open(session: UiSession, plugin: File, open: () -> Unit) = withContext(Dispatchers.Main.immediate) {
        screens[plugin.absolutePath] = Screen(session, resourcesOf(plugin))
        try {
            open()
        } catch (t: Throwable) {
            screens.remove(plugin.absolutePath)
            throw t
        }
        poll(session)
    }

    /** Returns once the main thread has run what was posted before (the extension's dialog fragment's show). */
    override suspend fun settled(session: UiSession) = suspendCancellableCoroutine { done ->
        main.post { if (done.isActive) done.resume(Unit) }
    }

    override suspend fun act(session: UiSession, node: Int, action: String, value: Any?) = withContext(Dispatchers.Main.immediate) {
        val screen = screenOf(session) ?: throw EngineRefusal("screen ${session.id} is closed")
        val view = screen.ids.view(node)
        try {
            if (action == "focus" || action == "blur") {
                // A page's focus (Android's lent WebView): only once it's in the sheet.
                val container = (view as? WebView)?.parent as? ExtensionPageContainer ?: return@withContext
                if (action == "blur") {
                    container.blurPage()
                } else {
                    container.focusPage(
                        when (value) {
                            true -> ExtensionPageContainer.Entry.FIRST
                            false -> ExtensionPageContainer.Entry.LAST
                            else -> ExtensionPageContainer.Entry.BACK
                        },
                    )
                }
                return@withContext
            }
            if (action == "close") {
                // A lent page sits in the sheet's view: its stand-in holds its place in the window. What Compose draws is there as well.
                val inWindow = view?.let { (it as? WebView)?.let { page -> lent[page]?.standIn } ?: screen.compose.inWindow(it) }
                val window = windowOf(screen, node, inWindow) ?: throw EngineRefusal("node $node is in no open window")
                val force = value == "force"
                // A page inside a window of Support's goes back to the one before, as anywhere. But a key listener there
                // isn't asked: many a pop-up closes itself by one, and would be gone from Support.
                val isKept = screen.support && window.root in screen.fromKept
                val goesBehind = isKept && (force || !window.hasCallback)
                if (!force && !goesBehind && window.takesBack) window.steps.asked(screen.tree.rootOf(window.root))
                if (goesBehind) putBack(session, listOf(window)) else dismiss(window, force, asksKeys = !isKept)
            } else {
                if (view == null) throw EngineRefusal("node $node is gone")
                screen.wasHeld = false
                captured.forEach {
                    if (it.session !== session) return@forEach
                    it.steps.acted()
                    it.leftAlone = false
                }
                UiActions.apply(view, action, value)
            }
        } finally {
            read(session)
            main.postDelayed({ read(session) }, SETTLE_MS)
        }
    }

    /** The window that [node], [view], is in, or was the root of ([UiTree.windowOf]): two quick Backs name the same root. */
    private fun windowOf(screen: Screen, node: Int, view: View?): Captured? {
        val windows = captured.filter { it.session === screen.session }
        val id = screen.tree.windowOf(node)
        return windows.lastOrNull { view != null && (it.root === view || view.isWithin(it.root)) } ?: windows.lastOrNull { it.id == id }
    }

    override suspend fun close(session: UiSession, force: Boolean) = withContext(Dispatchers.Main.immediate) {
        val windows = captured.filter { it.session === session }.asReversed()
        if (windows.isEmpty()) {
            end(session, "closed")
            return@withContext
        }
        // Support's own windows go back behind its button, the extension never told (the spec's §7); one that joined it
        // meanwhile (the pop-up's own sub-dialog, a page a call waits on) closes as any screen's window does.
        val screen = screenOf(session)
        screen?.closing = true
        val back = if (screen?.support == true) windows.filter { it.root in screen.fromKept } else emptyList()
        if (back.isNotEmpty()) putBack(session, back)
        val rest = windows - back.toSet()
        if (rest.isEmpty()) return@withContext
        val wasHeld = screen?.wasHeld == true
        // A key listener of the extension's may throw: the rest closes all the same.
        rest.forEach { window -> runCatching { dismiss(window, force) }.onFailure { Log.w("cs3", "a window failed at its Back: ${it.javaClass.name}") } }
        if (!force) {
            main.postDelayed({
                val left = captured.filter { it.session === session }
                if (!wasHeld && left.any { it !in windows }) {
                    screen?.wasHeld = true
                    screen?.closing = false
                } else {
                    left.asReversed().forEach { dismiss(it, force = true) }
                }
            }, FORCE_AFTER_MS)
        }
    }

    override suspend fun openKept(session: UiSession, plugin: File): Boolean = withContext(Dispatchers.Main.immediate) {
        val windows = kept.take(plugin)
        popups?.kept(plugin, emptyList(), null)
        if (windows.isEmpty()) return@withContext false
        val screen = Screen(session, resourcesOf(plugin), support = true)
        screens[plugin.absolutePath] = screen
        // The oldest at the bottom, as they came; visible again (still hidden), so they're drawn and read.
        windows.asReversed().forEach {
            screen.fromKept += it.root
            it.root.visibility = View.VISIBLE
            take(it.root, it.params, session, it.owner)
        }
        poll(session)
        true
    }

    override suspend fun forgetKept(plugin: File) = withContext(Dispatchers.Main.immediate) {
        // Pages still waiting for their sort go too (the spec's §7): sorted later, they'd be kept for an extension that's gone.
        parkedPages.entries.filter { it.value.plugin.absolutePath == plugin.absolutePath }.forEach { (root, owner) ->
            parkedPages.remove(root)
            forceOut(root, owner)
        }
        val windows = kept.take(plugin)
        windows.forEach { forceOut(it.root, it.owner) }
        if (windows.isNotEmpty()) popups?.kept(plugin, emptyList(), null)
    }

    /**
     * Lends the page at [node] of screen [session] (the extension's WebView) to [container], a platform view in the
     * sheet: a stand-in takes its slot, so its window's tree keeps the page node. A page already lent moves from the
     * view it was in. False when the node is no page, or its screen is closed. Main thread.
     */
    fun lendPage(session: Int, node: Int, container: ViewGroup): Boolean {
        val screen = screens.values.firstOrNull { it.session.id == session && !it.session.ended } ?: return false
        val page = screen.ids.view(node) as? WebView ?: return false
        if (page !in lent) lent[page] = PageSlot.takeOut(page, session) ?: return false
        (page.parent as? ViewGroup)?.removeView(page)
        container.addView(page, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        // Another page can keep the process that would bring this one. One that has come may work as long as it likes.
        if (page.isEmpty()) watch(page) { page in lent && page.isEmpty() }
        return true
    }

    private fun WebView.isEmpty() = copyBackForwardList().size == 0

    /** [container]'s platform view went: its page goes back to its slot, unless the extension emptied that. */
    fun returnPage(container: ViewGroup) {
        val page = container.getChildAt(0) as? WebView ?: return
        val slot = lent.remove(page) ?: return
        container.removeView(page)
        if (!slot.putBack()) Log.i("cs3", "a page's slot went while the sheet showed it: it's let go of")
    }

    /** Focus left the page lent to [container]: its screen tells the app. */
    fun pageFocusLeft(container: ViewGroup, direction: String) {
        val page = container.getChildAt(0) as? WebView ?: return
        val slot = lent[page] ?: return
        val screen = screens.values.firstOrNull { it.session.id == slot.session } ?: return
        screen.session.pageFocusLeft(screen.ids.of(page), direction)
    }

    override fun adding(root: View, params: WindowManager.LayoutParams) {
        // No pop-up rules yet (no engine) and no screen open: nothing to take in, and no owner lookup (a walk
        // of the stack) for the app's windows. With the rules on, each window added is looked up: SkyStream
        // itself adds few (its UI is Flutter's), and the walk skips the framework's and the app's frames.
        if (popups == null && screens.isEmpty()) return
        // The screens and the rules are the main thread's. Only an extension's window is told of: SkyStream's
        // own aren't the rules' to hold.
        if (Looper.myLooper() !== Looper.getMainLooper()) {
            val plugin = owners.onStack() ?: return
            Log.i("cs3", "${plugin.name}'s window added off the main thread shows as Android draws it")
            popups?.escaped(plugin, "thread")
            return
        }
        val owner = owners.ownerOf(root, params, ::composeOwner, ::capturedOwner)
        if (owner == null) {
            if (PageDialogs.isAdding()) {
                ofPage(root, params)
                return
            }
            if (screens.isNotEmpty()) Log.i("cs3", "a window no extension owns shows as Android draws it, with a screen open")
            return
        }
        // An ended screen's extension (it restarted, or crashed) gets no new windows into it.
        val screen = screens[owner.plugin.absolutePath]?.takeUnless { it.session.ended }
        if (screen != null) {
            hide(root, params)
            take(root, params, screen.session, owner)
            return
        }
        val popups = popups
        if (popups == null) {
            Log.i("cs3", "${owner.plugin.name}'s window shows as Android draws it: no screen of its is open")
            return
        }
        // Hidden before it exists, then sorted once added, off WindowManagerGlobal's lock (the spec's pop-up rules).
        // Whether the extension made it invisible is read first: hiding sets its alpha.
        val unseen = params.alpha <= 0f || params.width in 0..1 || params.height in 0..1
        hide(root, params)
        sorting[root] = owner.plugin
        val sorts = { sort(root, params, owner, popups, unseen) }
        // Compose has no words before it is laid out for the first time, and what is posted to a view waits for that.
        if (ComposeScreens.isIn(root)) root.post { main.post(sorts) } else main.post(sorts)
    }

    private fun hide(root: View, params: WindowManager.LayoutParams) {
        Hiding.hide(params)
        root.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
    }

    private fun take(
        root: View,
        params: WindowManager.LayoutParams,
        session: UiSession,
        owner: WindowOwners.Owner,
        asksForPage: Boolean = false,
    ) {
        captured += Captured(root, params, session, nextWindow++, Kinds.of(root, params), owner, asksForPage)
        PageDialogs.pagesIn(root).forEach(leftBehind::remove)
        main.post { read(session) }
    }

    /**
     * A page's own dialog ([PageDialogs]). It goes into the page's screen, so that its × and Back get a person out, however
     * often the page asks: over the app, as Android draws it, one that asks without end would hold them there. A page with
     * no screen, or with one that closes, is answered no, unseen, and so is one that might be another extension's. One of
     * SkyStream's own pages that a person sees (a site check, a sign-in) is no extension's business: its dialog shows as
     * Android draws it, when its title names that page's site, or it asks "leave this page?", and it can be no other
     * page's. Those that work out of sight, for an extension's link too, are answered no as well.
     *
     * "Leave this page?" and what a frame of another site asks are answered no too while pages of two extensions are about,
     * for their title says nothing of the page. A page that was never in a window is known to nobody, and could be the one
     * that asks: with a screen open it is taken for that screen's, and its site is in the title a person reads.
     */
    private fun ofPage(root: View, params: WindowManager.LayoutParams) {
        val pages = pagesNow(PageDialogs.activityOf(root.context))
        val named = PageDialogs.named(root, pages)
        val may = named.ifEmpty { pages.values }
        val under = may.lastOrNull { it.window != null }?.window
        val isKnown = named.isNotEmpty() || PageDialogs.isLeaving(root)
        if (isKnown && may.isNotEmpty() && may.all { it.isOursSeen }) {
            asksOurs += root
            return
        }
        hide(root, params)
        if (under == null || may.mapNotNull { it.plugin }.distinct().size > 1) {
            main.post { refuse(root) }
        } else {
            take(root, params, under.session, WindowOwners.Owner(under.owner.plugin, null), asksForPage = true)
        }
    }

    /** Every page there is now that was ever in a window, and whose it is. */
    private fun pagesNow(activity: Activity?): Map<WebView, Asker> {
        val pages = LinkedHashMap<WebView, Asker>()
        fun add(root: View, plugin: File) = PageDialogs.pagesIn(root).forEach { pages[it] = Asker(plugin.absolutePath) }
        leftBehind.forEach { (page, plugin) -> pages[page] = Asker(plugin.absolutePath) }
        sorting.forEach { (root, plugin) -> add(root, plugin) }
        parkedPages.forEach { (root, owner) -> add(root, owner.plugin) }
        kept.find { add(it.root, it.owner.plugin); false }
        for (window in captured) {
            val isOpen = !window.session.ended && screenOf(window.session)?.closing == false
            pagesOf(window).forEach { pages[it] = Asker(window.owner.plugin.absolutePath, window.takeIf { isOpen }) }
            // The sheet still shows one that its extension took out of the window meanwhile.
            lent.values.filter { it.session == window.session.id }.forEach { slot ->
                pages.getOrPut(slot.page) { Asker(window.owner.plugin.absolutePath, window.takeIf { isOpen }) }
            }
        }
        // SkyStream's own are in the activity's window. So are the extensions' that the sheet shows, which are known by now,
        // and those that an extension put there itself, which pass for SkyStream's.
        activity?.window?.peekDecorView()?.let(PageDialogs::pagesIn)?.forEach { page ->
            pages.getOrPut(page) { Asker(null, isOursSeen = PageDialogs.isSeen(page)) }
        }
        return pages
    }

    /** A window of [plugin]'s goes: its pages may stay. */
    private fun leaves(root: View, plugin: File) = PageDialogs.pagesIn(root).forEach { staysBehind(it, plugin) }

    /**
     * One that nobody sees any more, and that keeps the process of all pages, is no loss. With a screen open it isn't
     * looked for: that screen's page has a watch of its own, and may be what the process waits for, with a question.
     */
    private fun staysBehind(page: WebView, plugin: File) {
        if (leftBehind.put(page, plugin) == null) main.post { watch(page) { page in leftBehind && screens.isEmpty() } }
    }

    /**
     * Readies the extensions' pages for the end of the process that runs all pages: Android ends the app with it unless
     * the client of each page says that it is dealt with, and an extension's own client doesn't. [ready], SkyStream's own,
     * need nothing. False while there is a page that was never in a window, which nobody can ready, and while a person is
     * asked something by a page: all pages wait for the answer, and none of them is at fault. Main thread.
     */
    fun pagesMayEnd(ready: Collection<WebView>): Boolean {
        if (captured.any { it.asksForPage } || asksOurs.any { it.isAttachedToWindow }) return false
        val pages = pagesNow(PageDialogs.activityOf(owners.activity()))
        val there = pagesThere()
        if (there == null || there > (pages.keys + ready).size) {
            Log.i("cs3", "a page nobody knows of keeps the pages' process from ending (${there ?: "not counted"})")
            // It may be one that nobody holds any more.
            Runtime.getRuntime().gc()
            return false
        }
        (pages.keys - ready.toSet()).forEach { it.webViewClient = ends }
        return true
    }

    /** The client of a page whose process ends: its window goes with it, for the page is empty from then on. */
    private val ends = object : WebViewClient() {
        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            main.post { hasEnded(view) }
            return true
        }
    }

    private fun hasEnded(page: WebView) {
        captured.filter { page in pagesOf(it) }.map { it.session }.distinct().forEach { session ->
            val windows = captured.filter { it.session === session }
            end(session, "error")
            windows.forEach { forceOut(it.root, it.owner) }
        }
        kept.find { page in PageDialogs.pagesIn(it.root) }?.let { forceOut(it.root, it.owner) }
        parkedPages.entries.firstOrNull { page in PageDialogs.pagesIn(it.key) }?.let { (root, owner) -> forceOut(root, owner) }
        leftBehind.remove(page)
        // Still in the app's window, where its extension put it.
        (page.parent as? ViewGroup)?.let { runCatching { it.removeView(page) } }
        page.destroy()
    }

    /** The pages of [window], those lent to the sheet among them. */
    private fun pagesOf(window: Captured): List<WebView> =
        PageDialogs.pagesIn(window.root) + lent.values.filter { it.standIn.isWithin(window.root) }.map { it.page }

    /**
     * Answers a page's dialog no. It is always answered: all of the app's pages share one thread, which waits with the page.
     * One of many right after each other comes from a loop that nothing ends, and gets its answer later, so that the main
     * thread isn't kept at it. The count is one for all pages, for nobody says which page asks; at worst another page's
     * answer comes that much later too.
     */
    private fun refuse(root: View) {
        val now = SystemClock.uptimeMillis()
        refused = if (now - refusedAt <= AT_ONCE_MS) refused + 1 else 1
        refusedAt = now
        if (refused <= REFUSED_MAX) return cancel(root)
        if (refused == REFUSED_MAX + 1) Log.i("cs3", "a page with no screen asks without end: it is answered more slowly")
        // Counted from the answer on, or the wait would end the row.
        refusedAt = now + LATER_MS
        main.postDelayed({ cancel(root) }, LATER_MS)
    }

    /** Closes a window no extension's fragment shows, as a person would: its dialog cancels, else it goes at once. */
    private fun cancel(root: View) {
        val dialog = Dialogs.of(root)
        if (dialog != null) {
            runCatching { dialog.cancel() }
        } else {
            runCatching { root.context.getSystemService(WindowManager::class.java).removeViewImmediate(root) }
        }
    }

    /** A window of [owner]'s extension with no screen of its open, once added. */
    private fun sort(
        root: View,
        params: WindowManager.LayoutParams,
        owner: WindowOwners.Owner,
        popups: Popups,
        unseen: Boolean,
    ) {
        if (sorting.remove(root) == null) return
        val plugin = owner.plugin
        // Its screen opened meanwhile: it's that screen's.
        screens[plugin.absolutePath]?.takeUnless { it.session.ended }?.let { screen ->
            take(root, params, screen.session, owner)
            return
        }
        when (val sorted = popups.sort(plugin, root.holdsPage(), unseen)) {
            is Sorting.Show -> {
                screens[plugin.absolutePath] = Screen(sorted.session, resourcesOf(plugin))
                take(root, params, sorted.session, owner)
                poll(sorted.session)
            }
            Sorting.Drop -> drop(root, owner, popups)
            Sorting.Keep -> keep(root, params, owner, popups)
            is Sorting.Later -> {
                // Hidden still (alpha 0, untouchable): its page keeps loading while its call decides.
                parkedPages[root] = owner
                main.postDelayed({ sortPage(root, params, owner, popups) }, sorted.afterMs)
            }
        }
    }

    /** A background window holding a page, parked [Sorting.Later]: taken into its screen if one opened, else sorted again. */
    private fun sortPage(root: View, params: WindowManager.LayoutParams, owner: WindowOwners.Owner, popups: Popups) {
        if (parkedPages.remove(root) == null) return
        val plugin = owner.plugin
        screens[plugin.absolutePath]?.takeUnless { it.session.ended }?.let { screen ->
            take(root, params, screen.session, owner)
            return
        }
        if (popups.sortPage(plugin) == Sorting.Drop) drop(root, owner, popups) else keep(root, params, owner, popups)
    }

    /** A page a call of its extension waits on: cancelled as if closed, so the call goes on. */
    private fun drop(root: View, owner: WindowOwners.Owner, popups: Popups) {
        Log.i("cs3", "${owner.plugin.name}'s background window with a page in it, which a call waits on, closes, as if closed")
        cancel(root, owner)
        popups.dropped(owner.plugin, "page")
    }

    /** Kept out of sight for the extension's Support button, titled by its first words. */
    private fun keep(root: View, params: WindowManager.LayoutParams, owner: WindowOwners.Owner, popups: Popups) {
        val plugin = owner.plugin
        val words = UiTree(NodeIds(), ComposeScreens()::drawn).wordsOf(root)
        val title = words.firstOrNull()?.take(TITLE_MAX) ?: plugin.nameWithoutExtension
        // Parked: gone, so it has no drawing surface while it waits (read before, as a tree skips it).
        root.visibility = View.GONE
        kept.keep(plugin, Parked(root, params, owner), title, words).forEach { forceOut(it.root, it.owner) }
        popups.kept(plugin, kept.titles(plugin), title)
    }

    /**
     * Puts Support's [windows] (top first) back behind its button, parked as they were kept (the spec's §7, the
     * owner 2026-10-08): the extension is never told they closed, so Support opens them again. A page of theirs
     * lent to the sheet goes back to its slot first. The screen ends once none is left.
     */
    private fun putBack(session: UiSession, windows: List<Captured>) {
        val plugin = session.plugin
        for (window in windows) {
            captured.remove(window)
            lent.values.filter { it.standIn.isWithin(window.root) }.forEach { slot ->
                (slot.page.parent as? ViewGroup)?.removeView(slot.page)
                lent.remove(slot.page)
                slot.putBack()
            }
            // Read before it's gone, as a tree skips it.
            val words = UiTree(NodeIds(), ComposeScreens()::drawn).wordsOf(window.root)
            val title = words.firstOrNull()?.take(TITLE_MAX) ?: plugin.nameWithoutExtension
            window.root.visibility = View.GONE
            kept.putBack(plugin, Parked(window.root, window.params, window.owner), title, words).forEach { forceOut(it.root, it.owner) }
        }
        popups?.kept(plugin, kept.titles(plugin), null)
        if (captured.none { it.session === session }) end(session, "closed") else read(session)
    }

    private fun View.holdsPage(): Boolean =
        this is android.webkit.WebView || (this is ViewGroup && (0 until childCount).any { getChildAt(it).holdsPage() })

    /** Closes a window as the person would: its dialog cancels (its extension hears it), else it goes at once. */
    private fun cancel(root: View, owner: WindowOwners.Owner) {
        leaves(root, owner.plugin)
        val dialog = owner.fragment?.dialog ?: Dialogs.of(root)
        if (dialog != null) runCatching { dialog.cancel() } else forceOut(root, owner)
    }

    /** Dismisses a window at once: its fragment, else its dialog, else the window itself. */
    private fun forceOut(root: View, owner: WindowOwners.Owner) {
        leaves(root, owner.plugin)
        val fragment = owner.fragment
        val dialog = Dialogs.of(root)
        when {
            fragment != null -> runCatching { fragment.dismissAllowingStateLoss() }
            dialog != null -> runCatching { dialog.dismiss() }
            else -> runCatching { root.context.getSystemService(WindowManager::class.java).removeViewImmediate(root) }
        }
    }

    override fun updating(root: View, params: WindowManager.LayoutParams) {
        // An extension making its window visible or focusable again (for a field, say) would show it, or take
        // SkyStream's keyboard: hidden again, whether it's a screen's, waiting to be sorted, or kept.
        captured.firstOrNull { it.root === root }?.let { window ->
            Hiding.hide(params)
            window.params = params
            return
        }
        if (root in sorting) Hiding.hide(params)
        if (root in parkedPages) Hiding.hide(params)
        kept.find { it.root === root }?.let { parked ->
            Hiding.hide(params)
            parked.params = params
        }
    }

    override fun removed(root: View) {
        sorting.remove(root)?.let { leaves(root, it) }
        parkedPages.remove(root)?.let { leaves(root, it.plugin) }
        // A kept window its extension closed by itself: its Support button follows, told off the window lock.
        kept.gone { it.root === root }?.let { plugin ->
            leaves(root, plugin)
            main.post { popups?.kept(plugin, kept.titles(plugin), null) }
        }
        val gone = captured.firstOrNull { it.root === root } ?: return
        pagesOf(gone).forEach { staysBehind(it, gone.owner.plugin) }
        captured.remove(gone)
        // Taken away by Android itself, with the activity, say: the page is answered still. After an answer it hears no other.
        if (gone.asksForPage) main.post { cancel(root) }
        main.postDelayed({
            // A session ended elsewhere (replaced, a restart, a crash) is let go of here too, once its windows are gone.
            if (captured.none { it.session === gone.session }) end(gone.session, "closed") else read(gone.session)
        }, END_GRACE_MS)
    }

    /**
     * Without the window hook (a future Android that blocks it), [activity]'s DialogFragments are still
     * hidden: each one an open screen's extension starts is hidden and taken in from its start, before its
     * first frame. Plain dialogs then show as Android draws them.
     */
    fun watchFragments(activity: FragmentActivity) {
        activity.supportFragmentManager.registerFragmentLifecycleCallbacks(
            object : FragmentManager.FragmentLifecycleCallbacks() {
                override fun onFragmentStarted(fm: FragmentManager, f: Fragment) {
                    val window = (f as? DialogFragment)?.dialog?.window ?: return
                    val root = window.decorView
                    // Started again (the app came back from the background): taken in, being sorted, or kept
                    // already. A kept one sorted again would replace itself, its same words dismissing it.
                    if (captured.any { it.root === root } || root in sorting || root in parkedPages || kept.find { it.root === root } != null) return
                    val params = window.attributes
                    adding(root, params)
                    // Taken in, or hidden to be sorted: it takes the hidden parameters before its first frame.
                    if (!Hiding.isHidden(params)) return
                    // The window exists already; it takes the hidden parameters before its first frame.
                    window.attributes = params
                    // By the fragment's own callbacks its dialog is gone (onDestroyView clears it): the
                    // window's removal says it closed.
                    root.addOnAttachStateChangeListener(
                        object : View.OnAttachStateChangeListener {
                            override fun onViewAttachedToWindow(view: View) = Unit

                            override fun onViewDetachedFromWindow(view: View) {
                                view.removeOnAttachStateChangeListener(this)
                                removed(view)
                            }
                        },
                    )
                }
            },
            true,
        )
    }

    private fun capturedOwner(token: IBinder?): File? =
        token?.let { t -> captured.firstOrNull { it.root.windowToken === t }?.session?.plugin }

    /**
     * Whose a dialog of Compose is: [root] lives as long as the screen that it was made in. If none of the windows says so,
     * it's the one extension that has such a screen.
     */
    private fun composeOwner(root: View): File? {
        val lives = ComposeScreens.livesIn(root).ifEmpty { return null }
        val windows = ArrayList<Pair<View, File>>()
        captured.asReversed().mapTo(windows) { it.root to it.owner.plugin }
        sorting.mapTo(windows) { it.key to it.value }
        parkedPages.mapTo(windows) { it.key to it.value.plugin }
        kept.find { windows += it.root to it.owner.plugin; false }
        val drawn = windows.map { (window, plugin) -> ComposeScreens.livesIn(window) to plugin }.filter { it.first.isNotEmpty() }
        return drawn.firstOrNull { (its, _) -> its.any { it in lives } }?.second ?: drawn.map { it.second }.distinct().singleOrNull()
    }

    private fun screenOf(session: UiSession): Screen? = screens[session.plugin.absolutePath]?.takeIf { it.session === session }

    /** Reads [session]'s windows in [READ_MS], once however often it's asked meanwhile. */
    private fun read(session: UiSession) {
        if (session.ended || !scheduled.add(session.id)) return
        main.postDelayed({
            scheduled.remove(session.id)
            snapshot(session)
        }, READ_MS)
    }

    /** Reads every [POLL_MS] while the screen is open: an extension changes it by itself too (loads, timers). */
    private fun poll(session: UiSession) {
        if (session.ended || screenOf(session) == null) return
        read(session)
        main.postDelayed({ poll(session) }, POLL_MS)
    }

    private fun snapshot(session: UiSession) {
        val screen = screenOf(session) ?: return
        val windows = captured.filter { it.session === session }
        // Lists grow to hold every item; they're read once laid out again.
        if (windows.fold(false) { changed, w -> Lists.makeTall(w.root) or screen.compose.makeTall(w.root) || changed }) {
            read(session)
            return
        }
        val trees = windows.map { w ->
            screen.tree.window(
                w.id,
                w.kind,
                null,
                w.cancelable,
                w.root,
                Hiding.isHidden(w.params),
                fullScreen = w.params.flags and WindowManager.LayoutParams.FLAG_FULLSCREEN != 0,
                keepScreenOn = w.params.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON != 0,
                takesBack = w.takesBack,
                steps = w.steps,
            )
        }
        if (trees == screen.last) return
        screen.last = trees
        session.publish(trees)
    }

    /**
     * Closes [window] as Back does, or [force]d out at once. Back goes to the window's dialog itself: its own key listener
     * first (Phase 7c's §3), then the dialog, which closes only if it's cancelable (as a key it would reach no dialog under
     * Android 16's predictive back). A window still there once Back has settled isn't cancelable, and is published so,
     * unless its key listener or a callback of its extension's took Back. Forced, a dialog's window is dismissed through
     * its dialog, so its extension hears it (a game's Play call ends); only one that stays is removed outright. What a page
     * asks is answered no, or the page would wait for good, and with it every page of the app, which share one thread.
     */
    private fun dismiss(window: Captured, force: Boolean, asksKeys: Boolean = true) {
        val fragment = window.owner.fragment
        if (force) {
            if (fragment != null) {
                runCatching { fragment.dismissAllowingStateLoss() }
            } else {
                Dialogs.of(window.root)?.let { runCatching { if (window.asksForPage) it.cancel() else it.dismiss() } }
                if (window.root.isAttachedToWindow) {
                    runCatching { window.root.context.getSystemService(WindowManager::class.java).removeViewImmediate(window.root) }
                }
            }
            return
        }
        val steps = window.steps.count
        val isItsOwn = window.hasCallback || window.overridesBack
        followStep(window)
        val dialog = window.dialog
        if (dialog != null && asksKeys && Dialogs.keyBack(dialog)) return
        when {
            dialog != null -> @Suppress("DEPRECATION") dialog.onBackPressed()
            fragment != null -> if (fragment.isCancelable) fragment.dismissAllowingStateLoss()
            else -> {
                // Not a dialog's (a popup, a window of its own): its views take Back as a key.
                val (down, up) = Dialogs.backKeys()
                window.root.dispatchKeyEvent(down)
                window.root.dispatchKeyEvent(up)
            }
        }
        if (isItsOwn) return
        window.steps.leftAlone()
        main.postDelayed({
            val isSaid = window.staysOnBack && window.leftAlone
            if (window in captured && window.root.isAttachedToWindow && !isSaid && window.steps.count == steps) {
                window.staysOnBack = true
                window.leftAlone = true
                read(window.session)
            }
        }, SETTLE_MS)
    }

    /**
     * Sees whether the Back that goes to [window] now takes a page of it a step back in its own history, and tells the
     * app: it takes two Backs to one window for a wish to leave it, and one that did what it was for is none. It is seen
     * once the page before has come. A page that goes on again by itself holds nobody by that: in one row of Backs only a
     * step further back than all before counts.
     */
    private fun followStep(window: Captured) {
        val now = SystemClock.uptimeMillis()
        if (now - window.lastBack >= STEP_MS) window.furthestBack = historyOf(window)
        window.lastBack = now
        lookForStep(window, until = now + STEP_MS)
    }

    private fun lookForStep(window: Captured, until: Long) {
        main.postDelayed({
            if (window !in captured) return@postDelayed
            val at = historyOf(window)
            if (at < window.furthestBack) {
                window.furthestBack = at
                window.steps.took()
                window.staysOnBack = false
                window.leftAlone = false
                read(window.session)
            } else if (SystemClock.uptimeMillis() < until) {
                lookForStep(window, until)
            }
        }, SETTLE_MS)
    }

    /** Where the pages of [window] stand in their histories. */
    private fun historyOf(window: Captured) = pagesOf(window).sumOf { it.copyBackForwardList().currentIndex }

    private fun end(session: UiSession, reason: String) {
        if (screenOf(session) != null) screens.remove(session.plugin.absolutePath)
        captured.filter { it.session === session }.forEach { window -> pagesOf(window).forEach { staysBehind(it, window.owner.plugin) } }
        captured.removeAll { it.session === session }
        // Its pages' views go with the sheet: anything still lent goes back now.
        lent.values.filter { it.session == session.id }.forEach { slot ->
            (slot.page.parent as? ViewGroup)?.removeView(slot.page)
            lent.remove(slot.page)
            slot.putBack()
        }
        session.end(reason)
    }

    private fun View.isWithin(root: View): Boolean {
        var parent = this.parent
        while (parent is ViewGroup) {
            if (parent === root) return true
            parent = parent.parent
        }
        return false
    }

    private companion object {
        const val READ_MS = 50L
        const val SETTLE_MS = 300L

        /** For how long a Back is of the same row as the one before. */
        const val STEP_MS = StepsBack.ROW_MS
        const val POLL_MS = 500L
        const val END_GRACE_MS = 300L
        const val FORCE_AFTER_MS = 400L

        /** Two of a page's dialogs within this are one right after the other, and so many of them are a loop. */
        const val AT_ONCE_MS = 300L
        const val REFUSED_MAX = 20

        /** How long each more of a loop waits for its answer. */
        const val LATER_MS = 1000L

        /** A kept window's title, at most: its first words. */
        const val TITLE_MAX = 80
    }
}
