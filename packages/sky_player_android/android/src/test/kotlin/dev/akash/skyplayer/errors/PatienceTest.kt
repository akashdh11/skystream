package dev.akash.skyplayer.errors

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** How long the player helps itself, whatever takes turns. */
class PatienceTest {
    private var nowMs = 1_000L
    private val patience = Patience(limitMs = 60_000) { nowMs }

    /** There is a picture for [ms], and then an error. */
    private fun shows(ms: Long) {
        patience.pictures(true)
        nowMs += ms
        patience.pictures(true)
        patience.error()
        patience.pictures(false)
    }

    @Test
    fun `errors between which a picture only flashes up are one row, and that ends`() {
        shows(ms = 3_600_000)
        assertEquals(1, patience.errors)
        repeat(30) {
            nowMs += 500
            assertFalse(patience.isOver)
            shows(ms = 1_400)
        }
        assertEquals(31, patience.errors)
        assertEquals(57_000L, patience.lastsMs)
        nowMs += 3_000
        assertTrue(patience.isOver)
    }

    @Test
    fun `a picture that is there for a while ends the row`() {
        repeat(50) {
            shows(ms = 5_000)
            nowMs += 20_000
            assertEquals(1, patience.errors)
            assertFalse(patience.isOver)
        }
        patience.pictures(true)
        nowMs += 5_000
        // It goes for another reason than an error.
        patience.pictures(false)
        assertEquals(0 to 0L, patience.errors to patience.lastsMs)
    }

    @Test
    fun `nobody's time counts`() {
        patience.error()
        nowMs += 3_600_000
        patience.begin()
        assertFalse(patience.isOver)
        patience.error()
        nowMs += 59_999
        assertFalse(patience.isOver)
        nowMs++
        assertTrue(patience.isOver)
    }
}
