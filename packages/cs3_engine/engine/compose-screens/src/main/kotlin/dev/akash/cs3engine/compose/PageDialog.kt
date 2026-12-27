package dev.akash.cs3engine.compose

import android.widget.LinearLayout
import androidx.activity.ComponentDialog
import androidx.compose.ui.platform.AbstractComposeView
import dev.akash.cs3engine.stubs.Ui

/**
 * A dialog a page shows, as a window of its own, which the app draws as any alert. Whether it's open is the page's to say:
 * Back only asks the page, and closed in any other way (its screen ends) it tells the page.
 */
internal class PageDialog(private val page: AbstractComposeView, private val node: Node, private val person: PageViews.Person) : ComponentDialog(page.context) {
    val content = LinearLayout(page.context).apply { orientation = LinearLayout.VERTICAL }
    private var closing = false
    private val alert get() = node.part as? Alert

    init {
        setContentView(content)
        setOnDismissListener { if (!closing) ask() }
    }

    override fun cs3Kind(): String = "alert"

    fun open() {
        val cancelable = alert?.closes ?: true
        if (cs3Cancelable() != cancelable) setCancelable(cancelable)
        if (isShowing || closing) return
        Ui.shownFrom(this, page.madeFrom)
        show()
    }

    fun close() {
        closing = true
        dismiss()
    }

    override fun cs3TakesBack(): Boolean = node.backSteps?.any == true

    /** Its Back is the engine's own. */
    override fun cs3OverridesBack(): Boolean = false

    override fun onBackPressed() {
        val steps = node.backSteps
        // Closed beside it, in the app, comes as Back too: one that can be closed in either way is.
        if (steps?.any == true) person.did { steps.take() } else if (alert?.closes == true) ask()
    }

    private fun ask() {
        val alert = alert ?: return
        person.did(alert.onDismiss)
    }
}
