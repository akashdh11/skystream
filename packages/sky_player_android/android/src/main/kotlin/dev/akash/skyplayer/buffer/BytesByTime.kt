package dev.akash.skyplayer.buffer

/**
 * Where in time the bytes of a film lie: how many had been loaded when the buffer reached a time.
 * Its length alone doesn't tell that, since a film is quiet and loud by turns.
 *
 * It keeps a point for every [grain] of bytes, and between two points it's the bytes in proportion.
 * When there are too many, every second one goes. Everything happens on the playback thread, a
 * hundred times a second, and makes no garbage.
 */
internal class BytesByTime(private val grain: Long) {
    private val times = LongArray(POINTS)
    private val bytes = LongArray(POINTS)
    private var count = 0

    /** What was loaded and thrown away again before it was played. */
    private var givenUp = 0L

    /** The buffer reaches [timeUs] now, and [loaded] bytes have been loaded in all. */
    fun reached(timeUs: Long, loaded: Long) {
        if (count > 0 && timeUs < times[count - 1]) {
            // Its end moved back: there was a seek, or segments were given up for better ones.
            givenUp = loaded - before(timeUs)
            while (count > 0 && times[count - 1] >= timeUs) count--
        }
        // The last point moves on with the buffer until it's far enough from the one before it.
        val isFar = count < 2 || bytes[count - 1] - bytes[count - 2] >= grain
        if (count == 0 || (isFar && timeUs > times[count - 1])) {
            if (count == POINTS) thinOut()
            count++
        }
        times[count - 1] = timeUs
        // Bytes that come while the buffer gets no longer count as before its end. That may put too
        // much behind the playing position, and then a seek back costs a request. The other way
        // round the film would run dry.
        bytes[count - 1] = loaded - givenUp
    }

    /** How many of all the [loaded] bytes belong after [timeUs]. */
    fun after(timeUs: Long, loaded: Long): Long = loaded - givenUp - before(timeUs)

    private fun before(timeUs: Long): Long {
        val found = times.binarySearch(timeUs, 0, count)
        if (found >= 0) return bytes[found]
        val next = -found - 1
        if (next == 0) return if (count > 0) bytes[0] else 0
        if (next == count) return bytes[count - 1]
        val part = (timeUs - times[next - 1]).toDouble() / (times[next] - times[next - 1])
        return bytes[next - 1] + (part * (bytes[next] - bytes[next - 1])).toLong()
    }

    /** Every second point goes. */
    private fun thinOut() {
        val last = count - 1
        count = 0
        for (i in 0 until last step 2) {
            times[count] = times[i]
            bytes[count++] = bytes[i]
        }
        times[count] = times[last]
        bytes[count++] = bytes[last]
    }

    private companion object {
        const val POINTS = 512
    }
}
