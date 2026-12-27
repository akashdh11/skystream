package dev.akash.skyplayer.decode

import kotlin.math.roundToInt

/** Not turned, and without the shape of a pixel. */
internal data class PixelSize(val width: Int, val height: Int) {
    val isKnown get() = width > 0 && height > 0
}

/**
 * How large the pictures are that one decoder gives. It has to say so before the first one of another size
 * (Android's documentation of `MediaCodec`, "Adaptive Playback Support"), and it is right: a playlist may round,
 * or not know of a cut edge. But one of the Android emulator's never said it again. So where the stream
 * has another size by now and the decoder still names the old one, the stream counts.
 */
internal class PictureSizes {
    private var told: PixelSize? = null

    /** What the stream was when the decoder said that. */
    private var streamThen: PixelSize? = null

    fun newDecoder() {
        told = null
        streamThen = null
    }

    /** [decoder] is what the decoder says now, and [stream] what was named for the picture that comes next. */
    fun of(decoder: PixelSize, stream: PixelSize): PixelSize {
        val then = streamThen
        if (decoder != told || decoder == stream || then == null) {
            told = decoder
            streamThen = stream
            return decoder
        }
        if (stream == then || !stream.isKnown || !then.isKnown) return decoder
        // What was cut off then is so now.
        return PixelSize(
            scaled(decoder.width, stream.width, then.width),
            scaled(decoder.height, stream.height, then.height),
        )
    }

    private fun scaled(told: Int, now: Int, then: Int) = (told.toDouble() * now / then).roundToInt()
}
