package androidx.compose.ui.focus

/** The app moves the focus over the page's controls, by keys or a remote: the page itself moves nothing. */
interface FocusManager {
    fun clearFocus(force: Boolean = false)
    fun moveFocus(focusDirection: FocusDirection): Boolean
}
