package dev.akash.skyplayer.buffer

import org.junit.Assert.assertEquals
import org.junit.Test

class StallsTest {
    private var nowMs = 5_000L

    private fun stalls(firstMs: Int = 3_000, mostMs: Int = 40_000) = Stalls(firstMs, mostMs) { nowMs }

    /** One that begins now and lasts for so many [seconds]. */
    private fun Stalls.next(seconds: Int = 2, isForWant: Boolean = true): Int {
        val beganMs = nowMs
        val least = leastMs(beganMs, isForWant)
        nowMs += seconds * 1_000L
        // By then more lies ahead.
        assertEquals("it stays the same one", least, leastMs(beganMs, isForWant = false))
        return least
    }

    private fun plays(seconds: Int) {
        nowMs += seconds * 1_000L
    }

    @Test
    fun `after each stall there has to be more, and after five minutes without one it begins anew`() {
        val stalls = stalls()
        assertEquals(listOf(3_000, 6_000, 10_000, 15_000, 15_000), List(5) { stalls.next().also { plays(seconds = 299) } })
        plays(seconds = 1)
        assertEquals(listOf(3_000, 6_000), List(2) { stalls.next() })
        assertEquals("five minutes from its end", 10_000, stalls.next(seconds = 200))
        plays(seconds = 200)
        assertEquals(15_000, stalls.next())
    }

    @Test
    fun `what isn't for want of data doesn't count`() {
        val stalls = stalls()
        assertEquals(List(5) { 3_000 }, List(5) { stalls.next(isForWant = false) })
        assertEquals(listOf(3_000, 6_000), List(2) { stalls.next() })
    }

    @Test
    fun `it goes by what the app asks for, and never beyond what the loader brings`() {
        assertEquals(listOf(600, 1_200, 2_000, 3_000), stalls(firstMs = 600).run { List(4) { next() } })
        assertEquals(listOf(3_000, 6_000, 8_000, 8_000), stalls(mostMs = 8_000).run { List(4) { next() } })
        assertEquals(listOf(0, 0), stalls(firstMs = 0).run { List(2) { next() } })
    }
}
