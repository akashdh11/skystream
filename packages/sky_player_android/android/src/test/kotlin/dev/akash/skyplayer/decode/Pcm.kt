package dev.akash.skyplayer.decode

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.AudioProcessor.AudioFormat
import androidx.media3.common.audio.AudioProcessor.StreamMetadata
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue

internal const val PCM_16 = C.ENCODING_PCM_16BIT
internal const val PCM_FLOAT = C.ENCODING_PCM_FLOAT

/** Sets a processor up the way Media3's sink does. */
internal fun <T : AudioProcessor> T.begin(
    encoding: Int = PCM_16,
    channels: Int = 1,
    rate: Int = 48_000,
): T = apply {
    configure(AudioFormat(rate, channels, encoding))
    flush(StreamMetadata.DEFAULT)
}

private fun direct(bytes: Int): ByteBuffer =
    ByteBuffer.allocateDirect(bytes).order(ByteOrder.nativeOrder())

internal fun ShortArray.toBuffer(): ByteBuffer = direct(size * 2).also { it.asShortBuffer().put(this) }

internal fun FloatArray.toBuffer(): ByteBuffer = direct(size * 4).also { it.asFloatBuffer().put(this) }

internal fun ByteBuffer.shorts() = ShortArray(remaining() / 2).also { asShortBuffer().get(it) }

internal fun ByteBuffer.floats() = FloatArray(remaining() / 4).also { asFloatBuffer().get(it) }

internal fun AudioProcessor.run(samples: ShortArray): ShortArray {
    queueInput(samples.toBuffer())
    return output.shorts()
}

internal fun AudioProcessor.run(samples: FloatArray): FloatArray {
    queueInput(samples.toBuffer())
    return output.floats()
}

/** Fails if a processor makes anything new for each buffer: a weak box has no memory to spare. */
internal fun assertMakesNothingPerBuffer(processor: AudioProcessor, samples: ShortArray) {
    val input = samples.toBuffer()
    fun once(): ByteBuffer {
        input.clear()
        processor.queueInput(input)
        return processor.output
    }
    val first = once()
    // Until everything is compiled, the JVM itself allocates.
    repeat(200) { assertSame(first, once()) }
    val before = allocatedBytes()
    repeat(1000) { once() }
    val bytes = allocatedBytes() - before
    assertTrue("$bytes bytes for 1000 buffers", bytes < 10_000)
}

/** What this thread has allocated so far. By name, since Android's own classes don't have it. */
private fun allocatedBytes(): Long {
    val thread = Class.forName("java.lang.management.ManagementFactory")
        .getMethod("getThreadMXBean").invoke(null)
    return Class.forName("com.sun.management.ThreadMXBean")
        .getMethod("getCurrentThreadAllocatedBytes").invoke(thread) as Long
}
