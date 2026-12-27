package dev.akash.skyplayer.cs3

import android.graphics.Canvas
import android.graphics.Paint
import android.text.Layout
import android.text.Layout.Alignment
import android.text.Spanned
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.style.BackgroundColorSpan
import android.text.style.LineBackgroundSpan

/**
 * A box with round corners behind each line.
 *
 * From CloudStream (GPL-3.0), `ui/player/RoundedBackgroundColorSpan.kt`, inspired by
 * <https://medium.com/@Semper_Viventem/simple-implementation-of-rounded-background-for-text-in-android-60a7706c0419>.
 * FORK.md says what differs from it.
 *
 * Media3's `SubtitlePainter` draws a text with an edge twice, the edge first and then the letters. Only the
 * first of them may have the box, or it would cover the edge. The painter marks that one itself: it gives
 * it a [BackgroundColorSpan] when the style has a background colour. So the style has one that nobody can
 * see, [markOf], and this draws where that is.
 */
internal class RoundedBackgroundColorSpan(
    private val alignment: Alignment,
    private val padding: Float,
    private val radius: Float,
    /** One for all cues. */
    private val paint: Paint,
) : LineBackgroundSpan {
    override fun drawBackground(
        canvas: Canvas,
        textPaint: Paint,
        left: Int,
        right: Int,
        top: Int,
        baseline: Int,
        bottom: Int,
        text: CharSequence,
        start: Int,
        end: Int,
        lineNumber: Int,
    ) {
        if (text !is Spanned || text.getSpans(start, end, BackgroundColorSpan::class.java).isEmpty()) return
        // The line may end with the blank it was broken at, which takes no place.
        var last = end
        while (last > start && text[last - 1].isWhitespace()) last--
        if (last == start) return

        val width = Layout.getDesiredWidth(text, start, last, textPaint as TextPaint)
        val room = right - left - width
        val textLeft = left + when (alignment) {
            Alignment.ALIGN_CENTER -> room / 2
            Alignment.ALIGN_NORMAL -> if (isRightToLeft(text, start)) room else 0f
            Alignment.ALIGN_OPPOSITE -> if (isRightToLeft(text, start)) 0f else room
        }
        canvas.drawRoundRect(
            textLeft - padding, top.toFloat(), textLeft + width + padding, bottom.toFloat(), radius, radius, paint,
        )
    }

    /** As Android's `StaticLayout` finds it out for the paragraph that the place [at] is in. */
    private fun isRightToLeft(text: CharSequence, at: Int): Boolean {
        val first = if (at == 0) 0 else text.lastIndexOf('\n', at - 1) + 1
        val end = text.indexOf('\n', at).let { if (it < 0) text.length else it }
        return TextDirectionHeuristics.FIRSTSTRONG_LTR.isRtl(text, first, end - first)
    }

    companion object {
        /** [argb] so faint that nobody sees it, and still a colour to Media3. */
        fun markOf(argb: Int) = (argb and 0xFFFFFF) or 0x01000000
    }
}
