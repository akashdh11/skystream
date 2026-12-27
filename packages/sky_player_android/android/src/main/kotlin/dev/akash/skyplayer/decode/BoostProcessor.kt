package dev.akash.skyplayer.decode

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor.AudioFormat
import androidx.media3.common.audio.BaseAudioProcessor
import java.nio.ByteBuffer
import kotlin.math.abs
import kotlin.math.min

/**
 * Makes decoded sound up to twice as loud. Cut off at full scale, a loud scene would crackle, so
 * the upper part of the range is bent: from [KNEE] on, sound gets less and less louder, until what
 * was at full scale stays there.
 */
internal class BoostProcessor : BaseAudioProcessor() {
    /** From 1, which changes nothing, to 2. It may change at any time, on any thread. */
    @Volatile
    var gain = 1f
        set(value) {
            field = value.coerceIn(1f, 2f)
        }

    /** The gain of the last frame. It follows [gain] in small steps: a jump would click. */
    private var current = 1f
    private var bend = 0f

    /** Stays in the chain at 100 % too: Media3 asks only when it sets the sound up anew. */
    override fun onConfigure(inputAudioFormat: AudioFormat): AudioFormat =
        when (inputAudioFormat.encoding) {
            C.ENCODING_PCM_16BIT, C.ENCODING_PCM_FLOAT -> inputAudioFormat
            else -> AudioFormat.NOT_SET
        }

    override fun queueInput(inputBuffer: ByteBuffer) {
        // An empty one may be the very buffer that would be written to.
        if (!inputBuffer.hasRemaining()) return
        // A damaged film may end within a frame. What is left of it goes nowhere: were it left here,
        // Media3 would ask for ever.
        val end = inputBuffer.limit()
        inputBuffer.limit(end - inputBuffer.remaining() % inputAudioFormat.bytesPerFrame)
        val out = replaceOutputBuffer(inputBuffer.remaining())
        val target = gain
        if (current == target && target == 1f) {
            out.put(inputBuffer)
        } else {
            val step = 1f / (inputAudioFormat.sampleRate * SECONDS_FROM_ONE_TO_TWO)
            val isFloat = inputAudioFormat.encoding == C.ENCODING_PCM_FLOAT
            while (inputBuffer.hasRemaining()) {
                if (current != target) follow(target, step)
                repeat(inputAudioFormat.channelCount) {
                    if (isFloat) {
                        out.putFloat(louder(inputBuffer.getFloat()))
                    } else {
                        out.putShort(toShort(louder(inputBuffer.getShort() / FULL_SCALE)))
                    }
                }
            }
        }
        inputBuffer.limit(end)
        inputBuffer.position(end)
        out.flip()
    }

    private fun follow(target: Float, step: Float) {
        current = when {
            abs(target - current) <= step -> target
            target > current -> current + step
            else -> current - step
        }
        // So that full scale stays full scale.
        bend = (current - 1) / ((1 - KNEE) * (current - KNEE))
    }

    private fun louder(sample: Float): Float {
        val over = min(abs(sample), 1f) * current - KNEE
        if (over <= 0) return sample * current
        val bent = min(KNEE + over / (1 + bend * over), 1f)
        return if (sample < 0) -bent else bent
    }

    private fun toShort(sample: Float): Short {
        val scaled = sample * FULL_SCALE
        val rounded = (if (scaled < 0) scaled - 0.5f else scaled + 0.5f).toInt()
        return min(rounded, Short.MAX_VALUE.toInt()).toShort()
    }

    private companion object {
        const val KNEE = 0.7f
        const val FULL_SCALE = 32_768f
        const val SECONDS_FROM_ONE_TO_TWO = 0.05f
    }
}
