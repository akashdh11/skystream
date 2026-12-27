package androidx.compose.foundation.layout

import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.MeasurePolicy
import dev.akash.cs3engine.compose.Layout

@Composable
fun columnMeasurePolicy(verticalArrangement: Arrangement.Vertical, horizontalAlignment: Alignment.Horizontal): MeasurePolicy = Layout.Column

interface ColumnScope {
    fun Modifier.weight(weight: Float, fill: Boolean = true): Modifier
    fun Modifier.align(alignment: Alignment.Horizontal): Modifier
}

object ColumnScopeInstance : ColumnScope {
    // A share of the height says nothing here: the app's page is as high as it is.
    override fun Modifier.weight(weight: Float, fill: Boolean): Modifier = this
    override fun Modifier.align(alignment: Alignment.Horizontal): Modifier = this
}
