package dev.akash.skyplayer.buffer

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.TrackGroup
import androidx.media3.common.util.Clock
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.BaseMediaSource
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MediaSourceEventListener
import androidx.media3.exoplayer.source.SampleQueue
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocator

/**
 * A film made of sizes and times only: 25 pictures a second with their sound, [megabits] a second
 * in all, a keyframe every [keyframeEvery] seconds that is eight times as large as another picture.
 */
internal class Film(
    val seconds: Int,
    val keyframeEvery: Int,
    val megabits: (second: Int) -> Double,
) {
    constructor(seconds: Int, keyframeEvery: Int, megabits: Double) :
        this(seconds, keyframeEvery, { megabits })

    val pictures = seconds * PICTURES
    val durationUs = seconds * 1_000_000L

    private val group = keyframeEvery * PICTURES
    private val sizes = IntArray(pictures) { picture ->
        val each = megabits(picture / PICTURES) * 125_000 / PICTURES - SOUND
        val share = each * group / (group + KEYFRAME - 1)
        (if (isKeyframe(picture)) share * KEYFRAME else share).toInt()
    }
    private val before = LongArray(pictures + 1).also {
        for (i in 0 until pictures) it[i + 1] = it[i] + sizes[i] + SOUND
    }

    fun isKeyframe(picture: Int) = picture % group == 0

    fun size(picture: Int) = sizes[picture]

    /** All bytes of the film before a time. */
    fun bytesBefore(timeUs: Long) = bytesBefore((timeUs / PICTURE_US).toInt())

    fun bytesBefore(picture: Int) = before[picture.coerceIn(0, pictures)]

    /** The picture that begins at a place in the file. */
    fun pictureAt(bytes: Long) = before.binarySearch(bytes)

    fun keyframeBefore(picture: Int) = picture / group * group

    companion object {
        const val PICTURES = 25
        const val PICTURE_US = 1_000_000L / PICTURES

        /** The bytes of sound that go with each picture: 640 kbit/s. */
        const val SOUND = 3_200
        const val KEYFRAME = 8
    }
}

/** A connection that brings [megabits] a second, and nothing in the seconds it [stops]. */
internal class Link(
    private val megabits: Double,
    private val stops: (second: Long) -> Boolean = { false },
) {
    fun bytes(fromMs: Long, toMs: Long): Long =
        (fromMs until toMs).count { !stops(it / 1000) } * (megabits * 125).toLong()
}

/**
 * Plays a [Film] through Media3's own sample queues. The loader keeps to the rules of
 * `ProgressiveMediaPeriod`: it asks after every MiB whether it may go on. With [segment] seconds
 * it keeps to those of HLS and DASH: what has begun is loaded to its end. [onDiscard] hears of
 * every discard that arrives here. A broadcast doesn't say how long it is.
 */
internal class FilmSource(
    private val film: Film,
    private val link: Link,
    private val clock: Clock,
    private val segment: Int = 0,
    private val isBroadcast: Boolean = false,
    private val onDiscard: (positionUs: Long, toKeyframe: Boolean) -> Unit = { _, _ -> },
) : BaseMediaSource() {
    /** The period that was made last. */
    lateinit var period: FilmPeriod
        private set

    override fun getMediaItem(): MediaItem = MediaItem.fromUri("https://example.com/film")

    override fun maybeThrowSourceInfoRefreshError() = Unit

    override fun prepareSourceInternal(mediaTransferListener: TransferListener?) {
        val lengthUs = if (isBroadcast) C.TIME_UNSET else film.durationUs
        refreshSourceInfo(
            SinglePeriodTimeline(lengthUs, !isBroadcast, false, isBroadcast, null, mediaItem),
        )
    }

    override fun releaseSourceInternal() = Unit

    override fun createPeriod(
        id: MediaSource.MediaPeriodId,
        allocator: Allocator,
        startPositionUs: Long,
    ): MediaPeriod =
        FilmPeriod(film, link, clock, segment, onDiscard, allocator, createEventDispatcher(id))
            .also { period = it }

    override fun releasePeriod(mediaPeriod: MediaPeriod) = (mediaPeriod as FilmPeriod).release()
}

/** The same two say this when they begin with one. */
internal fun MediaSourceEventListener.EventDispatcher.segmentBegins(type: Int, format: Format) = loadStarted(
    LoadEventInfo.Builder(LoadEventInfo.getNewId(), DataSpec(Uri.EMPTY), 0).build(),
    C.DATA_TYPE_MEDIA,
    type,
    format,
    C.SELECTION_REASON_UNKNOWN,
    null,
    C.TIME_UNSET,
    C.TIME_UNSET,
    /* retryCount= */ 0,
)

/** As `HlsSampleStreamWrapper` and `ChunkSampleStream` say it, before they ask for the next one. */
internal fun MediaSourceEventListener.EventDispatcher.segmentLoaded(type: Int, format: Format, bytes: Long) =
    loadCompleted(
        LoadEventInfo.Builder(LoadEventInfo.getNewId(), DataSpec(Uri.EMPTY), 0).setBytesLoaded(bytes).build(),
        C.DATA_TYPE_MEDIA,
        type,
        format,
        C.SELECTION_REASON_UNKNOWN,
        null,
        C.TIME_UNSET,
        C.TIME_UNSET,
    )

/** The least and the most of something. */
internal class Range {
    var least = Long.MAX_VALUE
        private set
    var most = Long.MIN_VALUE
        private set

    fun add(value: Long) {
        least = minOf(least, value)
        most = maxOf(most, value)
    }
}

/** How long the buffer reached ahead, how long and with how many bytes behind, and what it held. */
internal class Seen {
    val aheadUs = Range()
    val keptUs = Range()
    val behind = Range()
    val held = Range()
}

internal class FilmPeriod(
    private val film: Film,
    private val link: Link,
    private val clock: Clock,
    private val segment: Int,
    private val onDiscard: (positionUs: Long, toKeyframe: Boolean) -> Unit,
    private val allocator: Allocator,
    private val events: MediaSourceEventListener.EventDispatcher,
) : MediaPeriod {
    /** How often a connection was opened: at the start, and at each seek outside what is held. */
    var requests = 0
        private set

    /** What was seen since [measure]. */
    var seen = Seen()
        private set

    private val picture = SampleQueue.createWithoutDrm(allocator)
    private val sound = SampleQueue.createWithoutDrm(allocator)
    private val queues = listOf(picture, sound)
    private val groups = TrackGroupArray(TrackGroup(PICTURE), TrackGroup(SOUND))
    private lateinit var callback: MediaPeriod.Callback

    private var next = 0
    private var written = 0
    private var pendingUs = 0L
    private var isPending = true
    private var loads = false
    private var asksAt = 0L
    private var begunAt = 0L
    private var loaded = 0L
    private var lastMs = 0L
    private var left = 0L

    private val isFinished get() = next == film.pictures

    fun measure() {
        seen = Seen()
    }

    fun release() = queues.forEach { it.release() }

    override fun prepare(callback: MediaPeriod.Callback, positionUs: Long) {
        this.callback = callback
        picture.format(PICTURE)
        sound.format(SOUND)
        restart(positionUs)
        callback.onPrepared(this)
    }

    private fun restart(positionUs: Long) {
        requests++
        queues.forEach { it.reset() }
        pendingUs = positionUs
        isPending = true
        next = film.keyframeBefore((positionUs / Film.PICTURE_US).toInt())
        written = 0
        loads = false
    }

    override fun reevaluateBuffer(positionUs: Long) {
        load()
        if (isFinished || isPending) return
        seen.aheadUs.add(bufferedPositionUs - positionUs)
        seen.held.add(allocator.totalBytesAllocated.toLong())
    }

    private fun load() {
        val now = clock.elapsedRealtime()
        if (loads) left += link.bytes(lastMs, now)
        lastMs = now
        while (loads && left > 0 && !isFinished) {
            val size = film.size(next)
            val count = minOf(left, size.toLong() - written).toInt()
            repeatedly(count) { picture.sampleData(NOTHING, it, false) }
            written += count
            left -= count
            loaded += count
            if (written < size) break
            val timeUs = next * Film.PICTURE_US
            val flags = if (film.isKeyframe(next)) C.BUFFER_FLAG_KEY_FRAME else 0
            picture.sampleMetadata(timeUs, flags, size, 0, null)
            repeatedly(Film.SOUND) { sound.sampleData(NOTHING, it, false) }
            sound.sampleMetadata(timeUs, C.BUFFER_FLAG_KEY_FRAME, Film.SOUND, 0, null)
            loaded += Film.SOUND
            left -= Film.SOUND
            written = 0
            next++
            isPending = false
            val asks = if (segment == 0) loaded >= asksAt else next % (segment * Film.PICTURES) == 0
            if (asks || isFinished) {
                loads = false
                if (segment > 0) events.segmentLoaded(C.TRACK_TYPE_DEFAULT, PICTURE, loaded - begunAt)
                callback.onContinueLoadingRequested(this)
            }
        }
    }

    private fun repeatedly(count: Int, write: (Int) -> Int) {
        var rest = count
        while (rest > 0) rest -= write(rest)
    }

    override fun continueLoading(loadingInfo: LoadingInfo): Boolean {
        if (loads || isFinished) return false
        loads = true
        asksAt = loaded + (1 shl 20)
        begunAt = loaded
        lastMs = clock.elapsedRealtime()
        if (segment > 0) events.segmentBegins(C.TRACK_TYPE_DEFAULT, PICTURE)
        return true
    }

    override fun isLoading() = loads

    override fun getBufferedPositionUs(): Long = when {
        isFinished -> C.TIME_END_OF_SOURCE
        isPending -> pendingUs
        else -> queues.minOf { it.largestQueuedTimestampUs }
    }

    override fun getNextLoadPositionUs(): Long {
        if (segment == 0 || isFinished || isPending) return bufferedPositionUs
        val pictures = segment * Film.PICTURES
        return (next + pictures - 1) / pictures * pictures * Film.PICTURE_US
    }

    override fun discardBuffer(positionUs: Long, toKeyframe: Boolean) {
        onDiscard(positionUs, toKeyframe)
        queues.forEach { it.discardTo(positionUs, toKeyframe, true) }
        val firstUs = picture.firstTimestampUs
        val readUs = picture.largestReadTimestampUs
        if (firstUs < 0 || readUs < 0) return
        // The renderers of these tests read a quarter of a second ahead.
        val playingUs = (readUs - 250_000).coerceAtLeast(firstUs)
        seen.keptUs.add(playingUs - firstUs)
        seen.behind.add(film.bytesBefore(playingUs) - film.bytesBefore(firstUs))
    }

    override fun seekToUs(positionUs: Long): Long {
        if (isPending || !queues.all { it.seekTo(positionUs, isFinished) }) restart(positionUs)
        return positionUs
    }

    override fun getAdjustedSeekPositionUs(positionUs: Long, seekParameters: SeekParameters) =
        positionUs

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
            streams[i] = Stream(queues[groups.indexOf(selection.trackGroup)])
            streamResetFlags[i] = true
        }
        return positionUs
    }

    private inner class Stream(private val queue: SampleQueue) : SampleStream {
        override fun isReady() = queue.isReady(isFinished)

        override fun maybeThrowError() = Unit

        override fun readData(holder: FormatHolder, buffer: DecoderInputBuffer, readFlags: Int) =
            queue.read(holder, buffer, readFlags, isFinished)

        override fun skipData(positionUs: Long): Int =
            queue.getSkipCount(positionUs, isFinished).also { queue.skip(it) }
    }

    companion object {
        val PICTURE: Format = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H265).build()
        val SOUND: Format = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AC3).build()

        /** The bytes themselves don't matter. */
        private val NOTHING = DataReader { _, _, length -> length }
    }
}
