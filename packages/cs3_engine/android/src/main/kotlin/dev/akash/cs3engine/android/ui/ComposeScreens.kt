package dev.akash.cs3engine.android.ui

import android.view.View
import android.view.ViewGroup
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.findViewTreeLifecycleOwner
import kotlin.math.roundToInt

/** The view that holds everything Compose draws in a window, and the one that a screen puts around it. */
private const val COMPOSE_ROOT = "androidx.compose.ui.platform.AndroidComposeView"
private const val COMPOSE_HOLDER = "androidx.compose.ui.platform.AbstractComposeView"

/** How tall such a view is made: room for some hundred rows. */
private const val TALL_DP = 6000

/**
 * The screens that extensions draw with Compose: to Android such a screen is one view without children. One of these belongs
 * to one open screen and ends with it. It says nothing about any other view, and as long as there is none of Compose's, no
 * class of Compose is loaded.
 */
internal class ComposeScreens {
    private val mirrors = HashMap<View, ComposeMirror>()

    /** Plain widgets that stand for what Compose draws in [view], as it is now. Null for every other view. */
    fun drawn(view: View): View? {
        if (view is MirrorPlace) return view.holder
        if (!isRoot(view)) return null
        return mirrorOf(view).read()
    }

    private fun mirrorOf(view: View) = mirrors.getOrPut(view) { ComposeMirror(view) }

    /** The view of the window that [widget], one of a mirror's, stands for a part of. Any other view is itself. */
    fun inWindow(widget: View): View = mirrors.entries.firstOrNull { it.value.has(widget) }?.key ?: widget

    /** Gives what Compose draws under [root] room for many rows. True when something changed (read again after the next layout). */
    fun makeTall(root: View): Boolean {
        // A dialog that has closed, while its screen stays.
        mirrors.keys.removeAll { !it.isAttachedToWindow }
        // Both, or the second waits for a reading of its own.
        return roots(root).fold(false) { changed, it -> hasGrown(it) or mirrorOf(it).makeRoom() || changed }
    }

    companion object {
        private fun isRoot(view: View) = view.javaClass.name == COMPOSE_ROOT

        private fun isHolder(view: View) = generateSequence<Class<*>>(view.javaClass) { it.superclass }.any { it.name == COMPOSE_HOLDER }

        private fun views(root: View, isOne: (View) -> Boolean): Sequence<View> = sequence {
            if (isOne(root)) {
                yield(root)
            } else if (root is ViewGroup) {
                for (index in 0 until root.childCount) root.getChildAt(index)?.let { yieldAll(views(it, isOne)) }
            }
        }

        private fun roots(root: View) = views(root, ::isRoot)

        /** Whether something under [root] is drawn with Compose. */
        fun isIn(root: View) = views(root, ::isHolder).any()

        /** The life that each of Compose's screens under [root] is bound to: a dialog has that of the screen it is over. */
        fun livesIn(root: View): List<LifecycleOwner> = views(root, ::isHolder).mapNotNull { it.findViewTreeLifecycleOwner() }.toList()

        /** What isn't a list gets the room that it asks for, which without this ends with the screen. */
        private fun hasGrown(root: View): Boolean {
            val holder = root.parent as? View ?: return false
            val height = (TALL_DP * root.resources.displayMetrics.density).roundToInt()
            if (holder.minimumHeight >= height) return false
            holder.minimumHeight = height
            holder.layoutParams = holder.layoutParams.apply { this.height = height }
            return true
        }
    }
}
