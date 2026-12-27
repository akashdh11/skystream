package dev.akash.skyplayer.errors

import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.StreamKey
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.WrappingMediaSource
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocator
import java.io.IOException

/**
 * Has all that was loaded of [media3] played before the error of what can't be loaded counts.
 *
 * Media3 asks each renderer that isn't ready for the error of its stream (`ExoPlayerImplInternal.doSomeWork`), and gets
 * the one that ended the loading, whatever still lies in the queues (`ProgressiveMediaPeriod.maybeThrowError`). A film
 * that is cut off, or whose playlist names a segment that nobody has, would end wherever a picture is late: at its start,
 * while the decoder is on its way from the keyframe, and at each jump inside the buffer.
 */
internal class PlaysOut(
    val media3: MediaSource,
    private val prepared: () -> Unit = {},
    /** Whether a picture that nobody sees isn't loaded: [PictureLoads][dev.akash.skyplayer.net.PictureLoads]. */
    private val stopsPicture: () -> Boolean = { false },
) : WrappingMediaSource(media3) {
    override fun createPeriod(id: MediaSource.MediaPeriodId, allocator: Allocator, startPositionUs: Long): MediaPeriod {
        prepared()
        return PlaysOutPeriod(super.createPeriod(id, allocator, startPositionUs), stopsPicture)
    }

    override fun releasePeriod(mediaPeriod: MediaPeriod) = super.releasePeriod((mediaPeriod as PlaysOutPeriod).period)
}

/** How long the film may stand for a load that is on its way, once a part of it can't be had. */
private const val STANDS_MS = 20_000L

/** Everything in here happens on the playback thread. */
private class PlaysOutPeriod(val period: MediaPeriod, private val stopsPicture: () -> Boolean) :
    MediaPeriod by period, MediaPeriod.Callback {
    private lateinit var callback: MediaPeriod.Callback

    /** The streams of the picture and the sound. The film is as long as they are. */
    private var leading = emptyList<Stream>()

    override fun prepare(callback: MediaPeriod.Callback, positionUs: Long) {
        this.callback = callback
        period.prepare(this, positionUs)
    }

    override fun onPrepared(mediaPeriod: MediaPeriod) = callback.onPrepared(this)

    override fun onContinueLoadingRequested(source: MediaPeriod) = callback.onContinueLoadingRequested(this)

    override fun selectTracks(
        selections: Array<out ExoTrackSelection?>,
        mayRetainStreamFlags: BooleanArray,
        streams: Array<SampleStream?>,
        streamResetFlags: BooleanArray,
        positionUs: Long,
    ): Long {
        // Media3's periods know only streams of their own.
        val inner = Array(streams.size) { (streams[it] as Stream?)?.media3 }
        val startUs = period.selectTracks(selections, mayRetainStreamFlags, inner, streamResetFlags, positionUs)
        for (i in streams.indices) {
            // A stream that stays must stay the same for the player, or it starts the decoder anew.
            if ((streams[i] as Stream?)?.media3 === inner[i]) continue
            streams[i] = inner[i]?.let { Stream(it, type = selections[i]?.trackGroup?.type) }
        }
        leading = streams.mapNotNull { stream -> (stream as Stream?)?.takeIf { it.leads } }
        return startUs
    }

    /**
     * Once a part of the film can't be had Media3 loads none of the others either (`MediaPeriodHolder.hasLoadingError`).
     * It has to know that while the error is held back, too. Or it would take itself to be loading still, and with less
     * left than a start asks for it would wait for ever (`ExoPlayerImplInternal.shouldTransitionToReadyState`).
     */
    override fun getNextLoadPositionUs(): Long =
        if (leading.any { it.hasFailed() }) C.TIME_END_OF_SOURCE else period.nextLoadPositionUs

    /**
     * Whether the picture or the sound has nothing left, and nothing is on its way. What the other one has can't be played
     * then: another sound that is chosen after the picture has failed gets nothing any more, and the film would stand.
     *
     * What is on its way may never come: subtitles behind a break in the times wait for the picture's or the sound's word,
     * without a limit (`TimestampAdjuster.sharedInitializeOrWait`).
     */
    private fun hasRunDry(): Boolean {
        val mostMs = leading.maxOfOrNull { it.emptyForMs() ?: -1 } ?: -1
        return mostMs >= if (period.isLoading) STANDS_MS else 0
    }

    private inner class Stream(val media3: SampleStream, private val type: Int?) : SampleStream by media3 {
        val leads = type !in ASIDE

        /**
         * A picture that isn't loaded has neither run dry nor failed: it begins anew when somebody looks. Its error would
         * end the loading of the sound.
         */
        private val rests get() = type == C.TRACK_TYPE_VIDEO && stopsPicture()

        /** Since when it has nothing left. Looked at while an error is held back. */
        private var emptySinceMs: Long? = null

        fun emptyForMs(): Long? {
            if (rests) emptySinceMs = null
            if (rests || media3.isReady) return null
            val nowMs = SystemClock.elapsedRealtime()
            return nowMs - (emptySinceMs ?: nowMs.also { emptySinceMs = it })
        }

        override fun readData(formats: FormatHolder, buffer: DecoderInputBuffer, readFlags: Int): Int =
            media3.readData(formats, buffer, readFlags).also { if (it == C.RESULT_BUFFER_READ) emptySinceMs = null }

        fun hasFailed() = try {
            if (!rests) media3.maybeThrowError()
            false
        } catch (_: IOException) {
            true
        }

        /**
         * A queue that waits for its keys isn't ready, so what goes wrong with those comes out as ever.
         *
         * At an error of its text Media3 switches the subtitles off, for the rest of the film. Where the picture or the
         * sound has one, that is for them to tell. One of the text alone comes out at once: until it is off, the others
         * don't load on either (`CompositeSequenceableLoader.continueLoading`).
         */
        override fun maybeThrowError() {
            val isHeld = if (leads) media3.isReady && hasFailed() && !hasRunDry() else leading.any { it.hasFailed() }
            if (!isHeld && !rests) media3.maybeThrowError()
        }

        // A default method, which a delegate leaves out.
        override fun getFlags(): Int = media3.flags
    }

    // Default methods, which a delegate leaves out.

    override fun getStreamKeys(trackSelections: List<ExoTrackSelection>): List<StreamKey> =
        period.getStreamKeys(trackSelections)

    override fun setUsesStreamPrerollFlags() = period.setUsesStreamPrerollFlags()

    override fun setEndPositionUs(endPositionUs: Long): Long = period.setEndPositionUs(endPositionUs)

    private companion object {
        /** Media3 plays on without these. */
        val ASIDE = setOf(C.TRACK_TYPE_TEXT, C.TRACK_TYPE_METADATA)
    }
}
