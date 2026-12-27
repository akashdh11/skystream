package androidx.compose.ui.focus

/** Asked for the focus, it says no: which control has it is the app's to say. */
class FocusRequester {
    fun requestFocus(focusDirection: FocusDirection = FocusDirection.Enter): Boolean = false
}
