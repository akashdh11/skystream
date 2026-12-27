package dev.akash.skyplayer.subtitles

import dev.akash.skyplayer.Alarms
import kotlin.math.ceil

/** Where the film is, as the viewer hears it. */
internal interface Playhead {
    val positionMs: Long
    val speed: Float

    /** Whether the position goes on now: not while paused, and not while the stream stalls. */
    val isMoving: Boolean

    /** Whether the film is over. Then nothing shows, however long a line would stay. */
    val isOver: Boolean get() = false
}

/**
 * Hands what is to be seen of a [timeline] to [show], at the moment it changes. Until then it sleeps, and
 * while the film stands still nothing wakes it.
 *
 * It can't know when the film leaves its course. So call [look] after a seek, a pause, a stall, the end of
 * either, and a change of speed. For the main thread only.
 */
internal class SubtitleClock<T>(
    private val alarms: Alarms,
    private val playhead: Playhead,
    private val show: (List<T>) -> Unit,
) {
    private val wake = Runnable(::look)
    private var showing: List<T> = emptyList()

    /** What it is showing from. Another one replaces what shows at once, and null clears it. */
    var timeline: SubtitleTimeline<T>? = null
        set(value) {
            if (value === field) return
            field = value
            look(isNew = true)
        }

    /** Makes the subtitles later, or earlier where it is less than zero. */
    var delayMs = 0L
        set(value) {
            field = value
            look()
        }

    fun look() = look(isNew = false)

    private fun look(isNew: Boolean) {
        alarms.cancel(wake)
        val atMs = playhead.positionMs - delayMs
        val now = timeline?.takeUnless { playhead.isOver }?.at(atMs)
        val what = now?.what.orEmpty()
        if (if (isNew) what.isNotEmpty() || showing.isNotEmpty() else !what.isSameAs(showing)) {
            showing = what
            show(what)
        }
        if (now == null || now.untilMs == Long.MAX_VALUE || !playhead.isMoving || playhead.speed <= 0) return
        val waitMs = ceil((now.untilMs - atMs) / playhead.speed.toDouble()).toLong()
        // A film that only just starts says that it plays while its position still stands.
        alarms.later(maxOf(waitMs, SHORTEST_WAIT_MS), wake)
    }

    /** By identity: two cues may say the same. */
    private fun List<T>.isSameAs(others: List<T>) = size == others.size && indices.all { this[it] === others[it] }

    private companion object {
        /** Later than this nobody sees that a line comes late. */
        const val SHORTEST_WAIT_MS = 10L
    }
}
