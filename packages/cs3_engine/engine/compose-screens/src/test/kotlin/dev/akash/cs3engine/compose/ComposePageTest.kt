package dev.akash.cs3engine.compose

import android.content.Context
import dev.akash.cs3test.compose.ComposePage
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The test extension's page, compiled against Android's Compose: what the app gets to draw, and what a press does. */
class ComposePageTest {
    private val prefs = Context().getSharedPreferences("compose_page", 0)
    private var closed = 0
    private lateinit var rig: Rig

    @BeforeTest
    fun open() {
        prefs.edit().clear().commit()
        rig = Rig { context -> viewOf(context) { ComposePage(prefs) { closed++ } } }
    }

    @AfterTest
    fun close() {
        rig.close()
        assertEquals(emptyList(), rig.uncaught)
    }

    @Test
    fun `it's drawn as words and controls`() {
        assertEquals(
            """
            column
              row
                column
                  text heading "Compose settings"
                  text "Every kind of control"
                iconButton label="✕"
              text heading "Switches"
              row
                text "🔔 Sounds"
                text "When a film is found"
                switch "" on
              row
                text "Dark posters"
                switch ""
              row
                text "Newest first"
                checkbox ""
              row
                text "Fast"
                radio "" on
              row
                text "Careful"
                radio ""
              row
                button "SD"
                button "HD"
                button "4K"
              text "Quality: HD"
              text "Timeout: 30 s"
              slider label="Timeout: 30 s" 30/60
              text "Name"
              field "" hint="What the list is called"
              text "The name of the list"
              text "Secret word"
              field "" password
              button "Show"
              row!
                text "📁 More"
                text "Opens a page inside this one"
              row
                button "Look"
                button "Reset"
              text "Nothing looked for yet"
              text "One of the older kind, in 9 letters"
            """.trimIndent(),
            rig.shown(),
        )
    }

    @Test
    fun `a switch turns, also one that its row turns, and is kept`() {
        val sounds = rig.id(kind = "switch")
        rig.act(sounds, "check", false)
        rig.until("off") { "switch \"\" on" !in rig.shown() }
        assertFalse(prefs.getBoolean("sounds", true))
        val dark = rig.id(kind = "switch", nth = 1)
        rig.act(dark, "check", true)
        rig.untilShown("Posters are darker now.")
        assertTrue(prefs.getBoolean("dark_page", false))
        assertEquals(listOf(sounds, dark), listOf(rig.id(kind = "switch"), rig.id(kind = "switch", nth = 1)), "the same things as before, for the app")
        rig.act(dark, "check", false)
        rig.until("gone") { "darker" !in rig.shown() }
    }

    @Test
    fun `one of several is picked`() {
        rig.act(rig.id(kind = "radio", nth = 1), "check", true)
        rig.untilShown("text \"Careful\"\n    radio \"\" on")
        // The press moves the one, and the page's next frame the other.
        rig.untilShown("text \"Fast\"\n    radio \"\"\n")
        assertEquals("Careful", prefs.getString("page_mode", null))
        rig.press("4K")
        rig.untilShown("Quality: 4K")
    }

    @Test
    fun `a slider goes by the page's steps, and says so when it's let go`() {
        rig.act(rig.id(kind = "slider"), "slide", 43)
        rig.untilShown("slider label=\"Timeout: 45 s\" 45/60")
        rig.until("kept") { prefs.getInt("page_timeout", 0) == 45 }
        // Less than a step up or down still moves it.
        rig.act(rig.id(kind = "slider"), "slide", 46)
        rig.untilShown("50/60")
        rig.act(rig.id(kind = "slider"), "slide", 0)
        rig.untilShown("Timeout: 5 s")
    }

    @Test
    fun `words are typed, as the page takes them`() {
        val name = rig.id(kind = "field")
        rig.act(name, "text", "Our own list of films")
        rig.untilShown("field \"Our own list\"")
        rig.untilShown("At most 12 letters")
        rig.act(name, "submit")
        rig.until("kept") { prefs.getString("page_name", "") == "Our own list" }
        // This one waits for a press before it says anything.
        rig.act(rig.id(kind = "field", nth = 1), "text", "open")
        rig.untilShown("4 letters")
        rig.untilShown("The name of the list")
        rig.press("Show")
        rig.untilShown("button \"Hide\"")
        rig.untilShown("field \"open\" password")
    }

    @Test
    fun `a page inside the page opens, and Back leaves it first`() {
        assertFalse(rig.takesBack)
        rig.act(rig.row("📁 More"), "click")
        rig.untilShown("Nothing to choose here.")
        assertEquals(
            """
            column
              row
                iconButton label="‹"
                column
                  text heading "More"
                  text "A page inside the page"
                iconButton label="✕"
              text "Nothing to choose here."
            """.trimIndent(),
            rig.shown(),
        )
        assertTrue(rig.takesBack)
        rig.back()
        rig.untilShown("Compose settings")
        assertFalse(rig.takesBack, "the next Back closes it")
        assertTrue(rig.dialog.isShowing)
        rig.back()
        assertFalse(rig.dialog.isShowing)
        assertEquals(0, closed)
    }

    @Test
    fun `work in the background shows what it found`() {
        rig.press("Look")
        rig.untilShown("Looking…")
        rig.untilShown("3 found")
    }

    @Test
    fun `a dialog is a window of its own`() {
        rig.act(rig.id(kind = "switch"), "check", false)
        rig.press("Reset")
        rig.until("asked") { rig.windowCount == 2 }
        assertEquals(
            """
            column
              text heading "Reset everything?"
              text "The page goes back to how it came."
              row
                button "Keep"
                button "Reset all"
            """.trimIndent(),
            rig.shown(),
        )
        rig.press("Keep")
        rig.until("closed") { rig.windowCount == 1 }
        rig.press("Reset")
        rig.until("asked again") { rig.windowCount == 2 }
        rig.back()
        rig.until("closed by Back") { rig.windowCount == 1 }
        rig.press("Reset")
        rig.until("asked once more") { rig.windowCount == 2 }
        rig.press("Reset all")
        rig.untilShown("text \"Reset\"")
        assertTrue(prefs.all.isEmpty())
    }

    @Test
    fun `its own button closes the screen`() {
        rig.press("✕")
        assertEquals(1, closed)
    }
}
