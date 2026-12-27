package dev.akash.skyplayer.buffer

import org.junit.Assert.assertEquals
import org.junit.Test

/** Times are in seconds here, and bytes in small numbers: the class doesn't care. */
class BytesByTimeTest {
    private val bytes = BytesByTime(grain = 10)

    @Test
    fun `it knows how much was loaded after a time, however the bitrate changed`() {
        bytes.reached(0, 0)
        // Ten quiet seconds, then ten loud ones.
        for (s in 1L..10) bytes.reached(s, s * 10)
        for (s in 11L..20) bytes.reached(s, 100 + (s - 10) * 100)
        assertEquals(1100, bytes.after(0, 1100))
        assertEquals(1050, bytes.after(5, 1100))
        assertEquals(1000, bytes.after(10, 1100))
        assertEquals(500, bytes.after(15, 1100))
        assertEquals(0, bytes.after(20, 1100))
    }

    @Test
    fun `between two times it was the bytes in proportion`() {
        bytes.reached(0, 0)
        bytes.reached(1_000_000, 500)
        assertEquals(250, bytes.after(500_000, 500))
        // Outside of what it knows nothing is made up.
        assertEquals(500, bytes.after(-5, 500))
        assertEquals(0, bytes.after(9_000_000, 500))
    }

    @Test
    fun `what came since the end was looked at lies after it`() {
        bytes.reached(0, 0)
        bytes.reached(10, 100)
        assertEquals(50 + 400, bytes.after(5, 500))
    }

    @Test
    fun `sound that came before its picture doesn't hide the picture`() {
        bytes.reached(10, 1000)
        // A segment with all its sound first: the buffer reaches the end at once, and then the
        // picture comes.
        bytes.reached(20, 1008)
        for (loaded in 1100L..2000 step 100) bytes.reached(20, loaded)
        bytes.reached(21, 2100)
        assertEquals(100, bytes.after(20, 2100))
        assertEquals(600, bytes.after(15, 2100))
        assertEquals(1100, bytes.after(10, 2100))
    }

    @Test
    fun `after a seek that empties the buffer it's right again with the first bytes`() {
        // Ahead of all that was held, behind it, and to a place in it that isn't held any more.
        for (place in listOf(5_000L, 20L, 1_010L)) {
            val bytes = BytesByTime(grain = 10)
            for (s in 1_000L..1_030) bytes.reached(s, (s - 1_000) * 10)
            bytes.reached(place + 1, 310)
            assertEquals("$place", 0, bytes.after(place + 1, 310))
            bytes.reached(place + 11, 410)
            assertEquals("$place", 100, bytes.after(place + 1, 410))
            assertEquals("$place", 50, bytes.after(place + 6, 410))
        }
    }

    @Test
    fun `segments given up for a better quality are gone`() {
        bytes.reached(0, 0)
        for (s in 1L..60) bytes.reached(s, s * 10)
        // All after 30 s was thrown away, and comes again at five times the bitrate.
        bytes.reached(30, 600)
        assertEquals(0, bytes.after(30, 600))
        assertEquals(100, bytes.after(20, 600))
        bytes.reached(40, 1_100)
        assertEquals(500, bytes.after(30, 1_100))
        assertEquals(600, bytes.after(20, 1_100))
    }

    @Test
    fun `it takes two hours of film without losing its place`() {
        var most = 0L
        for (s in 0L..7_200) {
            bytes.reached(s, s * 25)
            val played = s - 60
            if (played < 30) continue
            most = maxOf(most, Math.abs(bytes.after(played, s * 25) - 60 * 25))
            assertEquals(90L * 25, bytes.after(played - 30, s * 25))
        }
        assertEquals(0, most)
    }

    @Test
    fun `what doesn't fit makes it coarser and never wrong`() {
        for (s in 0L..100_000) bytes.reached(s, s * 25)
        for (s in 0L..100_000 step 997) {
            assertEquals("$s", (100_000 - s) * 25.0, bytes.after(s, 100_000L * 25) * 1.0, 1.0)
        }
    }
}
