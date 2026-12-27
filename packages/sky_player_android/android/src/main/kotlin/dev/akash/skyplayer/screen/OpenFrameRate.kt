package dev.akash.skyplayer.screen

import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Tracks
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.ForwardingRenderer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.analytics.AnalyticsListener.EventTime
import dev.akash.skyplayer.extract.usualRateOf
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage

/**
 * What the display does about the frame rate of one open, by the viewer's wish:
 *
 * | Wish | On a TV | On a phone or a tablet |
 * |---|---|---|
 * | `off` | nothing | nothing |
 * | `seamlessOnly` | Media3 tells Android the rate of what it draws, from Android 11 on, and Android changes the display's where nobody sees it | the same |
 * | `always` | [FrameRateMatcher] asks for a display mode | the same as `seamlessOnly`: its display changes without going black |
 *
 * With `always` it is decided once in an open, before the film plays. Until then the picture's decoder isn't
 * ready for Media3, which goes on loading, and Dart hears that it opens: neither of a pause, nor that it is
 * ready. A new ExoPlayer, another quality or another track change nothing any more: in the middle of a scene
 * an uneven picture is better than none.
 *
 * The rate is the one that the source names. Where it names none, or one that no film has, it is measured
 * ([pictures]) in what is loaded before the film can play anyway. If that takes too long the film plays as it
 * is, to its end.
 *
 * For the main thread. After [end] it does nothing more.
 */
internal class OpenFrameRate(
    private var wish: FrameRateMatchingMessage?,
    isTv: Boolean,
    private val display: FrameRateMatcher,
    /** Whose film it is. */
    private val player: Any,
) {
    private val main = Handler(Looper.getMainLooper())
    private val isMatching = isTv && wish == FrameRateMatchingMessage.ALWAYS && display.hasChoice

    /** Whether the film has to wait. Read on the playback thread. */
    @Volatile
    private var isHeld = isMatching
    private var isDecided = !isMatching

    /** How many times it has waited for the display. Only the end of the last one lets the film go. */
    private var waits = 0

    /** Whether it was found out that the source names no rate. */
    private var isMeasured = false

    /** Whether the first picture is there, so that the film would soon play. */
    private var hasPicture = false
    private val measureNoLonger = Runnable { decide(pictures?.rate) }

    /** What measures the rate, or null where nobody needs it. */
    val pictures: PictureTimes? = if (isMatching) PictureTimes { main.post(::measured) } else null

    private var exo: ExoPlayer? = null

    init {
        if (isMatching) display.stay(player) else display.leave(player)
    }

    /** What [renderers] makes, with a picture that isn't ready while the display isn't. */
    fun over(renderers: RenderersFactory): RenderersFactory {
        if (!isMatching) return renderers
        return RenderersFactory { handler, video, audio, text, metadata ->
            val made = renderers.createRenderers(handler, video, audio, text, metadata)
            Array(made.size) { if (made[it].trackType == C.TRACK_TYPE_VIDEO) Held(made[it]) else made[it] }
        }
    }

    private inner class Held(renderer: Renderer) : ForwardingRenderer(renderer) {
        private var hasTold = false

        override fun isReady(): Boolean {
            val isReady = super.isReady()
            if (!isHeld || !isReady) return isReady
            if (!hasTold) main.post(::pictureCame)
            hasTold = true
            return false
        }
    }

    private fun pictureCame() {
        hasPicture = true
        measureOnlyAWhile()
    }

    /** The app is on the screen again. The film waits until the display is as it was. */
    fun comesBack() {
        if (isMatching && isDecided) hold { display.comesBack(player, it) }
    }

    /**
     * Holds the film until [wait] says that the display is ready. While a TV changes its mode its sound may be gone,
     * and Android tells that like headphones that are pulled out: nobody has asked for a pause.
     */
    private fun hold(wait: (onReady: () -> Unit) -> Unit) {
        val number = ++waits
        isHeld = true
        exo?.setHandleAudioBecomingNoisy(false)
        wait {
            if (number == waits) {
                isHeld = false
                exo?.setHandleAudioBecomingNoisy(true)
            }
        }
    }

    fun follow(exo: ExoPlayer) {
        this.exo = exo
        tellMedia3()
        if (!isDecided) exo.addAnalyticsListener(news) else if (isHeld) exo.setHandleAudioBecomingNoisy(false)
    }

    fun leave() {
        exo?.removeAnalyticsListener(news)
        exo = null
    }

    /** Takes the viewer's wish while it plays. A display mode counts from the next open, or it would go black. */
    fun configure(wish: FrameRateMatchingMessage) {
        this.wish = wish
        tellMedia3()
    }

    /** Two that ask for a rate, the window and the surface, would ask against each other. */
    private fun tellMedia3() {
        exo?.videoChangeFrameRateStrategy =
            if (isMatching || wish == FrameRateMatchingMessage.OFF) {
                C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF
            } else {
                C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_ONLY_IF_SEAMLESS
            }
    }

    fun end() {
        leave()
        isDecided = true
        pictures?.stop()
        main.removeCallbacks(measureNoLonger)
    }

    private val news = object : AnalyticsListener {
        override fun onTracksChanged(eventTime: EventTime, tracks: Tracks) {
            if (tracks.isEmpty) return
            val group = tracks.groups.firstOrNull { it.type == C.TRACK_TYPE_VIDEO && it.isSelected }
            // Sound only.
                ?: return decide(null)
            see((0 until group.length).filter(group::isTrackSelected).map(group::getTrackFormat))
        }

        override fun onVideoInputFormatChanged(eventTime: EventTime, format: Format, reuse: DecoderReuseEvaluation?) =
            see(listOf(format))
    }

    private fun see(formats: List<Format>) {
        if (isDecided) return
        val named = formats.firstNotNullOfOrNull { usualRateOf(it.frameRate.toDouble()) }
        if (named != null) return decide(named)
        if (isMeasured) return
        isMeasured = true
        if (pictures!!.isDone) measured() else measureOnlyAWhile()
    }

    /** On a slow connection the times of the pictures come late, but so does all else that a start needs. */
    private fun measureOnlyAWhile() {
        if (isDecided || !isMeasured || !hasPicture) return
        main.removeCallbacks(measureNoLonger)
        main.postDelayed(measureNoLonger, MEASURES_MS)
    }

    /** All pictures that it takes were read. Until it [isMeasured] the source may still name the rate itself. */
    private fun measured() {
        if (isMeasured) decide(pictures?.rate)
    }

    private fun decide(rate: Double?) {
        if (isDecided) return
        isDecided = true
        main.removeCallbacks(measureNoLonger)
        exo?.removeAnalyticsListener(news)
        pictures?.stop()
        Log.d(TAG, "${rate ?: "An unknown number of"} pictures a second${if (isMeasured) ", measured" else ""}")
        hold { display.match(player, rate, it) }
    }

    private companion object {
        const val TAG = "SkyPlayer"

        /** Once the first picture is there. A film has the others by then, and radio with a cover never has. */
        const val MEASURES_MS = 2_000L
    }
}
