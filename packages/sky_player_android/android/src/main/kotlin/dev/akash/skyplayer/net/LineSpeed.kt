package dev.akash.skyplayer.net

import android.os.SystemClock

/** The mean is over ten of these. */
private const val STEP_MS = 500L
private const val STEPS = 10

/** Before that nobody can say anything. */
private const val LOOK_MS = 1_000L

/** A server that has sent nothing for so long may send nothing for longer. */
private const val SILENT_MS = 3_000L

/**
 * How fast a film comes in from the network, over the last five seconds in which it waited for that. While it rests with
 * all that it wants, or reads what the disk has, the last figure stands: that says nothing about the server. A connection
 * that has failed is waited for until there is another, or nothing loads any more.
 *
 * It is told of every request and every read, on whatever thread loads.
 */
internal class LineSpeed(private val nowMs: () -> Long = SystemClock::elapsedRealtime) {
    /** For how long it has waited before [sinceMs]. */
    private var beforeMs = 0L

    /** Null while it doesn't. */
    private var sinceMs: Long? = null

    private var isLoading = false

    /** Who has asked the network, and has neither got all nor given up. */
    private val asking = mutableSetOf<Any>()

    /** Whose request has failed. A load that is given up while it waits for its next try says nothing. */
    private val failed = mutableSetOf<Any>()

    /** What came in each step, and the number of the one that was written last. */
    private val came = LongArray(STEPS)
    private var last = 0L

    /** When some of it came last. */
    private var cameMs = 0L

    /** Whether an ExoPlayer loads. */
    @Synchronized
    fun loads(isLoading: Boolean) {
        this.isLoading = isLoading
        if (!isLoading) failed.clear()
        changed()
    }

    /** The ExoPlayer has gone, and with it all that it had asked for. */
    @Synchronized
    fun leave() {
        asking.clear()
        loads(false)
    }

    @Synchronized
    fun asks(who: Any) {
        asking += who
        failed -= who
        changed()
    }

    /** Nothing came of it, or not all, and it will ask again. */
    @Synchronized
    fun asksAgain(who: Any) {
        asking -= who
        if (isLoading) failed += who
        changed()
    }

    @Synchronized
    fun hasEnough(who: Any) {
        asking -= who
        failed -= who
        changed()
    }

    private fun changed() {
        val waits = isLoading && (asking.isNotEmpty() || failed.isNotEmpty())
        if (waits == (sinceMs != null)) return
        beforeMs = waitedMs()
        sinceMs = if (waits) nowMs() else null
    }

    private fun waitedMs() = beforeMs + (sinceMs?.let { nowMs() - it } ?: 0)

    /** What comes while no ExoPlayer plays this is for the next film, or for one that is gone. */
    @Synchronized
    fun came(bytes: Int) {
        if (sinceMs == null) return
        goOn()
        came[(last % STEPS).toInt()] += bytes.toLong()
        cameMs = nowMs()
    }

    /** Whether it waits for the server, and nothing has come for a while. That is no failure before our patience is over. */
    val isSilent: Boolean
        @Synchronized get() = sinceMs?.let { nowMs() - maxOf(it, cameMs) >= SILENT_MS } ?: false

    /** Null: it hasn't waited for long enough. */
    val bytesPerSecond: Long?
        @Synchronized get() {
            val lastsMs = goOn()
            if (lastsMs < LOOK_MS) return null
            val overMs = minOf(lastsMs, (STEPS - 1) * STEP_MS + lastsMs % STEP_MS)
            return came.sum() * 1_000 / overMs
        }

    /** Forgets what is too long ago. Gives for how long it has waited. */
    private fun goOn(): Long {
        val lastsMs = waitedMs()
        val now = lastsMs / STEP_MS
        for (step in maxOf(last + 1, now - STEPS + 1)..now) came[(step % STEPS).toInt()] = 0
        last = now
        return lastsMs
    }
}
