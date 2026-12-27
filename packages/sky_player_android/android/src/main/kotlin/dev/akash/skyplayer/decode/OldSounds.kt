package dev.akash.skyplayer.decode

import android.os.Handler
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.Util
import androidx.media3.decoder.CryptoConfig
import androidx.media3.decoder.DecoderException
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.decoder.SimpleDecoder
import androidx.media3.decoder.SimpleDecoderOutputBuffer
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DecoderAudioRenderer
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.BAD_DATA

/** Plays an [OldSound], decoded by [library]. */
internal class OldSounds(
    handler: Handler,
    listener: AudioRendererEventListener,
    sink: AudioSink,
    private val library: OldFormatsLibrary,
) : DecoderAudioRenderer<OldSoundDecoder>(handler, listener, sink) {
    override fun getName() = NAME

    override fun supportsFormatInternal(format: Format): Int {
        if (!MimeTypes.isAudio(format.sampleMimeType)) return C.FORMAT_UNSUPPORTED_TYPE
        val header = oldSoundIn(format) ?: return C.FORMAT_UNSUPPORTED_SUBTYPE
        // The library is asked last: a film without such a sound doesn't load it.
        val isPlayed = sinkSupportsFormat(header.decoded) && library.isThere
        return if (isPlayed) C.FORMAT_HANDLED else C.FORMAT_UNSUPPORTED_SUBTYPE
    }

    override fun createDecoder(format: Format, cryptoConfig: CryptoConfig?) =
        OldSoundDecoder.open(library, checkNotNull(oldSoundIn(format)))

    override fun getOutputFormat(decoder: OldSoundDecoder): Format = decoder.header.decoded

    private val OldSoundHeader.decoded: Format get() = Util.getPcmFormat(C.ENCODING_PCM_16BIT, channels, rate)

    companion object {
        /** By it an error tells that FFmpeg has decoded, see [isFfmpeg]. */
        const val NAME = "FfmpegOldSounds"
    }
}

/**
 * Decodes one sound of a film, a block at a time, on a thread of its own. What can't be decoded is silent: an error would end
 * the film, which plays without this sound wherever nobody has it.
 */
internal class OldSoundDecoder private constructor(
    private val library: OldFormatsLibrary,
    val header: OldSoundHeader,
    /** 0 where the library doesn't open it. */
    private val decoder: Long,
) : SimpleDecoder<DecoderInputBuffer, SimpleDecoderOutputBuffer, DecoderException>(places(), places()) {
    private val time = LongArray(1)

    /** So many blocks in a row are broken, since the last jump. */
    private var lost = 0
    private val silence by lazy { ByteArray(header.decodedBytes) }

    /** For the log, and with it for the device tests. */
    private var blocks = 0
    private var broken = 0

    init {
        setInitialInputBufferSize(header.block)
    }

    override fun getName() = nameOf(header)

    // Native code reads and writes only what doesn't move.
    override fun createInputBuffer() = DecoderInputBuffer(DecoderInputBuffer.BUFFER_REPLACEMENT_MODE_DIRECT)

    override fun createOutputBuffer() = SimpleDecoderOutputBuffer(::releaseOutputBuffer)

    override fun createUnexpectedDecodeException(error: Throwable) = DecoderException("$name failed", error)

    override fun decode(input: DecoderInputBuffer, output: SimpleDecoderOutputBuffer, reset: Boolean): DecoderException? {
        if (reset) {
            if (decoder != 0L) library.flushSound(decoder)
            lost = 0
        }
        val data = input.data!!
        time[0] = input.timeUs
        blocks++
        val bytes = if (decoder == 0L || lost == MOST_LOST) BAD_DATA else library.decodeSound(decoder, data, data.limit(), time)
        when {
            bytes < 0 -> {
                broken++
                if (lost < MOST_LOST) lost++
                // For as long as the block lasts: the picture would jump over a hole.
                output.init(input.timeUs, silence.size).put(silence).flip()
            }
            else -> {
                lost = 0
                if (bytes == 0) output.shouldBeSkipped = true else library.takeSound(decoder, output.init(time[0], bytes))
            }
        }
        return null
    }

    override fun release() {
        // It waits for the thread that decodes.
        super.release()
        if (decoder != 0L) library.closeSound(decoder)
        Log.d("SkyPlayer", "$name had $blocks blocks, $broken of them broken")
    }

    companion object {
        /** A second of the smallest blocks, and some of most. By then the sound isn't what the file says, and what does come of it is noise. */
        private const val MOST_LOST = 64

        fun open(library: OldFormatsLibrary, header: OldSoundHeader): OldSoundDecoder {
            val decoder = header.run { library.openSound(sound.codec, extra, channels, rate, block, bits, bytesPerSecond) }
            if (decoder == 0L) Log.w("SkyPlayer", "${nameOf(header)} can't be opened, the film goes on without its sound")
            return OldSoundDecoder(library, header, decoder)
        }

        private fun nameOf(header: OldSoundHeader) = "ffmpeg9.1-${header.sound.codec}"
    }
}

/** For as many buffers as Media3's FFmpeg has. `SimpleDecoder` fills them. */
@Suppress("UNCHECKED_CAST")
private inline fun <reified T> places(): Array<T> = arrayOfNulls<T>(16) as Array<T>
