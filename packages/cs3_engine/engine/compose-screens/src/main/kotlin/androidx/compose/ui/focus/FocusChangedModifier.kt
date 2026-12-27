package androidx.compose.ui.focus

import androidx.compose.ui.Modifier
import dev.akash.cs3engine.compose.FocusHeard

fun Modifier.onFocusChanged(onFocusChanged: (FocusState) -> Unit): Modifier = this then FocusHeard(onFocusChanged)
