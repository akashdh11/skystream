package dev.akash.skyplayer.decode

import android.content.Context
import android.os.Build.VERSION.SDK_INT
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ForwardingRenderer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.audio.AudioOutput
import androidx.media3.exoplayer.audio.AudioOutputProvider
import androidx.media3.exoplayer.audio.AudioOutputProvider.FormatConfig
import androidx.media3.exoplayer.audio.AudioOutputProvider.FormatSupport
import androidx.media3.exoplayer.audio.AudioOutputProvider.OutputConfig
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.AudioTrackAudioOutput
import androidx.media3.exoplayer.audio.AudioTrackAudioOutputProvider
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.audio.ForwardingAudioOutputProvider
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil
import androidx.media3.exoplayer.text.TextOutput
import androidx.media3.exoplayer.video.MediaCodecVideoRenderer
import androidx.media3.exoplayer.video.VideoRendererEventListener
import dev.akash.skyplayer.cs3.DynamicRangeCompressor
import dev.akash.skyplayer.isHandheld
import dev.akash.skyplayer.subtitles.ShiftedText
import java.util.concurrent.ConcurrentHashMap

/**
 * What one build of the player decodes with, as [plan] says: the device's decoders and FFmpeg's,
 * and the way of the sound. Made anew for every build, since one sink can't share it with another.
 */
internal open class SkyRenderersFactory(
    private val context: Context,
    plan: DecoderPlan,
    private val ffmpeg: FfmpegDecoders = NextLib,
    private val deviceDecoders: MediaCodecSelector = MediaCodecSelector.DEFAULT,
    private val oldFormats: OldFormatsLibrary = OldFormats,
    /** Tells, for the device tests, whether the device's sound decoders fail by now. */
    private val soundFails: (() -> Boolean)? = null,
    /** See [DecoderPace]. It lasts as long as the process. */
    brokeOff: MutableSet<String> = BROKE_OFF,
) : DefaultRenderersFactory(context) {
    /** What this build goes by. Of it only tunneling can change while it plays. */
    var plan = plan
        private set

    /** Volume above 100 %. Each build begins at 100 % again. */
    val boost = BoostProcessor()

    val pace = DecoderPace(brokeOff)

    /** Every decoder of the device that Media3 has thought of, and whether it is hardware. */
    private val hardware = ConcurrentHashMap<String, Boolean>()

    /** Every type of sound that may leave as it is in the file, and whether somebody here can decode it. */
    private val leavesAsItIs = ConcurrentHashMap<String, Boolean>()

    init {
        // If the device's first decoder can't be opened, its next one is: often a slow one that is
        // software too. An error comes only when there is no other, and FFmpeg's turn after that.
        setEnableDecoderFallback(true)
        setMediaCodecSelector(::decodersFor)
    }

    /**
     * Media3 asks this on its playback thread, when it chooses the tracks. The first question may take
     * the device a second, so nobody may ask on the main thread.
     */
    private fun decodersFor(mimeType: String, secure: Boolean, tunneling: Boolean): List<MediaCodecInfo> {
        val fromMs = SystemClock.elapsedRealtime()
        val decoders = deviceDecoders.getDecoderInfos(mimeType, secure, tunneling)
        val tookMs = SystemClock.elapsedRealtime() - fromMs
        if (tookMs >= SLOW_MS) {
            Log.d(TAG, "The device took $tookMs ms to name its decoders for $mimeType (${Thread.currentThread().name})")
        }
        for (decoder in decoders) hardware[decoder.name] = decoder.hardwareAccelerated
        return decoders
    }

    /** Takes the viewer's wish while it plays, and tells what to set. */
    fun tunneling(wanted: Boolean): Boolean {
        plan = plan.withTunneling(wanted)
        return plan.tunneling
    }

    /** Whether a decoder that plays is the device's hardware. FFmpeg's are not. */
    open fun isHardware(decoder: String): Boolean = hardware[decoder] ?: false

    /**
     * What to build after [error], once this build has played for [playedMs]. Null: it isn't about
     * decoding, or nothing is left to try. A film that wouldn't go on where it is ([canGoOnAnew]) gets no
     * other start with the same decoder: it would begin at 0:00 again, and another source goes on at the place.
     */
    fun after(error: PlaybackException, playedMs: Long, canGoOnAnew: Boolean = true): Retry? {
        val trouble = troubleIn(error) ?: return null
        return after(if (trouble is Trouble.Decoder && !canGoOnAnew) trouble.copy(listed = false) else trouble, playedMs)
    }

    fun after(trouble: Trouble, playedMs: Long): Retry? {
        // It may have been the hurry, and not the film. The next build has none, and gets no further retry from here.
        if (trouble.mayBeOfDevicePictures && pace.brokeOff()) return Retry(plan)
        return plan.after(trouble, playedMs) { isOurs(it) || ffmpeg.knows(it) }
    }

    /** Whether our own decoders take a type, and nobody else's FFmpeg is to have it. */
    private fun isOurs(mimeType: String?): Boolean =
        plan.old != Place.NONE && oldFormatFor(mimeType) != null && oldFormats.isThere

    private fun isOurs(format: Format): Boolean = fitsOldFormats(format.width, format.height) && isOurs(format.sampleMimeType)

    /** Whether the device isn't asked at all. A film that is too much for ours may still be its. */
    private fun goesPastDevice(format: Format) =
        isUnsafeForDevice(format.sampleMimeType, format.containerMimeType, format.initializationData.firstOrNull()) &&
            isOurs(format) && plan.ffmpegTakes(format.toPicture()) == Takes.YES

    /**
     * Whether somebody here can decode [sound], which plays now. It may leave as it is in the file only
     * because nobody can.
     */
    open fun decodes(sound: Format): Boolean = sound.sampleMimeType?.let(leavesAsItIs::get) ?: true

    /** The answer to [decodes], from the device's decoders and FFmpeg's. Not for the main thread. */
    private fun findDecoder(sound: Format): Boolean {
        val isOpen = sound.cryptoType == C.CRYPTO_TYPE_NONE
        if (plan.sound != Place.NONE && isOpen && ffmpeg.knows(sound.sampleMimeType!!)) return true
        return try {
            MediaCodecUtil.getDecoderInfosSoftMatch(::decodersFor, sound, false, false)
                .any { it.isFormatSupported(context, sound) }
        } catch (_: MediaCodecUtil.DecoderQueryException) {
            false
        }
    }

    /**
     * What to build when [decoder] turns out to have been given a picture that it shows in the
     * wrong colours, else null. In many HLS streams only the picture itself tells that it is HDR,
     * and by then its decoder has been chosen.
     */
    fun afterFormat(decoder: String, format: Format): Retry? {
        if (!isFfmpeg(decoder) || plan.ffmpegTakes(format.toPicture()) != Takes.NO) return null
        return after(Trouble.Colours, playedMs = 0)
    }

    override fun getCodecAdapterFactory(): MediaCodecAdapter.Factory {
        val codecs = super.getCodecAdapterFactory()
        return if (soundFails == null) codecs else FailingSound(codecs, soundFails)
    }

    override fun buildVideoRenderers(
        context: Context,
        extensionRendererMode: Int,
        mediaCodecSelector: MediaCodecSelector,
        enableDecoderFallback: Boolean,
        eventHandler: Handler,
        eventListener: VideoRendererEventListener,
        allowedVideoJoiningTimeMs: Long,
        out: ArrayList<Renderer>,
    ) {
        val first = out.size
        super.buildVideoRenderers(
            context,
            extensionRendererMode,
            mediaCodecSelector,
            enableDecoderFallback,
            eventHandler,
            eventListener,
            allowedVideoJoiningTimeMs,
            out,
        )
        // Set up as `DefaultRenderersFactory` sets up Media3's. What isn't set here is the same in both.
        val ours = MediaCodecVideoRenderer.Builder(context)
            .setCodecAdapterFactory(getCodecAdapterFactory())
            .setMediaCodecSelector(mediaCodecSelector)
            .setAllowedJoiningTimeMs(allowedVideoJoiningTimeMs)
            .setEnableDecoderFallback(enableDecoderFallback)
            .setEventHandler(eventHandler)
            .setEventListener(eventListener)
            .setMaxDroppedFramesToNotify(MAX_DROPPED_VIDEO_FRAME_COUNT_TO_NOTIFY)
        // On Android 7.0 Media3 has seen a higher rate do harm (`DefaultDecoderFactory` in its Transformer).
        out[first] = DevicePictures(ours, ::goesPastDevice, pace, mayHurry = SDK_INT >= 25 && isHandheld(context))
        fun add(place: Place, renderer: Renderer) = out.add(if (place == Place.BEFORE) first else out.size, renderer)
        if (plan.picture != Place.NONE) {
            val renderer = ffmpeg.pictures(
                allowedVideoJoiningTimeMs,
                eventHandler,
                eventListener,
                MAX_DROPPED_VIDEO_FRAME_COUNT_TO_NOTIFY,
            )
            add(plan.picture, PlannedPictures(renderer, plan) { !isOurs(it) })
        }
        if (plan.old != Place.NONE) {
            val renderer = OldPictures(
                allowedVideoJoiningTimeMs,
                eventHandler,
                eventListener,
                MAX_DROPPED_VIDEO_FRAME_COUNT_TO_NOTIFY,
                oldFormats,
                plan.deinterlaces,
            )
            add(plan.old, PlannedPictures(renderer, plan) { true })
        }
    }

    override fun buildAudioRenderers(
        context: Context,
        extensionRendererMode: Int,
        mediaCodecSelector: MediaCodecSelector,
        enableDecoderFallback: Boolean,
        audioSink: AudioSink,
        eventHandler: Handler,
        eventListener: AudioRendererEventListener,
        out: ArrayList<Renderer>,
    ) {
        val first = out.size
        super.buildAudioRenderers(
            context,
            extensionRendererMode,
            mediaCodecSelector,
            enableDecoderFallback,
            audioSink,
            eventHandler,
            eventListener,
            out,
        )
        if (plan.sound != Place.NONE) {
            val sound = ffmpeg.sound(eventHandler, eventListener, audioSink)
            out.add(if (plan.sound == Place.BEFORE) first else out.size, sound)
        }
        // Nobody else takes these, so its place doesn't matter.
        if (plan.old != Place.NONE) out.add(OldSounds(eventHandler, eventListener, audioSink, oldFormats))
    }

    override fun buildTextRenderers(
        context: Context,
        output: TextOutput,
        outputLooper: Looper,
        extensionRendererMode: Int,
        out: ArrayList<Renderer>,
    ) {
        val first = out.size
        super.buildTextRenderers(context, output, outputLooper, extensionRendererMode, out)
        for (i in first..<out.size) out[i] = ShiftedText(out[i])
    }

    /**
     * Media3 puts its own steps behind ours: skipping silence, and the speed. (Public for the
     * tests, which play through it.)
     */
    public override fun buildAudioSink(
        context: Context,
        enableFloatOutput: Boolean,
        enableAudioOutputPlaybackParams: Boolean,
    ): AudioSink {
        val compressor = plan.compressor?.let { DynamicRangeCompressor(it) }
        val outputs = AudioTrackAudioOutputProvider.Builder(context).build()
        return DefaultAudioSink.Builder(context)
            .setEnableFloatOutput(enableFloatOutput)
            .setEnableAudioOutputPlaybackParameters(enableAudioOutputPlaybackParams)
            .setAudioProcessors(listOfNotNull<AudioProcessor>(compressor, boost).toTypedArray())
            .setAudioOutputProvider(PlannedOutputs(outputs))
            .build()
    }

    /** The device's outputs. What a TV or an amplifier would decode goes there only if the plan has it. */
    private inner class PlannedOutputs(outputs: AudioOutputProvider) :
        ForwardingAudioOutputProvider(outputs) {
        override fun getAudioOutput(config: OutputConfig): AudioOutput {
            val output = super.getAudioOutput(config)
            return if (output is AudioTrackAudioOutput) LastingOutput(output) else output
        }

        override fun getFormatSupport(config: FormatConfig): FormatSupport {
            val sound = config.format
            val mimeType = sound.sampleMimeType
            if (mimeType == null || mimeType == MimeTypes.AUDIO_RAW) return super.getFormatSupport(config)
            if (!plan.encodedSound) return FormatSupport.UNSUPPORTED
            val support = super.getFormatSupport(config)
            // Media3 asks for no decoder then, but a change of the speed will need to know.
            if (support.supportLevel != AudioOutputProvider.FORMAT_UNSUPPORTED) {
                leavesAsItIs.getOrPut(mimeType) { findDecoder(sound) }
            }
            return support
        }
    }

    private companion object {
        const val TAG = "SkyPlayer"

        /** From here on it is worth a line in the log. */
        const val SLOW_MS = 20

        val BROKE_OFF: MutableSet<String> = ConcurrentHashMap.newKeySet()
    }
}

/**
 * One of FFmpeg's picture renderers. By itself it takes whatever it can decode, however large or colourful,
 * and Media3 would give it more than is good for the picture. So what it answers follows [plan], and
 * [isFor] tells which films it is asked for at all.
 */
private class PlannedPictures(
    renderer: Renderer,
    private val plan: DecoderPlan,
    private val isFor: (Format) -> Boolean,
) : ForwardingRenderer(renderer) {
    // One for good: Media3 keeps it, and sets its listener on it.
    private val capabilities = object : RendererCapabilities {
        private val ffmpeg = renderer.capabilities

        override fun supportsFormat(format: Format): Int {
            val answer = ffmpeg.supportsFormat(format)
            if (RendererCapabilities.getFormatSupport(answer) != C.FORMAT_HANDLED) return answer
            if (!isFor(format)) return RendererCapabilities.create(C.FORMAT_UNSUPPORTED_SUBTYPE)
            // What else it says, such as whether it can change sizes, stays.
            val rest = answer and RendererCapabilities.FORMAT_SUPPORT_MASK.inv()
            return when (plan.ffmpegTakes(format.toPicture())) {
                Takes.YES -> answer
                Takes.TOO_MUCH -> rest or C.FORMAT_EXCEEDS_CAPABILITIES
                Takes.NO -> RendererCapabilities.create(C.FORMAT_UNSUPPORTED_SUBTYPE)
            }
        }

        override fun getName() = ffmpeg.name
        override fun getTrackType() = ffmpeg.trackType
        override fun supportsMixedMimeTypeAdaptation() = ffmpeg.supportsMixedMimeTypeAdaptation()
        override fun setListener(listener: RendererCapabilities.Listener) =
            ffmpeg.setListener(listener)

        override fun clearListener() = ffmpeg.clearListener()
    }

    override fun getCapabilities(): RendererCapabilities = capabilities
}
