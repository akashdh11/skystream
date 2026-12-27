package androidx.compose.material3

import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.VisualTransformation
import dev.akash.cs3engine.compose.Field
import dev.akash.cs3engine.compose.FieldNode
import dev.akash.cs3engine.compose.FieldPart

class TextFieldColors internal constructor() {
    internal companion object {
        val Any = TextFieldColors()
    }
}

@Composable
fun OutlinedTextField(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    readOnly: Boolean = false,
    textStyle: TextStyle = TextStyle.Default,
    label: (@Composable () -> Unit)? = null,
    placeholder: (@Composable () -> Unit)? = null,
    leadingIcon: (@Composable () -> Unit)? = null,
    trailingIcon: (@Composable () -> Unit)? = null,
    prefix: (@Composable () -> Unit)? = null,
    suffix: (@Composable () -> Unit)? = null,
    supportingText: (@Composable () -> Unit)? = null,
    isError: Boolean = false,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    singleLine: Boolean = false,
    maxLines: Int = if (singleLine) 1 else Int.MAX_VALUE,
    minLines: Int = 1,
    interactionSource: MutableInteractionSource? = null,
    shape: Shape = RectangleShape,
    colors: TextFieldColors = TextFieldColors.Any,
) = FieldNode(
    Field(value, enabled && !readOnly, onValueChange, visualTransformation, keyboardOptions, keyboardActions, singleLine || maxLines == 1, interactionSource),
    modifier,
) {
    FieldPart(Field.Part.Label, label)
    FieldPart(Field.Part.Placeholder, placeholder)
    FieldPart(Field.Part.Beside, leadingIcon)
    FieldPart(Field.Part.Beside, prefix)
    FieldPart(Field.Part.Beside, suffix)
    FieldPart(Field.Part.Beside, trailingIcon)
    FieldPart(Field.Part.Supporting, supportingText)
}
