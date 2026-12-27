package dev.akash.skyplayer

import android.content.Context
import android.graphics.SurfaceTexture
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.datasource.TransferListener
import androidx.media3.decoder.CryptoConfig
import androidx.media3.decoder.DecoderException
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.decoder.SimpleDecoder
import androidx.media3.decoder.VideoDecoderOutputBuffer
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.drm.DrmSessionEventListener
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MediaSourceEventListener
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.exoplayer.upstream.BandwidthMeter
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import androidx.media3.exoplayer.video.DecoderVideoRenderer
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeMediaClockRenderer
import androidx.media3.test.utils.FakeMediaPeriod
import androidx.media3.test.utils.FakeMediaPeriod.TrackDataFactory
import androidx.media3.test.utils.FakeMediaSource
import androidx.media3.test.utils.FakeRenderer
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.net.waitUntil
import java.time.Duration
import org.junit.rules.ExternalResource
import org.robolectric.Shadows.shadowOf

/**
 * Real ExoPlayers on real playback threads. Only the decoders pretend. While a test waits the clock goes
 * on, [speed] times as fast as the real one. Otherwise it stands still.
 */
internal class RealPlayer(private val speed: Int = 1) : ExternalResource() {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val main = shadowOf(Looper.getMainLooper())
    private val built = mutableListOf<ExoPlayer>()

    /** Makes the decoder of the pictures. */
    var pictures: (Handler, VideoRendererEventListener) -> Renderer = ::SoftPictures

    /** Makes the decoder of the sound. */
    var sound: (Handler, AudioRendererEventListener) -> Renderer = { _, _ -> FakeRenderer(C.TRACK_TYPE_AUDIO) }

    val nowMs: Long get() = SystemClock.elapsedRealtime()

    override fun after() {
        built.forEach(ExoPlayer::release)
        main.idle()
    }

    /** [around] puts something around the renderers, as the player itself does. */
    fun build(
        around: (RenderersFactory) -> RenderersFactory = { it },
        meter: BandwidthMeter = DefaultBandwidthMeter.getSingletonInstance(context),
    ): ExoPlayer = ExoPlayer.Builder(
        context,
        around(RenderersFactory { main, video, audio, _, _ -> arrayOf(pictures(main, video), sound(main, audio)) }),
    )
        .setBandwidthMeter(meter)
        .setLoadControl(DefaultLoadControl.Builder().setBufferDurationsMs(20_000, 20_000, 200, 200).build())
        .build()
        .also { built += it }

    /** Lets time pass until something [isSo], and calls [each] with every step. */
    fun runUntil(what: String, each: () -> Unit = {}, isSo: () -> Boolean) {
        var movedTo = System.nanoTime()
        waitUntil(what) {
            // Not in leaps, or seconds may pass here while the threads that load and decode get no turn.
            val passed = (System.nanoTime() - movedTo) / NANOS_PER_MS
            movedTo += passed * NANOS_PER_MS
            main.idleFor(Duration.ofMillis((passed * speed).coerceAtMost(20)))
            // The playback threads keep step, or positions would lag behind on a busy machine.
            for (exo in built) if (!exo.isReleased) shadowOf(exo.playbackLooper).idle()
            main.idle()
            each()
            isSo()
        }
    }

    /** Lets [ms] pass, and calls [each] with every step. */
    fun run(ms: Long, each: () -> Unit = {}) {
        val end = nowMs + ms
        runUntil("$ms ms have passed", each) { nowMs >= end }
    }

    private companion object {
        const val NANOS_PER_MS = 1_000_000L
    }
}

/** Something to draw on. */
internal fun newSurface() = Surface(SurfaceTexture(0))

/** Whether Media3 has read what it plays. Until then its timeline only holds the place. */
internal val Player.hasRealTimeline: Boolean
    get() = !currentTimeline.isEmpty && !currentTimeline.getWindow(0, Timeline.Window()).isPlaceholder

/** From one keyframe to the next. */
internal const val KEYFRAME_MS = 2_000L

/**
 * A film of [lengthMs] with sound, and with a picture up to [pictureMs]. Only the first [arrivedMs] are ever
 * there. A seek that may end on a keyframe ends on the one before.
 */
internal fun mediaOf(
    lengthMs: Long,
    pictureMs: Long = lengthMs,
    arrivedMs: Long = lengthMs,
    formats: List<Format> = listOf(PICTURE, SOUND),
): MediaSource {
    val samples = TrackDataFactory { format, id ->
        val endMs = minOf(arrivedMs, if (format.sampleMimeType == PICTURE.sampleMimeType) pictureMs else lengthMs)
        TrackDataFactory
            .samplesWithRateDurationAndKeyframeInterval(0, 20f, endMs * 1_000, (KEYFRAME_MS / 50).toInt())
            .create(format, id)
            .filter { arrivedMs == lengthMs || it != FakeSampleStreamItem.END_OF_STREAM_ITEM }
    }
    val drmLess = DrmSessionManager.DRM_UNSUPPORTED
    return object : FakeMediaSource(film(lengthMs), drmLess, samples, *formats.toTypedArray()) {
        override fun createMediaPeriod(
            id: MediaSource.MediaPeriodId,
            tracks: TrackGroupArray,
            allocator: Allocator,
            events: MediaSourceEventListener.EventDispatcher,
            drm: DrmSessionManager,
            drmEvents: DrmSessionEventListener.EventDispatcher,
            transfer: TransferListener?,
        ): MediaPeriod = object : FakeMediaPeriod(tracks, allocator, samples, events, drm, drmEvents, false) {
            override fun getAdjustedSeekPositionUs(positionUs: Long, seekParameters: SeekParameters): Long {
                val keyframeUs = positionUs - positionUs % (KEYFRAME_MS * 1_000)
                return seekParameters.resolveSeekPositionUs(positionUs, keyframeUs, keyframeUs)
            }
        }
    }
}

/**
 * Media3's own renderer for pictures that are decoded in software, which FFmpeg's is built on: when it
 * draws, what it tells of that and when it is ready are the real thing. Only the decoder behind it
 * pretends.
 */
internal open class SoftPictures(main: Handler, listener: VideoRendererEventListener) :
    DecoderVideoRenderer(/* allowedJoiningTimeMs = */ 5_000, main, listener, /* maxDroppedFramesToNotify = */ 50) {

    override fun getName() = "SoftPictures"

    override fun supportsFormat(format: Format) = RendererCapabilities.create(
        if (format.sampleMimeType == PICTURE.sampleMimeType) C.FORMAT_HANDLED else C.FORMAT_UNSUPPORTED_TYPE,
    )

    override fun createDecoder(format: Format, cryptoConfig: CryptoConfig?) = NothingDecoder(format)

    override fun renderOutputBufferToSurface(outputBuffer: VideoDecoderOutputBuffer, surface: Surface) =
        outputBuffer.release()

    override fun setDecoderOutputMode(outputMode: Int) = Unit
}

/** SimpleDecoder takes arrays of nulls and fills them itself. */
@Suppress("UNCHECKED_CAST")
private inline fun <reified T> room() = arrayOfNulls<T>(8) as Array<T>

/** Gives a picture for each sample. */
internal open class NothingDecoder(private val format: Format) :
    SimpleDecoder<DecoderInputBuffer, VideoDecoderOutputBuffer, DecoderException>(room(), room()) {
    override fun getName() = "NothingDecoder"
    override fun createInputBuffer() = DecoderInputBuffer(DecoderInputBuffer.BUFFER_REPLACEMENT_MODE_NORMAL)
    override fun createOutputBuffer() = VideoDecoderOutputBuffer(::releaseOutputBuffer)
    override fun createUnexpectedDecodeException(error: Throwable) = DecoderException("It broke", error)

    override fun decode(
        input: DecoderInputBuffer,
        output: VideoDecoderOutputBuffer,
        reset: Boolean,
    ): DecoderException? {
        output.init(input.timeUs, C.VIDEO_OUTPUT_MODE_SURFACE_YUV, null)
        output.initForPrivateFrame(format.width, format.height)
        return null
    }
}

/**
 * Sound whose clock starts late, as an AudioTrack's does: for [lateMs] after each start Media3 says that it
 * plays, and its position stands still.
 */
internal class LateSound(private val lateMs: Long) : FakeMediaClockRenderer(C.TRACK_TYPE_AUDIO) {
    private var placeUs = 0L
    private var runsFromMs = Long.MAX_VALUE
    private var parameters = PlaybackParameters.DEFAULT

    override fun getPositionUs(): Long {
        val ranMs = SystemClock.elapsedRealtime() - runsFromMs
        return if (ranMs > 0) placeUs + (ranMs * 1_000 * parameters.speed).toLong() else placeUs
    }

    override fun setPlaybackParameters(playbackParameters: PlaybackParameters) {
        placeUs = positionUs
        if (runsFromMs < SystemClock.elapsedRealtime()) runsFromMs = SystemClock.elapsedRealtime()
        parameters = playbackParameters
    }

    override fun getPlaybackParameters() = parameters

    override fun onPositionReset(positionUs: Long, joining: Boolean, sampleStreamIsResetToKeyFrame: Boolean) {
        super.onPositionReset(positionUs, joining, sampleStreamIsResetToKeyFrame)
        placeUs = positionUs
        if (runsFromMs != Long.MAX_VALUE) runsFromMs = SystemClock.elapsedRealtime() + lateMs
    }

    override fun onStarted() {
        super.onStarted()
        runsFromMs = SystemClock.elapsedRealtime() + lateMs
    }

    override fun onStopped() {
        placeUs = positionUs
        runsFromMs = Long.MAX_VALUE
        super.onStopped()
    }
}
