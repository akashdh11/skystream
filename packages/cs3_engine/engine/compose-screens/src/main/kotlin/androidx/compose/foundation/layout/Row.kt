package androidx.compose.foundation.layout

import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.MeasurePolicy
import dev.akash.cs3engine.compose.Layout
import dev.akash.cs3engine.compose.Width

@Composable
fun rowMeasurePolicy(horizontalArrangement: Arrangement.Horizontal, verticalAlignment: Alignment.Vertical): MeasurePolicy = Layout.Row

interface RowScope {
    fun Modifier.weight(weight: Float, fill: Boolean = true): Modifier
    fun Modifier.align(alignment: Alignment.Vertical): Modifier
}

object RowScopeInstance : RowScope {
    override fun Modifier.weight(weight: Float, fill: Boolean): Modifier = this then Width.Share(weight)
    override fun Modifier.align(alignment: Alignment.Vertical): Modifier = this
}
