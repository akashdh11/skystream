package dev.akash.skyplayer.cs3

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor.AudioFormat
import androidx.media3.common.audio.AudioProcessor.StreamMetadata
import androidx.media3.common.audio.BaseAudioProcessor
import dev.akash.skyplayer.pigeon.CompressorMessage
import java.nio.ByteBuffer
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.pow

/**
 * A dynamic range compressor for the audio player.
 *
 * From CloudStream (GPL-3.0), `ui/player/DynamicRangeCompressor.kt`, changed in December 2026. What
 * differs from it, and why, is in FORK.md.
 *
 * ## What it does
 * A dynamic range compressor automatically turns down loud sounds and turns up
 * quiet ones, narrowing the gap between the loudest and quietest moments.
 * This is useful for watching movies or TV shows where action/explosion scenes
 * are very loud but dialogue scenes are very quiet — the compressor brings
 * everything to a more comfortable, even volume.
 *
 * ## Algorithm
 * Implements a standard single-band feed-forward peak compressor using a
 * 1-pole IIR envelope follower. This is the same algorithm used in most
 * audio software (Audacity, VLC, etc.) and is well-established DSP. It is
 * NOT a port or derivative of any specific implementation — the math is
 * standard and covered extensively in audio engineering literature
 * (e.g. Zölzer "Digital Audio Signal Processing").
 *
 * Uses a single shared envelope across all channels so left and right always
 * receive identical gain — independent per-channel envelopes would destroy
 * the stereo image.
 *
 * Handles both PCM_16BIT and PCM_FLOAT (both are used by ExoPlayer depending
 * on the source and device).
 */
internal class DynamicRangeCompressor(settings: CompressorMessage) : BaseAudioProcessor() {

    /**
     * The level (in dB) above which compression kicks in. Signals quieter than
     * this pass through unchanged; louder signals get compressed.
     * Lower = compresses more content (including quieter sounds like dialogue).
     * -24 dB is a good starting point for movies: it catches action peaks
     * while leaving quiet dialogue mostly untouched before makeup gain.
     */
    private val threshold = settings.thresholdDb.toFloat()

    /**
     * How aggressively to compress sounds that exceed the threshold.
     * A ratio of 8:1 means an 8 dB increase above the threshold becomes only
     * 1 dB in the output. Higher = more "squashed" dynamic range.
     * Below ~2 is barely noticeable; above ~10 sounds very processed/radio-like.
     */
    private val ratio = settings.ratio.toFloat().coerceAtLeast(1f)

    /**
     * How quickly (in ms) the compressor clamps down when a loud sound starts.
     * Too low (< 1 ms): no transient punch, sounds dull.
     * Too high (> 50 ms): loud transients slip through before gain reduces.
     * 5 ms preserves punch while still catching most action scene peaks.
     */
    private val attackMs = settings.attackMs.toFloat().coerceAtLeast(0f)

    /**
     * How quickly (in ms) the compressor lets go after a loud sound ends.
     * Too low (< 50 ms): audible "pumping" — volume visibly breathes up/down.
     * Too high (> 800 ms): gain stays low too long, quieter sounds after
     * an action scene stay suppressed for a noticeable time.
     * 400 ms is slow enough to be transparent on most movie content.
     */
    private val releaseMs = settings.releaseMs.toFloat().coerceAtLeast(0f)

    /**
     * Output gain (in dB) applied after compression.
     * Compression reduces overall loudness so makeup gain brings it back up.
     * +12 dB compensates for the typical reduction at a 8:1 ratio with a
     * -24 dB threshold, and also lifts quiet dialogue to a more audible level.
     * Too high risks clipping on uncompressed peaks below the threshold.
     */
    private val makeupLinear = dbToLinear(settings.makeupDb.toFloat())

    private val threshLinear = dbToLinear(threshold)

    // Single shared envelope across all channels — keeps L/R gain identical
    // so stereo image is preserved and no crackling from gain mismatch.
    private var envelope = 0f

    private var attackCoeff = 0f
    private var releaseCoeff = 0f

    // ── AudioProcessor ────────────────────────────────────────────────────────

    override fun onConfigure(inputAudioFormat: AudioFormat): AudioFormat =
        when (inputAudioFormat.encoding) {
            C.ENCODING_PCM_16BIT, C.ENCODING_PCM_FLOAT -> inputAudioFormat
            else -> AudioFormat.NOT_SET // pass unsupported formats through unchanged
        }

    override fun queueInput(inputBuffer: ByteBuffer) {
        if (!inputBuffer.hasRemaining()) return
        val out = replaceOutputBuffer(inputBuffer.remaining())
        val frameCount = inputBuffer.remaining() / inputAudioFormat.bytesPerFrame
        val channelCount = inputAudioFormat.channelCount
        if (inputAudioFormat.encoding == C.ENCODING_PCM_FLOAT) {
            processFloat(inputBuffer, out, frameCount, channelCount)
        } else {
            processShort(inputBuffer, out, frameCount, channelCount)
        }
        // Ours: what is no whole frame, as in a damaged film. Were it left, Media3 would ask for ever.
        inputBuffer.position(inputBuffer.limit())
        out.flip()
    }

    /** Processes PCM_FLOAT frames. Two-pass: peak detection then gain application. */
    private fun processFloat(
        input: ByteBuffer, out: ByteBuffer,
        frameCount: Int, channelCount: Int,
    ) {
        repeat(frameCount) {
            val frameStart = input.position()
            var peak = 0f
            repeat(channelCount) { val s = input.getFloat(); val a = if (s < 0f) -s else s; if (a > peak) peak = a }
            advanceEnvelope(peak)
            val gain = computeGain() * makeupLinear
            input.position(frameStart)
            repeat(channelCount) { out.putFloat(input.getFloat() * gain) }
        }
    }

    /** Processes PCM_16BIT frames. Two-pass: peak detection then gain application. */
    private fun processShort(
        input: ByteBuffer, out: ByteBuffer,
        frameCount: Int, channelCount: Int,
    ) {
        repeat(frameCount) {
            val frameStart = input.position()
            var peak = 0f
            repeat(channelCount) { val s = input.getShort() / 32768f; val a = if (s < 0f) -s else s; if (a > peak) peak = a }
            advanceEnvelope(peak)
            val gain = computeGain() * makeupLinear
            input.position(frameStart)
            repeat(channelCount) {
                val s = input.getShort() / 32768f
                out.putShort((s * gain * 32768f).toInt().coerceIn(-32768, 32767).toShort())
            }
        }
    }

    private fun advanceEnvelope(peak: Float) {
        val coeff = if (peak > envelope) attackCoeff else releaseCoeff
        envelope = peak + coeff * (envelope - peak)
    }

    override fun onFlush(streamMetadata: StreamMetadata) {
        // Called on every seek. Reset envelope so there's no gain burst
        // from stale state — which is what caused crackling after skipping.
        envelope = 0f
        attackCoeff = coefficient(attackMs)
        releaseCoeff = coefficient(releaseMs)
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private fun computeGain(): Float {
        return if (envelope <= threshLinear) {
            1f
        } else {
            val overDb = linearToDb(envelope) - threshold
            dbToLinear(-(overDb * (1f - 1f / ratio)))
        }
    }

    private fun coefficient(ms: Float): Float =
        exp(-1.0 / (inputAudioFormat.sampleRate * ms / 1000.0)).toFloat()

    private fun dbToLinear(db: Float): Float = 10f.pow(db / 20f)
    private fun linearToDb(linear: Float): Float =
        if (linear <= 0f) -120f else (20.0 * ln(linear.toDouble()) / ln(10.0)).toFloat()
}
