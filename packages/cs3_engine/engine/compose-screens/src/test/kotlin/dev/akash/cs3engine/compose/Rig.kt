package dev.akash.cs3engine.compose

import android.app.Dialog
import android.content.Context
import android.content.Intent
import android.view.View
import androidx.activity.ComponentDialog
import dev.akash.cs3engine.stubs.MainThread
import dev.akash.cs3engine.stubs.Platform
import dev.akash.cs3engine.stubs.Ui
import dev.akash.cs3engine.ui.NodeIds
import dev.akash.cs3engine.ui.UiActions
import dev.akash.cs3engine.ui.UiTree
import java.util.Collections
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit

/** Runs [block] on the engine's main thread, as everything of a screen is run there. */
internal fun <T> onMain(block: () -> T): T {
    val result = CompletableFuture<T>()
    MainThread.post {
        try {
            result.complete(block())
        } catch (error: Throwable) {
            result.completeExceptionally(error)
        }
    }
    return try {
        result.get(20, TimeUnit.SECONDS)
    } catch (e: ExecutionException) {
        throw e.cause ?: e
    }
}

/** A dialog with a page in it, read and pressed as the app reads and presses any extension's screen. */
internal class Rig(page: (Context) -> View) : AutoCloseable {
    val uncaught: MutableList<Throwable> = Collections.synchronizedList(mutableListOf())
    private val ids = NodeIds()
    private val tree = UiTree(ids)
    val dialog: Dialog

    /** The windows in the order in which the engine heard of them: the app draws the last one on top. */
    val told: MutableList<Any> = Collections.synchronizedList(mutableListOf())

    init {
        Ui.setListener(object : Ui.Listener {
            override fun shown(window: Ui.Window) {
                told += window.owner
            }

            override fun dismissed(window: Ui.Window) {}
        })
        Platform.install(object : Platform.Host {
            override fun startActivity(context: Context, intent: Intent) {}
            override fun toast(text: CharSequence) {}
            override fun copy(text: CharSequence) {}
            override fun exit(status: Int) {}
            override fun uncaught(error: Throwable) {
                uncaught += error
            }
        })
        dialog = onMain { ComponentDialog(Context()).also { it.setContentView(page(it.context)) } }
        show()
    }

    fun show() = onMain { dialog.show() }

    fun dismiss() = onMain { dialog.dismiss() }

    fun back() = onMain { (Ui.windows().last().owner as Dialog).cs3Back() }

    /** Whether the page takes the next Back for a step of its own, as the app is told it. */
    val takesBack: Boolean get() = onMain { (Ui.windows().last().owner as Dialog).cs3TakesBack() }

    /** The windows' trees, the page's first. */
    private fun windows(): List<Map<String, Any?>?> = onMain { Ui.windows().map { tree.node(it.root) } }

    /** What the app gets to draw, a line for each thing: its kind, and what it says. Of the window on top, or of [window]. */
    fun shown(window: Int = -1): String {
        val windows = windows()
        val node = windows[if (window < 0) windows.lastIndex else window] ?: return ""
        return buildString { outline(node, "", this) }.trimEnd()
    }

    val windowCount: Int get() = onMain { Ui.windows().size }

    private fun outline(node: Map<String, Any?>, indent: String, out: StringBuilder) {
        out.append(indent).append(node["kind"])
        if (node["tappable"] == true && node["kind"] in setOf("row", "column", "text")) out.append("!")
        if (node["heading"] == true) out.append(" heading")
        listOf("text", "label", "hint").forEach { key -> node[key]?.let { out.append(if (key == "text") " \"$it\"" else " $key=\"$it\"") } }
        node["input"]?.takeIf { it != "text" }?.let { out.append(" ").append(it) }
        if (node["checked"] == true) out.append(" on")
        node["value"]?.let { out.append(" $it/${node["max"]}") }
        if (node["enabled"] == false) out.append(" off")
        out.append("\n")
        children(node).forEach { outline(it, "$indent  ", out) }
    }

    @Suppress("UNCHECKED_CAST")
    private fun children(node: Map<String, Any?>) = node["children"] as? List<Map<String, Any?>> ?: emptyList()

    private fun all(node: Map<String, Any?>): List<Map<String, Any?>> = listOf(node) + children(node).flatMap(::all)

    /** The number of the first thing called [name], or of the [nth] thing of the kind [kind]. */
    fun id(name: String? = null, kind: String? = null, nth: Int = 0): Int {
        val nodes = windows().last()?.let(::all) ?: emptyList()
        fun says(node: Map<String, Any?>) = name == null || node["text"] == name || node["label"] == name || node["hint"] == name
        val found = nodes.filter { (kind == null || it["kind"] == kind) && says(it) }.getOrNull(nth) ?: error("no $kind called $name in\n${shown()}")
        return found["id"] as Int
    }

    /** The number of the first thing that takes a tap and has [words] inside. */
    fun row(words: String): Int = windows().last()!!.let(::all)
        .last { it["tappable"] == true && all(it).any { inner -> inner["text"] == words } }["id"] as Int

    fun act(id: Int, action: String, value: Any? = null) {
        onMain { Ui.acting { UiActions.apply(ids.view(id)!!, action, value) } }
    }

    fun press(name: String) = act(id(name), "click")

    /** Several [actions] one right after the other, before anything else may run. */
    fun actAtOnce(id: Int, vararg actions: Pair<String, Any?>) = onMain {
        for ((action, value) in actions) Ui.acting { UiActions.apply(ids.view(id)!!, action, value) }
    }

    /** Waits until [test] holds, for what a page does in its own time. */
    fun until(what: String, test: () -> Boolean) {
        val end = System.nanoTime() + 5_000_000_000
        while (!test()) {
            check(System.nanoTime() < end) { "not $what:\n${shown()}\n${uncaught.joinToString("\n") { it.stackTraceToString() }}" }
            Thread.sleep(10)
        }
    }

    fun untilShown(text: String) = until("showing $text") { shown().contains(text) }

    override fun close() {
        onMain { Ui.windows().forEach { (it.owner as Dialog).dismiss() } }
        onMain {}
        Ui.setListener(null)
        Platform.install(null)
    }
}
