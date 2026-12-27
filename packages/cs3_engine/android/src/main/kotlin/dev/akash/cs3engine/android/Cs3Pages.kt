package dev.akash.cs3engine.android

import android.annotation.SuppressLint
import android.os.Debug
import android.webkit.WebView

/**
 * The extensions' pages among all others of the app: Android runs them all in one process, and a page of one extension
 * whose script never ends keeps the pages of everybody. The app has one watch over that process, `PageProcess` of
 * challenge_browser, and joins the two.
 */
object Cs3Pages {
    /** Sees whether the process still answers a page, as long as that is wanted, and ends it if it doesn't. */
    @JvmStatic
    var watch: (page: WebView, isWanted: () -> Boolean) -> Unit = { _, _ -> }

    /** Whether the app outlives the end of that process: `PageProcess.mayEnd`. [ready] are the app's own pages. Main thread. */
    @JvmStatic
    fun mayEnd(ready: Collection<WebView>): Boolean = Cs3EnginePlugin.pagesMayEnd(ready)

    /**
     * How many WebViews the app has, those of classes made from it and those that nobody holds any more among them; null
     * where Android doesn't say. Android 17 has a call for it, and those before one that isn't among its public ones.
     */
    @SuppressLint("DiscouragedPrivateApi", "PrivateApi")
    internal fun count(): Long? {
        val page = WebView::class.java
        return runCatching {
            Debug::class.java.getMethod("getInstanceCount", Class::class.java, Boolean::class.javaPrimitiveType).invoke(null, page, true) as Long
        }.recoverCatching {
            Debug::class.java.getMethod("countInstancesOfClass", Class::class.java).invoke(null, page) as Long
        }.getOrNull()
    }
}
