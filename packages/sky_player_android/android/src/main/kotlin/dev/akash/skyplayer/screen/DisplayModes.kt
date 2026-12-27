package dev.akash.skyplayer.screen

import kotlin.math.abs
import kotlin.math.roundToInt

/** What a display can be set to: its size in pixels, and how many pictures it shows a second. */
internal data class DisplayMode(val id: Int, val width: Int, val height: Int, val rate: Float)

/** The modes that show no less and no more than [this] one does. Another size would be another request. */
internal fun DisplayMode.siblings(all: List<DisplayMode>): List<DisplayMode> =
    all.filter { it.width == width && it.height == height }

/**
 * The mode in which a film of [rate] pictures a second runs evenly: each is shown equally long. Null where
 * the display has none, as for 24 on one that knows only 50 and 60.
 *
 * The first rule that tells two modes apart decides:
 *
 * | Rule | Example |
 * |---|---|
 * | an exact multiple, before one that is 0.1 % off and shows a picture twice every 40 s | 23.976 before 24 |
 * | the one that is on [now]: every change is two black seconds | 60 stays for 30 |
 * | 48 to 60 Hz: the controls move smoothly too, and every cable carries it | 50 before 25 |
 * | below that, before more: a TV may have no HDR left at 120 Hz, or fewer colours | 24 before 120 |
 */
internal fun modeFor(rate: Double, now: DisplayMode, all: List<DisplayMode>): DisplayMode? =
    now.siblings(all).filter { it.offBy(rate) <= NEARLY }.minWithOrNull(
        compareBy({ it.offBy(rate) > EXACT }, { it.id != now.id }, { it.rank }, { it.rate }),
    )

/** How far this mode's rate is from the closest multiple of [rate], as a share. */
private fun DisplayMode.offBy(rate: Double): Double {
    val times = (this.rate / rate).roundToInt()
    return if (times < 1) Double.MAX_VALUE else abs(this.rate / (times * rate) - 1)
}

private val DisplayMode.rank: Int
    get() = when {
        rate < 47 -> 1
        rate < 61 -> 0
        else -> 2
    }

/** 24 and 23.976 are 0.1 % apart. Android tells a rate as a float, and some boxes round it. */
private const val EXACT = 0.0004
private const val NEARLY = 0.0015
