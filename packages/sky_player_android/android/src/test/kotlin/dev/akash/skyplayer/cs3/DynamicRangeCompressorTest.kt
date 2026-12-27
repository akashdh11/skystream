package dev.akash.skyplayer.cs3

import androidx.media3.common.audio.AudioProcessor.AudioFormat
import androidx.media3.common.audio.AudioProcessor.StreamMetadata
import dev.akash.skyplayer.decode.COMPRESSOR
import dev.akash.skyplayer.decode.PCM_16
import dev.akash.skyplayer.decode.PCM_FLOAT
import dev.akash.skyplayer.decode.assertMakesNothingPerBuffer
import dev.akash.skyplayer.decode.begin
import dev.akash.skyplayer.decode.run
import dev.akash.skyplayer.decode.toBuffer
import dev.akash.skyplayer.pigeon.CompressorMessage
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DynamicRangeCompressorTest {
    /** Speech, then an explosion, then speech: a second and a half in stereo, the right side softer. */
    private val scene = ShortArray(2 * 72_000) {
        val frame = it / 2
        val level = if (frame in 24_000 until 48_000) 0.95 else 0.04
        val side = if (it % 2 == 0) 1.0 else 0.6
        (sin(2 * PI * 440 * frame / 48_000) * level * side * 32_767).toInt().toShort()
    }

    /** CloudStream's algorithm, written down once more: what each sample is multiplied by. */
    private fun gains(input: ShortArray, settings: CompressorMessage): DoubleArray {
        val attack = exp(-1 / (48_000 * settings.attackMs / 1_000))
        val release = exp(-1 / (48_000 * settings.releaseMs / 1_000))
        var envelope = 0.0
        return DoubleArray(input.size / 2) {
            val peak = max(abs(input[2 * it] / 32_768.0), abs(input[2 * it + 1] / 32_768.0))
            envelope = peak + (if (peak > envelope) attack else release) * (envelope - peak)
            val overDb = 20 * log10(max(envelope, 1e-6)) - settings.thresholdDb
            val lessDb = if (overDb > 0) overDb * (1 - 1 / settings.ratio) else 0.0
            10.0.pow((settings.makeupDb - lessDb) / 20)
        }
    }

    private fun assertSoundsLike(settings: CompressorMessage) {
        val gains = gains(scene, settings)
        val out = DynamicRangeCompressor(settings).begin(channels = 2).run(scene)
        for (i in scene.indices) {
            val expected = (scene[i] * gains[i / 2]).coerceIn(-32_768.0, 32_767.0)
            assertEquals("$settings, sample $i", expected, out[i].toDouble(), 2.0)
        }
    }

    @Test
    fun `it sounds as CloudStream's does, with each of its settings`() {
        assertSoundsLike(COMPRESSOR)
        assertSoundsLike(COMPRESSOR.copy(thresholdDb = -12.0))
        assertSoundsLike(COMPRESSOR.copy(ratio = 2.0))
        assertSoundsLike(COMPRESSOR.copy(attackMs = 50.0))
        assertSoundsLike(COMPRESSOR.copy(releaseMs = 40.0))
        assertSoundsLike(COMPRESSOR.copy(makeupDb = 3.0))
    }

    @Test
    fun `it listens to every channel`() {
        // Six of them, and only the last one is loud, as an explosion behind the viewer.
        fun first(loud: Int): Short {
            val scene = ShortArray(6 * 48_000) { if (it % 6 == loud) 30_000 else 300 }
            val pressed = DynamicRangeCompressor(COMPRESSOR).begin(channels = 6).run(scene)
            return pressed[pressed.size - 6 + (if (loud == 0) 1 else 0)]
        }
        val quiet = first(loud = -1)
        for (loud in 0 until 6) {
            assertEquals("channel $loud", first(loud = 0), first(loud))
            assertTrue("channel $loud", first(loud) < quiet / 2)
        }
    }

    @Test
    fun `of sound that ends within a frame it takes the whole ones, and skips the rest`() {
        for ((encoding, sample) in listOf(PCM_16 to 2, PCM_FLOAT to 4)) {
            for (bytes in 1..(4 * sample + 1)) {
                val processor = DynamicRangeCompressor(COMPRESSOR).begin(encoding, channels = 2)
                val input = ShortArray(20) { 1_000 }.toBuffer()
                input.limit(bytes)
                processor.queueInput(input)
                assertEquals("$bytes: nothing stays behind", 0, input.remaining())
                assertEquals("$bytes", bytes / (2 * sample) * (2 * sample), processor.output.remaining())
            }
        }
    }

    @Test
    fun `float sounds as 16-bit does`() {
        // Without makeup, so that nothing reaches full scale: only 16-bit has a limit there.
        val settings = COMPRESSOR.copy(makeupDb = 0.0)
        val short = DynamicRangeCompressor(settings).begin(PCM_16, channels = 2).run(scene)
        val float = DynamicRangeCompressor(settings).begin(PCM_FLOAT, channels = 2)
            .run(FloatArray(scene.size) { scene[it] / 32_768f })
        for (i in short.indices) assertEquals(float[i] * 32_768f, short[i].toFloat(), 1f)
    }

    @Test
    fun `a sudden loud sound doesn't turn over at full scale`() {
        // Before the envelope has followed, the makeup lifts it beyond. In CloudStream it becomes
        // -32768 there.
        val out = DynamicRangeCompressor(COMPRESSOR).begin().run(ShortArray(100) { 30_000 })
        assertEquals(32_767, out.first().toInt())
        assertTrue(out.all { it > 0 })
        val down = DynamicRangeCompressor(COMPRESSOR).begin().run(ShortArray(100) { -30_000 })
        assertEquals(-32_768, down.first().toInt())
        assertTrue(down.all { it < 0 })
    }

    @Test
    fun `sound of the old format is finished in the old format`() {
        val whole = DynamicRangeCompressor(COMPRESSOR).begin(channels = 2).run(scene)
        val processor = DynamicRangeCompressor(COMPRESSOR).begin(channels = 2)
        val half = scene.size / 2
        val first = processor.run(scene.copyOfRange(0, half))
        // Media3 names the next format while sound of this one is still to come.
        processor.configure(AudioFormat(44_100, 6, PCM_FLOAT))
        val second = processor.run(scene.copyOfRange(half, scene.size))
        assertArrayEquals(whole, first + second)
        processor.flush(StreamMetadata.DEFAULT)
        assertEquals(6 * 10, processor.run(FloatArray(6 * 10) { 0.01f }).size)
    }

    @Test
    fun `after a seek it begins anew`() {
        val processor = DynamicRangeCompressor(COMPRESSOR).begin(channels = 2)
        val first = processor.run(scene)
        processor.flush(StreamMetadata.DEFAULT)
        assertArrayEquals(first, processor.run(scene))
    }

    @Test
    fun `silence stays silence`() {
        val out = DynamicRangeCompressor(COMPRESSOR).begin().run(ShortArray(4_800))
        assertTrue(out.all { it == 0.toShort() })
    }

    @Test
    fun `settings that make no sense do no harm`() {
        val quiet = ShortArray(960) { 1_000 }
        for (ratio in listOf(0.0, -3.0, 0.5)) {
            // As one to one: only the makeup is left.
            val settings = COMPRESSOR.copy(ratio = ratio, makeupDb = 0.0, thresholdDb = -60.0)
            assertArrayEquals("$ratio", quiet, DynamicRangeCompressor(settings).begin().run(quiet))
        }
        for (ms in listOf(0.0, -5.0)) {
            val settings = COMPRESSOR.copy(attackMs = ms, releaseMs = ms)
            val out = DynamicRangeCompressor(settings).begin().run(scene)
            assertTrue("$ms", out.maxOf { abs(it.toInt()) } in 5_000..20_000)
        }
    }

    @Test
    fun `it makes nothing new for each buffer`() {
        assertMakesNothingPerBuffer(DynamicRangeCompressor(COMPRESSOR).begin(channels = 2), scene)
    }
}
