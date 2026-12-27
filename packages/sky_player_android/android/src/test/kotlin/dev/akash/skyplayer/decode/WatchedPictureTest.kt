package dev.akash.skyplayer.decode

import androidx.media3.common.C
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WatchedPictureTest {
    private val next = NextPicture()

    /** A look at [due], with pictures read up to [read], in seconds. */
    private fun isMissing(due: Double, read: Double, given: Int, hasMore: Boolean = true) =
        next.isMissing(PictureLook(us(read), us(due), hasMore), given)

    private fun us(seconds: Double) = (seconds * C.MICROS_PER_SECOND).toLong()

    @Test
    fun `a decoder that takes everything and gives nothing back misses a picture once that is due`() {
        assertFalse(isMissing(due = 10.0, read = 10.5, given = 250))
        assertFalse(isMissing(due = 10.4, read = 11.0, given = 250))
        assertTrue(isMissing(due = 10.5, read = 11.1, given = 250, hasMore = false))
        assertTrue(isMissing(due = 11.5, read = 12.0, given = 250))
        assertFalse("it goes on", isMissing(due = 12.5, read = 13.0, given = 251))
        assertFalse(isMissing(due = 12.9, read = 13.4, given = 251))
    }

    @Test
    fun `so does one that takes nothing any more`() {
        assertFalse(isMissing(due = 10.0, read = 10.5, given = 250))
        assertTrue(isMissing(due = 11.0, read = 10.5, given = 250))
    }

    @Test
    fun `so does one that has shown all it had before anybody looked`() {
        assertFalse(isMissing(due = 10.0, read = 10.25, given = 250))
        assertTrue(isMissing(due = 11.0, read = 10.5, given = 256))
        assertTrue(isMissing(due = 12.0, read = 10.5, given = 256))
        assertFalse("nothing is there for it", isMissing(due = 13.0, read = 10.5, given = 256, hasMore = false))
        assertFalse("it goes on", isMissing(due = 14.0, read = 14.25, given = 280))
    }

    @Test
    fun `in a film of stills none is missing before its time`() {
        assertFalse("the second hasn't come", isMissing(due = 0.5, read = 0.0, given = 1, hasMore = false))
        assertFalse(isMissing(due = 1.5, read = 60.0, given = 1))
        assertFalse(isMissing(due = 59.5, read = 600.0, given = 1))
        assertFalse(isMissing(due = 60.5, read = 660.0, given = 2))
        assertFalse(isMissing(due = 119.5, read = 660.0, given = 2))
        assertTrue(isMissing(due = 660.5, read = 1_200.0, given = 2))
    }

    @Test
    fun `one that is shown between the look and the count isn't missed after that`() {
        assertFalse(isMissing(due = 59.94, read = 60.0, given = 2))
        assertFalse(isMissing(due = 75.0, read = 120.0, given = 2))
        assertFalse("at a speed of 3", isMissing(due = 119.85, read = 120.0, given = 3))
        assertFalse(isMissing(due = 140.0, read = 180.0, given = 3))
    }

    @Test
    fun `a cover stands for as long as its song lasts`() {
        assertFalse(isMissing(due = 0.0, read = 0.0, given = 0))
        for (due in 1..200) assertFalse(isMissing(due.toDouble(), read = 0.0, given = 1, hasMore = false))
    }

    @Test
    fun `the last picture is missing only if it was never shown`() {
        val end = PictureLook(C.TIME_END_OF_SOURCE, us(100.0), hasMore = true)
        isMissing(due = 98.0, read = 98.5, given = 2_450)
        assertFalse("the picture is shorter than the sound", next.isMissing(end, 2_500))
        isMissing(due = 98.0, read = 98.5, given = 2_450)
        assertTrue(next.isMissing(end, 2_450))
        next.forget()
        assertFalse("it has none left", next.isMissing(end, 2_450))
    }

    @Test
    fun `what a decoder had before a seek is missed by nobody`() {
        isMissing(due = 10.0, read = 10.5, given = 250)
        next.forget()
        assertFalse(isMissing(due = 500.0, read = 500.0, given = 250))
        assertFalse(isMissing(due = 500.0, read = 500.5, given = 250))
        assertEquals(true, isMissing(due = 500.5, read = 501.0, given = 250))
    }
}
