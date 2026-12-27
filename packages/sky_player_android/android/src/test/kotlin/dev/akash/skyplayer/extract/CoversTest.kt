package dev.akash.skyplayer.extract

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CoversTest {
    private val covers = Covers().apply { expect(3) }

    /** After how many of these pictures, in milliseconds, it is clear that they are a film's. Null: never. */
    private fun filmAfter(timesMs: Iterable<Int>) =
        timesMs.indexOfFirst { covers.isFilm(3, it * 1000L) }.takeIf { it >= 0 }?.plus(1)

    @Test
    fun `a film is known by its fourth picture, at 25 a second and at one in two seconds`() {
        assertEquals(4, filmAfter(0..1000 step 40))
        covers.expect(3)
        assertEquals("it stays one", 1, filmAfter(listOf(0)))
        for ((what, times) in mapOf("slow" to (0..20_000 step 2000), "from the middle on" to (3_600_000..3_700_000 step 1000))) {
            val fresh = Covers().apply { expect(1) }
            assertEquals(what, 3, times.indexOfFirst { fresh.isFilm(1, it * 1000L) })
        }
    }

    @Test
    fun `a cover that is read again and again stays one, and so do the pictures to a book's chapters`() {
        assertEquals(null, filmAfter(List(50) { 0 }))
        assertEquals("two covers", null, filmAfter(List(50) { it % 2 * 40 }))
        assertEquals("three", null, filmAfter(List(50) { it % 3 * 40 }))
        assertEquals("a picture in five seconds", null, filmAfter(0..600_000 step 5000))
        assertEquals("a little less than one in two", null, filmAfter(0..600_000 step 2001))
    }

    @Test
    fun `it counts what it has been told to, each for itself`() {
        assertTrue(covers.expects(3))
        assertFalse(covers.expects(4))
        assertFalse((0..100).any { covers.isFilm(4, it * 1000L) })
        covers.expect(4)
        // The two covers of a record, front and back, in turns.
        assertFalse((0..100).any { covers.isFilm(3 + it % 2, 0) })
    }
}
