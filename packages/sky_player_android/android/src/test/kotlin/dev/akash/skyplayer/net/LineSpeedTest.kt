package dev.akash.skyplayer.net

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LineSpeedTest {
    private var nowMs = 70_123L
    private val line = LineSpeed { nowMs }.apply { loads(true) }.apply { asks(this@LineSpeedTest) }

    /** So many [seconds], in each of which so many [bytes] come in ten pieces. */
    private fun comes(seconds: Int, bytes: Int) = repeat(seconds * 10) {
        line.came(bytes / 10)
        nowMs += 100
    }

    @Test
    fun `it is the mean of the last five seconds`() {
        comes(seconds = 20, bytes = 1_000_000)
        assertEquals(1_000_000.0, line.bytesPerSecond!!.toDouble(), 1_000.0)
        comes(seconds = 2, bytes = 0)
        assertEquals("a sixth of a second less or more", 600_000.0, line.bytesPerSecond!!.toDouble(), 70_000.0)
        comes(seconds = 3, bytes = 0)
        assertEquals("nothing comes any more", 0L, line.bytesPerSecond)
        comes(seconds = 10, bytes = 250_000)
        assertEquals(250_000.0, line.bytesPerSecond!!.toDouble(), 1_000.0)
    }

    @Test
    fun `at the beginning it is the mean of what there is, and nothing in the first second`() {
        line.came(500_000)
        nowMs += 999
        assertNull(line.bytesPerSecond)
        nowMs += 1
        assertEquals(500_000L, line.bytesPerSecond)
        nowMs += 1_000
        assertEquals(250_000L, line.bytesPerSecond)
    }

    @Test
    fun `a server that sends nothing for an hour has no speed, and nothing of that is left later`() {
        comes(seconds = 5, bytes = 1_000_000)
        nowMs += 3_600_000
        assertEquals(0L, line.bytesPerSecond)
        comes(seconds = 5, bytes = 80_000)
        assertEquals(80_000.0, line.bytesPerSecond!!.toDouble(), 1_000.0)
    }

    @Test
    fun `while the film rests the last figure stands, and short loads count together`() {
        comes(seconds = 5, bytes = 1_000_000)
        line.loads(false)
        nowMs += 600_000
        assertEquals(1_000_000.0, line.bytesPerSecond!!.toDouble(), 1_000.0)
        repeat(25) {
            line.loads(true)
            line.came(100_000)
            nowMs += 200
            line.loads(false)
            nowMs += 9_800
        }
        assertEquals(500_000.0, line.bytesPerSecond!!.toDouble(), 30_000.0)
    }

    @Test
    fun `a server is silent when nothing has come for three seconds, and only while it is asked`() {
        nowMs += 2_999
        assertFalse(line.isSilent)
        nowMs += 1
        assertTrue("it hasn't answered at all", line.isSilent)
        line.came(1)
        assertFalse(line.isSilent)
        nowMs += 3_000
        assertTrue(line.isSilent)
        line.asksAgain(this)
        line.asks(this)
        assertTrue("another connection brings nothing by itself", line.isSilent)
        line.came(1)
        line.hasEnough(this)
        nowMs += 60_000
        assertFalse("nobody asks", line.isSilent)
        line.asks(this)
        assertFalse("each request has its time", line.isSilent)
        nowMs += 3_000
        assertTrue(line.isSilent)
        line.loads(false)
        assertFalse("the film has enough", line.isSilent)
    }

    @Test
    fun `what the disk has takes no time, and a connection that is waited for does`() {
        comes(seconds = 5, bytes = 1_000_000)
        line.hasEnough(this)
        nowMs += 60_000
        assertEquals("from the disk", 1_000_000.0, line.bytesPerSecond!!.toDouble(), 1_000.0)
        line.asks(this)
        nowMs += 6_000
        assertEquals(0L, line.bytesPerSecond)
    }

    @Test
    fun `where all comes from the disk nobody knows, nor from what came before anybody played it`() {
        val line = LineSpeed { nowMs }
        line.asks(this)
        line.came(5_000_000)
        line.hasEnough(this)
        nowMs += 5_000
        line.loads(true)
        nowMs += 5_000
        assertNull(line.bytesPerSecond)
        line.asks(this)
        nowMs += 1_000
        assertEquals(0L, line.bytesPerSecond)
    }

    @Test
    fun `a connection that has failed is waited for, until another load has all or nothing loads any more`() {
        comes(seconds = 5, bytes = 1_000_000)
        line.asksAgain(this)
        nowMs += 2_000
        assertEquals(600_000.0, line.bytesPerSecond!!.toDouble(), 70_000.0)
        line.hasEnough(this)
        nowMs += 60_000
        assertEquals("nobody wants it any more", 600_000.0, line.bytesPerSecond!!.toDouble(), 70_000.0)

        line.asks(this)
        line.asksAgain(this)
        line.loads(false)
        line.loads(true)
        nowMs += 60_000
        assertEquals("it was given up between two tries", 600_000.0, line.bytesPerSecond!!.toDouble(), 70_000.0)
    }

    @Test
    fun `what a player had asked for goes with it`() {
        comes(seconds = 5, bytes = 1_000_000)
        line.leave()
        line.loads(true)
        nowMs += 60_000
        assertEquals("the next one reads the disk", 1_000_000.0, line.bytesPerSecond!!.toDouble(), 1_000.0)
    }
}
