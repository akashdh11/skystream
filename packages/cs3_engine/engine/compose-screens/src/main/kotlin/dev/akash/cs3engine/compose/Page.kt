package dev.akash.cs3engine.compose

import androidx.activity.OnBackPressedCallback
import androidx.activity.OnBackPressedDispatcherOwner
import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.runtime.BroadcastFrameClock
import androidx.compose.runtime.Composition
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Recomposer
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.AbstractComposeView
import androidx.compose.ui.platform.LocalContext
import dev.akash.cs3engine.stubs.MainThread
import dev.akash.cs3engine.stubs.Ui
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.Runnable
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.util.IdentityHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.CoroutineContext

/**
 * One open page: its composition, with a recomposer of its own, so that a page that fails ends alone. After each batch
 * of changes its nodes are read and its views made ([PageReader], [PageViews]). Main thread only.
 */
internal class Page(private val view: AbstractComposeView) : PageViews.Person {
    private val root = Node()

    /** Back on the window the page is in: the page's own `BackHandler`s come first, as long as one wants it. */
    private val back: OnBackPressedCallback = object : OnBackPressedCallback(false) {
        override fun handleOnBackPressed() {
            did { steps.take() }
        }
    }
    private val steps = BackSteps { back.isEnabled = it }
    private val framePosted = AtomicBoolean()
    private val clock = BroadcastFrameClock { wantFrame() }

    @Volatile
    private var lastFrame = 0L
    private val turns = Turns()
    private val scope = CoroutineScope(Job() + turns + clock + CoroutineExceptionHandler { _, error -> fail(error) })
    private val recomposer = Recomposer(scope.coroutineContext)
    private val composition = Composition(NodeApplier(root) { present() }, recomposer)
    private val views = PageViews(view.context, this)
    private val dialogs = IdentityHashMap<Node, PageDialog>()
    private var focused: Node? = null
    private var settling = false
    private var closed = false

    private fun window(): OnBackPressedDispatcherOwner? {
        val root = view.rootView
        return Ui.windows().lastOrNull { it.root === root }?.owner as? OnBackPressedDispatcherOwner
    }

    fun open() {
        window()?.onBackPressedDispatcher?.addCallback(back)
        scope.launch(start = CoroutineStart.UNDISPATCHED) { recomposer.runRecomposeAndApplyChanges() }
        composition.setContent {
            CompositionLocalProvider(LocalContext provides view.context, LocalBackSteps provides steps) { view.Content() }
        }
    }

    fun close() {
        if (closed) return
        closed = true
        back.remove()
        // The page's own code runs once more here (onDispose): it may fail, and the rest still goes.
        try {
            composition.dispose()
        } catch (error: Throwable) {
            Screens.failed(view, error)
        }
        recomposer.cancel()
        scope.cancel()
        dialogs.values.toList().forEach { it.close() }
        dialogs.clear()
        view.removeAllViews()
    }

    private fun fail(error: Throwable) {
        Screens.failed(view, error)
        Screens.close(view)
    }

    private fun present() {
        if (closed) return
        val reader = PageReader()
        views.show(reader.read(root.children), view)
        tellFocus(root)
        val alerts = reader.alerts
        dialogs.keys.filter { node -> alerts.none { it === node } }.forEach { dialogs.remove(it)?.close() }
        var i = 0
        // A dialog's own content may hold another: read, it joins the end of the list.
        while (i < alerts.size) {
            val node = alerts[i++]
            val dialog = dialogs.getOrPut(node) { PageDialog(view, node, this) }
            views.show(reader.read(node.children), dialog.content)
            dialog.open()
        }
    }

    /** A page hears once how the focus stands with each thing that asks, as Compose tells it. */
    private fun tellFocus(node: Node) {
        if (!node.focusTold) {
            node.focusTold = true
            node.focusHeard.forEach { it.heard(Focus.None) }
        }
        node.children.forEach(::tellFocus)
    }

    override fun did(action: () -> Unit) {
        if (closed) return
        try {
            action()
        } finally {
            settle()
        }
    }

    /** A page that doesn't take a press keeps its own value: the view, which moved with the press, goes back. */
    private fun settle() {
        if (settling) return
        settling = true
        MainThread.postDelayed({
            settling = false
            catchUp()
            present()
        }, SETTLE_MS)
    }

    /**
     * What has changed and isn't drawn yet is drawn now, as it is long before a person's next touch on Android: here two
     * presses may come as one (the words of a field, then its Enter). A page that is never at rest holds nobody up.
     */
    override fun catchUp() {
        for (i in 0 until FRAMES_AT_ONCE) {
            if (closed) return
            Snapshot.sendApplyNotifications()
            turns.take()
            if (closed || !recomposer.hasPendingWork) return
            frame()
        }
    }

    /** The person is in [node], a field: it hears a press, which some pages wait for before they take words, and the focus. */
    override fun focus(node: Node) {
        if (focused === node) return
        focused?.let { tell(it, Focus.None, Focus.None) }
        focused = node
        (node.part as? Field)?.interactions?.let { heard ->
            val press = PressInteraction.Press(Offset.Zero)
            heard.tryEmit(press)
            heard.tryEmit(PressInteraction.Release(press))
            heard.tryEmit(FocusInteraction.Focus())
        }
        tell(node, Focus.Here, Focus.Inside)
    }

    private fun tell(node: Node, here: Focus, around: Focus) {
        node.focusHeard.forEach { it.heard(here) }
        var parent = node.parent
        while (parent != null) {
            parent.focusHeard.forEach { it.heard(around) }
            parent = parent.parent
        }
    }

    /** Somebody waits for a frame: at most one every [FRAME_MS], which is as often as the app reads a screen anyway. */
    private fun wantFrame() {
        if (!framePosted.compareAndSet(false, true)) return
        val since = (System.nanoTime() - lastFrame) / 1_000_000
        MainThread.postDelayed({
            framePosted.set(false)
            frame()
        }, (FRAME_MS - since).coerceIn(0, FRAME_MS))
    }

    private fun frame() {
        lastFrame = System.nanoTime()
        clock.sendFrame(lastFrame)
    }

    /** Everything of a page runs as a task of the engine's main thread, one after the other; or, with [take], what waits runs now. */
    private class Turns : CoroutineDispatcher() {
        private val waiting = ConcurrentLinkedQueue<Runnable>()

        override fun dispatch(context: CoroutineContext, block: Runnable) {
            waiting += block
            MainThread.post { waiting.poll()?.run() }
        }

        /** What comes in meanwhile waits for its own turn. */
        fun take() = repeat(waiting.size) { waiting.poll()?.run() }
    }

    private companion object {
        const val FRAME_MS = 32L
        const val SETTLE_MS = 100L
        const val FRAMES_AT_ONCE = 3
    }
}
