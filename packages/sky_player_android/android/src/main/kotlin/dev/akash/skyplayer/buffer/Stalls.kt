package dev.akash.skyplayer.buffer

import android.os.SystemClock
import androidx.media3.common.C

/** How much is waited for after one stall, the next, and so on, in thirds of the first: with 3 s these are 3, 6, 10 and 15. */
private val THIRDS = intArrayOf(3, 6, 10, 15)

/** After so long without one it begins anew. */
private const val CALM_MS = 300_000L

/**
 * How much of a film has to lie ahead before it goes on after it has stood for want of data. Each time it is more: with what
 * was enough the last time it stands again, and a viewer minds five short stops more than one that is longer.
 *
 * It goes with an open, whatever number of ExoPlayers that takes.
 */
internal class Stalls(
    private val firstMs: Int,
    /** The loader rests with more than that, and then nothing would come. */
    private val mostMs: Int,
    private val nowMs: () -> Long = SystemClock::elapsedRealtime,
) {
    constructor(budget: ByteBudget) : this(budget.afterRebufferMs, budget.resumeBelowMs)

    private var turn = -1

    /** When the last one began, and when it was heard of last. */
    private var beganMs = C.TIME_UNSET
    private var lastMs = C.TIME_UNSET

    /** For the one that began at [sinceMs]. Unless it [isForWant] of data it doesn't count. */
    @Synchronized
    fun leastMs(sinceMs: Long, isForWant: Boolean): Int {
        if (sinceMs != beganMs) {
            if (!isForWant) return firstMs
            val isCalm = lastMs == C.TIME_UNSET || nowMs() - lastMs >= CALM_MS
            turn = if (isCalm) 0 else minOf(turn + 1, THIRDS.lastIndex)
            beganMs = sinceMs
        }
        lastMs = nowMs()
        return (firstMs.toLong() * THIRDS[turn] / THIRDS[0]).coerceAtMost(mostMs.toLong()).toInt()
    }
}
