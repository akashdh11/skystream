@file:JvmName("KeyEvent_androidKt")

package androidx.compose.ui.input.key

val KeyEvent.key: Key
    get() = Key.of(nativeKeyEvent.keyCode)

val KeyEvent.type: KeyEventType
    get() = when (nativeKeyEvent.action) {
        android.view.KeyEvent.ACTION_DOWN -> KeyEventType.KeyDown
        android.view.KeyEvent.ACTION_UP -> KeyEventType.KeyUp
        else -> KeyEventType.Unknown
    }
