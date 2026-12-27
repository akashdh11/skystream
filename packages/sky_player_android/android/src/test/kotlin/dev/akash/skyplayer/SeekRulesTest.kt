package dev.akash.skyplayer

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SeekRulesTest {
    @Test
    fun `a film can be sought to any place in it, and to its end`() {
        for (target in listOf(0L, 5_000L, 59_999L, 60_000L, 90_000L)) {
            assertTrue("to $target", isForMedia3(target, positionMs = 10_000, lengthMs = 60_000, canSeek = true))
        }
        assertTrue("from the end", isForMedia3(5_000, positionMs = 60_000, lengthMs = 60_000, canSeek = true))
        assertTrue("on from the end", isForMedia3(70_000, positionMs = 60_000, lengthMs = 60_000, canSeek = true))
    }

    @Test
    fun `without a length any place will do`() =
        assertTrue(isForMedia3(90_000, positionMs = 10_000, lengthMs = null, canSeek = true))

    @Test
    fun `what can't be sought stays where it is`() {
        assertFalse(isForMedia3(20_000, positionMs = 10_000, lengthMs = null, canSeek = false))
        assertFalse(isForMedia3(5_000, positionMs = 10_000, lengthMs = 60_000, canSeek = false))
    }

    @Test
    fun `before anything is known of a source, a seek says where it starts`() =
        assertTrue(isForMedia3(20_000, positionMs = 0, lengthMs = null, canSeek = null))

    @Test
    fun `a film that runs on past its length isn't thrown back to it by a skip forward`() {
        fun fromBehindTheLength(target: Long) = isForMedia3(target, positionMs = 2_500, lengthMs = 2_000, canSeek = true)
        assertFalse(fromBehindTheLength(12_500))
        assertFalse(fromBehindTheLength(2_600))
        // Nor by one back that would land on the length, or behind it.
        assertFalse(fromBehindTheLength(2_200))
        assertFalse(fromBehindTheLength(2_000))
        assertTrue(fromBehindTheLength(1_999))
        assertTrue(fromBehindTheLength(0))
    }

    private fun again(
        startMs: Long? = 40_000,
        positionMs: Long = 2_000,
        isLocal: Boolean = true,
    ) = startsAgain(startMs, positionMs, isLocal)

    @Test
    fun `a start that was cut at a length known too early is sought once more`() = assertTrue(again())

    @Test
    fun `a start that landed isn't`() {
        assertFalse(again(positionMs = 40_000))
        // As exact as a frame allows.
        assertFalse(again(positionMs = 39_960))
        assertFalse(again(positionMs = 40_040))
    }

    @Test
    fun `nor is one without a place, or one online`() {
        assertFalse(again(startMs = null))
        assertFalse(again(isLocal = false))
    }
}
