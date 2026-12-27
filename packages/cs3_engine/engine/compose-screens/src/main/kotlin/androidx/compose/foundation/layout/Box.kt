package androidx.compose.foundation.layout

import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.MeasurePolicy
import dev.akash.cs3engine.compose.Layout
import dev.akash.cs3engine.compose.LayoutNode

fun maybeCachedBoxMeasurePolicy(alignment: Alignment, propagateMinConstraints: Boolean): MeasurePolicy = Layout.Box

@Composable
fun Box(modifier: Modifier) = LayoutNode(Layout.Box, modifier) {}

interface BoxScope {
    fun Modifier.align(alignment: Alignment): Modifier
    fun Modifier.matchParentSize(): Modifier
}

object BoxScopeInstance : BoxScope {
    override fun Modifier.align(alignment: Alignment): Modifier = this
    override fun Modifier.matchParentSize(): Modifier = this
}
