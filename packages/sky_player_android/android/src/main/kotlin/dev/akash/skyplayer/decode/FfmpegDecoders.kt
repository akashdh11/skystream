package dev.akash.skyplayer.decode

import android.os.Handler
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.video.VideoRendererEventListener
import io.github.anilbeesetti.nextlib.media3ext.ffdecoder.FfmpegAudioRenderer
import io.github.anilbeesetti.nextlib.media3ext.ffdecoder.FfmpegLibrary
import io.github.anilbeesetti.nextlib.media3ext.ffdecoder.FfmpegVideoRenderer

/** FFmpeg's decoders. The tests have others: there its libraries can't be loaded. */
internal interface FfmpegDecoders {
    /**
     * Whether FFmpeg is there and has a decoder for this type. Whoever asks first loads its
     * libraries, which takes a moment. That is Media3's playback thread, for the first film.
     */
    fun knows(mimeType: String): Boolean

    fun pictures(
        joiningTimeMs: Long,
        handler: Handler,
        listener: VideoRendererEventListener,
        droppedToNotify: Int,
    ): Renderer

    fun sound(handler: Handler, listener: AudioRendererEventListener, sink: AudioSink): Renderer
}

/**
 * NextLib's. Where its libraries are missing or don't load, its renderers take nothing, so the
 * device's play alone, and Media3 writes why into the log, once.
 */
internal object NextLib : FfmpegDecoders {
    override fun knows(mimeType: String) = FfmpegLibrary.supportsFormat(mimeType)

    override fun pictures(
        joiningTimeMs: Long,
        handler: Handler,
        listener: VideoRendererEventListener,
        droppedToNotify: Int,
    ): Renderer = FfmpegVideoRenderer(joiningTimeMs, handler, listener, droppedToNotify)

    override fun sound(
        handler: Handler,
        listener: AudioRendererEventListener,
        sink: AudioSink,
    ): Renderer = FfmpegAudioRenderer(handler, listener, sink)
}
