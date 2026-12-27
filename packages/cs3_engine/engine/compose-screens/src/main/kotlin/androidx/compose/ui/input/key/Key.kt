package androidx.compose.ui.input.key

/** A key by its number, as Android's own Compose keeps it: the key code in the upper half. */
@JvmInline
value class Key(val keyCode: Long) {
    companion object {
        val Unknown: Key = of(0)
        val Back: Key = of(4)
        val DirectionUp: Key = of(19)
        val DirectionDown: Key = of(20)
        val DirectionLeft: Key = of(21)
        val DirectionRight: Key = of(22)
        val DirectionCenter: Key = of(23)
        val Enter: Key = of(66)
        val NumPadEnter: Key = of(160)

        internal fun of(code: Int): Key = Key(code.toLong() shl 32)
    }
}
