package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.extractor.SeekPoint
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val SECOND = 1_000_000L

@RunWith(RobolectricTestRunner::class)
internal class ReadIndexTest {
    /** Of a film of a hundred seconds, whose clusters begin at 1,000. */
    private val index = ReadIndex().apply { begins(100 * SECOND, firstAt = 1_000, endsAt = 101_000) }

    private fun points(seconds: Double) = index.getSeekPoints((seconds * SECOND).toLong()).let { listOf(it.first, it.second) }

    private fun point(seconds: Double, place: Long) = SeekPoint((seconds * SECOND).toLong(), place)

    @Test
    fun `before anything is read the film can be sought in, from its first cluster on`() {
        assertTrue(index.isSeekable)
        assertEquals(100 * SECOND, index.durationUs)
        assertEquals(List(2) { point(50.0, 1_000) }, points(50.0))
    }

    @Test
    fun `inside what is known a place has the key frames around it, and beyond that it is one itself`() {
        index.add(1 * SECOND, 1_000)
        index.add(5 * SECOND, 5_000)
        index.add(9 * SECOND, 9_000)
        assertEquals(listOf(point(1.0, 1_000), point(5.0, 5_000)), points(4.0))
        assertEquals(List(2) { point(5.0, 5_000) }, points(5.0))
        assertEquals(List(2) { point(9.0, 9_000) }, points(9.0))
        assertEquals("before the first", List(2) { point(0.5, 1_000) }, points(0.5))
        assertEquals(List(2) { point(70.0, 9_000) }, points(70.0))
        assertEquals(listOf(false, true), listOf(9L, 10L).map { index.isBeyond(it * SECOND) })
    }

    @Test
    fun `it keeps one point a second at most, however many there are`() {
        for (at in 0 until 90 * 25) index.add(at * SECOND / 25, 1_000L + at)
        for (second in 0 until 89) assertEquals(point(second.toDouble(), 1_000L + second * 25), points(second + 0.5).first())
    }

    @Test
    fun `where the film's own clock jumps back, all but what lies behind that is found`() {
        for (second in 0L..40) index.add(second * SECOND, 1_000 + second)
        for (second in 0L..60) index.add(second * SECOND, 2_000 + second)
        assertEquals(listOf(point(20.0, 1_020), point(21.0, 1_021)), points(20.5))
        assertEquals(listOf(point(50.0, 2_050), point(51.0, 2_051)), points(50.5))
        assertEquals(point(80.0, 2_060), points(80.0).first())
    }

    @Test
    fun `reading a part again changes nothing`() {
        for (second in 0L..40) index.add(second * SECOND, 1_000 + second)
        val before = (0..100).map { points(it.toDouble()) }
        for (second in 10L..40) index.add(second * SECOND + 1, 1_000 + second)
        assertEquals(before, (0..100).map { points(it.toDouble()) })
    }

    @Test
    fun `the lead goes by the longest step, within limits`() {
        assertEquals(5 * SECOND, index.leadUs)
        index.add(0, 1_000)
        index.add(2 * SECOND, 1_001, stepUs = 2 * SECOND)
        assertEquals(5 * SECOND, index.leadUs)
        index.add(12 * SECOND, 1_002, stepUs = 10 * SECOND)
        index.add(11 * SECOND, 1_003, stepUs = -SECOND)
        index.add(14 * SECOND, 1_004, stepUs = 2 * SECOND)
        assertEquals(15 * SECOND, index.leadUs)
        index.add(80 * SECOND, 1_005, stepUs = 66 * SECOND)
        assertEquals(30 * SECOND, index.leadUs)
    }

    @Test
    fun `it guesses how much lies before a place, and without the film's size says too much`() {
        assertEquals(50_000, index.bytesTo(50 * SECOND))
        index.add(20 * SECOND, 41_000)
        assertEquals("less has 30 s, and the rest 60,000 bytes for 80", 22_500, index.bytesTo(50 * SECOND))
        assertEquals(0, index.bytesTo(20 * SECOND))
        index.begins(90 * SECOND, firstAt = 1_000, endsAt = null)
        assertEquals(Long.MAX_VALUE, index.bytesTo(50 * SECOND))
        assertEquals("the start is no jump", 0, index.bytesTo(0))
    }

    @Test
    fun `the next extractor of the same film goes on with it, and one of another file begins anew`() {
        index.add(20 * SECOND, 21_000, stepUs = 20 * SECOND)
        for (endsAt in listOf(101_000L, null)) {
            index.begins(100 * SECOND, firstAt = 1_000, endsAt)
            assertFalse(index.isBeyond(20 * SECOND))
            assertEquals(40_000, index.bytesTo(60 * SECOND))
        }
        for ((lengthS, firstAt, endsAt) in listOf(Triple(99L, 1_000L, 101_000L), Triple(99L, 1_001L, 101_000L), Triple(99L, 1_001L, 101_001L))) {
            index.begins(lengthS * SECOND, firstAt, endsAt)
            assertTrue(index.isBeyond(20 * SECOND))
            assertEquals(5 * SECOND, index.leadUs)
            index.add(20 * SECOND, 21_000, stepUs = 20 * SECOND)
        }
    }

    @Test
    fun `whoever asks while it grows gets a point that is there`() {
        val isOver = AtomicBoolean()
        val wrong = AtomicReference<String>()
        val asks = thread {
            var at = 0L
            while (!isOver.get()) {
                at = (at + 7_777) % 20_000
                val found = index.getSeekPoints(at * SECOND)
                for (point in listOf(found.first, found.second)) {
                    val isKnown = point.position == 1_000 + point.timeUs / SECOND
                    if (!isKnown && point.timeUs != at * SECOND) wrong.set("$at: $found")
                }
                if (found.first.timeUs > at * SECOND) wrong.set("$at: $found")
            }
        }
        for (second in 0L until 20_000) index.add(second * SECOND, 1_000 + second)
        isOver.set(true)
        asks.join()
        assertNull(wrong.get())
        assertEquals(point(12_345.0, 13_345), points(12_345.5).first())
    }

    @Test
    fun `what doesn't say how long it is gets no index`() {
        val reading = ReadThrough(index).apply { clusterBegins() }
        assertFalse(reading.indexOf(C.TIME_UNSET, 0, 1_000).isSeekable)
        assertTrue(reading.indexOf(SECOND, 0, 1_000).isSeekable)
    }
}
