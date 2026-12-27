package androidx.compose.ui.platform

import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager

val LocalFocusManager: ProvidableCompositionLocal<FocusManager> = staticCompositionLocalOf { StillFocus }

val LocalSoftwareKeyboardController: ProvidableCompositionLocal<SoftwareKeyboardController?> = staticCompositionLocalOf { null }

private object StillFocus : FocusManager {
    override fun clearFocus(force: Boolean) {}
    override fun moveFocus(focusDirection: FocusDirection): Boolean = false
}
