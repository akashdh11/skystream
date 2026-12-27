package dev.akash.cs3engine.compose

import androidx.compose.runtime.snapshots.ObserverHandle
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.platform.AbstractComposeView
import dev.akash.cs3engine.stubs.MainThread
import dev.akash.cs3engine.stubs.Platform
import dev.akash.cs3engine.stubs.Ui
import java.util.Collections
import java.util.IdentityHashMap
import java.util.WeakHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * The pages that are open, and the views that wait for their window to show. A page lives while its view is inside a showing
 * window: composed as the window shows, ended once the view has left it. With none open nothing of Compose runs, and
 * nothing here holds an extension's view, page or code. Main thread only.
 */
internal object Screens : Ui.Watcher {
    private val pages = IdentityHashMap<AbstractComposeView, Page>()
    private val waiting = Collections.newSetFromMap(WeakHashMap<AbstractComposeView, Boolean>())
    private val applyPosted = AtomicBoolean()

    /**
     * Hears when a state changes, from the first page on and for good: Compose keeps each changed state until somebody asks
     * for the changes, those too that an extension changes after its page has closed.
     */
    private var writes: ObserverHandle? = null

    fun isOpen(view: AbstractComposeView): Boolean = view in pages

    /** Whether any page is open. */
    val isBusy: Boolean get() = pages.isNotEmpty()

    /** [view] has a page: it opens now if its window shows, else as soon as it does. */
    fun wait(view: AbstractComposeView) {
        if (!MainThread.isMainThread()) {
            MainThread.post { wait(view) }
            return
        }
        if (view.isAttachedToWindow) return open(view)
        waiting += view
        Ui.setWatcher(this)
    }

    fun close(view: AbstractComposeView) {
        if (!MainThread.isMainThread()) {
            MainThread.post { close(view) }
            return
        }
        waiting -= view
        pages.remove(view)?.close()
        rest()
    }

    private fun open(view: AbstractComposeView) {
        if (view in pages) return
        waiting -= view
        if (writes == null) writes = Snapshot.registerGlobalWriteObserver { changed() }
        val page = Page(view)
        pages[view] = page
        Ui.setWatcher(this)
        try {
            page.open()
        } catch (error: Throwable) {
            close(view)
            // Told once the window that is just showing has shown: whoever hears it may end the screen.
            MainThread.post { failed(view, error) }
        }
    }

    /**
     * [error] in [view]'s page. Whose page it is, is read from its stack, which may be Compose's and ours alone (a value that
     * can't be shown): then it's told by where the view was made.
     */
    fun failed(view: AbstractComposeView, error: Throwable) {
        try {
            generateSequence(error) { it.cause }.take(MOST_CAUSES).last().initCause(view.madeFrom)
        } catch (e: IllegalStateException) {
            // It was made to have no cause.
        }
        Platform.host().uncaught(error)
    }

    /** The pages draw what they still have to: a press must meet each as it is by now. */
    override fun acts() = pages.values.toList().forEach { it.catchUp() }

    /** Whose window shows now, and whose no longer. */
    override fun look() {
        for (view in pages.keys.toList()) {
            if (view.isAttachedToWindow) continue
            close(view)
            // Put into a window again, it starts anew, as on Android.
            if (view.hasPage) wait(view)
        }
        for (view in waiting.toList()) if (view.isAttachedToWindow) open(view)
        rest()
    }

    private fun rest() {
        if (pages.isEmpty() && waiting.isEmpty()) Ui.setWatcher(null)
    }

    /** A state changed, on any thread: the pages hear of it on the main thread. */
    private fun changed() {
        if (applyPosted.compareAndSet(false, true)) {
            MainThread.post {
                applyPosted.set(false)
                Snapshot.sendApplyNotifications()
            }
        }
    }

    private const val MOST_CAUSES = 20
}
