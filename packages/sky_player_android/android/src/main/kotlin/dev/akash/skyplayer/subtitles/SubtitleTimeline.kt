package dev.akash.skyplayer.subtitles

/** The end of a cue whose file names none. */
internal const val UNTIL_NEXT = Long.MAX_VALUE

/** How long a cue shows, at most, whose end is wrong or isn't there, and that no other follows. */
private const val WITHOUT_AN_END_MS = 5_000L

/**
 * No more cues show at a time. Nobody reads thirty, but a broken file, and one with animated signs, may
 * have thousands, and the main thread would have to lay them all out.
 */
internal const val MOST_AT_ONCE = 30

/** [what] shows from [startMs] to just before [endMs] of the film. */
internal class Timed<out T>(val startMs: Long, val endMs: Long, val what: T)

/** Which cues show at a position, and when that changes next. The cues may come in any order and overlap. */
internal class SubtitleTimeline<out T>(cues: List<Timed<T>>) {
    /** Until [untilMs] nothing changes: `Long.MAX_VALUE` when nothing ever does. */
    class Showing<out T>(val what: List<T>, val untilMs: Long)

    private val cues = withEnds(cues)
    private val starts = LongArray(this.cues.size) { this.cues[it].startMs }

    /** The last end of all cues up to this one, so that a search back knows where to stop. */
    private val lastEnds = LongArray(this.cues.size)

    init {
        var last = Long.MIN_VALUE
        for (i in lastEnds.indices) {
            last = maxOf(last, this.cues[i].endMs)
            lastEnds[i] = last
        }
    }

    fun at(positionMs: Long): Showing<T> {
        var after = starts.binarySearch(positionMs)
        // It finds any of several cues with one start.
        after = if (after < 0) -after - 1 else after + 1
        while (after < starts.size && starts[after] == positionMs) after++

        var untilMs = if (after < starts.size) starts[after] else Long.MAX_VALUE
        val showing = ArrayDeque<T>()
        var i = after - 1
        while (i >= 0 && lastEnds[i] > positionMs) {
            val cue = cues[i--]
            if (cue.endMs <= positionMs) continue
            untilMs = minOf(untilMs, cue.endMs)
            if (showing.size < MOST_AT_ONCE) showing.addFirst(cue.what)
        }
        return Showing(showing, untilMs)
    }

    /** By their starts, and each with an end that can be. What lasts no time is left out. */
    private fun <T> withEnds(cues: List<Timed<T>>): List<Timed<T>> {
        val sorted = cues.sortedBy { it.startMs }.toMutableList()
        var next: Long? = null
        for (i in sorted.indices.reversed()) {
            val cue = sorted[i]
            val for5s = cue.startMs + WITHOUT_AN_END_MS
            val endMs = when {
                cue.endMs == UNTIL_NEXT -> next ?: for5s
                cue.endMs < cue.startMs -> minOf(next ?: for5s, for5s)
                else -> cue.endMs
            }
            if (endMs != cue.endMs) sorted[i] = Timed(cue.startMs, endMs, cue.what)
            if (i > 0 && sorted[i - 1].startMs < cue.startMs) next = cue.startMs
        }
        return sorted.filter { it.endMs > it.startMs }
    }
}
