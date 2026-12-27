package dev.akash.skyplayer.screen

import dev.akash.skyplayer.extract.USUAL_RATES
import kotlin.math.abs
import kotlin.math.roundToLong

/** So many pictures tell 23.976 from 24, even where a file keeps their times in milliseconds only. */
internal const val PICTURES_TO_MEASURE = 48

/**
 * How many pictures a second a film has whose pictures come at [timesUs], in any order. One of the usual
 * rates, or null: for a film of another one, or of none, there is no display mode anyway.
 *
 * Every picture has to lie on the beat of a rate, a little off as it may be. One that is missing leaves its
 * beat empty, and one that is there twice adds none. The average would do for neither.
 */
internal fun measuredRate(timesUs: Collection<Long>): Double? {
    val times = timesUs.distinct().sorted()
    // The lowest that fits: whatever lies on the beat of 25 lies on that of 50, too.
    val lowest = USUAL_RATES.firstOrNull { unevenness(times, it) != null } ?: return null
    // 24 and 23.976 both fit. The one that drifts away from the pictures is wrong.
    return USUAL_RATES.filter { abs(it / lowest - 1) < TWINS }.minBy { unevenness(times, it) ?: Double.MAX_VALUE }
}

/** By how much the pictures at [times] are off the beat of [rate], or null where that isn't theirs. */
private fun unevenness(times: List<Long>, rate: Double): Double? {
    if (times.size < FEWEST) return null
    val beatUs = 1e6 / rate
    var pictures = 1
    var beats = 0L
    var lastUs = times[0]
    var earliest = 0.0
    var latest = 0.0
    for (timeUs in times) {
        val passed = (timeUs - lastUs) / beatUs
        if (passed < SAME_BEAT) continue
        beats += passed.roundToLong().coerceAtLeast(1)
        lastUs = timeUs
        pictures++
        val offUs = timeUs - times[0] - beats * beatUs
        earliest = minOf(earliest, offUs)
        latest = maxOf(latest, offUs)
        if (latest - earliest > MOST_OFF_US) return null
    }
    return (latest - earliest).takeIf { pictures >= FEWEST && beats <= pictures * MOST_BEATS }
}

/** With fewer, whose times are in milliseconds, 23.976 is taken for 24 too often, and 59.94 for 60. */
private const val FEWEST = 24

/** Two that are closer than this part of a beat are one picture, told twice. */
private const val SAME_BEAT = 0.25

/** Rounding to milliseconds makes 1,000 of it. At 60 a second a quarter of a beat is a little more than this. */
private const val MOST_OFF_US = 4_000.0

/** A slide show lies on the beat of any film. */
private const val MOST_BEATS = 3
private const val TWINS = 0.002
