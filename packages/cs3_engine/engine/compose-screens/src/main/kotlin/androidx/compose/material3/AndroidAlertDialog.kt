@file:JvmName("AndroidAlertDialog_androidKt")

package androidx.compose.material3

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import dev.akash.cs3engine.compose.Alert
import dev.akash.cs3engine.compose.AlertNode
import dev.akash.cs3engine.compose.Layout
import dev.akash.cs3engine.compose.LayoutNode

@Composable
fun AlertDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    icon: (@Composable () -> Unit)? = null,
    title: (@Composable () -> Unit)? = null,
    text: (@Composable () -> Unit)? = null,
    shape: Shape = RectangleShape,
    containerColor: Color = Color.Unspecified,
    iconContentColor: Color = Color.Unspecified,
    titleContentColor: Color = Color.Unspecified,
    textContentColor: Color = Color.Unspecified,
    tonalElevation: Dp = 0.dp,
    properties: DialogProperties = DialogProperties(),
) = AlertNode(Alert(onDismissRequest, properties.dismissOnBackPress, properties.dismissOnClickOutside)) {
    if (title != null) ProvideTextStyle(TextStyle(fontSize = 24.sp), title)
    text?.invoke()
    LayoutNode(Layout.Row, Modifier) {
        dismissButton?.invoke()
        confirmButton()
    }
}
