package androidx.activity.compose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import dev.akash.cs3engine.compose.BackStep
import dev.akash.cs3engine.compose.LocalBackSteps

/** Takes Back while [enabled]: the newest first. */
@Composable
fun BackHandler(enabled: Boolean = true, onBack: () -> Unit) {
    val steps = LocalBackSteps.current
    val step = remember { BackStep() }
    SideEffect {
        step.enabled = enabled
        step.onBack = onBack
        steps.look()
    }
    DisposableEffect(steps) {
        steps += step
        onDispose { steps -= step }
    }
}
