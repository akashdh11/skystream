package dev.akash.skyplayer.buffer

import androidx.media3.common.C
import androidx.media3.common.StreamKey
import androidx.media3.common.util.Util
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MediaSourceEventListener
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.WrappingMediaSource
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocation
import androidx.media3.exoplayer.upstream.Allocator
import java.util.concurrent.atomic.AtomicLong

/** A step back, unless the viewer has set another. Nobody goes back by much less. */
private const val STEP_BACK_US = 10_000_000L

/**
 * Keeps what was played from eating what lies ahead.
 *
 * Media3 keeps a fixed number of seconds behind the playing position. Of a loud film those are more
 * bytes than the whole budget. The buffer is full of them then, nothing is loaded, and Media3 frees
 * them only when less than half a second lies ahead (`ExoPlayerImplInternal.shouldContinueLoading`):
 * every hiccup of the network stops the picture. So here they get their share of the budget
 * ([shareBehind]) and not more, and whole groups of pictures only, since a seek needs a keyframe.
 *
 * Where that share is too small for a step back, it would be there for nothing. Then only the group
 * that plays stays: a picture that was switched off comes back with it.
 */
internal class BackBufferSource(
    source: MediaSource,
    private val backBufferUs: Long,
    private val loadControl: SkyLoadControl,
) : WrappingMediaSource(source) {
    /** What tells the load control when a segment begins, and how large it was, on the playback thread. */
    private val segments = object : MediaSourceEventListener {
        override fun onLoadStarted(
            windowIndex: Int,
            mediaPeriodId: MediaSource.MediaPeriodId?,
            loadEventInfo: LoadEventInfo,
            mediaLoadData: MediaLoadData,
            retryCount: Int,
        ) {
            if (retryCount == 0 && mediaLoadData.isLarge) loadControl.segmentBegins()
        }

        override fun onLoadCompleted(
            windowIndex: Int,
            mediaPeriodId: MediaSource.MediaPeriodId?,
            loadEventInfo: LoadEventInfo,
            mediaLoadData: MediaLoadData,
        ) {
            if (mediaLoadData.isLarge) loadControl.segmentLoaded(loadEventInfo.bytesLoaded)
        }
    }

    /**
     * Whether it is a segment of the picture, or of all in one. A whole file has no format here. It asks after every
     * MiB, so its size doesn't matter.
     */
    private val MediaLoadData.isLarge
        get() = dataType == C.DATA_TYPE_MEDIA && trackFormat != null && trackType !in SMALL

    override fun prepareSourceInternal() {
        // With a handler for this very thread it hears of a segment before Media3 asks for the next.
        addEventListener(Util.createHandlerForCurrentLooper(), segments)
        super.prepareSourceInternal()
    }

    override fun releaseSourceInternal() {
        super.releaseSourceInternal()
        removeEventListener(segments)
    }

    override fun createPeriod(
        id: MediaSource.MediaPeriodId,
        allocator: Allocator,
        startPositionUs: Long,
    ): MediaPeriod {
        val own = OwnBytes(allocator)
        val period = super.createPeriod(id, own, startPositionUs)
        return BackBufferPeriod(period, own, backBufferUs, loadControl)
    }

    override fun releasePeriod(mediaPeriod: MediaPeriod) =
        super.releasePeriod((mediaPeriod as BackBufferPeriod).period)

    private companion object {
        /** Segments that are never large. Between two of the picture several of these may come. */
        val SMALL = setOf(C.TRACK_TYPE_AUDIO, C.TRACK_TYPE_TEXT)
    }
}

/** Everything in here happens on the playback thread. */
private class BackBufferPeriod(
    val period: MediaPeriod,
    private val own: OwnBytes,
    private val backBufferUs: Long,
    private val loadControl: SkyLoadControl,
) : MediaPeriod by period, MediaPeriod.Callback {
    private lateinit var callback: MediaPeriod.Callback
    private val bytes = BytesByTime(grain = loadControl.capBytes / 256L)
    private val keyframes = Keyframes()
    private val stepBackUs = minOf(STEP_BACK_US, backBufferUs)

    /** The stream that says where the keyframes are: the picture, or the sound without one. */
    private var leading: SampleStream? = null

    /** The group of pictures that plays, the first of [keyframes], is too large to be kept. */
    private var isTooLarge = false

    /** Nothing from before this is held in full: it was thrown away up to here, or the period began anew here. */
    private var heldFromUs = Long.MIN_VALUE

    /** The sound goes to the frame. What is left of the picture before that, from its keyframe on, is no use alone. */
    private fun discard(upToUs: Long, toKeyframe: Boolean = true) {
        period.discardBuffer(upToUs, toKeyframe)
        heldFromUs = maxOf(heldFromUs, upToUs)
    }

    /**
     * Media3 calls this a hundred times a second, with the playing position less the back buffer.
     * It gets that, and then a later position as often as it takes, up to the playing one.
     */
    override fun discardBuffer(positionUs: Long, toKeyframe: Boolean) {
        discard(positionUs, toKeyframe)
        // Without a back buffer that was the playing position, and so it is when Media3 clears it.
        if (!toKeyframe) {
            loadControl.keptBehindUs = 0
            return
        }
        val playingUs = positionUs + backBufferUs
        val share = loadControl.shareBehind
        keyframes.forgetBefore(positionUs)
        // After a group that was too large nothing is kept until one has been played that would have
        // fitted. Films keep to one length, and to begin with a group only to drop it in the middle
        // takes its room from what lies ahead for nothing.
        while (isTooLarge && keyframes.second <= playingUs) {
            isTooLarge = after(keyframes.first) - after(keyframes.second) > share
            keyframes.removeFirst()
            if (!isTooLarge) discard(keyframes.first)
        }
        val isStepTooLarge = after(playingUs - stepBackUs) - after(playingUs) > share
        if (!isTooLarge && isStepTooLarge && keyframes.second <= playingUs) {
            keyframes.forgetBefore(playingUs)
            discard(keyframes.first)
        }
        while (!isTooLarge && own.held - after(playingUs) > share) {
            isTooLarge = keyframes.second > playingUs
            if (isTooLarge) break
            keyframes.removeFirst()
            discard(keyframes.first)
        }
        if (isTooLarge) discard(playingUs, toKeyframe = false)
        loadControl.keptBehindUs = if (isTooLarge) 0 else playingUs - keptFromUs(playingUs)
    }

    /** From where on a seek finds all that it needs. */
    private fun keptFromUs(playingUs: Long) =
        if (keyframes.first == Long.MIN_VALUE) playingUs
        else maxOf(keyframes.first, heldFromUs).coerceAtMost(playingUs)

    /** Notes whether the period has thrown away what it held, to go on at [atUs]. */
    private fun mayLoadAnew(atUs: Long) {
        // Media3's periods say then that they hold nothing beyond that place.
        if (period.bufferedPositionUs == atUs) heldFromUs = atUs
    }

    /**
     * Where no keyframe is as near as [seekParameters] allows, Media3 goes back by all of it. That comes short of the place
     * for nothing: the pictures from the keyframe on have to be decoded all the same.
     */
    override fun getAdjustedSeekPositionUs(positionUs: Long, seekParameters: SeekParameters): Long {
        val placeUs = period.getAdjustedSeekPositionUs(positionUs, seekParameters)
        return if (placeUs == positionUs - seekParameters.toleranceBeforeUs) positionUs else placeUs
    }

    override fun seekToUs(positionUs: Long): Long = period.seekToUs(positionUs).also {
        loadControl.jumpedTo(it)
        mayLoadAnew(it)
    }

    /** How many of the bytes held lie after a time. */
    private fun after(timeUs: Long) = bytes.after(timeUs, own.loaded)

    /** Media3 calls this for the period that loads, before anything else. */
    override fun reevaluateBuffer(positionUs: Long) {
        period.reevaluateBuffer(positionUs)
        val endUs = period.bufferedPositionUs
        if (endUs != C.TIME_END_OF_SOURCE) bytes.reached(endUs, own.loaded)
    }

    override fun prepare(callback: MediaPeriod.Callback, positionUs: Long) {
        this.callback = callback
        period.prepare(this, positionUs)
    }

    override fun onPrepared(mediaPeriod: MediaPeriod) = callback.onPrepared(this)

    override fun onContinueLoadingRequested(source: MediaPeriod) =
        callback.onContinueLoadingRequested(this)

    override fun selectTracks(
        selections: Array<out ExoTrackSelection?>,
        mayRetainStreamFlags: BooleanArray,
        streams: Array<SampleStream?>,
        streamResetFlags: BooleanArray,
        positionUs: Long,
    ): Long {
        val inner = Array(streams.size) { (streams[it] as Watched?)?.stream }
        val startUs = period.selectTracks(
            selections,
            mayRetainStreamFlags,
            inner,
            streamResetFlags,
            positionUs,
        )
        for (i in streams.indices) {
            // A stream that stays must stay the same for the player, or it starts the decoder anew.
            if ((streams[i] as Watched?)?.stream !== inner[i]) streams[i] = inner[i]?.let(::Watched)
        }
        leading = LEADING.firstNotNullOfOrNull { type ->
            selections.indices.firstOrNull { selections[it]?.trackGroup?.type == type }
        }?.let { streams[it] }
        mayLoadAnew(startUs)
        return startUs
    }

    private inner class Watched(val stream: SampleStream) : SampleStream by stream {
        override fun readData(
            formatHolder: FormatHolder,
            buffer: DecoderInputBuffer,
            readFlags: Int,
        ): Int {
            val result = stream.readData(formatHolder, buffer, readFlags)
            if (this === leading && result == C.RESULT_BUFFER_READ && buffer.isKeyFrame) {
                keyframes.add(buffer.timeUs)
            }
            return result
        }

        override fun getFlags(): Int = stream.flags
    }

    // Default methods, which a delegate leaves out.

    override fun getStreamKeys(trackSelections: List<ExoTrackSelection>): List<StreamKey> =
        period.getStreamKeys(trackSelections)

    override fun setUsesStreamPrerollFlags() = period.setUsesStreamPrerollFlags()

    override fun setEndPositionUs(endPositionUs: Long): Long = period.setEndPositionUs(endPositionUs)

    private companion object {
        val LEADING = listOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO)
    }
}

/**
 * What one period has loaded, and how much of that is still held. What the player holds in all
 * won't do: a seek throws away whatever was loaded of the periods after the one that plays.
 */
private class OwnBytes(private val inner: Allocator) : Allocator by inner {
    private val each = inner.individualAllocationLength.toLong()
    private val taken = AtomicLong()
    private val givenBack = AtomicLong()

    val loaded: Long get() = taken.get()
    val held: Long get() = loaded - givenBack.get()

    override fun allocate(): Allocation {
        taken.addAndGet(each)
        return inner.allocate()
    }

    override fun release(allocation: Allocation) {
        givenBack.addAndGet(each)
        inner.release(allocation)
    }

    override fun release(allocationNode: Allocator.AllocationNode) {
        var node: Allocator.AllocationNode? = allocationNode
        while (node != null) {
            givenBack.addAndGet(each)
            node = node.next()
        }
        inner.release(allocationNode)
    }
}

/** The keyframes that were read, from the one on that what is kept begins with. */
private class Keyframes {
    private val times = LongArray(MOST)
    private var count = 0

    val first get() = if (count > 0) times[0] else Long.MIN_VALUE
    val second get() = if (count > 1) times[1] else Long.MAX_VALUE

    fun add(timeUs: Long) {
        // After a seek back all from there on is read again.
        while (count > 0 && times[count - 1] >= timeUs) count--
        if (count == MOST) {
            // Sound has nothing but keyframes. Every second one will do, too.
            count /= 2
            for (i in 1 until count) times[i] = times[2 * i]
        }
        times[count++] = timeUs
    }

    /** Leaves the last one before or at a time as the first. */
    fun forgetBefore(timeUs: Long) {
        while (second <= timeUs) removeFirst()
    }

    fun removeFirst() {
        times.copyInto(times, 0, 1, count)
        count--
    }

    private companion object {
        const val MOST = 128
    }
}
