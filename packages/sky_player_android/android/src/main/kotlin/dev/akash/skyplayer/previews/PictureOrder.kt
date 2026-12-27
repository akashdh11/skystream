package dev.akash.skyplayer.previews

import kotlin.math.abs

/**
 * Which places of a film of [lengthMs] get a picture, and which one is next: first where the finger is, then a row over
 * all of the film's length, then what lies beside the finger, the way in which it moves. It knows nothing of how one is
 * made.
 */
internal class PictureOrder(private val lengthMs: Long) {
    /** From further away a picture says nothing about a place. */
    val reachMs = minOf(MOST_REACH_MS, lengthMs / 20)

    /** Places that are nearer to each other than this have one picture. A film has few keyframes in so short a time. */
    private val stepMs = (reachMs / 4).coerceAtLeast(1)

    /** The very first and last seconds are black. */
    private val edgeMs = minOf(MOST_EDGE_MS, lengthMs / 20)

    /** All over the film from the first ones on. */
    private val row = listOf(6, 2, 9, 4, 11, 0, 7, 3, 10, 1, 8, 5)
        .map { placeAt((2 * it + 1) * lengthMs / (2 * ROW)) }.toMutableList()
    private val made = HashSet<Long>()
    private var finger: Long? = null

    /** 1 where the finger goes on in the film, -1 where it goes back, 0 while nobody knows. */
    private var way = 0

    private fun placeAt(positionMs: Long) =
        ((positionMs + stepMs / 2) / stepMs * stepMs).coerceIn(edgeMs, lengthMs - edgeMs)

    /** The finger is at [positionMs] now. */
    fun asks(positionMs: Long) {
        val place = placeAt(positionMs)
        finger?.let { if (place != it) way = place.compareTo(it) }
        finger = place
    }

    /** Whether there will be none nearer to [positionMs] than there is. */
    fun isMade(positionMs: Long) = placeAt(positionMs) in made

    /** Null while all is there that anybody may want. */
    fun next(): Long? {
        val finger = finger ?: return row.firstOrNull()
        if (finger !in made) return finger
        if (row.isNotEmpty()) return row.minBy { abs(it - finger) }
        val beside = if (way == 0) listOf(1, -1, 2, -2) else listOf(way, 2 * way, 3 * way, -way)
        return beside.map { placeAt(finger + it * reachMs) }.firstOrNull { it !in made }
    }

    /** That for [place] is there, or there is none. */
    fun made(place: Long) {
        made += place
        row -= place
    }

    /** Those for [places] had to go. They are made again if somebody asks there, and only then. */
    fun forget(places: List<Long>) {
        made -= places.toSet()
    }

    private companion object {
        const val ROW = 12
        const val MOST_REACH_MS = 60_000L
        const val MOST_EDGE_MS = 5_000L
    }
}
