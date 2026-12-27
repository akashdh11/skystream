package dev.akash.skyplayer.decode

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.exoplayer.ForwardingRenderer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererConfiguration
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.source.SampleStream

/** How far the picture is at one look, by the renderers' own clock. */
internal data class PictureLook(
    /** The last picture that the decoder was given, or [C.TIME_END_OF_SOURCE] once there are no more. */
    val readUs: Long,
    /** The one that belongs on the screen now. */
    val dueUs: Long,
    /** Whether there is another for the decoder to take, or the end. */
    val hasMore: Boolean,
)

/**
 * Media3 tells nobody which picture it asks a renderer for. This one keeps it, for the playback thread. And it has the
 * decoder stand still while the picture has a [rest]. To the player it is as if all went on: it is ready, and lets the film
 * go on and end. The way back is a jump to where the sound is by then, for the picture alone.
 */
internal class WatchedPicture(renderer: Renderer, private val rest: PictureRest) : ForwardingRenderer(renderer) {
    private var dueUs = C.TIME_UNSET
    private var source: PictureStream? = null
    private var offsetUs = 0L

    private var rests = false
        set(isSo) {
            field = isSo
            rest.hasBegun = isSo
        }

    /** While it [rests]: whether the film has come behind its last picture. */
    private var isThrough = false

    /** Until when the sound goes on without waiting for the first picture after a [rest], by the device's clock. */
    private var isAwaitedUntilUs = 0L
    private var nowUs = 0L

    /** Whether the decoder is still on its way to where the sound is after a [rest]. */
    private var isBehind = false
        set(isSo) {
            field = isSo
            rest.excusesDrops(isSo)
        }

    override fun enable(
        configuration: RendererConfiguration,
        formats: Array<Format>,
        stream: SampleStream,
        positionUs: Long,
        joining: Boolean,
        mayRenderStartOfStream: Boolean,
        startPositionUs: Long,
        offsetUs: Long,
        mediaPeriodId: MediaPeriodId,
    ) {
        rests = false
        isAwaitedUntilUs = 0
        isBehind = false
        super.enable(
            configuration, formats, over(stream, offsetUs), positionUs, joining, mayRenderStartOfStream,
            startPositionUs, offsetUs, mediaPeriodId,
        )
    }

    override fun disable() {
        isBehind = false
        super.disable()
    }

    override fun replaceStream(
        formats: Array<Format>,
        stream: SampleStream,
        startPositionUs: Long,
        offsetUs: Long,
        mediaPeriodId: MediaPeriodId,
    ) = super.replaceStream(formats, over(stream, offsetUs), startPositionUs, offsetUs, mediaPeriodId)

    private fun over(stream: SampleStream, offsetUs: Long): SampleStream {
        this.offsetUs = offsetUs
        isThrough = false
        return PictureStream(stream).also { source = it }
    }

    /** The player compares it with its own. */
    override fun getStream(): SampleStream? = if (super.getStream() == null) null else source?.stream

    override fun resetPosition(positionUs: Long, sampleStreamIsResetToKeyFrame: Boolean) {
        dueUs = positionUs
        isThrough = false
        isAwaitedUntilUs = 0
        isBehind = false
        source?.begins()
        super.resetPosition(positionUs, sampleStreamIsResetToKeyFrame)
    }

    override fun render(positionUs: Long, elapsedRealtimeUs: Long) {
        dueUs = positionUs
        nowUs = elapsedRealtimeUs
        val source = source
        source?.isToStop = rest.isOn
        if (!rests && rest.isOn && source?.mayStop(positionUs - offsetUs) == true) layDown()
        if (rests && !rest.isOn) takeUp()
        if (rests && source != null) isThrough = source.passes(positionUs - offsetUs)
        else super.render(positionUs, elapsedRealtimeUs)
        if (isBehind) isBehind = isAwaited && readingPositionUs <= positionUs + AHEAD_US
    }

    private fun layDown() {
        rests = true
        super.handleMessage(PictureRest.MSG_LET_GO, null)
    }

    private fun takeUp() {
        rests = false
        source?.begins()
        super.resetPosition(dueUs, /* sampleStreamIsResetToKeyFrame= */ true)
        isAwaitedUntilUs = nowUs + AWAITED_US
        isBehind = true
    }

    private val isAwaited get() = nowUs < isAwaitedUntilUs

    override fun isReady() = rests || isAwaited || super.isReady()

    override fun isEnded() = if (rests) isThrough else super.isEnded()

    /** Or the sound of the next part of the film would wait until the last picture of this one is over. */
    override fun hasReadStreamToEnd() = rests || super.hasReadStreamToEnd()

    /** Null while it has nothing to do, or nobody can say yet when its next picture comes. */
    fun look(): PictureLook? {
        if (state != Renderer.STATE_STARTED || dueUs == C.TIME_UNSET || rests || isAwaited) return null
        return PictureLook(readingPositionUs, dueUs, hasMore = stream?.isReady == true)
    }

    companion object {
        /**
         * Media3 waits for 5 s where a picture is switched on. But the decoder may have to begin many seconds before the
         * place, and whoever has only listened so far misses nothing that they had.
         */
        private const val AWAITED_US = 10_000_000L

        /** So far a decoder reads ahead that is with the sound. */
        private const val AHEAD_US = 250_000L

        /** What [renderers] makes, with each decoder of pictures under watch. */
        fun over(renderers: RenderersFactory, rest: PictureRest) =
            RenderersFactory { handler, video, audio, text, metadata ->
                val made = renderers.createRenderers(handler, video, audio, text, metadata)
                Array(made.size) { made[it].run { if (trackType == C.TRACK_TYPE_VIDEO) WatchedPicture(this, rest) else this } }
            }
    }
}

/**
 * Tells a decoder that has fallen silent from a film whose next picture isn't due yet. In a film of stills
 * that may take a minute.
 */
internal class NextPicture {
    private var given = 0

    /** One that the decoder has, and that had not been due when the last one came back. */
    private var nextUs: Long? = null

    /** What a decoder had before a seek never comes back. */
    fun forget() {
        nextUs = null
    }

    /** Whether one is missing by now, with so many [given] back since the decoder was switched on. */
    fun isMissing(look: PictureLook, given: Int): Boolean {
        if (given != this.given) forget()
        this.given = given
        nextUs = nextUs ?: look.readUs.takeIf { it > look.dueUs + EARLY_US }
        // One that takes nothing any more may have shown all it had before the next look.
        val next = nextUs ?: return look.hasMore && look.readUs != C.TIME_END_OF_SOURCE && look.dueUs > look.readUs
        // The last one there is may have been shown just now.
        return look.dueUs >= next && (look.hasMore || look.readUs > next)
    }

    private companion object {
        /**
         * Media3 gives a picture to the screen up to 50 ms before its time, which is three times as much of the film at
         * a speed of 3. And what has come back is counted a moment after the look: one may have been shown in between.
         */
        const val EARLY_US = 250_000L
    }
}
