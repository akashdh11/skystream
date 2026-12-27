package dev.akash.skyplayer.decode

import org.junit.Assert.assertEquals
import org.junit.Test

class PictureSizesTest {
    private val sizes = PictureSizes()

    private fun of(decoder: Pair<Int, Int>, stream: Pair<Int, Int>) =
        sizes.of(PixelSize(decoder.first, decoder.second), PixelSize(stream.first, stream.second)).run { width to height }

    @Test
    fun `a decoder that says each new size is believed, also where the playlist rounds`() {
        assertEquals(1920 to 800, of(1920 to 800, 1920 to 1080))
        assertEquals(1280 to 534, of(1280 to 534, 1280 to 720))
        assertEquals(1280 to 534, of(1280 to 534, 1280 to 720))
        assertEquals(1920 to 800, of(1920 to 800, 1920 to 1080))
    }

    @Test
    fun `where it keeps a new size quiet, the stream's counts, and what was cut off stays so`() {
        assertEquals(1280 to 720, of(1280 to 720, 1280 to 720))
        assertEquals(1920 to 1080, of(1280 to 720, 1920 to 1080))
        // Media3 asks again after a seek.
        assertEquals(1920 to 1080, of(1280 to 720, 1920 to 1080))
        assertEquals(854 to 480, of(1280 to 720, 854 to 480))
        assertEquals(1280 to 720, of(1280 to 720, 1280 to 720))
        sizes.newDecoder()
        assertEquals(1280 to 540, of(1280 to 540, 1280 to 720))
        assertEquals(1920 to 810, of(1280 to 540, 1920 to 1080))
    }

    @Test
    fun `one that says it a picture early is right`() {
        of(1280 to 720, 1280 to 720)
        assertEquals(1920 to 1080, of(1920 to 1080, 1280 to 720))
        assertEquals(1920 to 1080, of(1920 to 1080, 1920 to 1080))
        assertEquals(1920 to 1080, of(1920 to 1080, 1920 to 1080))
    }

    @Test
    fun `without a size in the stream there is only the decoder's`() {
        assertEquals(640 to 360, of(640 to 360, -1 to -1))
        assertEquals(640 to 360, of(640 to 360, 1280 to 720))
        assertEquals(640 to 360, of(640 to 360, -1 to -1))
    }

    @Test
    fun `a new decoder begins anew`() {
        of(1280 to 720, 1280 to 720)
        sizes.newDecoder()
        // The same size as the last one's, for another stream.
        assertEquals(1280 to 720, of(1280 to 720, 1920 to 1080))
    }
}
