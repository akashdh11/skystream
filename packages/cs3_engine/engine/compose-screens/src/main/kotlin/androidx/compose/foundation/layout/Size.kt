package androidx.compose.foundation.layout

import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import dev.akash.cs3engine.compose.Width

fun Modifier.fillMaxWidth(fraction: Float = 1f): Modifier = this then Width.Full

fun Modifier.size(size: Dp): Modifier = this then Width.Fixed

fun Modifier.size(width: Dp, height: Dp): Modifier = this then Width.Fixed

fun Modifier.height(height: Dp): Modifier = this

fun Modifier.heightIn(min: Dp = Dp.Unspecified, max: Dp = Dp.Unspecified): Modifier = this

fun Modifier.widthIn(min: Dp = Dp.Unspecified, max: Dp = Dp.Unspecified): Modifier = this

fun Modifier.defaultMinSize(minWidth: Dp = Dp.Unspecified, minHeight: Dp = Dp.Unspecified): Modifier = this
