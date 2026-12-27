package dev.akash.skyplayer.decode

import android.util.Log
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.decoder.Decoder
import androidx.media3.decoder.DecoderException
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.decoder.VideoDecoderOutputBuffer
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.AGAIN
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.BAD_DATA
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.END
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.FAILED
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.FIELDS
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.HEIGHT
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.OK
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.PICTURE
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.PIXEL_HEIGHT
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.PIXEL_WIDTH
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.REASONS
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.TIME_US
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.WIDTH
import java.util.ArrayDeque
import java.util.concurrent.Executor

/** A picture as it goes to the renderer. `decoderPrivate` is the library's own handle of it. */
internal class PaintedPicture(owner: Owner<VideoDecoderOutputBuffer>) : VideoDecoderOutputBuffer(owner) {
    /** How wide a pixel is for its height, or 0 when the stream doesn't say. */
    var pixelRatio = 0f
}

/**
 * Decodes one stream of an old format on a thread of its own.
 *
 * Media3's `SimpleDecoder` wants one picture for each packet. These decoders hold pictures back, to put them in order, and
 * give the last ones only when they are told of the end. So this is a plain [Decoder]: the packets wait in one queue and
 * the pictures in another, and all that both threads touch is under [lock].
 */
internal class OldPictureDecoder(
    private val library: OldFormatsLibrary,
    private val name: String,
    old: OldFormat,
    format: Format,
    threads: Int,
    deinterlaces: Boolean = true,
) : Decoder<DecoderInputBuffer, VideoDecoderOutputBuffer, DecoderException> {
    private val decoder = library.open(
        codec = old.codec,
        tag = tagOf(format.codecs),
        extra = format.initializationData.firstOrNull(),
        width = maxOf(format.width, 0),
        height = maxOf(format.height, 0),
        threads = threads,
        isDecodeOrder = format.containerMimeType == MimeTypes.VIDEO_AVI,
        keepsLines = !deinterlaces,
    )

    /** How Android is to turn the picture: one of `ANativeWindowTransform`, and whether that lays it on its side. */
    private val transform = if (library.canTurn()) TRANSFORMS[format.rotationDegrees] ?: 0 else 0
    private val isOnItsSide = transform and TURN_90 != 0

    private val lock = Object()
    private val freeInputs = ArrayDeque<DecoderInputBuffer>()
    private val packets = ArrayDeque<DecoderInputBuffer>()
    private val freeOutputs = ArrayDeque<PaintedPicture>()
    private val pictures = ArrayDeque<PaintedPicture>()
    private val outputs = List(PICTURES) { PaintedPicture(::takeBack) }

    /** For the renderer's thread alone: see [OldFormatsLibrary.paintsAs]. */
    private var form = 0

    private var given: DecoderInputBuffer? = null
    private var isFlushed = false
    private var isReleased = false
    private var error: DecoderException? = null
    private var fromUs = C.TIME_UNSET
    private var skipped = 0
    private var callback: Decoder.Callback? = null
    private var executor: Executor? = null

    private val thread = Thread(::work, "SkyPlayer:OldFormats")

    init {
        if (decoder == 0L) throw DecoderException("$name can't be opened")
        repeat(PACKETS) {
            val input = DecoderInputBuffer(DecoderInputBuffer.BUFFER_REPLACEMENT_MODE_DIRECT)
            input.ensureSpaceForWrite(format.maxInputSize.coerceIn(PACKET_SIZE, MAX_PACKET_SIZE))
            freeInputs.add(input)
        }
        freeOutputs.addAll(outputs)
        thread.start()
    }

    override fun getName() = name

    override fun setCallback(callback: Decoder.Callback, executor: Executor) = synchronized(lock) {
        this.callback = callback
        this.executor = executor
    }

    override fun setOutputStartTimeUs(outputStartTimeUs: Long) = synchronized(lock) { fromUs = outputStartTimeUs }

    override fun dequeueInputBuffer(): DecoderInputBuffer? = synchronized(lock) {
        error?.let { throw it }
        check(given == null)
        freeInputs.poll()?.also { given = it }
    }

    override fun queueInputBuffer(inputBuffer: DecoderInputBuffer) = synchronized(lock) {
        error?.let { throw it }
        require(inputBuffer === given)
        given = null
        packets.add(inputBuffer)
        lock.notifyAll()
    }

    /** Pictures that were ready before an error still come out. */
    override fun dequeueOutputBuffer(): VideoDecoderOutputBuffer? = synchronized(lock) {
        pictures.poll() ?: error?.let { throw it }
    }

    override fun flush() = synchronized(lock) {
        isFlushed = true
        skipped = 0
        given?.let(::takeBack)
        given = null
        while (packets.isNotEmpty()) takeBack(packets.remove())
        while (pictures.isNotEmpty()) pictures.remove().release()
        lock.notifyAll()
    }

    /** What the renderer still holds then goes with it. Such a picture may be given back later, and paints no more. */
    override fun release() {
        synchronized(lock) {
            isReleased = true
            lock.notifyAll()
        }
        var wasInterrupted = false
        while (true) {
            try {
                thread.join()
                break
            } catch (_: InterruptedException) {
                // The library must not close under a thread that decodes.
                wasInterrupted = true
            }
        }
        synchronized(lock) {
            outputs.forEach(::free)
            library.close(decoder)
        }
        if (wasInterrupted) Thread.currentThread().interrupt()
    }

    /** Paints on [surface], on the renderer's thread. */
    fun paint(picture: VideoDecoderOutputBuffer, surface: Surface) {
        if (picture.decoderPrivate == 0L) return
        if (library.paint(decoder, picture.decoderPrivate, surface, transform) != OK) {
            throw DecoderException("$name can't paint")
        }
        val form = library.paintsAs(decoder)
        if (form == this.form) return
        this.form = form
        val why = REASONS.getOrElse(library.whyRgba(decoder)) { "" }
        Log.d("SkyPlayer", "$name paints ${picture.width}x${picture.height} in form $form$why")
    }

    private fun takeBack(input: DecoderInputBuffer) {
        input.clear()
        freeInputs.add(input)
    }

    private fun takeBack(output: VideoDecoderOutputBuffer) = synchronized(lock) {
        free(output)
        output.clear()
        freeOutputs.add(output as PaintedPicture)
        lock.notifyAll()
    }

    private fun free(output: VideoDecoderOutputBuffer) {
        if (output.decoderPrivate != 0L) library.free(output.decoderPrivate)
        output.decoderPrivate = 0
    }

    private fun work() {
        try {
            while (true) decode(nextPacket() ?: return)
        } catch (e: Exception) {
            fail(e as? DecoderException ?: DecoderException(e))
        } catch (e: OutOfMemoryError) {
            fail(DecoderException(e))
        }
    }

    private fun fail(e: DecoderException) = synchronized(lock) {
        error = e
        tell { onOutputBufferAvailable() }
    }

    /** Waits for one. Null: there will be none. */
    private fun nextPacket(): DecoderInputBuffer? {
        val isAnew: Boolean
        val packet: DecoderInputBuffer
        synchronized(lock) {
            while (!isReleased && packets.isEmpty()) lock.wait()
            if (isReleased) return null
            packet = packets.remove()
            isAnew = isFlushed
            isFlushed = false
        }
        if (isAnew) library.flush(decoder)
        return packet
    }

    private fun decode(packet: DecoderInputBuffer) {
        val isEnd = packet.isEndOfStream
        val data = if (isEnd) null else packet.data
        val sent = if (isEnd || data != null) library.send(decoder, data, data?.limit() ?: 0, packet.timeUs) else BAD_DATA
        // The library has made a copy.
        synchronized(lock) {
            takeBack(packet)
            tell { onInputBufferAvailable() }
        }
        if (sent == FAILED) throw DecoderException("$name has given up")
        val told = LongArray(FIELDS)
        var errors = 0
        while (true) {
            when (library.receive(decoder, told)) {
                OK -> if (!handOver(told)) return
                AGAIN -> return
                END -> return handOverEnd()
                BAD_DATA -> if (++errors == MAX_ERRORS) return
                else -> throw DecoderException("$name has given up")
            }
        }
    }

    /** Puts a picture into the queue, once there is room. False: nobody wants it any more. */
    private fun handOver(told: LongArray): Boolean {
        synchronized(lock) {
            val output = if (isTooEarly(told[TIME_US])) null else freeOutput()
            if (output == null) {
                library.free(told[PICTURE])
                return !isReleased && !isFlushed
            }
            output.init(told[TIME_US], C.VIDEO_OUTPUT_MODE_SURFACE_YUV, null)
            output.decoderPrivate = told[PICTURE]
            val width = told[WIDTH].toInt()
            val height = told[HEIGHT].toInt()
            output.width = if (isOnItsSide) height else width
            output.height = if (isOnItsSide) width else height
            val pixel = if (told[PIXEL_WIDTH] > 0 && told[PIXEL_HEIGHT] > 0) told[PIXEL_WIDTH].toFloat() / told[PIXEL_HEIGHT] else 0f
            output.pixelRatio = if (isOnItsSide && pixel > 0) 1 / pixel else pixel
            add(output)
            return true
        }
    }

    private fun handOverEnd() = synchronized(lock) {
        val output = freeOutput() ?: return
        output.addFlag(C.BUFFER_FLAG_END_OF_STREAM)
        add(output)
    }

    /** Whether a picture lies before the place that the viewer has jumped to. */
    private fun isTooEarly(timeUs: Long): Boolean {
        if (fromUs == C.TIME_UNSET || timeUs >= fromUs || isFlushed || isReleased) return false
        skipped++
        return true
    }

    private fun freeOutput(): PaintedPicture? {
        while (!isReleased && !isFlushed && freeOutputs.isEmpty()) lock.wait()
        return if (isReleased || isFlushed) null else freeOutputs.remove()
    }

    private fun add(output: PaintedPicture) {
        output.skippedOutputBufferCount = skipped
        skipped = 0
        pictures.add(output)
        tell { onOutputBufferAvailable() }
    }

    private inline fun tell(crossinline what: Decoder.Callback.() -> Unit) {
        val callback = callback ?: return
        executor?.execute { callback.what() }
    }

    private companion object {
        const val PACKETS = 4

        /** That many are ready or on their way to the screen. The library holds what the format needs besides. */
        const val PICTURES = 4
        const val PACKET_SIZE = 32 * 1024
        const val MAX_PACKET_SIZE = 4 * 1024 * 1024
        const val MAX_ERRORS = 32
        const val TURN_90 = 4
        val TRANSFORMS = mapOf(90 to TURN_90, 180 to 3, 270 to (3 or TURN_90))
    }
}
