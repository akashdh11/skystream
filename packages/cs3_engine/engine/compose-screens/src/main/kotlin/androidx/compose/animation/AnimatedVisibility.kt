package androidx.compose.animation

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import dev.akash.cs3engine.compose.Layout
import dev.akash.cs3engine.compose.LayoutNode

class EnterTransition internal constructor() {
    companion object {
        val None: EnterTransition = EnterTransition()
    }
}

class ExitTransition internal constructor() {
    companion object {
        val None: ExitTransition = ExitTransition()
    }
}

interface AnimatedVisibilityScope

private object Shown : AnimatedVisibilityScope

/** Its content is there or not: nothing moves. */
@Composable
fun AnimatedVisibility(
    visible: Boolean,
    modifier: Modifier = Modifier,
    enter: EnterTransition = EnterTransition.None,
    exit: ExitTransition = ExitTransition.None,
    label: String = "AnimatedVisibility",
    content: @Composable AnimatedVisibilityScope.() -> Unit,
) {
    if (visible) LayoutNode(Layout.Box, modifier) { Shown.content() }
}

@Composable
fun RowScope.AnimatedVisibility(
    visible: Boolean,
    modifier: Modifier = Modifier,
    enter: EnterTransition = EnterTransition.None,
    exit: ExitTransition = ExitTransition.None,
    label: String = "AnimatedVisibility",
    content: @Composable AnimatedVisibilityScope.() -> Unit,
) {
    if (visible) LayoutNode(Layout.Box, modifier) { Shown.content() }
}

@Composable
fun ColumnScope.AnimatedVisibility(
    visible: Boolean,
    modifier: Modifier = Modifier,
    enter: EnterTransition = EnterTransition.None,
    exit: ExitTransition = ExitTransition.None,
    label: String = "AnimatedVisibility",
    content: @Composable AnimatedVisibilityScope.() -> Unit,
) {
    if (visible) LayoutNode(Layout.Box, modifier) { Shown.content() }
}
