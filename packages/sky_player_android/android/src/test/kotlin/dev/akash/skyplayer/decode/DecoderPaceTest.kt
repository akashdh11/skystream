package dev.akash.skyplayer.decode

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.ConcurrentHashMap

class DecoderPaceTest {
    /** As the app's own, which can't be asked for a null. */
    private val brokeOff: MutableSet<String> = ConcurrentHashMap.newKeySet()
    private val pace = DecoderPace(brokeOff).apply { newDecoder(CHIP) }

    private fun DecoderPace.asked(film: Float?, speed: Float = 1f, pixels: Long = 1920 * 1080) =
        rate(film, speed, pixels)

    @Test
    fun `it hurries from a jump to the first picture, and no longer`() {
        assertEquals(24f, pace.asked(24f))
        pace.setOut()
        assertEquals(240f, pace.asked(24f))
        pace.arrive()
        assertEquals(24f, pace.asked(24f))
    }

    @Test
    fun `where the film's rate isn't known it stays as it is, and one that was known counts on`() {
        pace.setOut()
        assertNull(pace.asked(null))
        assertEquals(240f, pace.asked(25f))
        assertEquals("Media3 may lose sight of it on the way", 240f, pace.asked(null))
        pace.arrive()
        assertEquals("or the decoder would hurry to the end of the film", 25f, pace.asked(null))
        pace.newDecoder(CHIP)
        assertNull("a new one has been told nothing", pace.asked(null))
    }

    @Test
    fun `a film at another speed keeps the rate of that`() {
        pace.setOut()
        assertEquals(48f, pace.asked(48f, speed = 2f))
        assertEquals(12f, pace.asked(12f, speed = 0.5f))
    }

    @Test
    fun `it doesn't hurry above full HD, nor for a film that is faster by itself`() {
        pace.setOut()
        assertEquals(240f, pace.asked(24f, pixels = 1920 * 1088))
        assertEquals(24f, pace.asked(24f, pixels = 2560 * 1440))
        assertEquals(24f, pace.asked(24f, pixels = 3840 * 2160))
        assertEquals(300f, pace.asked(300f))
    }

    @Test
    fun `a decoder that may not hurry never does`() {
        pace.newDecoder(null)
        pace.setOut()
        assertEquals(24f, pace.asked(24f))
        assertFalse(pace.brokeOff())
    }

    @Test
    fun `one that has broken off in a hurry isn't asked again, in no film`() {
        pace.setOut()
        pace.asked(24f)
        assertTrue(pace.brokeOff())
        assertEquals(24f, pace.asked(24f))
        assertFalse("then it was something else", pace.brokeOff())
        val next = DecoderPace(brokeOff)
        next.setOut()
        next.newDecoder(CHIP)
        assertEquals(24f, next.asked(24f))
        next.newDecoder("c2.other.hevc.decoder")
        assertEquals("another one may", 240f, next.asked(24f))
    }

    @Test
    fun `one that breaks off while the film plays has another reason`() {
        assertFalse(pace.brokeOff())
        pace.setOut()
        pace.asked(24f)
        pace.arrive()
        pace.asked(24f)
        assertFalse(pace.brokeOff())
        assertEquals(emptySet<String>(), brokeOff)
    }

    private companion object {
        const val CHIP = "c2.chip.avc.decoder"
    }
}
