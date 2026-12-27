package dev.akash.skyplayer.subtitles

import kotlin.math.roundToInt

/** The narrowest phone that Android knows, in logical pixels. */
private const val SMALLEST_PHONE = 320f

/** The text keeps a fifth of the height, however large the gap below it is. */
private const val LARGEST_GAP = 0.8

/**
 * How much smaller the text becomes in a window of this size, in logical pixels.
 *
 * CloudStream's text has a fixed size everywhere, 25 sp, and so does ours, wherever the window is as large
 * as a phone. That is this much of the window's height:
 *
 * | | Logical pixels | CloudStream | Here |
 * |---|---|---|---|
 * | A phone upright | 411 × 914 | 2.7 % (10.8 % of a film's in 16:9) | the same |
 * | A phone lying | 914 × 411 | 6.1 % | the same |
 * | A tablet | 1280 × 800 | 3.1 % | the same |
 * | A television, in HD or 4K | 960 × 540 | 4.6 % | the same |
 * | The film above a page | 411 × 231 | 10.8 % | 7.8 % |
 * | Picture-in-picture | 240 × 135 | 18.5 % | 7.8 % |
 *
 * On a television logical pixels follow the distance people sit at, so nothing is to be done there. A
 * share of the height, as Media3 does it, would make the text of a phone twice as large when it is held
 * upright, and a third smaller when it lies.
 */
internal fun smallWindowScale(widthDp: Float, heightDp: Float) = minOf(1f, minOf(widthDp, heightDp) / SMALLEST_PHONE)

/** How much of a window's width something covers at its left and at its right. */
internal data class SideInsets(val left: Double, val right: Double) {
    companion object {
        val NONE = SideInsets(0.0, 0.0)
    }
}

/**
 * So much of a window's width stays free at each side of a text. Android asks for it on a TV, as some sets cut off the edge
 * of what they show. On a phone held upright a long line would run from one edge of the screen to the other. The app reckons
 * with a line of nine tenths, too, where it keeps clear of one (`SubtitleRoom` in its `subtitle_style.dart`).
 */
internal const val RIM = 0.05

/**
 * Where a text of [width] pixels begins that would lie at [from] by its file's own word, so that all of it is between [first]
 * and [end]: moved as little as that takes. One that has no room there begins at [first].
 */
internal fun within(from: Int, width: Int, first: Int, end: Int) = from.coerceAtMost(end - width).coerceAtLeast(first)

/** Part of a window, in its pixels. */
internal data class Box(val left: Float, val top: Float, val width: Float, val height: Float)

/**
 * Where a film of this [ratio] lies in the window when all of it can be seen. Zero means nobody knows, and
 * it takes the whole window. Also where the film is made larger than the window, its picture subtitles
 * stay in here: they would be cut off otherwise.
 */
internal fun pictureBox(width: Float, height: Float, ratio: Float): Box {
    if (ratio <= 0 || width <= 0 || height <= 0) return Box(0f, 0f, width, height)
    val isWider = width / height > ratio
    val filmWidth = if (isWider) height * ratio else width
    val filmHeight = if (isWider) height else width / ratio
    // A pixel more or less is a matter of rounding, and no bar.
    if (width - filmWidth < 1 && height - filmHeight < 1) return Box(0f, 0f, width, height)
    return Box((width - filmWidth) / 2, (height - filmHeight) / 2, filmWidth, filmHeight)
}

/**
 * Where the plane of this [ratio] lies that a disc's subtitles were drawn for: around the [film], whose bars somebody
 * has cut off, but no wider than the window.
 */
internal fun planeAround(film: Box, ratio: Float, windowWidth: Float): Box {
    val width = maxOf(film.width, film.height * ratio).coerceAtMost(windowWidth)
    val height = width / ratio
    return Box(film.left + (film.width - width) / 2, film.top + (film.height - height) / 2, width, height)
}

/**
 * Where a picture goes that has its [place] on a [plane], when something covers a side of the window and only what lies
 * between [from] and [to] is seen. Nothing changes for a plane that is clear of it. Else the plane is laid into that
 * room, and gets as much smaller as it has to, with all that is on it. Up and down each picture keeps to the edge that
 * it is at: the line of a talk stays at the bottom of the film. The rule is the same in every engine.
 */
internal fun besideWhatCovers(place: Box, plane: Box, from: Float, to: Float): Box {
    // Half a pixel is a matter of rounding.
    if (plane.left > from - 0.5f && plane.left + plane.width < to + 0.5f) return place
    val scale = minOf(1f, (to - from) / plane.width)
    val height = place.height * scale
    val above = place.top - plane.top
    val below = plane.height - above - place.height
    val middle = above + place.height / 2
    val top = when {
        middle > plane.height * 2 / 3 -> plane.height - below * scale - height
        middle < plane.height / 3 -> above * scale
        else -> middle - height / 2
    }
    val left = (from + to - plane.width * scale) / 2 + (place.left - plane.left) * scale
    return Box(left, plane.top + top, place.width * scale, height)
}

/**
 * The gap below the text: the viewer's [offset] or the controls' [inset], whichever is larger, both a share of the [height].
 * Not the two together: text that is clear of the controls already stays where it is as they come.
 */
internal fun gapPx(height: Int, offset: Double, inset: Double) = (height * maxOf(share(offset), share(inset))).roundToInt()

/** Dart may send anything that is a number, and some things that are none. */
internal fun share(value: Double) = if (value.isNaN()) 0.0 else value.coerceIn(0.0, LARGEST_GAP)
