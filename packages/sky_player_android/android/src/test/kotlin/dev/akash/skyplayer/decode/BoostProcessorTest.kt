package dev.akash.skyplayer.decode

import androidx.media3.common.C
import kotlin.math.abs
import kotlin.math.max
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BoostProcessorTest {
    private val gains = listOf(1.01f, 1.25f, 1.5f, 1.99f, 2f)
    private val everyValue = ShortArray(65_536) { (it - 32_768).toShort() }

    /** One that has reached its gain: it doesn't jump there. */
    private fun settled(gain: Float, encoding: Int = PCM_16) = BoostProcessor().apply {
        this.gain = gain
        begin(encoding)
        if (encoding == PCM_16) run(ShortArray(4_800)) else run(FloatArray(4_800))
    }

    @Test
    fun `at 100 percent every bit stays as it was`() {
        assertArrayEquals(everyValue, settled(1f).run(everyValue))
        val odd = floatArrayOf(0.1f, -0f, 1f, -1f, 1.7f, -3f, Float.MIN_VALUE, Float.NaN)
        val out = settled(1f, PCM_FLOAT).run(odd)
        assertEquals(odd.map { it.toRawBits() }, out.map { it.toRawBits() })
    }

    @Test
    fun `back at 100 percent it is every bit again`() {
        val processor = settled(2f)
        processor.gain = 1f
        processor.run(ShortArray(4_800))
        assertArrayEquals(everyValue, processor.run(everyValue))
    }

    @Test
    fun `silence stays silence`() {
        assertTrue(settled(2f).run(ShortArray(1_000)).all { it == 0.toShort() })
        assertTrue(settled(2f, PCM_FLOAT).run(FloatArray(1_000)).all { it == 0f })
        // Also on the way to another volume.
        val beginning = BoostProcessor().apply { gain = 2f }.begin().run(ShortArray(4_800))
        assertTrue(beginning.all { it == 0.toShort() })
    }

    @Test
    fun `what isn't loud gets just as much louder`() {
        val half = settled(1.5f).run(shortArrayOf(1_000, -1_000, 10_000))
        assertArrayEquals(shortArrayOf(1_500, -1_500, 15_000), half)
        val twice = settled(2f).run(shortArrayOf(1, -1, 10_000))
        assertArrayEquals(shortArrayOf(2, -2, 20_000), twice)
        val float = settled(2f, PCM_FLOAT).run(floatArrayOf(0.25f, -0.25f))
        assertArrayEquals(floatArrayOf(0.5f, -0.5f), float, 0f)
    }

    @Test
    fun `nothing goes beyond full scale, or round to the other side`() {
        for (gain in gains) {
            val out = settled(gain).run(everyValue)
            for ((i, sample) in out.withIndex()) {
                assertTrue("$gain: ${everyValue[i]} became $sample", everyValue[i] * sample >= 0)
            }
            assertEquals("the loudest stays the loudest", 32_767, out.last().toInt())
            assertEquals(-32_768, out.first().toInt())
            val beyond = settled(gain, PCM_FLOAT).run(floatArrayOf(1f, 1.4f, 20f, -1f, -1.4f, -20f))
            assertArrayEquals(floatArrayOf(1f, 1f, 1f, -1f, -1f, -1f), beyond, 1e-6f)
            assertTrue("$gain: ${beyond.toList()}", beyond.all { it in -1f..1f })
        }
    }

    @Test
    fun `loud sound is bent and not cut off`() {
        for (gain in gains) {
            val out = settled(gain).run(everyValue)
            for (i in 1 until out.size) {
                val step = out[i] - out[i - 1]
                assertTrue("$gain: a step of $step at ${everyValue[i]}", step in 0..2)
            }
        }
        // Twice as loud would be 1.2, 1.4 and so on: a hard limit makes them all the same.
        val loud = settled(2f, PCM_FLOAT).run(floatArrayOf(0.5f, 0.6f, 0.7f, 0.8f, 0.9f, 1f))
        for (i in 1 until loud.size) assertTrue(loud.toList().toString(), loud[i] - loud[i - 1] > 0.01f)
    }

    @Test
    fun `up and down are treated alike`() {
        for (gain in gains) {
            val processor = settled(gain, PCM_FLOAT)
            val up = FloatArray(1_001) { it / 1_000f }
            val down = FloatArray(1_001) { -it / 1_000f }
            val mirrored = processor.run(down).map { -it }.toFloatArray()
            assertArrayEquals(processor.run(up), mirrored, 0f)
        }
    }

    @Test
    fun `16-bit and float sound the same`() {
        for (gain in gains) {
            val short = settled(gain).run(everyValue)
            val float = settled(gain, PCM_FLOAT)
                .run(FloatArray(everyValue.size) { everyValue[it] / 32_768f })
            for (i in short.indices) assertEquals(float[i] * 32_768f, short[i].toFloat(), 1f)
        }
    }

    @Test
    fun `a change while playing makes no click`() {
        for ((from, to) in listOf(1f to 2f, 2f to 1f, 1.2f to 1.7f)) {
            val processor = settled(from)
            val level = 8_000
            val steady = ShortArray(480) { level.toShort() }
            val before = processor.run(steady).last()
            assertEquals(from * level, before.toFloat(), 1f)
            processor.gain = to
            // Over several buffers, as it comes in reality.
            val after = (1..10).flatMap { processor.run(steady).toList() }
            var last = before
            var largest = 0
            for (sample in after) {
                largest = max(largest, abs(sample - last))
                last = sample
            }
            assertTrue("$from to $to: a jump of $largest", largest <= 10)
            assertEquals("there after a tenth of a second", to * level, last.toFloat(), 1f)
        }
    }

    @Test
    fun `all channels change together`() {
        val processor = BoostProcessor().apply { gain = 2f }.begin(channels = 6)
        val out = processor.run(ShortArray(6 * 4_800) { 5_000 })
        for (frame in out.toList().chunked(6)) assertEquals(1, frame.distinct().size)
        assertEquals(10_000, out.last().toInt())
    }

    @Test
    fun `it goes from 100 to 200 percent, whatever it is told`() {
        val out = { gain: Float -> settled(gain).run(shortArrayOf(1_000)).single().toInt() }
        assertEquals(1_000, out(0.3f))
        assertEquals(2_000, out(7f))
    }

    @Test
    fun `it makes nothing new for each buffer`() {
        assertMakesNothingPerBuffer(settled(2f), everyValue)
        assertMakesNothingPerBuffer(settled(1f), everyValue)
    }

    @Test
    fun `of sound that ends within a frame it takes the whole ones, and skips the rest`() {
        for (gain in listOf(1f, 1.5f)) {
            for (bytes in 1..9) {
                val processor = BoostProcessor().begin(channels = 2)
                processor.gain = gain
                val input = ShortArray(5) { 1_000 }.toBuffer()
                input.limit(bytes)
                processor.queueInput(input)
                assertEquals("$bytes at $gain: nothing stays behind", 0, input.remaining())
                assertEquals("$bytes at $gain", bytes / 4 * 4, processor.output.remaining())
            }
        }
    }

    @Test
    fun `it lets sound pass that it can't read`() {
        val processor = BoostProcessor().apply { gain = 2f }.begin(C.ENCODING_PCM_24BIT)
        assertFalse(processor.isActive)
    }
}
