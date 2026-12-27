package dev.akash.skyplayer.decode

import androidx.media3.common.C
import org.junit.Assert.assertEquals
import org.junit.Test

class LongWayTest {
    private val way = LongWay()

    /** The numbers of the pictures, [gapMs] apart from 0 on and a decoder's 10 ms after one another, that look ahead. */
    private fun looks(
        placeMs: Long,
        endMs: Long? = 3_600_000,
        isLive: Boolean = false,
        gapMs: Long = 40,
        pictures: Int = 100,
    ) = (0 until pictures).filter {
        way.isWorthALook(
            it * gapMs * 1_000, placeMs * 1_000, endMs?.times(1_000) ?: C.TIME_UNSET, isLive, nowMs = 5_000 + it * 10L,
        )
    }

    @Test
    fun `it looks at once, then four times a second, until the place is near`() {
        assertEquals(listOf(1, 26, 51, 76), looks(placeMs = 8_000))
        way.setOut()
        assertEquals("half a second is no way", listOf(1, 26), looks(placeMs = 2_000))
        way.setOut()
        assertEquals(emptyList<Int>(), looks(placeMs = 500))
    }

    @Test
    fun `each jump looks at once`() {
        looks(placeMs = 8_000, pictures = 3)
        assertEquals("the last look was just now", emptyList<Int>(), looks(placeMs = 8_000, pictures = 3))
        way.setOut()
        assertEquals(listOf(1), looks(placeMs = 8_000, pictures = 3))
    }

    @Test
    fun `where neighbours are marked as key frames, no mark is believed until the next jump`() {
        listOf(true, false, false, true, false).forEach(way::given)
        assertEquals(listOf(1), looks(placeMs = 8_000, pictures = 3))
        way.setOut()
        listOf(true, true, false, false).forEach(way::given)
        assertEquals(emptyList<Int>(), looks(placeMs = 8_000))
        way.setOut()
        assertEquals(listOf(1), looks(placeMs = 8_000, pictures = 3))
    }

    @Test
    fun `nothing is left out in a film's last minutes, nor without knowing where it ends, nor among stills`() {
        assertEquals(emptyList<Int>(), looks(placeMs = 8_000, endMs = 368_000))
        way.setOut()
        assertEquals(emptyList<Int>(), looks(placeMs = 8_000, endMs = null))
        way.setOut()
        assertEquals(emptyList<Int>(), looks(placeMs = 60_000, gapMs = 1_000, pictures = 50))
        way.setOut()
        assertEquals("a live channel has no last picture", listOf(1), looks(8_000, null, isLive = true, pictures = 9))
    }
}
