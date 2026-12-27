package dev.akash.skyplayer.screen

import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.AspectRatioFrameLayout.RESIZE_MODE_FILL
import androidx.media3.ui.AspectRatioFrameLayout.RESIZE_MODE_FIT
import androidx.media3.ui.AspectRatioFrameLayout.RESIZE_MODE_ZOOM
import dev.akash.skyplayer.pigeon.VideoFitMessage
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.roundToLong

/** How large a picture is shown, in square pixels and turned upright. */
internal data class PictureSize(val width: Long, val height: Long) {
    /** Within what a view can be laid out for. */
    val ratio: Float get() = (width.toFloat() / height).coerceIn(1 / LONGEST, LONGEST)
}

/**
 * The size as shown of a picture that Media3 gives as [width] times [height], turned upright already, of
 * pixels that are [pixelRatio] times as wide as high. Null while there is none.
 *
 * A film's header names the pixels' shape, so it can be anything. What no film has is taken for a square.
 */
internal fun pictureSize(width: Int, height: Int, pixelRatio: Float): PictureSize? {
    if (width <= 0 || height <= 0) return null
    val shape = if (pixelRatio in 1 / LONGEST_PIXEL..LONGEST_PIXEL) pixelRatio else 1f
    return PictureSize((width * shape).roundToLong().coerceAtLeast(1), height.toLong())
}

/**
 * The shape of a pixel in a picture of this [size]. FFmpeg's decoder doesn't tell it, and then the stream does: old
 * television and DVDs have such as aren't square.
 */
internal fun ExoPlayer.pixelRatio(size: VideoSize): Float =
    size.pixelWidthHeightRatio.takeIf { it != 1f } ?: videoFormat?.pixelWidthHeightRatio ?: 1f

/**
 * How the viewer wants to see a picture: its [fit], and what a pinch has made of it. It is scaled around its
 * middle, and then moved by fractions of the area, to the right and down.
 *
 * [ratio] is the picture's own, its width by its height, and 0 while there is none yet.
 */
internal data class Framing(
    val ratio: Float = 0f,
    val fit: VideoFitMessage = VideoFitMessage.FIT,
    val scale: Double = 1.0,
    val panX: Double = 0.0,
    val panY: Double = 0.0,
)

/** One direction of a picture in its area: where it begins and how long it is, and what the view does for it. */
internal data class Along(val start: Int, val length: Int, val scale: Float, val move: Float)

/**
 * Where the picture lies, in pixels of its area, and what is asked of the views for it: [resizeMode] of the
 * frame around the surface, scale and move of the surface alone. What lies beside it stays where it is.
 */
internal data class Placement(val resizeMode: Int, val x: Along, val y: Along)

/** Where a picture that is framed as [framing] says lies in an area of [width] times [height]. */
internal fun placementOf(width: Int, height: Int, framing: Framing): Placement {
    val (frameWidth, frameHeight) = frameSize(width, height, framing)
    return Placement(
        resizeMode = when (framing.fit) {
            // The capabilities leave `original` out, so it doesn't come.
            VideoFitMessage.FIT, VideoFitMessage.ORIGINAL -> RESIZE_MODE_FIT
            VideoFitMessage.CROP -> RESIZE_MODE_ZOOM
            VideoFitMessage.STRETCH -> RESIZE_MODE_FILL
        },
        x = along(width, frameWidth, framing.scale, framing.panX),
        y = along(height, frameHeight, framing.scale, framing.panY),
    )
}

/** What `AspectRatioFrameLayout` makes of itself: `onMeasure`, with its tolerance and its rounding. */
private fun frameSize(width: Int, height: Int, framing: Framing): Pair<Int, Int> {
    val ratio = framing.ratio
    if (width <= 0 || height <= 0 || ratio <= 0) return width to height
    val wider = ratio / (width.toFloat() / height) - 1
    // As little as that nobody sees, and without it a hair of black would stay at the edge.
    if (abs(wider) <= SAME_SHAPE || framing.fit == VideoFitMessage.STRETCH) return width to height
    val isFullWidth = (wider > 0) != (framing.fit == VideoFitMessage.CROP)
    return if (isFullWidth) width to (width / ratio).toInt() else (height * ratio).toInt() to height
}

/** [area] and [frame] are lengths. The frame stands in the middle of the area. */
private fun along(area: Int, frame: Int, scale: Double, pan: Double): Along {
    val laidOut = (area - frame) / 2
    if (area <= 0 || frame <= 0) return Along(laidOut, frame, 1f, 0f)
    // On whole pixels. Beside an edge between two there may be a hair of what lies behind the window.
    val length = (frame * scale.orElse(1.0) { it > 0 }.coerceIn(SMALLEST, LARGEST)).roundToInt().coerceAtLeast(1)
    // Out of sight it would look as if the film had broken off.
    val farthest = (area + length) / 2.0 - minOf(area, length) * LEAST_SEEN
    val panned = (pan.orElse(0.0) { true } * area).coerceIn(-farthest, farthest)
    val shift = (frame - length) / 2.0
    val start = laidOut + (shift + panned).roundToInt()
    return Along(start, length, length.toFloat() / frame, (start - laidOut - shift).toFloat())
}

private inline fun Double.orElse(other: Double, isFine: (Double) -> Boolean) =
    if (isFinite() && isFine(this)) this else other

/** The most stretched pixels in use, those of 3D films with half the width, are twice as wide as high. */
private const val LONGEST_PIXEL = 10f

/** A picture that fills the area would be longer than a number can say, and that ended the app. */
private const val LONGEST = 50f

/** `AspectRatioFrameLayout.MAX_ASPECT_RATIO_DEFORMATION_FRACTION`. */
private const val SAME_SHAPE = 0.01f

/** The port has no limits. Beyond these nobody sees what it is. */
private const val SMALLEST = 0.1
private const val LARGEST = 10.0

/** So much of the picture, or of the area where that is smaller, always stays in sight. */
private const val LEAST_SEEN = 0.25
