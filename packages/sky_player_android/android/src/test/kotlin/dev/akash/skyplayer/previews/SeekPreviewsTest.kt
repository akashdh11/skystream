package dev.akash.skyplayer.previews

import dev.akash.skyplayer.subtitles.FakeAlarms
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val MINUTE = 60_000L

/** When a picture is made, what the app is told, and what ends them. */
class SeekPreviewsTest {
    private val alarms = FakeAlarms()

    private val film = object : Previewed {
        override var fits: Boolean? = true
        override var lengthMs = 120 * MINUTE
        override var canSpare = true
        override var aheadMs = 30_000L
        override var isShortOfMemory = false
        override var hasShrunk = false
    }

    private inner class Taker : PictureTaker {
        override var isHopeless = false
        var isOver = false
        private var running: Pair<Long, (Shot?) -> Unit>? = null
        val place: Long? get() = running?.first

        override fun take(placeMs: Long, done: (Shot?) -> Unit) {
            check(!isOver && running == null) { "One at a time" }
            asked += placeMs
            running = placeMs to done
        }

        override fun end() {
            check(!isOver)
            isOver = true
        }

        /** The picture is there. */
        fun gives(shot: Shot? = shotOf(place!!)) {
            val done = running!!.second
            running = null
            done(shot)
        }
    }

    private val takers = mutableListOf<Taker>()

    /** The places that a picture was asked for, in order. */
    private val asked = mutableListOf<Long>()
    private val narrowed = mutableListOf<Int>()
    private val previews = SeekPreviews(film, alarms, { Taker().also { takers += it } }) { jpeg, width, done ->
        narrowed += width
        done(jpeg)
    }
    private val taker get() = takers.last()

    private fun shotOf(place: Long) = Shot(place, jpegOf(place))
    private fun jpegOf(place: Long) = byteArrayOf((place / MINUTE).toByte())

    private fun begin() {
        previews.isWanted = true
        previews.filmChanged()
    }

    /** All that is wanted now is made. */
    private fun makeAll() {
        while (takers.isNotEmpty() && !taker.isOver && taker.place != null) taker.gives()
    }

    private class Answer {
        var count = 0
        var jpeg: ByteArray? = null
    }

    private fun ask(minute: Long, width: Int = PREVIEW_WIDTH) = Answer().also {
        previews.ask(minute * MINUTE, width) { jpeg ->
            it.count++
            it.jpeg = jpeg
        }
    }

    private fun assertAnswer(minute: Long, answer: Answer) {
        assertEquals("one answer", 1, answer.count)
        assertArrayEquals(jpegOf(minute * MINUTE), answer.jpeg)
    }

    private fun assertNone(answer: Answer) {
        assertEquals("one answer", 1, answer.count)
        assertNull(answer.jpeg)
    }

    @Test
    fun `nothing is made unless the app will ask`() {
        previews.filmChanged()
        alarms.pass(60_000)
        assertEquals(0, takers.size)
        assertNone(ask(5))
        begin()
        assertEquals(1, asked.size)
    }

    @Test
    fun `the first one waits for thirty seconds ahead, the next ones only for a full buffer`() {
        film.aheadMs = 20_000
        film.canSpare = false
        begin()
        alarms.pass(5_000)
        film.aheadMs = 40_000
        alarms.pass(5_000)
        assertEquals("it still loads", 0, asked.size)
        film.canSpare = true
        alarms.pass(500)
        assertEquals(1, asked.size)
        film.aheadMs = 12_000
        taker.gives()
        assertEquals(2, asked.size)
    }

    @Test
    fun `a buffer that never holds thirty seconds is full when it rests for a while`() {
        film.aheadMs = 8_000
        begin()
        alarms.pass(500)
        film.canSpare = false
        alarms.pass(500)
        film.canSpare = true
        alarms.pass(1_500)
        assertEquals("between two loads", 0, asked.size)
        alarms.pass(500)
        assertEquals(1, asked.size)
    }

    @Test
    fun `the row is made one by one, and then all is let go of`() {
        begin()
        makeAll()
        assertEquals(12, asked.size)
        assertEquals(1, takers.size)
        alarms.pass(4_000)
        assertTrue("it waits for the next ask", !taker.isOver)
        alarms.pass(2_000)
        assertTrue(taker.isOver)
        assertEquals("nobody looks any more", 0, alarms.waiting)
    }

    @Test
    fun `what is there is answered at once, and what isn't when it is made`() {
        begin()
        makeAll()
        assertAnswer(15, ask(15))
        val answer = ask(50)
        assertEquals("beside the last one", 16 * MINUTE, taker.place)
        taker.gives()
        assertEquals(0, answer.count)
        assertEquals(50 * MINUTE, taker.place)
        taker.gives()
        assertAnswer(50, answer)
    }

    @Test
    fun `an answer comes within a second, with the nearest one that is a minute away at most`() {
        begin()
        makeAll()
        val near = ask(16)
        val alone = ask(20)
        assertEquals("the newer ask ends the older one", 1, near.count)
        assertNull(near.jpeg)
        alarms.pass(899)
        assertEquals(0, alone.count)
        alarms.pass(1)
        assertNone(alone)
        // The one for minute 16 is on its way.
        val again = ask(16)
        alarms.pass(900)
        assertAnswer(15, again)
        makeAll()
        assertAnswer(16, ask(16))
    }

    @Test
    fun `an answer doesn't wait for the film`() {
        begin()
        makeAll()
        film.canSpare = false
        assertAnswer(15, ask(16))
        assertNone(ask(50))
    }

    @Test
    fun `a narrower one is made of it where the app has less room`() {
        begin()
        makeAll()
        assertAnswer(15, ask(15, width = 200))
        assertAnswer(15, ask(15, width = 900))
        assertEquals(listOf(200), narrowed)
        assertNone(ask(15, width = 0))
    }

    @Test
    fun `none begins while the film loads, and at the second look the connection goes`() {
        begin()
        film.canSpare = false
        alarms.pass(500)
        assertTrue("for a moment only", !taker.isOver)
        alarms.pass(500)
        assertTrue(taker.isOver)
        alarms.pass(10_000)
        assertEquals(1, takers.size)
        film.canSpare = true
        alarms.pass(500)
        assertEquals("later it goes on with the same", listOf(asked[0], asked[0]), asked)
    }

    @Test
    fun `a film that waits for data ends the one that is being made at once`() {
        begin()
        makeAll()
        val answer = ask(50)
        previews.filmWaits()
        assertTrue(taker.isOver)
        assertNone(answer)
        previews.filmChanged()
        assertEquals(2, takers.size)
    }

    @Test
    fun `where the film needs the link in the middle of three in a row there are no more`() {
        begin()
        repeat(3) {
            film.canSpare = false
            alarms.pass(1_000)
            assertTrue(taker.isOver)
            film.canSpare = true
            alarms.pass(1_000)
        }
        assertEquals(3, takers.size)
        previews.filmChanged()
        assertNone(ask(50))
        alarms.pass(60_000)
        assertEquals(3, takers.size)
    }

    /**
     * Such a wait counted here once as one that breaks a picture off. But Media3 says that a film waits at each seek,
     * also inside of its buffer: three jumps of the viewer's ended the pictures for the whole film.
     */
    @Test
    fun `however often the viewer jumps, the row comes`() {
        begin()
        repeat(10) {
            previews.filmWaits()
            assertTrue(taker.isOver)
            alarms.pass(100)
            previews.filmChanged()
        }
        assertEquals(11, takers.size)
        makeAll()
        assertEquals(12, asked.distinct().size)
    }

    @Test
    fun `while Android says that memory is low nobody begins, and one that is there goes on`() {
        film.isShortOfMemory = true
        begin()
        alarms.pass(5_000)
        assertEquals(0, takers.size)
        assertNone(ask(50))
        film.isShortOfMemory = false
        alarms.pass(500)
        assertEquals(50 * MINUTE, taker.place)
        film.isShortOfMemory = true
        taker.gives()
        assertTrue(!taker.isOver)
        assertEquals(2, asked.size)
    }

    @Test
    fun `once the film's buffer had to shrink they end for this film`() {
        begin()
        taker.gives()
        val made = asked[0] / MINUTE
        film.hasShrunk = true
        alarms.pass(500)
        assertTrue(taker.isOver)
        assertAnswer(made, ask(made))
        assertNone(ask(50))
        previews.filmChanged()
        alarms.pass(60_000)
        assertEquals(1, takers.size)
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `a film that has turned into one without pictures gets no more, whoever asks`() {
        begin()
        makeAll()
        film.fits = false
        previews.filmChanged()
        assertTrue(taker.isOver)
        assertAnswer(15, ask(15))
        assertNone(ask(50))
        alarms.pass(60_000)
        assertEquals(1, takers.size)
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `a host that refuses is never asked again in this open`() {
        begin()
        taker.gives()
        taker.isHopeless = true
        taker.gives(null)
        assertTrue(taker.isOver)
        assertAnswer(asked[0] / MINUTE, ask(asked[0] / MINUTE))
        assertNone(ask(50))
        previews.filmChanged()
        alarms.pass(60_000)
        assertEquals(1, takers.size)
        assertEquals(2, asked.size)
    }

    @Test
    fun `a load of the film that fails once there was a picture ends them, and one before that doesn't`() {
        film.canSpare = false
        begin()
        previews.filmFailed()
        film.canSpare = true
        alarms.pass(500)
        val answer = ask(50)
        assertEquals("nobody else was there then", 1, takers.size)
        previews.filmFailed()
        assertNone(answer)
        assertTrue(taker.isOver)
        assertNone(ask(60))
        assertEquals(1, takers.size)
    }

    @Test
    fun `a host that has turned the film away gets no connection for them, also where they hadn't begun`() {
        film.canSpare = false
        begin()
        previews.filmFailed(isTurnedAway = true)
        film.canSpare = true
        alarms.pass(500)
        assertNone(ask(50))
        assertEquals(0, takers.size)
    }

    /** This one was let pass once. But a host may cut the film's resting connection, and that shows as it reads on. */
    @Test
    fun `also when nothing of ours is open any more`() {
        begin()
        makeAll()
        alarms.pass(10_000)
        assertTrue(taker.isOver)
        previews.filmFailed()
        assertNone(ask(50))
        assertEquals("the next one would cut it again", 1, takers.size)
    }

    @Test
    fun `a film that stands with enough ahead while there is a player for the pictures has too much to do`() {
        begin()
        val answer = ask(50)
        previews.filmWaits(isBehind = true)
        assertTrue(taker.isOver)
        assertNone(answer)
        previews.filmChanged()
        alarms.pass(60_000)
        assertEquals(1, takers.size)
    }

    @Test
    fun `one that stood before there was any has them all the same`() {
        film.canSpare = false
        begin()
        previews.filmWaits(isBehind = true)
        assertEquals(0, takers.size)
        film.canSpare = true
        previews.filmChanged()
        alarms.pass(500)
        assertEquals(1, takers.size)
    }

    @Test
    fun `a place without a picture isn't tried again, and after three in a row there are no more`() {
        begin()
        taker.gives(null)
        taker.gives()
        taker.gives(null)
        taker.gives(null)
        assertEquals(asked.size, asked.distinct().size)
        assertTrue(!taker.isOver)
        taker.gives(null)
        assertTrue(taker.isOver)
        assertNone(ask(50))
    }

    @Test
    fun `one that never comes ends them`() {
        begin()
        alarms.pass(19_500)
        assertTrue(!taker.isOver)
        alarms.pass(500)
        assertTrue(taker.isOver)
        alarms.pass(60_000)
        assertEquals(1, takers.size)
    }

    @Test
    fun `where none can be made nobody tries again`() {
        var tries = 0
        val none = SeekPreviews(film, alarms, { null.also { tries++ } }) { _, _, _ -> }
        none.isWanted = true
        alarms.pass(60_000)
        assertEquals(1, tries)
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `while nobody is there nothing is made, and nobody looks`() {
        begin()
        previews.rest()
        assertTrue(taker.isOver)
        assertEquals(0, alarms.waiting)
        previews.filmChanged()
        assertEquals(2, takers.size)
    }

    @Test
    fun `a film that doesn't fit has none`() {
        film.fits = null
        begin()
        assertNone(ask(5))
        film.fits = false
        previews.filmChanged()
        alarms.pass(60_000)
        assertNone(ask(5))
        assertEquals(0, takers.size)
    }

    @Test
    fun `switched off, all of it goes`() {
        begin()
        makeAll()
        val waiting = ask(50)
        previews.isWanted = false
        assertNone(waiting)
        assertTrue(taker.isOver)
        assertNone(ask(15))
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `at the end all is let go of, and what waits is answered`() {
        begin()
        makeAll()
        val waiting = ask(16)
        assertEquals("the one for minute 15 is near enough, but its film has gone", 0, waiting.count)
        previews.end()
        assertNone(waiting)
        assertTrue(taker.isOver)
        assertEquals(0, alarms.waiting)
        assertNone(ask(15))
        // What was on its way when it ended.
        taker.gives()
        assertEquals(1, takers.size)
    }
}
