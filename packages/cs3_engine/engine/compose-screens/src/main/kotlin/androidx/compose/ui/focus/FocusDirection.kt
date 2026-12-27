package androidx.compose.ui.focus

@JvmInline
value class FocusDirection internal constructor(@Suppress("unused") private val value: Int) {
    companion object {
        val Next: FocusDirection = FocusDirection(1)
        val Previous: FocusDirection = FocusDirection(2)
        val Left: FocusDirection = FocusDirection(3)
        val Right: FocusDirection = FocusDirection(4)
        val Up: FocusDirection = FocusDirection(5)
        val Down: FocusDirection = FocusDirection(6)
        val Enter: FocusDirection = FocusDirection(7)
        val Exit: FocusDirection = FocusDirection(8)
    }
}
