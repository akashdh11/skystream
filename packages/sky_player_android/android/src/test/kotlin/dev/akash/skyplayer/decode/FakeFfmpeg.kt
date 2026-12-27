package dev.akash.skyplayer.decode

import android.os.Handler
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeRenderer
import io.github.anilbeesetti.nextlib.media3ext.ffdecoder.FfmpegLibrary

/**
 * FFmpeg with its libraries loaded, which a JVM test can't have. Its renderers answer as NextLib's
 * do: they take every codec that NextLib has a name for, and look at nothing else.
 */
internal object FakeFfmpeg : FfmpegDecoders {
    private val codecName = FfmpegLibrary::class.java
        .getDeclaredMethod("getCodecName", String::class.java)
        .apply { isAccessible = true }

    /** The picture renderer that was made last, for what only the renderer itself can do. */
    var lastPicture: Stand? = null
        private set

    /** Where the sound renderer that was made last sends its sound. */
    var lastSink: AudioSink? = null
        private set

    override fun knows(mimeType: String) = codecName.invoke(null, mimeType) != null

    override fun pictures(
        joiningTimeMs: Long,
        handler: Handler,
        listener: VideoRendererEventListener,
        droppedToNotify: Int,
    ): Renderer = Stand(C.TRACK_TYPE_VIDEO, "FfmpegVideoRenderer").also { lastPicture = it }

    override fun sound(
        handler: Handler,
        listener: AudioRendererEventListener,
        sink: AudioSink,
    ): Renderer = Stand(C.TRACK_TYPE_AUDIO, "FfmpegAudioRenderer").also { lastSink = sink }

    class Stand(private val type: Int, private val name: String) : FakeRenderer(type) {
        override fun getName() = name

        fun changeCapabilities() = onRendererCapabilitiesChanged()

        override fun supportsFormat(format: Format): Int = when {
            MimeTypes.getTrackType(format.sampleMimeType) != type -> C.FORMAT_UNSUPPORTED_TYPE
            !knows(format.sampleMimeType!!) -> RendererCapabilities.create(C.FORMAT_UNSUPPORTED_SUBTYPE)
            format.cryptoType != C.CRYPTO_TYPE_NONE -> RendererCapabilities.create(C.FORMAT_UNSUPPORTED_DRM)
            else -> RendererCapabilities.create(
                C.FORMAT_HANDLED,
                RendererCapabilities.ADAPTIVE_NOT_SEAMLESS,
                RendererCapabilities.TUNNELING_NOT_SUPPORTED,
            )
        }
    }
}

/** An FFmpeg whose libraries can't be loaded. */
internal object MissingFfmpeg : FfmpegDecoders by FakeFfmpeg {
    override fun knows(mimeType: String) = false
}
