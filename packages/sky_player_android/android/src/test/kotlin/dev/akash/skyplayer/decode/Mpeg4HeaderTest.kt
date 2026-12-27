package dev.akash.skyplayer.decode

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class Mpeg4HeaderTest {
    /** Writes bits as the standard's tables list them (ISO/IEC 14496-2, 6.2.3). */
    private class Bits {
        private val bits = StringBuilder()
        fun put(value: Int, count: Int) = apply { bits.append(value.toString(2).padStart(count, '0')) }
        fun toBytes(): ByteArray {
            bits.append('0')
            while (bits.length % 8 != 0) bits.append('1')
            return bits.chunked(8).map { it.toInt(2).toByte() }.toByteArray()
        }
    }

    private fun header(
        profile: Int? = 0xF5,
        version: Int = 1,
        control: Boolean = true,
        lowDelay: Boolean = false,
        warp: Int = 0,
        quarter: Boolean = false,
        laced: Boolean = false,
        rate: Int = 25,
        isFixed: Boolean = true,
        shape: Int = 0,
    ): ByteArray {
        val before = profile?.let { byteArrayOf(0, 0, 1, 0xB0.toByte(), it.toByte()) } ?: byteArrayOf()
        val vol = Bits().put(0, 1).put(1, 8)
        vol.put(if (version != 1) 1 else 0, 1)
        if (version != 1) vol.put(version, 4).put(1, 3)
        vol.put(1, 4) // Square pixels.
        vol.put(if (control) 1 else 0, 1)
        if (control) vol.put(1, 2).put(if (lowDelay) 1 else 0, 1).put(0, 1)
        vol.put(shape, 2).put(1, 1).put(rate, 16).put(1, 1).put(if (isFixed) 1 else 0, 1)
        if (isFixed) vol.put(1, bitsFor(rate))
        vol.put(1, 1).put(640, 13).put(1, 1).put(352, 13).put(1, 1)
        vol.put(if (laced) 1 else 0, 1).put(1, 1)
        vol.put(warp, if (version == 1) 1 else 2)
        if (warp == 2) vol.put(640, 13).put(1, 1).put(352, 13).put(1, 1).put(0, 13).put(1, 1).put(0, 13).put(1, 1)
        if (warp != 0) vol.put(3, 6).put(3, 2).put(0, 1)
        vol.put(0, 1) // 8 bits.
        vol.put(0, 1) // H.263's way of quantising.
        if (version != 1) vol.put(if (quarter) 1 else 0, 1)
        return before + byteArrayOf(0, 0, 1, 0, 0, 0, 1, 0x20) + vol.put(1, 1).toBytes()
    }

    private fun bitsFor(rate: Int) = maxOf(1, 32 - Integer.numberOfLeadingZeros(rate - 1))

    @Test
    fun `a phone's own film is simple`() {
        assertTrue("by its profile", isSimpleMpeg4(header(profile = 3, control = false)))
        assertTrue("level 0", isSimpleMpeg4(header(profile = 8, control = false)))
        assertTrue("by its word that nothing comes out of order", isSimpleMpeg4(header(profile = null, lowDelay = true)))
        for (rate in listOf(1, 2, 24, 25, 30, 1000, 30000, 65535)) {
            assertTrue("at $rate", isSimpleMpeg4(header(profile = null, lowDelay = true, version = 2, rate = rate)))
            assertFalse("at $rate", isSimpleMpeg4(header(profile = null, lowDelay = true, version = 2, rate = rate, quarter = true)))
        }
    }

    @Test
    fun `what a device seldom knows isn't`() {
        assertFalse("B-frames", isSimpleMpeg4(header(lowDelay = false)))
        assertFalse("it doesn't say whether it has any", isSimpleMpeg4(header(control = false)))
        assertFalse("quarter pixel", isSimpleMpeg4(header(version = 2, lowDelay = true, quarter = true)))
        assertFalse("global motion", isSimpleMpeg4(header(version = 2, lowDelay = true, warp = 2)))
        assertFalse("a still sprite", isSimpleMpeg4(header(lowDelay = true, warp = 1)))
        assertFalse("interlaced", isSimpleMpeg4(header(lowDelay = true, laced = true)))
        assertFalse("not a rectangle", isSimpleMpeg4(header(lowDelay = true, shape = 1)))
    }

    /** Encoders write Simple into films that aren't. */
    @Test
    fun `a profile counts for less than what the header says`() {
        assertFalse(isSimpleMpeg4(header(profile = 3, version = 2, quarter = true)))
        assertFalse(isSimpleMpeg4(header(profile = 3, lowDelay = false)))
    }

    @Test
    fun `nothing is known of a header that isn't there or breaks off`() {
        assertFalse(isSimpleMpeg4(null))
        assertFalse(isSimpleMpeg4(byteArrayOf()))
        assertFalse(isSimpleMpeg4(ByteArray(40)))
        val whole = header(profile = null, version = 2, lowDelay = true)
        assertTrue(isSimpleMpeg4(whole))
        // Up to the last field that is looked at. What fills up the last byte may go.
        assertEquals(List(whole.size - 2) { false }, List(whole.size - 2) { isSimpleMpeg4(whole.copyOf(it)) })
    }
}
