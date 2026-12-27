package dev.akash.skyplayer

import kotlin.math.abs

/**
 * Whether a stream that Media3 plays as a channel is one, and may be called live.
 *
 * Media3 plays every stream so that doesn't say where it ends, and that may be a film: its server doesn't know how
 * large it is, its playlist lacks the last line, or it is still being made. All of these stand still or grow faster
 * than they play. Only a channel grows as fast as time passes. The rule is the same in all of our engines.
 *
 * Whoever makes a film just as fast as it plays can't be told from a channel by that. So a title that [isKnownFilm] isn't
 * live by its pace, only by what a channel alone does ([isCertain]).
 */
internal class LiveProof(private val isKnownFilm: Boolean = false) {
    private class Mark(val endMs: Long, val atMs: Long) {
        val aheadMs get() = endMs - atMs
    }

    /** It goes on for ever. Nothing takes that back. */
    var isLive = false
        private set

    /** Whether its pace has shown that, before anybody knew it. */
    var isByPace = false
        private set

    /** It is a film, and this long. Null: nobody knows. */
    var lengthMs: Long? = null
        private set

    /** Its end as it is, and since when it has been seen there. */
    private var last: Mark? = null

    /**
     * Where the end came to, and when. The first place isn't among them: nobody knows since when the end was there.
     */
    private val steps = ArrayDeque<Mark>()

    /** How far the end was ahead of the time at the first step of this load, also when that is forgotten. */
    private var firstAheadMs: Long? = null

    /**
     * It has gained more on the time than a channel can. Whoever makes a film faster than it plays, and then waits for its
     * viewer, keeps pace from there on, and that looks like a channel. So nothing takes this back.
     */
    private var hasGained = false

    /** Whether nothing has been seen yet since it is read anew. */
    private var isNewLoad = false

    /** How long a segment of its playlist is. Null where it comes in one piece. */
    private var segmentMs: Long? = null

    /** Somebody knows it. */
    fun isCertain() {
        isLive = true
        lengthMs = null
        beginsAnew()
    }

    /**
     * It is read anew from now on, and where that comes in is no step. The length of a film stays what it was, and one that
     * still ends where it did goes on standing: Media3 gives a playlist up that stands for three and a half segments.
     */
    fun loadBegan() {
        isNewLoad = true
        beginsAnew()
    }

    private fun beginsAnew() {
        steps.clear()
        firstAheadMs = null
    }

    /**
     * To be asked at each look. The stream ends at [endMs] by now, as the port counts, but without the jumps of its own
     * clock where it comes in one piece. Null: nobody can say, for the loader has all that it may have, and goes on with the
     * picture, whatever the stream does. All begins anew behind that. [segmentMs] is the length of a segment where a
     * playlist lists all that there is, and [readAtMs] is when it was read last. Of any other stream that stands still
     * nobody can say whether that is its end.
     */
    fun look(endMs: Long?, segmentMs: Long?, nowMs: Long, readAtMs: Long = nowMs) {
        if (isLive) return
        this.segmentMs = segmentMs
        val last = last
        val hasGrownUnseen = isNewLoad && last != null && endMs != null && endMs > last.endMs
        if (endMs != null) isNewLoad = false
        if (endMs == null || last == null || hasGrownUnseen || endMs <= last.endMs - SHORTER_MS) {
            this.last = endMs?.let { Mark(it, nowMs) }
            beginsAnew()
            val saidMs = lengthMs
            if (saidMs != null && endMs != null && abs(endMs - saidMs) > SHORTER_MS) lengthMs = null
            return
        }
        if (endMs <= last.endMs) {
            // Media3 asks for a playlist again after half a segment, and after a whole one where the last answer had news.
            if (segmentMs != null && readAtMs - last.atMs >= maxOf(3 * segmentMs, STANDS_MS)) lengthMs = last.endMs
            return
        }
        lengthMs = null
        val step = Mark(endMs, nowMs)
        this.last = step
        // Where it comes in small pieces, one of each second is enough.
        val before = steps.lastOrNull()
        if (before != null && nowMs - before.atMs < A_SECOND_MS) return
        steps += step
        gains(step.aheadMs)
        val oldestMs = maxOf(OLDEST_MS, (STEPS + 2) * largestOfPlaylistMs())
        while (nowMs - steps.first().atMs > oldestMs) steps.removeFirst()
        isByPace = keepsPace()
        isLive = isByPace
    }

    /**
     * It is [aheadMs] ahead of the time. That counts from the first step, not from the lowest place: a channel makes up for
     * a gap.
     */
    private fun gains(aheadMs: Long) {
        val firstMs = firstAheadMs ?: aheadMs.also { firstAheadMs = it }
        if (aheadMs - firstMs > maxOf(AHEAD_MS, 2 * largestOfPlaylistMs())) hasGained = true
    }

    /**
     * Seen from one of its steps on. A playlist is read only now and then, and has one segment more by then, or two: so
     * each step may be off by the largest one. Ten of them show the difference to a film that is made a little faster than
     * it plays, and that at first looks the same.
     */
    private fun keepsPace(): Boolean {
        if (isKnownFilm || hasGained || runsAhead()) return false
        val newest = steps.last()
        var largestMs = 0L
        for (index in steps.lastIndex - 1 downTo 0) {
            val first = steps[index]
            largestMs = maxOf(largestMs, steps[index + 1].endMs - first.endMs)
            val isLong = newest.atMs - first.atMs >= maxOf(LONG_ENOUGH_MS, STEPS * largestMs)
            if (isLong && missesMs(index) <= largestMs + LATE_MS) return true
        }
        return false
    }

    /** Whether it came faster than the clock lately, by more than a channel's server keeps for it. */
    private fun runsAhead(): Boolean {
        var leastMs = Long.MAX_VALUE
        var mostMs = 0L
        for (step in steps) {
            leastMs = minOf(leastMs, step.aheadMs)
            mostMs = maxOf(mostMs, step.aheadMs - leastMs)
        }
        return mostMs > maxOf(AHEAD_MS, 2 * largestOfPlaylistMs())
    }

    /**
     * A playlist has two segments more at a time, or three, as Media3 asks for it. A greater step isn't a channel's: more
     * of a film was made, or the clock in it jumps. What comes in one piece has no steps of its own.
     */
    private fun largestOfPlaylistMs(): Long {
        val segmentMs = segmentMs ?: return 0
        return minOf(3 * segmentMs, steps.zipWithNext { a, b -> b.endMs - a.endMs }.maxOrNull() ?: 0)
    }

    /** By how much the end has ever been off since the step number [index]. */
    private fun missesMs(index: Int): Long {
        val first = steps[index]
        return (index..steps.lastIndex).maxOf { abs(steps[it].endMs - first.endMs - (steps[it].atMs - first.atMs)) }
    }

    private companion object {
        /**
         * So long it has to keep pace with the time, and for ten of its largest steps. A film whose scenes differ, over a
         * line that is a little faster than it, does so for some seconds in many a scene.
         */
        const val LONG_ENOUGH_MS = 60_000L
        const val STEPS = 10

        /** By so much a step may be seen late. */
        const val LATE_MS = 500L

        /** No channel runs farther ahead of the time than its server has kept for it, and none by more than two steps. */
        const val AHEAD_MS = 20_000L

        /**
         * So old a step may be. Where they are large, as with segments of thirteen seconds of which two come at a time,
         * ten of them take longer, and those are kept.
         */
        const val OLDEST_MS = 240_000L
        const val STANDS_MS = 15_000L
        const val A_SECOND_MS = 1_000L

        /** What ends so much sooner than before is something else, and so is what is so much longer when it is read anew. */
        const val SHORTER_MS = 1_500L
    }
}
