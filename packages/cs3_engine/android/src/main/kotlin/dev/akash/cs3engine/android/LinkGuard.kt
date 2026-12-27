package dev.akash.cs3engine.android

import android.content.Intent
import androidx.core.content.IntentCompat
import java.io.File

/**
 * Keeps the browser from coming up by itself: a web page an extension's code opens goes to the app, as it does on
 * the JVM engines (JvmPlatform), and the app opens it at once only from the extension's own screen; otherwise it
 * offers it. Both contexts extensions start activities from ask here (ExtensionHostApplication, CloudStream's
 * MainActivity). Every other intent goes to Android.
 */
object LinkGuard {
    @Volatile
    private var calling: () -> File? = { null }

    @Volatile
    private var opened: (plugin: File, url: String) -> Unit = { _, _ -> }

    /** Set when the engine starts: whose code is calling, asked of web pages only, and who hears of the page it opened. */
    fun start(calling: () -> File?, opened: (plugin: File, url: String) -> Unit) {
        this.calling = calling
        this.opened = opened
    }

    /** For tests: as before [start]. */
    fun reset() = start({ null }, { _, _ -> })

    /** Whether [intent] opens a web page and an extension's code asks for it: the app has it then, and Android doesn't get it. */
    fun take(intent: Intent?): Boolean {
        val url = pageIn(intent) ?: return false
        val plugin = calling() ?: return false
        opened(plugin, url)
        return true
    }

    /**
     * The address of the web page [intent] opens, itself or through a chooser. One that names an app (a component or
     * a package) or another type than a page's is for that app, or for a player: a film has an https address too.
     */
    private fun pageIn(intent: Intent?): String? = when {
        intent == null -> null
        intent.action == Intent.ACTION_CHOOSER ->
            pageIn(IntentCompat.getParcelableExtra(intent, Intent.EXTRA_INTENT, Intent::class.java))
        intent.action != Intent.ACTION_VIEW || intent.component != null || intent.`package` != null -> null
        intent.type !in PAGE_TYPES || intent.data?.scheme?.lowercase() !in WEB -> null
        else -> intent.dataString
    }

    private val WEB = setOf("http", "https")
    private val PAGE_TYPES = setOf(null, "text/html")
}
