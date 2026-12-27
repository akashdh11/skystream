package dev.akash.skyplayer.decode

import android.media.MediaFormat
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Timeline
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.video.MediaCodecVideoRenderer
import java.nio.ByteBuffer

/**
 * Media3's renderer for the device's own decoders, which knows a new size also where the decoder keeps it quiet, has the
 * decoder hurry after a jump, by [pace], and takes the shortest way to the place there is, by [LongWay].
 */
internal class DevicePictures(
    builder: Builder,
    /** What is given to others, whatever the device says of itself. */
    private val goesPast: (Format) -> Boolean,
    private val pace: DecoderPace,
    /** Whether this device's decoders may hurry at all. */
    private val mayHurry: Boolean,
) : MediaCodecVideoRenderer(builder) {
    private val sizes = PictureSizes()
    private val way = LongWay()
    private val period = Timeline.Period()
    private val window = Timeline.Window()

    override fun supportsFormat(mediaCodecSelector: MediaCodecSelector, format: Format): Int = when {
        goesPast(format) -> RendererCapabilities.create(C.FORMAT_UNSUPPORTED_SUBTYPE)
        else -> super.supportsFormat(mediaCodecSelector, format)
    }

    override fun handleMessage(messageType: Int, message: Any?) {
        if (messageType == PictureRest.MSG_LET_GO) releaseCodec() else super.handleMessage(messageType, message)
    }

    override fun onCodecInitialized(
        name: String,
        configuration: MediaCodecAdapter.Configuration,
        initializedTimestampMs: Long,
        initializationDurationMs: Long,
    ) {
        sizes.newDecoder()
        // In tunnel mode nobody here hears of the first picture in time.
        val isFree = mayHurry && configuration.codecInfo.hardwareAccelerated && !getConfiguration().tunneling
        pace.newDecoder(name.takeIf { isFree })
        super.onCodecInitialized(name, configuration, initializedTimestampMs, initializationDurationMs)
        // It was opened at the film's rate, as ever.
        changePace()
    }

    override fun onPositionReset(positionUs: Long, joining: Boolean, sampleStreamIsResetToKeyFrame: Boolean) {
        super.onPositionReset(positionUs, joining, sampleStreamIsResetToKeyFrame)
        pace.setOut()
        way.setOut()
        changePace()
    }

    override fun onQueueInputBuffer(buffer: DecoderInputBuffer) {
        way.given(buffer.isKeyFrame)
        super.onQueueInputBuffer(buffer)
    }

    /**
     * A picture that lies before the place is decoded for the next ones alone, and Media3 decodes all of them, however
     * far it is. It looks for a nearer key frame only for pictures that are late. Asked from here, a decoder that fails
     * at it has failed in Media3's eyes too.
     */
    override fun processOutputBuffer(
        positionUs: Long,
        elapsedRealtimeUs: Long,
        codec: MediaCodecAdapter?,
        buffer: ByteBuffer?,
        bufferIndex: Int,
        bufferFlags: Int,
        sampleCount: Int,
        bufferPresentationTimeUs: Long,
        isDecodeOnlyBuffer: Boolean,
        isLastBuffer: Boolean,
        format: Format,
    ): Boolean {
        val isOnTheWay = isDecodeOnlyBuffer && !isLastBuffer && bufferPresentationTimeUs < lastResetPositionUs
        // Its buffer is gone with all others then, so nobody may touch it any more.
        if (isOnTheWay && isWorthALook(bufferPresentationTimeUs) && goOnFromNearest()) return false
        return super.processOutputBuffer(
            positionUs, elapsedRealtimeUs, codec, buffer, bufferIndex, bufferFlags, sampleCount,
            bufferPresentationTimeUs, isDecodeOnlyBuffer, isLastBuffer, format,
        )
    }

    private fun isWorthALook(pictureUs: Long) = way.isWorthALook(
        pictureUs - streamOffsetUs,
        lastResetPositionUs - streamOffsetUs,
        streamEndPositionUs,
        isLive(),
        clock.elapsedRealtime(),
    )

    private fun goOnFromNearest() =
        maybeDropBuffersToKeyframe(lastResetPositionUs, /* treatDroppedBuffersAsSkipped= */ true)

    private fun isLive(): Boolean {
        val id = mediaPeriodId ?: return false
        if (timeline.getIndexOfPeriod(id.periodUid) == C.INDEX_UNSET) return false
        return timeline.getWindow(timeline.getPeriodByUid(id.periodUid, period).windowIndex, window).isDynamic
    }

    /** Also for a picture that nobody sees, as while there is no screen to show it on. */
    override fun onProcessedOutputBuffer(presentationTimeUs: Long) {
        super.onProcessedOutputBuffer(presentationTimeUs)
        if (presentationTimeUs >= lastResetPositionUs) arrive()
    }

    /** Behind the last picture no more comes, and the sound may go on for minutes. */
    override fun renderToEndOfStream() {
        super.renderToEndOfStream()
        arrive()
    }

    private fun arrive() {
        if (!pace.isOnTheWay) return
        pace.arrive()
        changePace()
    }

    private fun changePace() = try {
        updateCodecOperatingRate()
    } catch (e: RuntimeException) {
        // It decodes on at the rate it has. Android has two ways to say that it won't take another.
        if (e !is IllegalStateException && e !is IllegalArgumentException) throw e
        Log.w("SkyPlayer", "${codecInfo?.name} takes no other rate", e)
        pace.brokeOff()
    }

    override fun getCodecOperatingRateV23(
        targetPlaybackSpeed: Float,
        format: Format,
        streamFormats: Array<Format>,
    ): Float {
        val filmRate = super.getCodecOperatingRateV23(targetPlaybackSpeed, format, streamFormats)
        if (codec == null) return filmRate
        return pace.rate(filmRate.takeIf { it > 0 }, targetPlaybackSpeed, format.toPicture().pixels) ?: filmRate
    }

    /**
     * Comes before the first picture of each new [format], and when the decoder has said something new. Of
     * [mediaFormat] Media3 reads the size only. In tunnel mode there is none, and the stream's size counts.
     */
    override fun onOutputFormatChanged(format: Format, mediaFormat: MediaFormat?) {
        super.onOutputFormatChanged(format, mediaFormat?.let { sized(format, it) })
    }

    private fun sized(format: Format, mediaFormat: MediaFormat): MediaFormat {
        val told = mediaFormat.pictureSize()
        val size = sizes.of(told, PixelSize(format.width, format.height))
        if (size == told) return mediaFormat
        Log.d("SkyPlayer", "${codecInfo?.name} still says ${told.height} lines for a picture of ${size.height}")
        return MediaFormat.createVideoFormat(format.sampleMimeType!!, size.width, size.height)
    }

    /** As Media3 reads it. */
    private fun MediaFormat.pictureSize(): PixelSize {
        val isCut = CUT.all(::containsKey)
        return PixelSize(
            if (isCut) getInteger(RIGHT) - getInteger(LEFT) + 1 else getInteger(MediaFormat.KEY_WIDTH),
            if (isCut) getInteger(BOTTOM) - getInteger(TOP) + 1 else getInteger(MediaFormat.KEY_HEIGHT),
        )
    }

    private companion object {
        // Android has names for them since version 13 only.
        const val LEFT = "crop-left"
        const val RIGHT = "crop-right"
        const val TOP = "crop-top"
        const val BOTTOM = "crop-bottom"
        val CUT = listOf(LEFT, RIGHT, TOP, BOTTOM)
    }
}
