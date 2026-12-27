package dev.akash.skyplayer.subtitles

import dev.akash.skyplayer.MainClock

/** Time that goes by only when a test says so. */
internal class FakeAlarms : MainClock {
    private class Waiting(val atMs: Long, val what: Runnable)

    override var nowMs = 0L
        private set
    private val all = mutableListOf<Waiting>()

    val waiting: Int get() = all.size
    val nextInMs: Long? get() = all.minOfOrNull { it.atMs }?.minus(nowMs)
    var woken = 0

    override fun later(delayMs: Long, what: Runnable) {
        all += Waiting(nowMs + delayMs, what)
    }

    override fun cancel(what: Runnable) {
        all.removeAll { it.what === what }
    }

    /** Lets [ms] go by, and tells [moved] of each piece of it before what comes due then. */
    fun pass(ms: Long, moved: (Long) -> Unit = {}) {
        val endMs = nowMs + ms
        while (true) {
            val next = all.minByOrNull { it.atMs }?.takeIf { it.atMs <= endMs } ?: break
            moved(next.atMs - nowMs)
            nowMs = next.atMs
            all.remove(next)
            woken++
            next.what.run()
        }
        moved(endMs - nowMs)
        nowMs = endMs
    }
}
