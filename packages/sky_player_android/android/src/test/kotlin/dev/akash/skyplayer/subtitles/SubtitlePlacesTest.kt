package dev.akash.skyplayer.subtitles

import org.junit.Assert.assertEquals
import org.junit.Test

class SubtitlePlacesTest {
    @Test
    fun `text is as large as in CloudStream, unless the window is smaller than any phone`() {
        // Width and height in logical pixels, and what 25 sp come to there.
        val screens = mapOf(
            "a phone upright" to Triple(411f, 914f, 25f),
            "a phone lying" to Triple(914f, 411f, 25f),
            "a small old phone" to Triple(320f, 533f, 25f),
            "a tablet" to Triple(1280f, 800f, 25f),
            "a television, in HD and in 4K" to Triple(960f, 540f, 25f),
            "the film above a page on a phone" to Triple(411f, 231f, 18f),
            "picture-in-picture on a phone" to Triple(240f, 135f, 10.5f),
        )
        for ((where, screen) in screens) {
            val (width, height, size) = screen
            assertEquals(where, size, 25f * smallWindowScale(width, height), 0.1f)
        }
    }

    @Test
    fun `the picture's place is where all of it can be seen`() {
        assertEquals(Box(0f, 0f, 1920f, 1080f), pictureBox(1920f, 1080f, 0f))
        assertEquals(Box(0f, 0f, 1920f, 1080f), pictureBox(1920f, 1080f, 16f / 9))
        assertEquals(Box(240f, 0f, 1920f, 1080f), pictureBox(2400f, 1080f, 16f / 9))
        assertEquals(Box(0f, 896.25f, 1080f, 607.5f), pictureBox(1080f, 2400f, 16f / 9))
    }

    @Test
    fun `a disc's plane lies around the film, and no wider than the window`() {
        val wide = Box(0f, 140f, 1920f, 800f)
        assertEquals(Box(0f, 0f, 1920f, 1080f), planeAround(wide, 16f / 9, 1920f))
        val narrow = Box(240f, 0f, 1440f, 1080f)
        assertEquals(Box(0f, 0f, 1920f, 1080f), planeAround(narrow, 16f / 9, 1920f))
        assertEquals(Box(0f, 601.25f, 1080f, 607.5f), planeAround(Box(0f, 500f, 1080f, 810f), 16f / 9, 1080f))
    }

    @Test
    fun `the larger of the gaps below the text counts, and leaves room for it`() {
        assertEquals(80, gapPx(1000, 0.08, 0.0))
        assertEquals(250, gapPx(1000, 0.08, 0.25))
        assertEquals(300, gapPx(1000, 0.3, 0.25))
        assertEquals(800, gapPx(1000, 0.9, 0.9))
        assertEquals(0, gapPx(1000, -0.5, 0.0))
        assertEquals(0, gapPx(1000, Double.NaN, 0.0))
    }

    @Test
    fun `a picture goes into the room beside what covers a side`() {
        fun assertPlaced(left: Float, top: Float, width: Float, height: Float, now: Box) {
            assertEquals("$now", left, now.left, 0.1f)
            assertEquals("$now", top, now.top, 0.1f)
            assertEquals("$now", width, now.width, 0.1f)
            assertEquals("$now", height, now.height, 0.1f)
        }
        // A window of 1600 by 900, of which 480 are covered: at the right, then at the left.
        val whole = Box(0f, 0f, 1600f, 900f)
        val low = Box(400f, 783.3f, 800f, 83.3f)
        assertPlaced(280f, 818.3f, 560f, 58.3f, besideWhatCovers(low, whole, 0f, 1120f))
        assertPlaced(760f, 818.3f, 560f, 58.3f, besideWhatCovers(low, whole, 480f, 1600f))
        assertPlaced(280f, 23.3f, 560f, 58.3f, besideWhatCovers(Box(400f, 33.3f, 800f, 83.3f), whole, 0f, 1120f))
        assertPlaced(420f, 415f, 280f, 70f, besideWhatCovers(Box(600f, 400f, 400f, 100f), whole, 0f, 1120f))
        // A film in 4:3 only has to be a little smaller, or nothing at all.
        val narrow = Box(200f, 0f, 1200f, 900f)
        val wide = Box(200f, 800f, 1200f, 50f)
        assertPlaced(0f, 806.7f, 1120f, 46.7f, besideWhatCovers(wide, narrow, 0f, 1120f))
        assertEquals(wide, besideWhatCovers(wide, narrow, 0f, 1400f))
        // One that would have room, but not where it is, keeps its size.
        val small = Box(1100f, 300f, 400f, 300f)
        assertPlaced(360f, 500f, 400f, 50f, besideWhatCovers(Box(1100f, 500f, 400f, 50f), small, 0f, 1120f))
        // Nothing is covered, and the plane was reckoned a hair too wide.
        assertEquals(low, besideWhatCovers(low, Box(-0.0001f, 0f, 1600.0002f, 900f), 0f, 1600f))
    }
}
