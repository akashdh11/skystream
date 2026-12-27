package dev.akash.skyplayer.subtitles

import android.content.Context
import android.widget.FrameLayout
import androidx.media3.common.text.Cue
import androidx.media3.ui.SubtitleView

/**
 * The subtitles over a player's picture. It keeps what there is to show as it came, so that a new [style],
 * new controls or another size of the window change it at once. As large as the player's view, and not as
 * the picture: the text may stand below that, and doesn't grow with it. For the main thread.
 *
 * [rim] is how much of the width a text leaves free at each side.
 */
internal class SubtitleLayer(context: Context, private val rim: Double = RIM) : FrameLayout(context) {
    private val view = SubtitleView(context)
    private var cues: List<Cue> = emptyList()
    private var look: SubtitleLook? = null

    var style = DEFAULT_STYLE
        set(value) = change(field != value) { field = value }

    /** How much of the height the controls take at the bottom. */
    var bottomInset = 0.0
        set(value) = change(field != value) { field = value }

    /** How much of the width something covers at each side. The text stands in the room between. */
    var sideInsets = SideInsets.NONE
        set(value) = change(field != value) { field = value }

    /** The film's width to its height, as it is shown; zero while that isn't known. For picture subtitles only. */
    var pictureRatio = 0f
        set(value) = change(field != value) { field = value }

    init {
        addView(view, LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
    }

    /** Shows [cues] in place of what showed. */
    fun show(cues: List<Cue>) {
        if (cues.isEmpty() && this.cues.isEmpty()) return
        this.cues = cues
        view.setCues(look?.dress(cues))
    }

    private inline fun change(isNew: Boolean, set: () -> Unit) {
        set()
        if (isNew && look != null) dress(width, height)
    }

    private fun dress(width: Int, height: Int) {
        val look = SubtitleLook(resources.displayMetrics, width, height, style, bottomInset, pictureRatio, sideInsets, rim)
        this.look = look
        look.applyTo(view)
        giveGapToWhatDraws()
        view.setCues(look.dress(cues))
    }

    /**
     * The view within Media3's draws, and minds a padding of its own as well. With the gap outside of it, it
     * ends above the gap, and what it draws below its end is cut off: over a `SurfaceView` Android shows of
     * a window only where a view says that it draws.
     */
    private fun giveGapToWhatDraws() {
        view.getChildAt(0).setPadding(view.paddingLeft, 0, view.paddingRight, view.paddingBottom)
        view.setPadding(0, 0, 0, 0)
    }

    /** Before the children are measured, so that they have their new gap in the same pass. */
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val height = MeasureSpec.getSize(heightMeasureSpec)
        if (width > 0 && height > 0 && (look == null || width != measuredWidth || height != measuredHeight)) dress(width, height)
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }
}
