package dev.akash.cs3engine.compose

import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.staticCompositionLocalOf
import dev.akash.cs3engine.stubs.Ui

/** One `BackHandler`. */
internal class BackStep {
    var enabled = false
    var onBack: () -> Unit = {}
}

/**
 * The `BackHandler`s of a page or a dialog: the newest one that wants Back takes it. [changed] hears whether [any] wants
 * it, each time that this is another.
 */
internal class BackSteps(private val changed: (Boolean) -> Unit = {}) {
    private val steps = ArrayList<BackStep>()

    var any = false
        private set

    operator fun plusAssign(step: BackStep) {
        steps += step
        look()
    }

    operator fun minusAssign(step: BackStep) {
        steps -= step
        look()
    }

    /** Looks anew whether one wants Back: a step came or went, or is enabled now, or no more. */
    fun look() {
        val now = steps.any { it.enabled }
        if (now == any) return
        any = now
        changed(now)
        // The app hears who takes Back with the window, and a page may look the same with and without.
        Ui.changed()
    }

    fun take(): Boolean {
        val step = steps.lastOrNull { it.enabled } ?: return false
        step.onBack()
        return true
    }
}

internal val LocalBackSteps: ProvidableCompositionLocal<BackSteps> = staticCompositionLocalOf { BackSteps() }
