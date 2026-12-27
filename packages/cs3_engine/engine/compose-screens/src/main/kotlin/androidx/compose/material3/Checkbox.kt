package androidx.compose.material3

import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import dev.akash.cs3engine.compose.Leaf
import dev.akash.cs3engine.compose.Toggle

class CheckboxColors internal constructor() {
    internal companion object {
        val Any = CheckboxColors()
    }
}

object CheckboxDefaults {
    @Composable
    fun colors(
        checkedColor: Color = Color.Unspecified,
        uncheckedColor: Color = Color.Unspecified,
        checkmarkColor: Color = Color.Unspecified,
        disabledCheckedColor: Color = Color.Unspecified,
        disabledUncheckedColor: Color = Color.Unspecified,
        disabledIndeterminateColor: Color = Color.Unspecified,
    ): CheckboxColors = CheckboxColors.Any
}

@Composable
fun Checkbox(
    checked: Boolean,
    onCheckedChange: ((Boolean) -> Unit)?,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    colors: CheckboxColors = CheckboxColors.Any,
    interactionSource: MutableInteractionSource? = null,
) = Leaf(Toggle(Toggle.Kind.Checkbox, checked, enabled, onCheckedChange), modifier)
