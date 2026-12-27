package dev.akash.skyplayer.screen

import android.os.SystemClock
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import dev.akash.skyplayer.PlaybackThread
import dev.akash.skyplayer.subtitles.SubtitleScreen

/**
 * Where the picture of one player goes. Dart may show it in several views at a time, as when one page
 * makes way for another. The newest that has a surface gets the picture, and an older one gets it back.
 *
 * It outlives its player for as long as a view of it is there: a surface that goes then may still be in
 * use too. All of this is for the main thread.
 */
internal class Screen(private val thread: PlaybackThread) : AnalyticsListener {
    /** In the order they were made. */
    private val views = mutableListOf<SkyPlayerView>()

    /** Who draws. */
    private var exo: ExoPlayer? = null

    /** The one that is drawn on, or would be, and since when. */
    private var target: SkyPlayerView? = null
    private var targetSinceMs = 0L

    /** Whether the picture that shows, if any, is still that of the open before. */
    private var isKept = false

    /** How the picture is framed in every view: also in the next one, with the shape of the last picture. */
    var framing = Framing()
        set(value) {
            field = value
            for (view in views) view.framing = value
        }

    /** What lies over the picture, on each view. */
    val subtitles = SubtitleScreen()

    /** Whether anybody can see a picture, or will as soon as there is a surface. */
    val hasView: Boolean get() = views.isNotEmpty()

    fun add(view: SkyPlayerView) {
        views += view
        view.framing = framing
        subtitles.add(view.subtitles)
    }

    fun remove(view: SkyPlayerView) {
        views -= view
        subtitles.remove(view.subtitles)
    }

    /** From now on [exo] draws. What was drawn last stays until it does. */
    fun show(exo: ExoPlayer) {
        this.exo = exo
        exo.addAnalyticsListener(this)
        draw()
    }

    /** Nobody draws any more. The last picture stays. */
    fun leave() {
        exo?.removeAnalyticsListener(this)
        exo = null
    }

    /** Black everywhere, until there is a picture of what comes next. */
    fun shut() {
        isKept = false
        views.forEach(SkyPlayerView::shut)
    }

    /** The picture stays until what comes next has one, or is known to have none. */
    fun keep() {
        isKept = true
    }

    /** A view has got a surface. */
    fun surfaceCame() {
        val newest = views.lastOrNull { it.surface != null }
        if (newest !== target) aim(newest)
    }

    /**
     * The surface of [view] goes as soon as this returns. No decoder may draw on it by then, or it
     * crashes: neither the one that does now, nor one before it that is still letting go.
     */
    fun surfaceGoes(view: SkyPlayerView) {
        val fromMs = SystemClock.elapsedRealtime()
        if (view === target) aim(views.lastOrNull { it.surface != null })
        if (thread.settle(LIMIT_MS)) {
            Log.d(TAG, "A surface goes after ${SystemClock.elapsedRealtime() - fromMs} ms")
        } else {
            Log.w(TAG, "A surface goes while a decoder may still draw on it")
        }
    }

    /**
     * A decoder hangs, and keeps the surface it draws on. No other can use that one again, so there have
     * to be new ones.
     */
    fun renew() {
        for (view in views.toList()) view.renew()
    }

    private fun aim(view: SkyPlayerView?) {
        target = view
        draw()
    }

    private fun draw() {
        targetSinceMs = SystemClock.elapsedRealtime()
        exo?.setVideoSurface(target?.surface)
    }

    /** A first picture is due after each new surface and each new source. */
    override fun onRenderedFirstFrame(eventTime: AnalyticsListener.EventTime, output: Any, renderTimeMs: Long) {
        // It may come late, from before the surface was lost. The new one can be the same object.
        if (output !== target?.surface || renderTimeMs < targetSinceMs) return
        isKept = false
        target?.open()
    }

    /** With sound only no picture would ever take the place of the one before. */
    override fun onTracksChanged(eventTime: AnalyticsListener.EventTime, tracks: Tracks) {
        if (isKept && !tracks.isEmpty && !tracks.containsType(C.TRACK_TYPE_VIDEO)) shut()
    }

    override fun onVideoSizeChanged(eventTime: AnalyticsListener.EventTime, videoSize: VideoSize) {
        val pixelRatio = exo?.pixelRatio(videoSize) ?: return
        val size = pictureSize(videoSize.width, videoSize.height, pixelRatio) ?: return
        framing = framing.copy(ratio = size.ratio)
        subtitles.pictureRatio = size.ratio
    }

    private companion object {
        const val TAG = "SkyPlayer"

        /** Android ends an app that doesn't answer for five seconds. */
        const val LIMIT_MS = 2_000L
    }
}
