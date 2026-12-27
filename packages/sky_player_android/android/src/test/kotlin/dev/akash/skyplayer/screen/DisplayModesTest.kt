package dev.akash.skyplayer.screen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DisplayModesTest {
    /** Modes in one size, with the first letters of their rates for an id. */
    private fun modes(vararg rates: Float) = rates.map { DisplayMode(id = (it * 1000).toInt(), 3840, 2160, it) }

    /** The rate that is chosen for [film], on a display that is at [now] and has [rates] too. */
    private fun chosen(film: Double, now: Float, vararg rates: Float): Float? {
        val all = modes(now, *rates)
        return modeFor(film, all.first(), all)?.rate
    }

    private val film = 24_000 / 1001.0
    private val ntsc = 30_000 / 1001.0
    private val ntscFields = 60_000 / 1001.0

    @Test
    fun `a TV that has everything`() {
        val tv = floatArrayOf(23.976f, 24f, 25f, 29.97f, 30f, 50f, 59.94f)
        assertEquals(23.976f, chosen(film, 60f, *tv))
        assertEquals(24f, chosen(24.0, 60f, *tv))
        assertEquals(50f, chosen(25.0, 60f, *tv))
        assertEquals(59.94f, chosen(ntsc, 60f, *tv))
        assertEquals(60f, chosen(30.0, 60f, *tv))
        assertEquals(50f, chosen(50.0, 60f, *tv))
        assertEquals(59.94f, chosen(ntscFields, 60f, *tv))
        assertEquals(60f, chosen(60.0, 60f, *tv))
        // It is there already from the film before.
        assertEquals(23.976f, chosen(film, 23.976f, 24f, 50f, 60f))
    }

    @Test
    fun `where the exact one isn't there, one that is off by a thousandth will do`() {
        assertEquals(24f, chosen(film, 60f, 24f, 50f))
        assertEquals(23.976f, chosen(24.0, 60f, 23.976f, 50f))
        assertEquals(60f, chosen(ntsc, 60f, 50f))
        assertEquals(60f, chosen(ntscFields, 60f, 50f))
        assertEquals(30f, chosen(ntsc, 50f, 24f, 30f))
    }

    @Test
    fun `where nothing fits, nothing is chosen`() {
        assertNull(chosen(film, 60f))
        assertNull(chosen(24.0, 60f, 50f, 59.94f, 30f, 25f))
        assertNull(chosen(25.0, 60f, 24f, 59.94f))
        assertNull(chosen(50.0, 60f, 25f))
        assertNull(chosen(60.0, 50f, 30f))
    }

    @Test
    fun `the smoothest that every cable carries, and no change for its own sake`() {
        assertEquals(48f, chosen(24.0, 60f, 24f, 48f, 120f))
        assertEquals(24f, chosen(24.0, 60f, 24f, 120f))
        assertEquals(120f, chosen(24.0, 60f, 120f))
        assertEquals(120f, chosen(24.0, 120f, 24f, 60f))
        assertEquals(100f, chosen(25.0, 100f, 50f))
        assertEquals(25f, chosen(25.0, 25f, 50f))
        // Off by a thousandth is a reason: a picture would stand twice as long every half a minute.
        assertEquals(59.94f, chosen(ntsc, 60f, 59.94f))
    }

    @Test
    fun `rates as boxes tell them`() {
        assertEquals(23.976025f, chosen(film, 60.000004f, 23.976025f, 24.000002f, 50f, 59.940063f))
        assertEquals(24.000002f, chosen(24.0, 60.000004f, 23.976025f, 24.000002f, 50f, 59.940063f))
        assertEquals(23.98f, chosen(film, 60f, 23.98f, 24f))
        assertEquals(59.94006f, chosen(ntscFields, 60f, 59.94006f))
    }

    @Test
    fun `only modes of the same size count`() {
        val now = DisplayMode(1, 3840, 2160, 60f)
        val small = DisplayMode(2, 1920, 1080, 24f)
        assertNull(modeFor(24.0, now, listOf(now, small)))
        assertEquals(listOf(now), now.siblings(listOf(now, small)))
    }
}
