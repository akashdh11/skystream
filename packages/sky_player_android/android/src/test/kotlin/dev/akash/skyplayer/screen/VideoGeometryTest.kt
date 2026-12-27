package dev.akash.skyplayer.screen

import dev.akash.skyplayer.pigeon.VideoFitMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage.CROP
import dev.akash.skyplayer.pigeon.VideoFitMessage.FIT
import dev.akash.skyplayer.pigeon.VideoFitMessage.ORIGINAL
import dev.akash.skyplayer.pigeon.VideoFitMessage.STRETCH
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VideoGeometryTest {
    @Test
    fun `square pixels are shown as they are`() {
        assertEquals(PictureSize(1920, 1080), pictureSize(1920, 1080, 1f))
        // A film held upright. Media3 has turned it already.
        assertEquals(PictureSize(1080, 1920), pictureSize(1080, 1920, 1f))
    }

    @Test
    fun `other pixels make it wider or narrower`() {
        assertEquals(PictureSize(1024, 576), pictureSize(720, 576, 64f / 45))
        assertEquals(PictureSize(640, 480), pictureSize(720, 480, 8f / 9))
        assertEquals(PictureSize(1, 100), pictureSize(1, 100, 0.01f))
    }

    @Test
    fun `without a picture there is no size`() {
        assertNull(pictureSize(0, 0, 1f))
        assertNull(pictureSize(1920, 0, 1f))
        assertNull(pictureSize(-1, -1, 1f))
    }

    @Test
    fun `a shape that can't be is taken for a square`() {
        assertEquals(PictureSize(1920, 1080), pictureSize(1920, 1080, 0f))
        assertEquals(PictureSize(1920, 1080), pictureSize(1920, 1080, Float.NaN))
        assertEquals(PictureSize(1920, 1080), pictureSize(1920, 1080, -1f))
        for (absurd in listOf(1e9f, Float.MAX_VALUE, Float.POSITIVE_INFINITY, 1e-9f, Float.MIN_VALUE)) {
            assertEquals("$absurd", PictureSize(1920, 1080), pictureSize(1920, 1080, absurd))
        }
    }

    @Test
    fun `whatever a film's header says, the picture is laid out`() {
        val sizes = listOf(1 to Int.MAX_VALUE, Int.MAX_VALUE to 1, 65_535 to 1, 1 to 65_535, Int.MAX_VALUE to Int.MAX_VALUE)
        for ((width, height) in sizes) for (pixel in listOf(0.1f, 1f, 10f, 1e9f)) for (fit in VideoFitMessage.entries) {
            val framing = Framing(pictureSize(width, height, pixel)!!.ratio, fit, scale = 1e9, panX = -1e9, panY = 1e9)
            for ((x, y) in listOf(placementOf(7680, 4320, framing), placementOf(4320, 7680, framing)).map { it.x to it.y }) {
                assertTrue("$width x $height x $pixel $fit: $x $y", x.length in 1..10_000_000 && y.length in 1..10_000_000)
            }
        }
    }

    @Test
    fun `its ratio is width by height`() = assertEquals(16f / 9, PictureSize(1920, 1080).ratio, 0.0001f)

    /** Where it begins and how long it is, sideways and down. */
    private fun assertLies(area: Pair<Int, Int>, framing: Framing, x: Pair<Int, Int>, y: Pair<Int, Int>) {
        val placement = placementOf(area.first, area.second, framing)
        assertEquals("$framing in $area", x to y, placement.run { (this.x.start to this.x.length) to (this.y.start to this.y.length) })
    }

    @Test
    fun `each fit in each area`() {
        val tv = 1920 to 1080
        val phone = 1080 to 2400
        val wide = Framing(ratio = 2.5f)
        val old = Framing(ratio = 4f / 3)
        val upright = Framing(ratio = 9f / 16)
        assertLies(tv, Framing(ratio = 16f / 9), 0 to 1920, 0 to 1080)
        assertLies(tv, wide, 0 to 1920, 156 to 768)
        assertLies(tv, wide.copy(fit = CROP), -390 to 2700, 0 to 1080)
        assertLies(tv, wide.copy(fit = STRETCH), 0 to 1920, 0 to 1080)
        assertLies(tv, old, 240 to 1440, 0 to 1080)
        assertLies(tv, old.copy(fit = CROP), 0 to 1920, -180 to 1440)
        assertLies(phone, wide, 0 to 1080, 984 to 432)
        // A film that was held upright, on a TV and on a phone.
        assertLies(tv, upright, 656 to 607, 0 to 1080)
        assertLies(phone, upright, 0 to 1080, 240 to 1920)
        assertLies(phone, upright.copy(fit = CROP), -135 to 1350, 0 to 2400)
        assertLies(phone, upright.copy(fit = STRETCH), 0 to 1080, 0 to 2400)
        // The capabilities leave it out.
        assertLies(tv, wide.copy(fit = ORIGINAL), 0 to 1920, 156 to 768)
    }

    @Test
    fun `no hair of black stays where the shapes are nearly the same`() {
        assertLies(1920 to 1080, Framing(ratio = 1.79f), 0 to 1920, 0 to 1080)
        assertLies(1919 to 1080, Framing(ratio = 16f / 9), 0 to 1919, 0 to 1080)
        // However it is rounded, a picture that is to fill the area does.
        for (width in 300..340) for (height in 200..230) for (ratio in listOf(0.5f, 1.33f, 1.78f, 2.39f)) {
            val lies = placementOf(width, height, Framing(ratio, CROP))
            assertTrue("$ratio in $width x $height: $lies", lies.x.covers(width) && lies.y.covers(height))
        }
    }

    private fun Along.covers(area: Int) = start <= 0 && start + length >= area

    @Test
    fun `it is scaled around its middle, and then moved by parts of the area`() {
        val tv = 1920 to 1080
        val film = Framing(ratio = 16f / 9)
        assertLies(tv, film.copy(scale = 2.0), -960 to 3840, -540 to 2160)
        assertLies(tv, film.copy(scale = 0.5), 480 to 960, 270 to 540)
        assertLies(tv, film.copy(panX = 0.25), 480 to 1920, 0 to 1080)
        assertLies(tv, film.copy(scale = 2.0, panX = 0.25, panY = -0.5), -480 to 3840, -1080 to 2160)
        // Of the area, not of the picture.
        assertLies(tv, Framing(ratio = 2.5f, panY = 0.5), 0 to 1920, 696 to 768)
    }

    @Test
    fun `it can't be moved out of sight`() {
        val film = Framing(ratio = 16f / 9)
        assertLies(1920 to 1080, film.copy(panX = 3.0, panY = -3.0), 1440 to 1920, -810 to 1080)
        // Large as it is, its corners can still be looked at.
        assertLies(1920 to 1080, film.copy(scale = 3.0, panX = 1.0, panY = 1.0), 0 to 5760, 0 to 3240)
        assertLies(1920 to 1080, film.copy(scale = 3.0, panX = 9.0), 1440 to 5760, -1080 to 3240)
    }

    @Test
    fun `numbers that make no sense change nothing`() {
        val film = Framing(ratio = 16f / 9)
        for (scale in listOf(0.0, -1.0, Double.NaN, Double.POSITIVE_INFINITY)) {
            assertLies(1920 to 1080, film.copy(scale = scale, panX = Double.NaN), 0 to 1920, 0 to 1080)
        }
        assertLies(1920 to 1080, film.copy(scale = 1e9), -8640 to 19200, -4860 to 10800)
        assertLies(1920 to 1080, film.copy(scale = 1e-9), 864 to 192, 486 to 108)
    }

    @Test
    fun `without a picture or an area nothing is asked for that a view can't do`() {
        assertLies(1920 to 1080, Framing(), 0 to 1920, 0 to 1080)
        for (area in listOf(0 to 0, 0 to 1080, 1920 to 0)) for (fit in VideoFitMessage.entries) {
            val placement = placementOf(area.first, area.second, Framing(1.5f, fit, scale = 2.0, panX = 0.1))
            for (along in listOf(placement.x, placement.y)) {
                assertTrue("$area, $fit: $along", along.scale.isFinite() && along.scale > 0 && along.move.isFinite())
            }
        }
    }

    @Test
    fun `its edges lie on whole pixels`() {
        for (scale in listOf(1.0, 0.777, 1.234, 2.01)) for (pan in listOf(0.0, 0.1234, -0.0777)) {
            val x = placementOf(1919, 1079, Framing(1.5f, FIT, scale, panX = pan)).x
            val frame = 1618
            val middle = (1919 - frame) / 2 + frame / 2f + x.move
            assertEquals("$scale, $pan", x.start.toFloat(), middle - frame * x.scale / 2, 0.01f)
        }
    }
}
