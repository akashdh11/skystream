package dev.akash.cs3engine.ui

import kotlin.test.Test
import kotlin.test.assertEquals

class StepsBackTest {
    private var now = 10_000L
    private val steps = StepsBack { now }
    private var ids = 0

    /** A window that says [words], by views that are new each time. */
    private fun page(vararg words: String): Map<String, Any?> =
        mapOf("id" to ids++, "kind" to "column", "children" to words.map { mapOf("id" to ids++, "kind" to "text", "text" to it) })

    /** A Back on the page [from], which shows [to] a moment later. */
    private fun back(from: String, to: String) {
        steps.asked(page(from))
        steps.shows(page(from))
        now += 100
        steps.shows(page(to))
    }

    @Test
    fun `each page that a Back leads to is a step`() {
        back("a film's episode", "a film")
        assertEquals(1, steps.count)
        back("a film", "all films")
        assertEquals(2, steps.count)
    }

    @Test
    fun `a page that takes Back and does nothing by it is none, whichever views say it`() {
        repeat(3) { back("wait", "wait") }
        assertEquals(0, steps.count)
    }

    @Test
    fun `what changes without a Back is none`() {
        steps.shows(page("loading"))
        steps.shows(page("films"))
        back("films", "start")
        steps.shows(page("start", "news"))
        assertEquals(1, steps.count)
    }

    @Test
    fun `what comes three seconds after the Back isn't its doing`() {
        steps.asked(page("wait"))
        now += StepsBack.ROW_MS
        steps.shows(page("done"))
        assertEquals(0, steps.count)
    }

    @Test
    fun `a page that goes to and fro holds nobody, and a later row begins anew`() {
        back("one", "two")
        repeat(5) {
            back("two", "one")
            back("one", "two")
        }
        assertEquals(1, steps.count)
        now += StepsBack.ROW_MS
        back("two", "one")
        assertEquals(2, steps.count)
    }

    @Test
    fun `a clock or a bar in a page that swallows Back is no step`() {
        fun loading(done: Int) = mapOf("id" to 1, "kind" to "column", "children" to listOf(
            mapOf("id" to 2, "kind" to "text", "text" to "Loading, $done% " + ".".repeat(done % 4)),
            mapOf("id" to 3, "kind" to "progress", "value" to done, "max" to 100),
        ))
        repeat(30) {
            steps.asked(loading(it))
            now += 100
            steps.shows(loading(it + 1))
        }
        assertEquals(0, steps.count)
    }

    @Test
    fun `a page whose words change by themselves holds nobody for long`() {
        val words = List(31) { "news " + "x".repeat(it) }
        repeat(30) { back(words[it], words[it + 1]) }
        assertEquals(8, steps.count)
    }

    @Test
    fun `nor for long where they wait between their Backs`() {
        val words = List(31) { "news " + "x".repeat(it) }
        repeat(30) {
            back(words[it], words[it + 1])
            now += StepsBack.ROW_MS
        }
        assertEquals(8, steps.count)
    }

    @Test
    fun `what comes after a Back that nobody took is no step`() {
        steps.asked(page("checking the server"))
        steps.leftAlone()
        now += 100
        steps.shows(page("loading films"))
        assertEquals(0, steps.count)
    }

    @Test
    fun `a Back that a web page's history tells of, and the title beside it too, is one step`() {
        back("a film", "all films")
        steps.took()
        assertEquals(1, steps.count)
        steps.asked(page("all films"))
        steps.took()
        steps.shows(page("start"))
        assertEquals(2, steps.count)
        steps.took()
        assertEquals(3, steps.count, "a page in the whole screen, whose Backs aren't noted")
    }

    @Test
    fun `a page that the person opens again is one to go back from again`() {
        repeat(12) {
            back("more", "start")
            now += 100
            steps.acted()
        }
        assertEquals(12, steps.count)
    }

    @Test
    fun `what a press brings after a Back that did nothing is no step`() {
        steps.asked(page("wait"))
        now += 100
        steps.acted()
        steps.shows(page("done"))
        assertEquals(0, steps.count)
    }
}
