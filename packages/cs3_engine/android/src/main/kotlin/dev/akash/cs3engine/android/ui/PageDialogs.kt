package dev.akash.cs3engine.android.ui

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import dev.akash.cs3engine.ui.NodeIds
import dev.akash.cs3engine.ui.UiTree
import java.net.URL

/**
 * Android's own dialogs for what a page asks: `alert`, `confirm`, `prompt` and "leave this page?", when the page's client
 * leaves them to it. No extension's code is on the stack then, and Android doesn't say which page asks: an extension's, or
 * one of SkyStream's own (a site check, a sign-in).
 */
internal object PageDialogs {
    /** What shows them in Android's WebView, on every version since 7. */
    private const val HELPER = "android.webkit.JsDialogHelper"

    /** Whether the window being added now is one. */
    fun isAdding(): Boolean = Throwable().stackTrace.any { it.className == HELPER }

    /** The pages in [root]. */
    fun pagesIn(root: View): List<WebView> = when (root) {
        is WebView -> listOf(root)
        is ViewGroup -> (0 until root.childCount).flatMap { pagesIn(root.getChildAt(it)) }
        else -> emptyList()
    }

    /**
     * Those of [pages] at the site in the title of [dialog], which is Android's own word, while the text under it is the
     * page's. None says nothing: a page an extension writes itself is at no site, a frame names its own, and "leave this
     * page?" names none.
     */
    fun <P> named(dialog: View, pages: Map<WebView, P>): Collection<P> {
        val title = titleIn(dialog) ?: return emptyList()
        return pages.filterKeys { titleOf(it, dialog) == title }.values
    }

    /** Whether [dialog] asks "leave this page?": it has no field, and Android's title. */
    @SuppressLint("DiscouragedApi")
    fun isLeaving(dialog: View): Boolean {
        val words = dialog.resources.getIdentifier("js_dialog_before_unload_title", "string", "android")
        return words != 0 && titleIn(dialog) == dialog.context.getString(words)
    }

    private fun titleIn(dialog: View): String? = UiTree(NodeIds()).wordsOf(dialog).firstOrNull()

    /** Whether a person sees [page]: SkyStream's own work in a host that lets everything through until one has to be shown. */
    fun isSeen(page: WebView): Boolean =
        page.isShown && generateSequence<View>(page) { it.parent as? View }.none { it.alpha == 0f }

    /** The activity that [context] is, or is made on. */
    tailrec fun activityOf(context: Context?): Activity? = when (context) {
        is Activity -> context
        is ContextWrapper -> activityOf(context.baseContext)
        else -> null
    }

    /**
     * The whole title Android gives a dialog of [page], in the words it takes from [dialog]'s context: "The page at
     * "https://films.example" says:". Null for a page at no site, whose title is no site's either.
     */
    @SuppressLint("DiscouragedApi")
    private fun titleOf(page: WebView, dialog: View): String? = runCatching {
        val site = URL(page.url).let { "${it.protocol}://${it.host}" }
        val words = dialog.resources.getIdentifier("js_dialog_title", "string", "android")
        dialog.context.getString(words, site)
    }.getOrNull()
}
