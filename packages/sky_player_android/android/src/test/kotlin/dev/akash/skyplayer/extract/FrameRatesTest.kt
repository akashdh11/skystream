package dev.akash.skyplayer.extract

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

private const val NONE = -1f

class FrameRatesTest {
    private fun assertRate(rate: Double, vararg pictureNs: Long) {
        for (ns in pictureNs) assertEquals("$ns ns", rate.toFloat(), frameRateOf(ns), 0f)
    }

    @Test
    fun `the usual rates come out exactly`() {
        assertRate(24_000 / 1001.0, 41_708_333)
        assertRate(24.0, 41_666_667)
        assertRate(25.0, 40_000_000)
        assertRate(30_000 / 1001.0, 33_366_667)
        assertRate(30.0, 33_333_333)
        assertRate(50.0, 20_000_000)
        assertRate(60_000 / 1001.0, 16_683_333)
        assertRate(60.0, 16_666_667)
    }

    @Test
    fun `a duration in whole microseconds, or in tenths of a millisecond, is still that rate`() {
        assertRate(24_000 / 1001.0, 41_708_334, 41_708_000, 41_710_000, 41_700_000)
        assertRate(24.0, 41_666_666, 41_667_000, 41_660_000)
        assertRate(30_000 / 1001.0, 33_367_000, 33_400_000)
        assertRate(30.0, 33_333_000, 33_300_000)
        assertRate(60_000 / 1001.0, 16_683_000, 16_700_000)
        assertRate(60.0, 16_667_000, 16_660_000)
    }

    @Test
    fun `another rate stays as it is`() {
        assertRate(1e9 / 66_666_667, 66_666_667)
        assertRate(1e9 / 42_000_000, 42_000_000)
        assertRate(1e9 / 20_833_333, 20_833_333)
        assertRate(1e9 / 16_600_000, 16_600_000)
        assertRate(1.0, 1_000_000_000)
    }

    @Test
    fun `what a source says is the usual rate that it means`() {
        for (said in listOf(23.976, 23.98, 23.976025, 23.97)) assertEquals("$said", 24_000 / 1001.0, usualRateOf(said)!!, 0.0)
        assertEquals(24.0, usualRateOf(24.0)!!, 0.0)
        assertEquals(24.0, usualRateOf(24.01)!!, 0.0)
        assertEquals(30_000 / 1001.0, usualRateOf(29.97)!!, 0.0)
        assertEquals(60_000 / 1001.0, usualRateOf(59.94)!!, 0.0)
        for (rate in listOf(25.0, 30.0, 50.0, 60.0)) assertEquals(rate, usualRateOf(rate)!!, 0.0)
        // An MP4 says what its pictures come to on average, and nothing is -1.
        for (said in listOf(23.4, 24.5, 12.0, 120.0, -1.0, 0.0, Double.NaN)) assertNull("$said", usualRateOf(said))
    }

    @Test
    fun `a number that is no film's says nothing`() {
        // A millisecond is what stands there when nobody knew better, and 119.88 or 120 a second
        // in old films that were an AVI once, over pictures that come 23.976 times.
        val tooFast = listOf(1L, 1_000_000L, 4_000_000L, 8_333_333L, 8_341_667L, 16_500_000L)
        val tooSlow = listOf(1_100_000_000L, 10_000_000_000L, Long.MAX_VALUE)
        val noDuration = listOf(0L, -1L, Long.MIN_VALUE)
        for (ns in tooFast + tooSlow + noDuration) {
            assertEquals("$ns ns", NONE, frameRateOf(ns), 0f)
        }
    }
}
