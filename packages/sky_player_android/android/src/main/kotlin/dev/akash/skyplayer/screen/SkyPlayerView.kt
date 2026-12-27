package dev.akash.skyplayer.screen

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.os.Build
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.FrameLayout
import androidx.media3.ui.AspectRatioFrameLayout
import dev.akash.skyplayer.subtitles.SubtitleLayer
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * The picture of a player in one of Dart's pages. Black where nothing plays, and without a [screen].
 *
 * It is there to be looked at, and for nothing else: focus, touches and screen readers belong to Dart.
 */
@SuppressLint("ViewConstructor") // Only the plugin makes one, never a layout file.
internal class SkyPlayerView(
    context: Context,
    private val screen: Screen?,
    private val level: Int = Build.VERSION.SDK_INT,
) : FrameLayout(context), PlatformView, SurfaceHolder.Callback {
    /** Gives the surface the shape of the picture. */
    private val frame = AspectRatioFrameLayout(context)

    /** Lies over the whole view and not only over the picture: text may stand below that. */
    val subtitles = SubtitleLayer(context)

    /**
     * Covers the surface while it has no picture. A `SurfaceView` cuts a hole into the window, and
     * behind the window Flutter's own surface still holds the page it drew last. That would show.
     */
    private val shutter = View(context).apply { setBackgroundColor(Color.BLACK) }

    /** What can be drawn on now. */
    var surface: Surface? = null
        private set

    private val picture get() = frame.getChildAt(0) as SurfaceView

    /** Whether there is a picture on [surface]. Without one it covers nothing. */
    private var isDrawn = false

    /** Whether the picture has to be away: see [onVisibilityAggregated]. */
    private var isAway = false
    // Asked once more: a picture that stays for a moment too long is a flaw, a black film is a fault.
    private val goAway = Runnable { hide(!isShown) }

    /** How the picture is to lie in here. */
    var framing = Framing()
        set(value) {
            field = value
            place()
        }

    init {
        setBackgroundColor(Color.BLACK)
        // Or the frame would cut off what a pinch makes larger than itself, and the bars would stay.
        clipChildren = false
        descendantFocusability = FOCUS_BLOCK_DESCENDANTS
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        frame.addView(newSurface(), MATCH_PARENT, MATCH_PARENT)
        addView(frame, LayoutParams(MATCH_PARENT, MATCH_PARENT, android.view.Gravity.CENTER))
        addView(subtitles, MATCH_PARENT, MATCH_PARENT)
        addView(shutter, MATCH_PARENT, MATCH_PARENT)
        screen?.add(this)
    }

    /**
     * Up to Android 7.1 a surface goes below those that the window has already, and one of them is Flutter's, with the
     * page it drew last: that would lie over the film. So it asks for the place above them, which is still behind the
     * window. From Android 8 on it goes above them by itself.
     */
    private fun newSurface() = SurfaceView(context).apply {
        if (level < Build.VERSION_CODES.O) setZOrderMediaOverlay(true)
        if (isAway) visibility = INVISIBLE
        holder.addCallback(this@SkyPlayerView)
    }

    /**
     * Flutter hides this view, by one around it, as long as the page that it shows has no film. From Android 10 on the
     * surface goes with it. Before, a surface knows only whether its own view is hidden, and the last picture would lie
     * over the page. Flutter does it for single frames, too, as when it begins to show the film. Those don't count, for
     * a surface that goes takes the decoder's with it. And on a slow box they may be long, just when a decoder starts:
     * a surface without a picture stays.
     */
    override fun onVisibilityAggregated(isVisible: Boolean) {
        super.onVisibilityAggregated(isVisible)
        if (level >= Build.VERSION_CODES.Q) return
        removeCallbacks(goAway)
        if (isVisible) hide(false) else if (isDrawn) postDelayed(goAway, HIDDEN_FOR_MS)
    }

    private fun hide(isAway: Boolean) {
        this.isAway = isAway
        picture.visibility = if (isAway) INVISIBLE else VISIBLE
    }

    /** Shows what is on the surface: there is a first picture. */
    fun open() {
        shutter.visibility = INVISIBLE
        val isFirst = !isDrawn
        isDrawn = true
        // It began behind a page.
        if (isFirst && level < Build.VERSION_CODES.Q && !isShown) postDelayed(goAway, HIDDEN_FOR_MS)
    }

    fun shut() {
        shutter.visibility = VISIBLE
    }

    /**
     * The scale and the move go to the `SurfaceView` alone, so whatever lies over the picture stays where it
     * is. Android 7, our oldest, moves a surface together with its view's properties, and without a new layout.
     * On a TV a surface that is scaled, or larger than the screen, may no longer fit the chip that lays the
     * film under the page: then the graphics chip does that, which costs a weak box pictures.
     */
    private fun place() {
        frame.setAspectRatio(framing.ratio)
        val placement = placementOf(width, height, framing)
        frame.resizeMode = placement.resizeMode
        with(picture) {
            scaleX = placement.x.scale
            scaleY = placement.y.scale
            translationX = placement.x.move
            translationY = placement.y.move
        }
    }

    override fun onSizeChanged(width: Int, height: Int, oldWidth: Int, oldHeight: Int) {
        super.onSizeChanged(width, height, oldWidth, oldHeight)
        place()
    }

    /** Another surface takes the place of this one, which is lost. */
    fun renew() {
        val old = picture
        old.holder.removeCallback(this)
        lose()
        frame.removeView(old)
        frame.addView(newSurface(), 0, LayoutParams(MATCH_PARENT, MATCH_PARENT))
        place()
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        surface = holder.surface
        screen?.surfaceCame()
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

    override fun surfaceDestroyed(holder: SurfaceHolder) = lose()

    private fun lose() {
        if (surface == null) return
        surface = null
        isDrawn = false
        shut()
        screen?.surfaceGoes(this)
    }

    override fun getView(): View = this

    override fun dispose() {
        removeCallbacks(goAway)
        lose()
        screen?.remove(this)
    }

    private companion object {
        const val HIDDEN_FOR_MS = 300L
    }
}

/** [screenOf] a player's id gives where its picture goes. Null when there is no such player. */
internal class SkyPlayerViewFactory(private val screenOf: (Long) -> Screen?) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        // A number comes as an Int or a Long, as large as it is.
        val playerId = (args as? Map<*, *>)?.get("playerId") as? Number
        return SkyPlayerView(context, playerId?.let { screenOf(it.toLong()) })
    }

    companion object {
        /** `SkyPlayerSurface` asks for it by this name. */
        const val VIEW_TYPE = "dev.akash.skyplayer/view"
    }
}
