package androidx.compose.ui.input.key

@JvmInline
value class KeyEvent(val nativeKeyEvent: android.view.KeyEvent)

@JvmInline
value class KeyEventType internal constructor(@Suppress("unused") private val value: Int) {
    companion object {
        val Unknown: KeyEventType = KeyEventType(0)
        val KeyUp: KeyEventType = KeyEventType(1)
        val KeyDown: KeyEventType = KeyEventType(2)
    }
}
