@file:JvmName("FrameRates")

package dev.akash.skyplayer.extract

import androidx.media3.common.Format
import kotlin.math.abs

/** What films and television are made in, and what the modes of a TV are made for. */
internal val USUAL_RATES = doubleArrayOf(
    24_000 / 1001.0,
    24.0,
    25.0,
    30_000 / 1001.0,
    30.0,
    50.0,
    60_000 / 1001.0,
    60.0,
)

/** How far off a usual rate is still that rate: some files round to a tenth of a millisecond. */
private const val ROUNDING = 0.002

/**
 * From one picture a second to 60, which may come out a little above it. A higher number is seldom
 * true: old films that were an AVI once say 120 over pictures that come 24 times a second. Media3
 * would take it for true, and turn down every decoder that promises 60 and no more.
 */
private val POSSIBLE_RATES = 1.0..60.5

/**
 * How many pictures a second a film has whose file says that each lasts [pictureNs]. One of the
 * usual rates comes out as exactly that one, since the closest two are only 0.1 % apart. A number
 * that no film can have gives [Format.NO_VALUE], as if the file had said nothing.
 */
internal fun frameRateOf(pictureNs: Long): Float {
    val rate = 1e9 / pictureNs
    if (rate !in POSSIBLE_RATES) return Format.NO_VALUE.toFloat()
    return (usualRateOf(rate) ?: rate).toFloat()
}

/** The usual rate that is meant by [rate]: a playlist says 23.98, and an MP4 only its average. Null for others. */
internal fun usualRateOf(rate: Double): Double? =
    USUAL_RATES.minBy { abs(it - rate) }.takeIf { abs(it - rate) < it * ROUNDING }
