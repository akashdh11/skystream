package dev.akash.skyplayer.screen

import kotlin.math.roundToLong
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MeasuredRateTest {
    private val usual = listOf(24_000 / 1001.0, 24.0, 25.0, 30_000 / 1001.0, 30.0, 50.0, 60_000 / 1001.0, 60.0)

    /** The times of a film's first pictures, to the microsecond. */
    private fun times(rate: Double, count: Int = 48, fromUs: Long = 0) =
        List(count) { fromUs + (it * 1e6 / rate).roundToLong() }

    private fun List<Long>.inMilliseconds() = map { (it / 1000.0).roundToLong() * 1000 }

    @Test
    fun `the usual rates, exactly and in milliseconds`() {
        for (rate in usual) {
            assertEquals(rate, measuredRate(times(rate, fromUs = 1_480_000)))
            // FLV and Matroska. Cut off instead of rounded is no different.
            assertEquals(rate, measuredRate(times(rate).inMilliseconds()))
            assertEquals(rate, measuredRate(times(rate, fromUs = 7_012_345).map { it / 1000 * 1000 }))
        }
    }

    @Test
    fun `pictures come in the order of the decoder`() {
        // Four at a time, the last of them first.
        val order = times(25.0).chunked(4).flatMap { listOf(it[3], it[1], it[0], it[2]) }
        assertEquals(25.0, measuredRate(order))
    }

    @Test
    fun `dropped pictures leave gaps, and doubled ones none`() {
        for (rate in usual) {
            val all = times(rate, count = 60).inMilliseconds()
            val dropped = all.filterIndexed { place, _ -> place % 5 != 2 }
            assertEquals("dropped at $rate", rate, measuredRate(dropped))
            // The same time twice, as the two fields of a picture have in some streams, or a moment later.
            assertEquals("doubled at $rate", rate, measuredRate(all + all))
            assertEquals("again at $rate", rate, measuredRate(dropped + dropped.filterIndexed { place, _ -> place % 7 == 0 }.map { it + 1_000 }))
        }
        val holes = times(24.0, count = 60).filterIndexed { place, _ -> place !in 20..24 }
        assertEquals(24.0, measuredRate(holes))
    }

    @Test
    fun `a little unevenness is none`() {
        val random = Random(7)
        for (rate in listOf(25.0, 50.0)) {
            assertEquals(rate, measuredRate(times(rate).map { it + random.nextLong(-1_500, 1_500) }))
        }
    }

    @Test
    fun `it answers with a usual rate or with nothing`() {
        for (rate in listOf(23.4, 24.5, 26.0, 28.0, 31.0, 48.0, 55.0, 90.0, 120.0)) assertNull("$rate", measuredRate(times(rate)))
        val random = Random(7)
        var time = 0L
        assertNull(measuredRate(List(48) { time.also { time += random.nextLong(10_000, 90_000) } }))
        // Radio with a picture, and a slide show.
        assertNull(measuredRate(times(1.0)))
        assertNull(measuredRate(times(5.0)))
    }

    @Test
    fun `half of a usual rate runs on that one's beat`() {
        assertEquals(25.0, measuredRate(times(12.5)))
        assertEquals(30.0, measuredRate(times(15.0)))
        // A film on American television: each picture stands for two fields or for three.
        var time = 0L
        val fields = List(48) { place -> time.also { time += (if (place % 2 == 0) 2 else 3) * 1_001_000 / 60 } }
        assertEquals(60_000 / 1001.0, measuredRate(fields))
    }

    @Test
    fun `half of them are enough, and fewer say nothing`() {
        for (rate in usual) assertEquals(rate, measuredRate(times(rate, count = 24)))
        assertNull(measuredRate(times(24.0, count = 23)))
        assertNull(measuredRate(emptyList()))
        assertNull(measuredRate(List(48) { 0L }))
    }

    // What ffprobe says of the test media, in the order of the files. All of it was told to be 24 or 25.

    @Test
    fun `an MP4`() = assertEquals(24.0, measuredRate(List(100) { (it * 1e6 / 24).roundToLong() }.take(PICTURES_TO_MEASURE)))

    @Test
    fun `a Matroska film, in milliseconds`() {
        val times = listOf(
            0, 42, 83, 125, 167, 208, 250, 292, 333, 375, 417, 458, 500, 542, 583, 625, 667, 708, 750, 792, 833, 875, 917,
            958, 1000, 1042, 1083, 1125, 1167, 1208, 1250, 1292, 1333, 1375, 1417, 1458, 1500, 1542, 1583, 1625, 1667, 1708,
            1750, 1792, 1833, 1875, 1917, 1958, 2000, 2042, 2083, 2125, 2167, 2208, 2250, 2292, 2333, 2375, 2417, 2458, 2500,
            2542, 2583, 2625, 2667, 2708, 2750, 2792, 2833, 2875, 2917, 2958, 3000, 3042, 3083, 3125, 3167, 3208, 3250, 3292,
            3333, 3375, 3417, 3458, 3500, 3542, 3583, 3625, 3667, 3708, 3750, 3792, 3833, 3875, 3917, 3958, 4000, 4042, 4083,
            4125,
        ).map { it * 1_000L }
        for (from in 0..52) assertEquals("from $from", 24.0, measuredRate(times.drop(from).take(PICTURES_TO_MEASURE)))
    }

    @Test
    fun `an interlaced channel, in the order of the decoder`() {
        val times = listOf(
            1480, 1640, 1560, 1520, 1600, 1800, 1720, 1680, 1760, 1960, 1880, 1840, 1920, 2000, 2040, 2080, 2120, 2160, 2200,
            2240, 2280, 2320, 2360, 2400, 2440, 2600, 2520, 2480, 2560, 2760, 2680, 2640, 2720, 2920, 2840, 2800, 2880, 2960,
            3000, 3040, 3080, 3120, 3160, 3200, 3240, 3280, 3320, 3360, 3400, 3560, 3480, 3440, 3520, 3720, 3640, 3600, 3680,
            3880, 3800, 3760, 3840, 3960, 3920, 4000, 4040, 4080, 4120, 4160, 4200, 4240, 4280, 4320, 4360, 4520, 4440, 4400,
            4480, 4680, 4600, 4560, 4640, 4840, 4760, 4720, 4800, 4880, 4920, 4960, 5000, 5040, 5080, 5120, 5160, 5200, 5240,
            5280, 5320, 5480, 5400, 5360,
        ).map { it * 1_000L }
        for (from in 0..52) assertEquals("from $from", 25.0, measuredRate(times.drop(from).take(PICTURES_TO_MEASURE)))
    }
}
