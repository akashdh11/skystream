package androidx.compose.ui.node

import androidx.compose.runtime.CompositionLocalMap
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.MeasurePolicy
import dev.akash.cs3engine.compose.Node

/** What Row, Column and Box, inlined in the page itself, make and fill in: one of our nodes. */
interface ComposeUiNode {
    var measurePolicy: MeasurePolicy
    var modifier: Modifier

    companion object {
        val Constructor: () -> ComposeUiNode = { Node() }
        val SetModifier: ComposeUiNode.(Modifier) -> Unit = { modifier = it }
        val SetMeasurePolicy: ComposeUiNode.(MeasurePolicy) -> Unit = { measurePolicy = it }
        val SetResolvedCompositionLocals: ComposeUiNode.(CompositionLocalMap) -> Unit = {}
        val SetCompositeKeyHash: ComposeUiNode.(Int) -> Unit = {}
        val ApplyOnDeactivatedNodeAssertion: ComposeUiNode.() -> Unit = {}
    }
}
