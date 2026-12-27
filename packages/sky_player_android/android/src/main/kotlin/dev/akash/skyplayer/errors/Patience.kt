package dev.akash.skyplayer.errors

/** A picture that has been there for so long is back. A shorter one only flashes up before the next error. */
private const val BACK_MS = 5_000L

/**
 * Ends what goes round in circles. Each way out of an error has a limit of its own, but two kinds of error can
 * take turns, and a picture that flashes up between them sets those limits back. So a row of errors is
 * measured here: from the first one that stopped the player until a picture has been there for five seconds in
 * one go. It may last for [limitMs].
 */
internal class Patience(private val limitMs: Long, private val nowMs: () -> Long) {
    private var sinceMs: Long? = null
    private var pictureSinceMs: Long? = null

    /** How many errors there are in this row by now. */
    var errors = 0
        private set

    /** For how long this row has lasted. */
    val lastsMs: Long get() = sinceMs?.let { nowMs() - it } ?: 0

    val isOver: Boolean get() = lastsMs >= limitMs

    fun pictures(areThere: Boolean) {
        if (!areThere) {
            settle()
        } else if (pictureSinceMs == null) {
            pictureSinceMs = nowMs()
        }
    }

    /** An error has stopped the player. */
    fun error() {
        settle()
        if (sinceMs == null) sinceMs = nowMs()
        errors++
    }

    /** What was so far doesn't count: nobody waited for it, or there was no network. */
    fun begin() {
        sinceMs = null
        errors = 0
    }

    private fun settle() {
        val isBack = pictureSinceMs?.let { nowMs() - it >= BACK_MS } ?: false
        pictureSinceMs = null
        if (isBack) begin()
    }
}
