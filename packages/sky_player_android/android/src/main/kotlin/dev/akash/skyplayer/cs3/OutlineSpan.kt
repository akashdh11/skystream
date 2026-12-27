package dev.akash.skyplayer.cs3

import android.text.TextPaint
import android.text.style.CharacterStyle

/**
 * How thick the line around the letters is that Media3's `SubtitlePainter` draws. It has none of its own to set.
 *
 * From CloudStream (GPL-3.0), `ui/player/OutlineSpan.kt`, which has it from
 * <https://github.com/androidx/media/pull/1840>.
 */
internal class OutlineSpan(val widthPx: Float) : CharacterStyle() {
    override fun updateDrawState(tp: TextPaint) {
        tp.strokeWidth = widthPx
    }
}
