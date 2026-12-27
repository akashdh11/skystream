package dev.akash.skyplayer.decode

import android.media.MediaCodec
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter

/**
 * The device's decoders, but those of sound fail once [fails] says so. No decoder does that when a
 * device test asks for it. Nothing else has a use for this.
 */
internal class FailingSound(
    private val codecs: MediaCodecAdapter.Factory,
    private val fails: () -> Boolean,
) : MediaCodecAdapter.Factory {
    override fun createAdapter(configuration: MediaCodecAdapter.Configuration): MediaCodecAdapter {
        val codec = codecs.createAdapter(configuration)
        return if (MimeTypes.isAudio(configuration.codecInfo.mimeType)) Failing(codec) else codec
    }

    private inner class Failing(private val codec: MediaCodecAdapter) : MediaCodecAdapter by codec {
        override fun dequeueInputBufferIndex(): Int {
            if (!fails()) return codec.dequeueInputBufferIndex()
            val error = IllegalStateException("It fails on purpose")
            // By this Media3 knows an error of a decoder.
            error.stackTrace = arrayOf(StackTraceElement(MediaCodec::class.java.name, "dequeueInputBuffer", null, -1))
            throw error
        }
    }
}
