package dev.akash.skyplayer.tracks

import android.content.Context
import android.net.Uri
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.common.util.Clock
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.drm.DrmSessionEventListener
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MediaSourceEventListener
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.trackselection.TrackSelector
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.test.utils.FakeAudioRenderer
import androidx.media3.test.utils.FakeClock
import androidx.media3.test.utils.FakeMediaPeriod
import androidx.media3.test.utils.FakeMediaSource
import androidx.media3.test.utils.FakeRenderer
import androidx.media3.test.utils.FakeTimeline
import androidx.media3.test.utils.FakeVideoRenderer
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.pigeon.TrackMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import java.io.FileNotFoundException
import java.io.InterruptedIOException
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import org.robolectric.Shadows.shadowOf

/** A real ExoPlayer with the open's selector in it, which does with the news what ours will do. */
internal class TrackBench(
    private val tracks: OpenTracks,
    renderers: RenderersFactory = oneOfEach,
    selector: (Context) -> TrackSelector = { newTrackSelector(it, tracks) },
    change: ExoPlayer.Builder.() -> Unit = {},
) {
    /** All that Dart would be told, one `tracksChanged` after the other. */
    val told = mutableListOf<List<TrackMessage>>()
    val player: ExoPlayer = ApplicationProvider.getApplicationContext<Context>().let { context ->
        ExoPlayer.Builder(context, renderers)
            .setTrackSelector(selector(context))
            .setClock(FakeClock(/* isAutoAdvancing = */ true))
            // To that clock ten minutes pass while a loader waits for its thread, and the player would give up.
            .setStuckBufferingDetectionTimeoutMs(Int.MAX_VALUE)
            .apply(change)
            .build()
    }

    init {
        player.addListener(object : Player.Listener {
            override fun onTracksChanged(now: Tracks) {
                tell()
            }
        })
        player.addAnalyticsListener(object : AnalyticsListener {
            override fun onVideoInputFormatChanged(
                eventTime: AnalyticsListener.EventTime,
                format: Format,
                decoderReuseEvaluation: DecoderReuseEvaluation?,
            ) {
                tell()
            }

            override fun onAudioInputFormatChanged(
                eventTime: AnalyticsListener.EventTime,
                format: Format,
                decoderReuseEvaluation: DecoderReuseEvaluation?,
            ) {
                tell()
            }
        })
    }

    /** Asks for the news, as the engine does, and passes it on. */
    fun tell(): List<TrackMessage>? = tracks.news(player)?.also { told += it }

    fun pick(type: TrackTypeMessage, id: String): Boolean = tracks.pick(type, id).also { tell() }

    fun open(source: MediaSource) {
        player.setMediaSource(source)
        player.prepare()
    }

    /** The ids of what plays now, as Dart knows it. */
    val selected get() = told.lastOrNull().orEmpty().filter { it.selected }.map { it.id }

    /** Lets the player work until [done]. That is what a test waits for; the time only ends a hopeless one. */
    fun until(what: String, seen: () -> Any = { told }, done: () -> Boolean) {
        val deadline = System.nanoTime() + 20_000_000_000
        while (!done()) {
            player.playerError?.let { throw AssertionError(what, it) }
            if (System.nanoTime() > deadline) {
                val now = "state ${player.playbackState}, at ${player.currentPosition} of ${player.bufferedPosition} ms"
                throw AssertionError("$what: it doesn't get there ($now). There is ${seen()}")
            }
            shadowOf(Looper.getMainLooper()).idle()
            Thread.yield()
        }
    }

    fun untilReady() = until("ready") { player.playbackState == Player.STATE_READY }
}

/** One renderer for each type, and it takes everything. */
internal val oneOfEach = RenderersFactory { handler, video, audio, _, _ ->
    val clock = Clock.DEFAULT.createHandler(handler.looper, null)
    arrayOf(FakeVideoRenderer(clock, video), FakeAudioRenderer(clock, audio), FakeRenderer(C.TRACK_TYPE_TEXT))
}

/** As on a phone with FFmpeg: the device's own decoder for some sounds, and another for the rest. */
internal val withFfmpeg = RenderersFactory { _, _, _, _, _ ->
    fun sounds(takes: (Format) -> Boolean): Renderer = object : FakeRenderer(C.TRACK_TYPE_AUDIO) {
        override fun supportsFormat(format: Format): Int = when {
            MimeTypes.isAudio(format.sampleMimeType) && !takes(format) ->
                RendererCapabilities.create(C.FORMAT_UNSUPPORTED_SUBTYPE)
            else -> super.supportsFormat(format)
        }
    }
    arrayOf(
        FakeRenderer(C.TRACK_TYPE_VIDEO),
        sounds { it.sampleMimeType == MimeTypes.AUDIO_AAC },
        sounds { it.sampleMimeType != MimeTypes.AUDIO_AAC },
        FakeRenderer(C.TRACK_TYPE_TEXT),
    )
}

/** A source with these tracks, in one period or in several, that notes which it is asked for. */
internal class NotingSource(
    private vararg val periods: TrackGroupArray,
    private val data: FakeMediaPeriod.TrackDataFactory = NOTHING_IN_IT,
) : FakeMediaSource(
    FakeTimeline(
        FakeTimeline.TimelineWindowDefinition.Builder()
            .setPeriodCount(periods.size)
            .setDurationUs(periods.size * PERIOD_US)
            .setWindowPositionInFirstPeriodUs(0)
            .build(),
    ),
    DrmSessionManager.DRM_UNSUPPORTED,
    data,
) {
    /** The formats of every selection, by the period. The first of a period is what it starts with. */
    val asked: List<MutableList<List<Format>>> = periods.map { CopyOnWriteArrayList() }

    /** What was asked for in the first period, by the name in the test. */
    val names get() = asked[0].map { formats -> formats.map { it.label ?: it.language ?: it.height.toString() } }

    override fun createMediaPeriod(
        id: MediaSource.MediaPeriodId,
        trackGroupArray: TrackGroupArray,
        allocator: Allocator,
        mediaSourceEventDispatcher: MediaSourceEventListener.EventDispatcher,
        drmSessionManager: DrmSessionManager,
        drmEventDispatcher: DrmSessionEventListener.EventDispatcher,
        transferListener: TransferListener?,
    ): MediaPeriod {
        val period = timeline!!.getIndexOfPeriod(id.periodUid)
        return object : FakeMediaPeriod(
            periods[period],
            allocator,
            data,
            mediaSourceEventDispatcher,
            drmSessionManager,
            drmEventDispatcher,
            /* deferOnPrepared = */ false,
        ) {
            override fun selectTracks(
                selections: Array<ExoTrackSelection?>,
                mayRetainStreamFlags: BooleanArray,
                streams: Array<SampleStream?>,
                streamResetFlags: BooleanArray,
                positionUs: Long,
            ): Long {
                asked[period] += selections.filterNotNull().flatMap { selection ->
                    (0 until selection.length()).map(selection::getFormat)
                }
                return super.selectTracks(selections, mayRetainStreamFlags, streams, streamResetFlags, positionUs)
            }
        }
    }

    companion object {
        const val PERIOD_US = 10_000_000L
        private val NOTHING_IN_IT = FakeMediaPeriod.TrackDataFactory.singleSampleWithTimeUs(0)
    }
}

/**
 * The network of a test: [files] by their address, and [asked] for in this order. One that isn't
 * there never answers, so that a test sees what is asked for first and nothing goes wrong.
 */
internal class NotingNetwork(private val files: Map<String, ByteArray>) : DataSource.Factory {
    val asked: MutableList<String> = CopyOnWriteArrayList()

    override fun createDataSource() = object : BaseDataSource(/* isNetwork = */ true) {
        private var spec: DataSpec? = null
        private var at = 0
        private var file = ByteArray(0)

        override fun open(dataSpec: DataSpec): Long {
            asked += dataSpec.uri.toString() + if (dataSpec.position > 0) "@${dataSpec.position}" else ""
            file = files[dataSpec.uri.toString()] ?: try {
                CountDownLatch(1).await()
                throw FileNotFoundException()
            } catch (_: InterruptedException) {
                throw InterruptedIOException()
            }
            spec = dataSpec
            at = dataSpec.position.toInt()
            return file.size - dataSpec.position
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            if (at == file.size) return C.RESULT_END_OF_INPUT
            val count = minOf(length, file.size - at)
            file.copyInto(buffer, offset, at, at + count)
            at += count
            return count
        }

        override fun getUri(): Uri? = spec?.uri

        override fun close() {
            spec = null
        }
    }
}

internal fun mediaItem(address: String) = MediaItem.fromUri(address)
