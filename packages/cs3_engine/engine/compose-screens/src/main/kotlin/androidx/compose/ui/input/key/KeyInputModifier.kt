package androidx.compose.ui.input.key

import androidx.compose.ui.Modifier

/** The app has the keys: a press reaches the page as an action, never as a key. */
fun Modifier.onPreviewKeyEvent(onPreviewKeyEvent: (KeyEvent) -> Boolean): Modifier = this
