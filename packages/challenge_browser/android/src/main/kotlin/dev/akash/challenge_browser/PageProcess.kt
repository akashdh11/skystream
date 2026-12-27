package dev.akash.challenge_browser

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature

/**
 * The process that runs every page of the app: Android's WebView has one for all of them, and one thread in it. A page
 * whose script never ends keeps that thread, and every other page stays white. [watch] finds that out and ends the
 * process; Android starts another for the next page. Android 7, and weak devices of Android 8 to 10, run the pages in
 * the app itself, where nothing can end them.
 *
 * Android ends the app with the process unless the client of each page says that it is dealt with. That of a [Page]
 * does. Whoever holds other pages, as the extensions' engine does, has a say through [mayEnd].
 *
 * Main thread only.
 */
object PageProcess {
    /**
     * Whether the app outlives the end of the process now. It is asked right before that, and may ready its pages. It is
     * given [ready], which it may meet too and must leave alone.
     */
    var mayEnd: (ready: Collection<WebView>) -> Boolean = { true }

    /** The pages whose client says already that their end is dealt with: each [Page]'s, and those that only ask here. */
    internal val ready = mutableSetOf<WebView>()

    private val main = Handler(Looper.getMainLooper())

    /**
     * Sees whether the process answers [page], and ends it if it doesn't: as long as [isWanted], for a page nobody
     * waits for is no reason. A page of its own is asked before that, since [page] may be past answering for another
     * reason: its owner destroyed it, or it was just changing its document.
     */
    fun watch(page: WebView, isWanted: () -> Boolean = { true }) {
        if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_VIEW_RENDERER_TERMINATE) &&
            WebViewFeature.isFeatureSupported(WebViewFeature.GET_WEB_VIEW_RENDERER)
        ) {
            Watch(page, isWanted).ask(page, ANSWER_MS)
        }
    }

    private class Watch(private val page: WebView, private val isWanted: () -> Boolean) {
        private var isAnswered = false

        /** The page that only asks. */
        private var asker: WebView? = null

        /** How often the process could not be ended yet. */
        private var refused = 0

        fun ask(from: WebView, within: Long) {
            from.evaluateJavascript("0") { isAnswered = true }
            val due = SystemClock.uptimeMillis() + within
            main.postDelayed({ look(from, within, due) }, within)
        }

        private fun look(from: WebView, within: Long, due: Long) {
            when {
                isAnswered || !isWanted() -> over()
                // This process stood still itself, as in the background: the answer may be on its way.
                SystemClock.uptimeMillis() - due > LATE_MS -> ask(from, within)
                // Destroyed, or pages run in the app itself, as they do on Android 7 and on weak devices of Android 8 to 10.
                WebViewCompat.getWebViewRenderProcess(page) == null -> over()
                asker == null -> {
                    val own = WebView(page.context)
                    own.settings.javaScriptEnabled = true
                    own.webViewClient = Dies
                    asker = own
                    ready += own
                    ask(own, SURE_MS)
                }
                !mayEnd(ready) -> if (++refused < REFUSED_MAX) ask(from, ANSWER_MS) else over()
                else -> {
                    Log.i("pages", "a page keeps the process of all pages and doesn't answer: the process ends")
                    WebViewCompat.getWebViewRenderProcess(from)?.terminate()
                    over()
                }
            }
        }

        private fun over() {
            val own = asker ?: return
            asker = null
            ready -= own
            own.destroy()
        }
    }

    /** The client of a page that nobody misses. */
    private object Dies : WebViewClient() {
        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean = true
    }

    private const val ANSWER_MS = 5000L

    /** A page can work for some seconds without an end in between, on a slow device above all. */
    private const val SURE_MS = 10_000L
    private const val LATE_MS = 1000L
    private const val REFUSED_MAX = 12
}
