package dev.akash.cs3engine.ui

import android.os.SystemClock

/**
 * How many Backs a window's page took for a step of its own, for the app (`stepsBack`): it takes two Backs to one window
 * for a wish to leave it, and one that did what it was for is none.
 *
 * A step is a Back after which the window shows what it hasn't shown in this row of Backs. So a page that swallows Back
 * holds nobody, nor does one that goes to and fro. Nor does one that counts or fills a bar meanwhile: figures, signs and how
 * far a bar is aren't looked at. A page whose words change by themselves would, so only the first [MOST] count until the
 * person does something else in the screen. One Back is one step at most.
 * Main thread only.
 */
class StepsBack(private val clock: () -> Long = SystemClock::uptimeMillis) {
    var count = 0
        private set

    /** What the window showed in this row of Backs. */
    private val shown = HashSet<Int>()
    private var inRow = 0
    private var last = -ROW_MS
    private var waits = false
    private var isCounted = false

    /** A Back goes to the window now, whose page takes it: it shows [root], a node of [UiTree]. */
    fun asked(root: Map<String, Any?>) {
        val now = clock()
        if (now - last >= ROW_MS) shown.clear()
        last = now
        shown += contentOf(root)
        waits = true
        isCounted = false
    }

    /** Nobody took the last Back: what the window shows from now on isn't its doing. */
    fun leftAlone() {
        waits = false
    }

    /** The window shows [root] now: the last Back was a step, if that is new. */
    fun shows(root: Map<String, Any?>) {
        if (!waits) return
        if (clock() - last >= ROW_MS || inRow == MOST) {
            waits = false
        } else if (shown.add(contentOf(root))) {
            waits = false
            isCounted = true
            inRow++
            count++
        }
    }

    /** The person did something else in the screen: what comes now is its doing, and their next Back begins a row. */
    fun acted() {
        shown.clear()
        inRow = 0
        waits = false
    }

    /** A Back was a step for certain, whatever the window shows: a web page's own history says so. */
    fun took() {
        waits = false
        if (isCounted && clock() - last < ROW_MS) isCounted = false else count++
    }

    /** What a node and all under it say in words, whichever views say it. */
    private fun contentOf(node: Any?): Int = when (node) {
        is Map<*, *> -> node.entries.fold(1) { all, (key, value) -> if (key == "id" || key == "value") all else 31 * (31 * all + key.hashCode()) + contentOf(value) }
        is List<*> -> node.fold(2) { all, child -> 31 * all + contentOf(child) }
        is String -> node.filter(Char::isLetter).hashCode()
        else -> node.hashCode()
    }

    companion object {
        /** For how long the app counts a second Back as the first one's (`cloudStreamPatience`). */
        const val ROW_MS = 3_000L

        private const val MOST = 8
    }
}
