package dev.akash.skyplayer.buffer

import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.TrackGroup
import androidx.media3.common.util.Clock
import androidx.media3.datasource.TransferListener
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.BaseMediaSource
import androidx.media3.exoplayer.source.DefaultCompositeSequenceableLoaderFactory
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MediaSourceEventListener
import androidx.media3.exoplayer.source.SampleQueue
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.SequenceableLoader
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocator

/**
 * A film whose picture and sound have loaders of their own. [pictures] and [sounds] are the lengths of the
 * segments in seconds; 0 is one file for both, in which the sound [falls] behind by a part of the time. The
 * sound's playlist comes [soundLateMs] late, and then [small] requests without any media (a key, an index).
 * What it has in each segment lies [earlyUs] before the times that the playlist gives. The last [silent]
 * seconds of one file have no sound, and the first [blind] no picture, though they count as loaded. Not every file
 * [isSeekable].
 */
internal class Show(
    val seconds: Int,
    val megabits: Double,
    val pictures: Int,
    val sounds: Int,
    val link: Double,
    val latencyMs: Long,
    val soundLateMs: Long = 0,
    val small: Int = 0,
    val earlyUs: Long = 0,
    val falls: Double = 0.0,
    val silent: Int = 0,
    val blind: Int = 0,
    val isSeekable: Boolean = true,
)

internal class ShowSource(private val show: Show, private val clock: Clock) : BaseMediaSource() {
    lateinit var period: ShowPeriod
        private set

    override fun getMediaItem(): MediaItem = MediaItem.fromUri("https://example.com/show")
    override fun maybeThrowSourceInfoRefreshError() = Unit
    override fun prepareSourceInternal(mediaTransferListener: TransferListener?) = refreshSourceInfo(
        SinglePeriodTimeline(show.seconds * 1_000_000L, show.isSeekable, false, false, null, mediaItem),
    )
    override fun releaseSourceInternal() = Unit
    override fun createPeriod(
        id: MediaSource.MediaPeriodId,
        allocator: Allocator,
        startPositionUs: Long,
    ): MediaPeriod =
        ShowPeriod(show, clock, allocator, createEventDispatcher(id)).also { period = it }
    override fun releasePeriod(mediaPeriod: MediaPeriod) = (mediaPeriod as ShowPeriod).release()
}

internal class ShowPeriod(
    private val show: Show,
    private val clock: Clock,
    private val allocator: Allocator,
    private val events: MediaSourceEventListener.EventDispatcher,
) : MediaPeriod {
    var held = 0L
        private set
    var soundAheadUs = Long.MAX_VALUE
        private set
    var pictureAheadUs = Long.MAX_VALUE
        private set

    private val link = Link(show.link)
    private val pictureBytes = (show.megabits * 125_000 / 25).toInt()
    private val groups = TrackGroupArray(
        TrackGroup("p", FilmPeriod.PICTURE),
        TrackGroup("a", FilmPeriod.SOUND.buildUpon().setLanguage("de").build()),
        TrackGroup("b", FilmPeriod.SOUND.buildUpon().setLanguage("fr").build()),
    )
    private lateinit var callback: MediaPeriod.Callback
    private var lastMs = 0L
    private val picture = Lane(FilmPeriod.PICTURE, show.pictures)
    private val sound = Lane(FilmPeriod.SOUND, show.sounds)
    private val file = OneFile()
    private val isFile = show.pictures == 0
    private val lanes = listOf(picture, sound)
    private val loader: SequenceableLoader = if (isFile) file else DefaultCompositeSequenceableLoaderFactory()
        .create(lanes, listOf(listOf(C.TRACK_TYPE_VIDEO), listOf(C.TRACK_TYPE_AUDIO)))
    private var language: TrackGroup? = null

    fun clear() {
        soundAheadUs = Long.MAX_VALUE
        pictureAheadUs = Long.MAX_VALUE
    }

    fun release() = lanes.forEach { it.queue.release() }

    override fun prepare(callback: MediaPeriod.Callback, positionUs: Long) {
        this.callback = callback
        lastMs = clock.elapsedRealtime()
        sound.thereMs = lastMs + show.soundLateMs
        sound.small = show.small
        callback.onPrepared(this)
    }

    private fun asks() = callback.onContinueLoadingRequested(this)

    /** What is common to the two loaders of `HlsSampleStreamWrapper` and `ChunkSampleStream`. */
    private inner class Lane(format: Format, private val length: Int) : SequenceableLoader {
        val queue: SampleQueue = SampleQueue.createWithoutDrm(allocator).also { it.format(format) }
        val isSound = format === FilmPeriod.SOUND
        private val type = if (isSound) C.TRACK_TYPE_AUDIO else C.TRACK_TYPE_VIDEO
        val size = if (isSound) Film.SOUND else pictureBytes
        val count = if (length == 0) 0 else (show.seconds + length - 1) / length
        var thereMs = 0L
        var small = 0
        var loads = false
        var opensMs = 0L
        var isFinished = false
        private var isSmall = false
        private var isPending = true
        private var pendingUs = 0L

        /** The segment that comes next, and the picture or the piece of sound in the one that loads. */
        private var chunk = 0
        private var at = 0
        private var written = 0
        private var loaded = 0L
        private var doneUs = 0L
        private var isWaiting = false

        fun reset(positionUs: Long, format: Format) {
            queue.reset()
            queue.format(format)
            isPending = true
            pendingUs = positionUs
            chunk = (positionUs / 1_000_000 / length).toInt()
            loads = false
            isFinished = false
            written = 0
        }

        override fun continueLoading(loadingInfo: LoadingInfo): Boolean {
            if (isFinished || loads) return false
            val now = clock.elapsedRealtime()
            if (now < thereMs) {
                isWaiting = true
                return false
            }
            if (chunk == count) {
                isFinished = true
                return true
            }
            loads = true
            opensMs = now + show.latencyMs
            isSmall = small > 0
            if (isSmall) {
                small--
                return true
            }
            if (isPending) doneUs = pendingUs
            isPending = false
            at = chunk * length * 25
            loaded = 0
            chunk++
            events.segmentBegins(type, queue.upstreamFormat!!)
            return true
        }

        /** Its playlist has come, or a request without media. */
        fun looks(now: Long) {
            if (isWaiting && now >= thereMs) {
                isWaiting = false
                asks()
            }
            if (loads && isSmall && now >= opensMs) {
                loads = false
                asks()
            }
        }

        val takes get() = loads && !isSmall

        fun take(bytes: Long) {
            var left = bytes
            while (left > 0) {
                val piece = minOf(left, (size - written).toLong()).toInt()
                queue.write(piece)
                written += piece
                loaded += piece
                left -= piece
                if (written < size) return
                written = 0
                val isKey = isSound || at % 50 == 0
                val timeUs = at * 40_000L - if (isSound) show.earlyUs else 0
                queue.sampleMetadata(timeUs, if (isKey) C.BUFFER_FLAG_KEY_FRAME else 0, size, 0, null)
                at++
                if (at == minOf(chunk * length, show.seconds) * 25) {
                    doneUs = at * 40_000L
                    loads = false
                    events.segmentLoaded(type, queue.upstreamFormat!!, loaded)
                    asks()
                    return
                }
            }
        }

        override fun isLoading() = loads

        override fun getNextLoadPositionUs() = when {
            isFinished -> C.TIME_END_OF_SOURCE
            isPending -> pendingUs
            else -> minOf(chunk * length, show.seconds) * 1_000_000L
        }

        override fun getBufferedPositionUs() = when {
            isFinished -> C.TIME_END_OF_SOURCE
            isPending -> pendingUs
            else -> maxOf(doneUs, queue.largestQueuedTimestampUs)
        }

        override fun reevaluateBuffer(positionUs: Long) = Unit
    }

    /** `ProgressiveMediaPeriod`: it asks after every MiB. */
    private inner class OneFile : SequenceableLoader {
        var loads = false
        var isFinished = false
        private var at = 0
        private var written = 0
        private var soundAt = 0
        private var loaded = 0L
        private var asksAt = 0L

        override fun continueLoading(loadingInfo: LoadingInfo): Boolean {
            if (isFinished || loads) return false
            loads = true
            asksAt = loaded + (1 shl 20)
            return true
        }

        fun take(bytes: Long) {
            var left = bytes
            while (left > 0 && loads) {
                val piece = minOf(left, (pictureBytes - written).toLong()).toInt()
                val isThere = at >= show.blind * 25
                if (isThere) picture.queue.write(piece)
                written += piece
                left -= piece
                loaded += piece
                if (written < pictureBytes) return
                written = 0
                if (isThere) picture.queue.sampleMetadata(
                    at * 40_000L, if (at % 50 == 0) C.BUFFER_FLAG_KEY_FRAME else 0, pictureBytes, 0, null,
                )
                at++
                val end = show.seconds * 25
                // What fell behind is at the end of the file, as it must be somewhere.
                val soundTo = minOf(if (at == end) end else (at * (1 - show.falls)).toInt(), end - show.silent * 25)
                while (soundAt < soundTo) {
                    sound.queue.write(Film.SOUND)
                    sound.queue.sampleMetadata(soundAt++ * 40_000L, C.BUFFER_FLAG_KEY_FRAME, Film.SOUND, 0, null)
                    loaded += Film.SOUND
                }
                isFinished = at == end
                if (isFinished || loaded >= asksAt) {
                    loads = false
                    asks()
                }
            }
        }

        override fun isLoading() = loads
        override fun getNextLoadPositionUs() = bufferedPositionUs
        override fun getBufferedPositionUs() = when {
            isFinished -> C.TIME_END_OF_SOURCE
            show.blind > 0 -> sound.queue.largestQueuedTimestampUs.coerceAtLeast(0)
            else -> lanes.minOf { it.queue.largestQueuedTimestampUs }.coerceAtLeast(0)
        }
        override fun reevaluateBuffer(positionUs: Long) = Unit
    }

    private fun SampleQueue.write(count: Int) {
        var rest = count
        while (rest > 0) rest -= sampleData(NOTHING, rest, false)
    }

    override fun reevaluateBuffer(positionUs: Long) {
        val now = clock.elapsedRealtime()
        val bytes = link.bytes(lastMs, now)
        lastMs = now
        if (isFile) file.take(bytes) else {
            lanes.forEach { it.looks(now) }
            val open = lanes.filter { it.takes && now >= it.opensMs }
            open.forEach { it.take(bytes / open.size) }
        }
        held = maxOf(held, allocator.totalBytesAllocated.toLong())
        fun ahead(lane: Lane) = if (isEnd(lane)) Long.MAX_VALUE
        else (lane.queue.largestQueuedTimestampUs.coerceAtLeast(0) - positionUs).coerceAtLeast(0)
        soundAheadUs = minOf(soundAheadUs, ahead(sound))
        pictureAheadUs = minOf(pictureAheadUs, ahead(picture))
    }

    private fun isEnd(lane: Lane) =
        if (isFile) file.isFinished else lane.nextLoadPositionUs == C.TIME_END_OF_SOURCE ||
            (!lane.loads && lane.nextLoadPositionUs == show.seconds * 1_000_000L)

    override fun continueLoading(loadingInfo: LoadingInfo) = loader.continueLoading(loadingInfo)
    override fun isLoading() = loader.isLoading
    override fun getBufferedPositionUs() = loader.bufferedPositionUs
    override fun getNextLoadPositionUs() = loader.nextLoadPositionUs

    override fun discardBuffer(positionUs: Long, toKeyframe: Boolean) =
        lanes.forEach { it.queue.discardTo(positionUs, toKeyframe, true) }

    override fun seekToUs(positionUs: Long): Long {
        if (isFile) {
            // It goes on loading where it is, also when there has been nothing yet for one of the two.
            for (queue in lanes.map { it.queue }) {
                check(queue.seekTo(positionUs, false) || queue.largestQueuedTimestampUs == Long.MIN_VALUE)
            }
        } else if (!lanes.all { it.queue.seekTo(positionUs, false) }) {
            picture.reset(positionUs, FilmPeriod.PICTURE)
            sound.reset(positionUs, language!!.getFormat(0))
        }
        return positionUs
    }

    override fun getAdjustedSeekPositionUs(positionUs: Long, seekParameters: SeekParameters) = positionUs
    override fun readDiscontinuity() = C.TIME_UNSET
    override fun maybeThrowPrepareError() = Unit
    override fun getTrackGroups() = groups

    override fun selectTracks(
        selections: Array<out ExoTrackSelection?>,
        mayRetainStreamFlags: BooleanArray,
        streams: Array<SampleStream?>,
        streamResetFlags: BooleanArray,
        positionUs: Long,
    ): Long {
        for (i in selections.indices) {
            val selection = selections[i]
            if (selection == null || !mayRetainStreamFlags[i]) streams[i] = null
            if (selection == null || streams[i] != null) continue
            val group = selection.trackGroup
            val lane = if (group.type == C.TRACK_TYPE_VIDEO) picture else sound
            if (lane === sound && !isFile) {
                if (language != null && language != group) {
                    sound.reset(positionUs, group.getFormat(0))
                    sound.thereMs = clock.elapsedRealtime() + show.soundLateMs
                }
                language = group
            }
            streams[i] = Stream(lane)
            streamResetFlags[i] = true
        }
        return positionUs
    }

    private inner class Stream(private val lane: Lane) : SampleStream {
        private val isAll get() = if (isFile) file.isFinished else lane.isFinished
        override fun isReady() = lane.queue.isReady(isAll)
        override fun maybeThrowError() = Unit
        override fun readData(holder: FormatHolder, buffer: DecoderInputBuffer, readFlags: Int) =
            lane.queue.read(holder, buffer, readFlags, isAll)
        override fun skipData(positionUs: Long): Int =
            lane.queue.getSkipCount(positionUs, isAll).also { lane.queue.skip(it) }
    }

    private companion object {
        val NOTHING = DataReader { _, _, length -> length }
    }
}
