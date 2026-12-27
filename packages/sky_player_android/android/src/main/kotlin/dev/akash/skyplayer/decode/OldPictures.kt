package dev.akash.skyplayer.decode

import android.os.Handler
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.VideoSize
import androidx.media3.decoder.CryptoConfig
import androidx.media3.decoder.VideoDecoderOutputBuffer
import androidx.media3.exoplayer.CodecParameters
import androidx.media3.exoplayer.DecoderCounters
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.video.DecoderVideoRenderer
import androidx.media3.exoplayer.video.VideoRendererEventListener

/** Shows the pictures of [OldFormat], decoded by our own [library]. */
internal class OldPictures private constructor(
    joiningTimeMs: Long,
    private val handler: Handler,
    private val listener: ShapeListener,
    droppedToNotify: Int,
    private val library: OldFormatsLibrary,
    private val deinterlaces: Boolean,
) : DecoderVideoRenderer(joiningTimeMs, handler, listener, droppedToNotify) {
    constructor(
        joiningTimeMs: Long,
        handler: Handler,
        listener: VideoRendererEventListener,
        droppedToNotify: Int,
        library: OldFormatsLibrary = OldFormats,
        deinterlaces: Boolean = true,
    ) : this(joiningTimeMs, handler, ShapeListener(listener), droppedToNotify, library, deinterlaces)

    private var decoder: OldPictureDecoder? = null
    private var shown: VideoSize? = null

    override fun getName() = NAME

    override fun supportsFormat(format: Format): Int {
        if (!MimeTypes.isVideo(format.sampleMimeType)) return RendererCapabilities.create(C.FORMAT_UNSUPPORTED_TYPE)
        val support = when {
            oldFormatFor(format.sampleMimeType) == null || !library.isThere -> C.FORMAT_UNSUPPORTED_SUBTYPE
            // Not "too much": that would be tried where nobody else is left, or where the viewer wants FFmpeg first.
            !fitsOldFormats(format.width, format.height) -> C.FORMAT_UNSUPPORTED_SUBTYPE
            format.cryptoType != C.CRYPTO_TYPE_NONE -> C.FORMAT_UNSUPPORTED_DRM
            else -> C.FORMAT_HANDLED
        }
        return if (support == C.FORMAT_HANDLED) {
            RendererCapabilities.create(support, ADAPTIVE_NOT_SEAMLESS, TUNNELING_NOT_SUPPORTED)
        } else {
            RendererCapabilities.create(support)
        }
    }

    override fun handleMessage(messageType: Int, message: Any?) {
        if (messageType == PictureRest.MSG_LET_GO) releaseDecoder() else super.handleMessage(messageType, message)
    }

    override fun createDecoder(format: Format, cryptoConfig: CryptoConfig?): OldPictureDecoder {
        val old = checkNotNull(oldFormatFor(format.sampleMimeType))
        val threads = threadsFor(format.width, format.height, Runtime.getRuntime().availableProcessors())
        return OldPictureDecoder(library, "$PREFIX${old.codec}", old, format, threads, deinterlaces).also { decoder = it }
    }

    /** It always paints on a surface. */
    override fun setDecoderOutputMode(outputMode: Int) = Unit

    override fun renderOutputBuffer(outputBuffer: VideoDecoderOutputBuffer, presentationTimeUs: Long, outputFormat: Format) {
        // Media3 tells the size without the shape of the pixels, and only a new size. The shape changes with it or alone, as
        // when a channel goes from 4:3 to 16:9.
        val size = VideoSize(outputBuffer.width, outputBuffer.height, listener.shape(outputBuffer, outputFormat))
        val old = shown
        shown = size
        if (old != null && old != size && old.width == size.width && old.height == size.height) {
            handler.post { listener.onVideoSizeChanged(size) }
        }
        super.renderOutputBuffer(outputBuffer, presentationTimeUs, outputFormat)
    }

    override fun renderOutputBufferToSurface(outputBuffer: VideoDecoderOutputBuffer, surface: Surface) {
        try {
            decoder?.paint(outputBuffer, surface)
        } finally {
            outputBuffer.release()
        }
    }

    override fun onDisabled() {
        shown = null
        super.onDisabled()
    }

    companion object {
        /** By it an error tells that FFmpeg has decoded, see [isFfmpeg]. */
        const val NAME = "FfmpegOldPictures"
        private const val PREFIX = "ffmpeg9.1-"
    }
}

/** 576 lines of a wide picture. A slow box decodes that with one processor. */
private const val SD = 1024 * 576

/** With how many threads to decode a picture. More than it needs would only hold more pictures. */
internal fun threadsFor(width: Int, height: Int, processors: Int): Int =
    if (width.toLong() * height <= SD && width > 0) 1 else processors.coerceIn(1, 3)

/** Passes everything on, and adds the shape of the pixels to the size. */
internal class ShapeListener(private val listener: VideoRendererEventListener) : VideoRendererEventListener {
    @Volatile
    private var ratio = 1f

    /** Where a file says it, somebody has set it right by hand. Else the stream knows, also when it changes. */
    fun shape(picture: VideoDecoderOutputBuffer, format: Format): Float {
        val byFile = format.pixelWidthHeightRatio.takeIf { it > 0 }
        val byStream = (picture as? PaintedPicture)?.pixelRatio?.takeIf { it > 0 }
        val isFile = byFile != null && byFile != 1f && format.containerMimeType !in BROADCAST
        ratio = (if (isFile) byFile else byStream ?: byFile) ?: 1f
        return ratio
    }

    override fun onVideoSizeChanged(videoSize: VideoSize) =
        listener.onVideoSizeChanged(VideoSize(videoSize.width, videoSize.height, ratio))

    // Kotlin passes on only what an interface leaves open, and these all have a body there.
    override fun onVideoEnabled(counters: DecoderCounters) = listener.onVideoEnabled(counters)
    override fun onVideoDecoderInitialized(decoderName: String, initializedTimestampMs: Long, initializationDurationMs: Long) =
        listener.onVideoDecoderInitialized(decoderName, initializedTimestampMs, initializationDurationMs)

    override fun onVideoInputFormatChanged(format: Format, decoderReuseEvaluation: DecoderReuseEvaluation?) =
        listener.onVideoInputFormatChanged(format, decoderReuseEvaluation)

    override fun onDroppedFrames(count: Int, elapsedMs: Long) = listener.onDroppedFrames(count, elapsedMs)
    override fun onVideoFrameProcessingOffset(totalProcessingOffsetUs: Long, frameCount: Int) =
        listener.onVideoFrameProcessingOffset(totalProcessingOffsetUs, frameCount)

    override fun onRenderedFirstFrame(output: Any, renderTimeMs: Long) = listener.onRenderedFirstFrame(output, renderTimeMs)
    override fun onVideoDecoderReleased(decoderName: String) = listener.onVideoDecoderReleased(decoderName)
    override fun onVideoDisabled(counters: DecoderCounters) = listener.onVideoDisabled(counters)
    override fun onVideoCodecError(videoCodecError: Exception) = listener.onVideoCodecError(videoCodecError)
    override fun onVideoCodecParametersChanged(codecParameters: CodecParameters) =
        listener.onVideoCodecParametersChanged(codecParameters)

    private companion object {
        val BROADCAST = setOf(MimeTypes.VIDEO_MP2T, MimeTypes.VIDEO_PS)
    }
}
