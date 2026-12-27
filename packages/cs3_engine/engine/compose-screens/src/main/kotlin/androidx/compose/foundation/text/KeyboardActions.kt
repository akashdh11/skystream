package androidx.compose.foundation.text

import androidx.compose.ui.text.input.ImeAction

interface KeyboardActionScope {
    fun defaultKeyboardAction(imeAction: ImeAction)
}

/** What the keyboard's own button does in a field. */
class KeyboardActions(
    val onDone: (KeyboardActionScope.() -> Unit)? = null,
    val onGo: (KeyboardActionScope.() -> Unit)? = null,
    val onNext: (KeyboardActionScope.() -> Unit)? = null,
    val onPrevious: (KeyboardActionScope.() -> Unit)? = null,
    val onSearch: (KeyboardActionScope.() -> Unit)? = null,
    val onSend: (KeyboardActionScope.() -> Unit)? = null,
) {
    /** [action]'s, or for a field that names none, the only one there is. */
    internal fun of(action: ImeAction): (KeyboardActionScope.() -> Unit)? = when (action) {
        ImeAction.Done -> onDone
        ImeAction.Go -> onGo
        ImeAction.Next -> onNext
        ImeAction.Previous -> onPrevious
        ImeAction.Search -> onSearch
        ImeAction.Send -> onSend
        else -> onDone ?: onGo ?: onSearch ?: onSend ?: onNext ?: onPrevious
    }

    companion object {
        val Default: KeyboardActions = KeyboardActions()
    }
}
