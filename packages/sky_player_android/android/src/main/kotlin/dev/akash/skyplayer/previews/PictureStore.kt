package dev.akash.skyplayer.previews

import java.util.TreeMap
import kotlin.math.abs

/** The picture that a film shows at [atMs], as a JPEG. */
internal class Shot(val atMs: Long, val jpeg: ByteArray)

/** The pictures of one film, by the time at which it shows them: never more than [mostBytes] together. */
internal class PictureStore(private val mostBytes: Int = 8 shl 20) {
    private class Kept(val place: Long, val jpeg: ByteArray)

    private val all = TreeMap<Long, Kept>()

    var bytes = 0
        private set

    /**
     * Keeps [shot], which was made for [place]. Those farthest from the [finger] go for it. Gives the places that they
     * were made for.
     */
    fun put(shot: Shot, place: Long, finger: Long): List<Long> {
        all.put(shot.atMs, Kept(place, shot.jpeg))?.let { bytes -= it.jpeg.size }
        bytes += shot.jpeg.size
        val gone = mutableListOf<Long>()
        while (bytes > mostBytes) {
            val first = all.firstKey()
            val last = all.lastKey()
            val farthest = all.remove(if (abs(first - finger) > abs(last - finger)) first else last) ?: break
            bytes -= farthest.jpeg.size
            gone += farthest.place
        }
        return gone
    }

    /** The one nearest to [positionMs], or null when there is none [withinMs] of it. */
    fun nearest(positionMs: Long, withinMs: Long): ByteArray? =
        listOfNotNull(all.floorEntry(positionMs), all.ceilingEntry(positionMs))
            .minByOrNull { abs(it.key - positionMs) }
            ?.takeIf { abs(it.key - positionMs) <= withinMs }
            ?.value?.jpeg

    fun clear() {
        all.clear()
        bytes = 0
    }
}
