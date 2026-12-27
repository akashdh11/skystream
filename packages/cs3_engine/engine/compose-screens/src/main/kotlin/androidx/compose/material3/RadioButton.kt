package androidx.compose.material3

import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import dev.akash.cs3engine.compose.Leaf
import dev.akash.cs3engine.compose.Toggle

class RadioButtonColors internal constructor() {
    internal companion object {
        val Any = RadioButtonColors()
    }
}

object RadioButtonDefaults {
    @Composable
    fun colors(
        selectedColor: Color = Color.Unspecified,
        unselectedColor: Color = Color.Unspecified,
        disabledSelectedColor: Color = Color.Unspecified,
        disabledUnselectedColor: Color = Color.Unspecified,
    ): RadioButtonColors = RadioButtonColors.Any
}

@Composable
fun RadioButton(
    selected: Boolean,
    onClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    colors: RadioButtonColors = RadioButtonColors.Any,
    interactionSource: MutableInteractionSource? = null,
) = Leaf(Toggle(Toggle.Kind.Radio, selected, enabled, onClick?.let { press -> { _: Boolean -> press() } }), modifier)
