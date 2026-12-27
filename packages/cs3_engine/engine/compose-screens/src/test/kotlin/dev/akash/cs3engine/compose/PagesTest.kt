package dev.akash.cs3engine.compose

import android.content.Context
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.platform.ComposeView
import dev.akash.cs3engine.stubs.Ui
import java.lang.ref.WeakReference
import java.util.Collections
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** How a page lives, fails and goes, and the odd ways pages are written. */
class PagesTest {
    private val heard: MutableList<String> = Collections.synchronizedList(mutableListOf())
    private var rig: Rig? = null

    private fun open(page: @androidx.compose.runtime.Composable () -> Unit) = Rig { viewOf(it, page) }.also { rig = it }

    @AfterTest
    fun close() {
        rig?.close()
        assertFalse(onMain { Screens.isBusy }, "nothing of a page runs on")
    }

    @Test
    fun `what the page doesn't take goes back`() {
        val rig = open { StubbornPage() }
        rig.act(rig.id(kind = "switch"), "check", true)
        rig.act(rig.id(kind = "slider"), "slide", 80)
        rig.act(rig.id(kind = "field"), "text", "other")
        rig.until("as it was") { "switch \"\" on" !in rig.shown() && "25/100" in rig.shown() && "field \"fixed\"" in rig.shown() }
    }

    @Test
    fun `a page that fails ends alone, wherever it fails, and says so once`() {
        // A press that fails is the presser's to hear of, as with the older kind of screens.
        Rig { viewOf(it) { FailingPage("press") } }.use { rig -> assertFailsWith<IllegalStateException> { rig.press("Go") } }
        for (at in listOf("again", "work")) {
            val rig = Rig { viewOf(it) { FailingPage(at) } }
            rig.press("Go")
            rig.until("told") { rig.uncaught.isNotEmpty() }
            rig.until("empty") { "Here" !in rig.shown() }
            onMain {}
            assertEquals(listOf(at), rig.uncaught.map { it.message })
            rig.close()
        }
        val rig = Rig { context -> LinearLayout(context).apply { addView(TextView(context).apply { text = "Before" }); addView(viewOf(context) { FailingPage("first") }) } }
        rig.until("told") { rig.uncaught.isNotEmpty() }
        assertEquals(listOf<String?>("first"), rig.uncaught.map { it.message })
        assertEquals("page made", rig.uncaught.single().cause?.message, "whose page it is, should the error's own stack not say")
        rig.close()
        // The next one is none the worse.
        this.rig = Rig { viewOf(it) { LivingPage(heard::add) } }
        assertEquals("text \"Alive\"", this.rig!!.shown())
    }

    @Test
    fun `a page lives while its window shows, and starts anew in the next`() {
        val rig = open { LivingPage(heard::add) }
        assertEquals(listOf("came"), heard)
        rig.dismiss()
        rig.until("gone") { heard == listOf("came", "went") && !onMain { Screens.isBusy } }
        rig.show()
        rig.until("there again") { heard.size == 3 }
        assertEquals("text \"Alive\"", rig.shown())
    }

    @Test
    fun `a page goes when its view is taken out, and comes with one put in`() {
        lateinit var frame: FrameLayout
        lateinit var page: View
        val rig = Rig { context -> FrameLayout(context).also { frame = it; it.addView(TextView(context).apply { text = "Mine" }) } }.also { rig = it }
        onMain { page = viewOf(frame.context) { LivingPage(heard::add) }; frame.addView(page) }
        rig.until("came") { heard == listOf("came") }
        assertEquals("column\n  text \"Mine\"\n  text \"Alive\"", rig.shown())
        onMain { frame.removeView(page) }
        rig.until("gone") { heard == listOf("came", "went") }
        assertEquals("text \"Mine\"", rig.shown())
    }

    @Test
    fun `content that is set again takes the place of the first`() {
        lateinit var view: ComposeView
        val rig = Rig { context -> (viewOf(context) { LivingPage(heard::add) } as ComposeView).also { view = it } }.also { rig = it }
        onMain { view.setContent { LivingPage { heard += "second $it" } } }
        rig.until("changed") { heard == listOf("came", "went", "second came") }
        assertEquals("text \"Alive\"", rig.shown())
    }

    @Test
    fun `a dialog that only its button closes stays, and Back goes a step inside it`() {
        val rig = open { AskingPage(heard::add) }
        assertTrue(rig.takesBack, "its handler is always there")
        rig.press("Ask")
        rig.until("asked") { rig.windowCount == 2 }
        assertFalse(rig.takesBack, "the page's isn't the dialog's")
        rig.back()
        rig.press("Details")
        rig.untilShown("text \"Details\"")
        assertTrue(rig.takesBack)
        rig.back()
        rig.untilShown("text \"Short\"")
        assertFalse(rig.takesBack)
        assertEquals(2, rig.windowCount)
        assertEquals(emptyList(), heard, "neither the page nor the dialog was asked")
        rig.press("Done")
        rig.until("closed") { rig.windowCount == 1 }
        rig.back()
        assertEquals(listOf("page"), heard)
    }

    @Test
    fun `a page's dialog goes with its screen, without a word to the page`() {
        val rig = open { OpenDialogPage(heard = heard::add) }
        rig.until("both") { rig.windowCount == 2 }
        assertEquals("text heading \"Over it\"", rig.shown())
        assertEquals("text \"Under it\"", rig.shown(window = 0))
        assertEquals(onMain { Ui.windows().map { it.owner } }, rig.told, "the engine heard of the page first, for the app draws the last one")
        rig.dismiss()
        rig.until("none") { rig.windowCount == 0 }
        assertEquals(emptyList(), heard)
    }

    @Test
    fun `a dialog that closes beside it, or by Back alone, asks its page`() {
        for ((back, outside) in listOf(false to true, true to false)) {
            // Its own list: the page hears of the end of its screen too.
            val asked: MutableList<String> = Collections.synchronizedList(mutableListOf())
            Rig { viewOf(it) { OpenDialogPage(back, outside, asked::add) } }.use { rig ->
                rig.until("both") { rig.windowCount == 2 }
                rig.back()
                assertEquals(listOf("dismissed"), asked.toList(), "Back $back, beside $outside")
            }
        }
    }

    @Test
    fun `what comes right after a change meets the page with it`() {
        val rig = open { LateValuesPage(heard::add) }
        val field = rig.id(kind = "field")
        rig.actAtOnce(field, "text" to "new", "submit" to null)
        rig.untilShown("field \"new\"")
        // The words that the page still shows, typed again.
        rig.actAtOnce(field, "text" to "newer", "text" to "new", "submit" to null)
        rig.act(rig.id(kind = "slider"), "slide", 75)
        assertEquals(listOf("done new", "done new", "finished 0.75"), heard)
    }

    @Test
    fun `a page that a press opens doesn't take its own values for the person's`() {
        val rig = open { LateValuesPage(heard::add) }
        rig.dismiss()
        rig.until("gone") { !onMain { Screens.isBusy } }
        onMain { Ui.acting { rig.dialog.show() } }
        rig.untilShown("33/100")
        assertEquals(emptyList(), heard)
    }

    @Test
    fun `a press that fails leaves its switch as the page has it, and what takes no words is off`() {
        val rig = open { OddPage() }
        val page = "column\n  switch \"\"\n  field \"fixed\" multiline off\n  slider 0/100"
        assertEquals(page, rig.shown())
        assertFailsWith<IllegalStateException> { rig.act(rig.id(kind = "switch"), "check", true) }
        rig.until("as it was") { rig.shown() == page }
    }

    @Test
    fun `rows that change places keep their numbers`() {
        val rig = open { MovingPage() }
        fun boxes() = (0..2).map { rig.id(kind = "checkbox", nth = it) }
        val before = boxes()
        rig.press("Turn")
        rig.until("turned") { boxes() != before }
        assertEquals(listOf(before[2], before[0], before[1]), boxes())
        rig.press("Drop")
        rig.until("dropped") { "three" !in rig.shown() }
        assertEquals(before[0], rig.id(kind = "checkbox"))
        assertTrue(rig.shown().endsWith("text \"two\"\n    checkbox \"\" on"))
    }

    @Test
    fun `a page that is never at rest is drawn thirty times a second at most, and ends with its window`() {
        val rig = open { RestlessPage() }
        fun frames() = rig.shown().filter(Char::isDigit).toInt()
        Thread.sleep(500)
        val since = System.nanoTime()
        val first = frames()
        Thread.sleep(1_000)
        val more = frames() - first
        // A busy computer sleeps for longer.
        val ms = (System.nanoTime() - since) / 1_000_000
        assertTrue(more in 5..ms / 32 + 2, "$more frames in $ms ms")
        rig.dismiss()
        rig.until("ended") { !onMain { Screens.isBusy } }
    }

    @Test
    fun `sliders of every range`() {
        val rig = open { SlidersPage() }
        assertEquals(listOf("50/100", "1/4", "40/120", "50/100"), Regex("\\d+/\\d+").findAll(rig.shown()).map { it.value }.toList())
        rig.act(rig.id(kind = "slider"), "slide", 75)
        rig.untilShown("text \"share 0.75\"")
        rig.act(rig.id(kind = "slider", nth = 1), "slide", 3)
        rig.untilShown("text \"quarters 0.75\"")
        rig.act(rig.id(kind = "slider", nth = 2), "slide", 41)
        rig.untilShown("text \"seconds 41.0\"")
        rig.act(rig.id(kind = "slider", nth = 3), "slide", 0)
        rig.untilShown("text \"below -10.0\"")
    }

    @Test
    fun `a slider's own number isn't written twice`() {
        val rig = open { NumbersPage() }
        fun page(number: Int) = """
            column
              text "Results"
              slider label="Results" $number/60
              text "Pages"
              slider label="Pages" $number/60
              text "Tries"
              slider label="Tries" $number/60
              row
                text "Wait"
                text "$number s"
              slider label="Wait" $number/60
        """.trimIndent()
        assertEquals(page(20), rig.shown())
        rig.act(rig.id(kind = "slider", nth = 1), "slide", 35)
        rig.untilShown("35 s")
        assertEquals(page(35), rig.shown())
    }

    @Test
    fun `a field for a secret is one, by its dots or by its keyboard`() {
        val fields = open { SecretsPage() }.shown().lines().filter { "field" in it }
        assertEquals(listOf("password", "password", "password", "password", "number", "url", "multiline"), fields.map { it.substringAfterLast("\" ") })
    }

    @Test
    fun `what takes a tap does, and only that`() {
        val rig = open { TapsPage(heard::add) }
        assertEquals(
            """
            column
              row!
                text "Row"
                text "Line one  ·  Line two"
              row
                column!
                  text "Both"
                switch "" on
              button "Link"
              row! off
                text "Off"
            """.trimIndent(),
            rig.shown(),
        )
        rig.act(rig.row("Row"), "click")
        rig.press("Link")
        rig.act(rig.row("Off"), "click")
        rig.act(rig.row("Both"), "click")
        rig.act(rig.id(kind = "switch"), "check", false)
        assertEquals(listOf("row", "link", "words", "switch false"), heard.toList())
    }

    /** What a page that has come and gone was made of: its view, and a thing its code holds. */
    private fun gone(): List<WeakReference<Any>> {
        val held = Any()
        lateinit var view: View
        val rig = Rig { context -> viewOf(context) { AskingPage { held.hashCode() } }.also { view = it } }
        rig.press("Ask")
        rig.until("asked") { rig.windowCount == 2 }
        rig.close()
        return listOf(WeakReference(view), WeakReference(held))
    }

    @Test
    fun `nothing holds a page that has closed`() {
        val gone = gone()
        val never = onMain { WeakReference<Any>(viewOf(Context()) { LivingPage {} }) }
        // An extension's own work may change a state after its page has closed.
        val later = onMain {
            val state = mutableStateOf("before")
            Snapshot.notifyObjectsInitialized()
            state.value = "after"
            WeakReference<Any>(state)
        }
        for (i in 0 until 50) {
            System.gc()
            if ((gone + never + later).all { it.get() == null }) break
            Thread.sleep(50)
        }
        assertEquals(listOf(null, null), gone.map { it.get() })
        assertNull(never.get(), "one that never showed")
        assertNull(later.get(), "a state that changed with no page open")
    }
}
