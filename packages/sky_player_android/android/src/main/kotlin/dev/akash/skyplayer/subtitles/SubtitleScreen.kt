package dev.akash.skyplayer.subtitles

import androidx.media3.common.text.Cue
import dev.akash.skyplayer.pigeon.SubtitleStyleMessage

/**
 * What the subtitles of one player look like, and what they say now. It outlives every open, and every view
 * that shows them: a new one looks like the others from the start. For the main thread.
 */
internal class SubtitleScreen {
    private val layers = mutableListOf<SubtitleLayer>()

    var style: SubtitleStyleMessage = DEFAULT_STYLE
        set(value) {
            field = value
            for (layer in layers) layer.style = value
        }

    /** How much of the height the controls take at the bottom. */
    var bottomInset = 0.0
        set(value) {
            field = value
            for (layer in layers) layer.bottomInset = value
        }

    /** How much of the width something covers at each side. */
    var sideInsets = SideInsets.NONE
        set(value) {
            field = value
            for (layer in layers) layer.sideInsets = value
        }

    /** The film's width to its height, as it is shown. Zero while nobody knows. */
    var pictureRatio = 0f
        set(value) {
            field = value
            for (layer in layers) layer.pictureRatio = value
        }

    /** What shows now, as it came. */
    var cues: List<Cue> = emptyList()
        private set

    fun add(layer: SubtitleLayer) {
        layers += layer
        layer.style = style
        layer.bottomInset = bottomInset
        layer.sideInsets = sideInsets
        layer.pictureRatio = pictureRatio
        layer.show(cues)
    }

    fun remove(layer: SubtitleLayer) {
        layers -= layer
    }

    /** Shows these in place of what showed. */
    fun show(cues: List<Cue>) {
        if (cues.isEmpty() && this.cues.isEmpty()) return
        this.cues = cues.take(MOST_AT_ONCE)
        for (layer in layers) layer.show(this.cues)
    }
}
