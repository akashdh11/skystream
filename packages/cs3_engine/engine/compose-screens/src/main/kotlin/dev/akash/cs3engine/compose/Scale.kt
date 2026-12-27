package dev.akash.cs3engine.compose

import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * A slider's range as the whole numbers the older kind of slider has. Whole numbers stay themselves (1 to 60 seconds), for
 * the app writes them beside the slider; a slider with steps between other numbers counts its steps; any other goes from 0 to 100.
 */
internal class Scale(private val slide: Slide) {
    private val length = slide.end - slide.start
    private val step = if (slide.steps > 0) length / (slide.steps + 1) else 0f
    private val whole = slide.start.isWhole() && slide.end.isWhole() && slide.start >= 0 && slide.end <= MOST &&
        if (slide.steps > 0) step.isWhole() else length >= FEWEST

    val max: Int = when {
        length <= 0 -> 0
        whole -> slide.end.toInt()
        slide.steps > 0 -> slide.steps + 1
        else -> 100
    }

    fun position(value: Float): Int = when {
        length <= 0 -> 0
        whole -> value.nearest()
        else -> ((value - slide.start) / length * max).nearest()
    }.coerceIn(0, max)

    /** The value at [position], where the person moved it: on a slider with steps the nearest, and never the one it left. */
    fun chosen(position: Int): Float {
        if (length <= 0) return slide.start
        val at = (if (whole) position.toFloat() else slide.start + length * position / max).coerceIn(slide.start, slide.end)
        if (slide.steps <= 0) return at
        val now = ((slide.value - slide.start) / step).nearest()
        var next = ((at - slide.start) / step).nearest()
        if (next == now && position != position(slide.value)) next += if (position > position(slide.value)) 1 else -1
        return (slide.start + step * next).coerceIn(slide.start, slide.end)
    }

    private fun Float.isWhole() = abs(this - nearest()) < 0.001f

    /** Some pages divide by zero before they know their numbers. */
    private fun Float.nearest() = if (isNaN()) 0 else roundToInt()

    private companion object {
        const val MOST = 100_000f
        const val FEWEST = 10f
    }
}
