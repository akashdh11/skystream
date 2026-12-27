package dev.akash.skyplayer.subtitles

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SubtitleClockTest {
    private val alarms = FakeAlarms()

    /** Plays as long as [isMoving], as fast as [speed] says. */
    private val film = object : Playhead {
        override var positionMs = 0L
        override var speed = 1f
        override var isMoving = true
        override var isOver = false
    }
    private val shown = mutableListOf<String>()
    private val clock = SubtitleClock<String>(alarms, film) { shown += it.joinToString("+").ifEmpty { "-" } }

    private val cues = SubtitleTimeline(
        listOf(Timed(1000, 3000, "a"), Timed(2000, 4000, "b"), Timed(600_000, 601_000, "z")),
    )

    /** Lets [ms] of real time go by, with the alarms that come due in it. */
    private fun pass(ms: Long) = alarms.pass(ms) { if (film.isMoving) film.positionMs += (it * film.speed).toLong() }

    private fun seek(toMs: Long) {
        film.positionMs = toMs
        clock.look()
    }

    @Test
    fun `it hands over what shows at the moment it changes, and nothing twice`() {
        clock.timeline = cues
        pass(999)
        assertEquals(emptyList<String>(), shown)
        pass(1)
        assertEquals(listOf("a"), shown)
        clock.look()
        pass(999)
        assertEquals(listOf("a"), shown)
        pass(3000)
        assertEquals(listOf("a", "a+b", "b", "-"), shown)
        assertEquals(1, alarms.waiting)
    }

    @Test
    fun `at twice the speed it wakes after half the time`() {
        clock.timeline = cues
        film.speed = 2f
        clock.look()
        assertEquals(500L, alarms.nextInMs)
        pass(500)
        assertEquals(listOf("a"), shown)
    }

    @Test
    fun `while nothing moves nothing wakes, and the cue stays`() {
        clock.timeline = cues
        pass(1500)
        film.isMoving = false
        clock.look()
        assertEquals(0, alarms.waiting)
        pass(60_000)
        assertEquals(listOf("a"), shown)
        film.isMoving = true
        clock.look()
        pass(500)
        assertEquals(listOf("a", "a+b"), shown)
    }

    @Test
    fun `a seek shows what belongs there, also while paused and back into a cue`() {
        clock.timeline = cues
        film.isMoving = false
        seek(3500)
        seek(1200)
        seek(1300)
        seek(600_500)
        seek(0)
        assertEquals(listOf("b", "a", "z", "-"), shown)
    }

    @Test
    fun `a positive delay makes the subtitles later, a negative one earlier`() {
        clock.timeline = cues
        clock.delayMs = 500
        pass(1499)
        assertEquals(emptyList<String>(), shown)
        pass(1)
        assertEquals(listOf("a"), shown)
        clock.delayMs = -500
        assertEquals(listOf("a", "a+b"), shown)
    }

    @Test
    fun `delays of minutes work both ways, also at the film's start`() {
        clock.timeline = cues
        clock.delayMs = -600_000
        assertEquals(listOf("z"), shown)
        clock.delayMs = 300_000
        assertEquals(listOf("z", "-"), shown)
        assertEquals(301_000L, alarms.nextInMs)
    }

    @Test
    fun `a film that lags behind is waited for, and one that stands still isn't asked all the time`() {
        clock.timeline = cues
        // The sound has only just started: the player says that it plays, and its position stands.
        alarms.pass(1000) { }
        assertEquals(emptyList<String>(), shown)
        film.positionMs = 999
        clock.look()
        alarms.woken = 0
        alarms.pass(1000) { }
        assertTrue("It woke ${alarms.woken} times in a second", alarms.woken <= 100)
        film.positionMs = 1000
        alarms.pass(10) { }
        assertEquals(listOf("a"), shown)
    }

    @Test
    fun `another file takes the place of the first at once, and none clears the screen`() {
        clock.timeline = cues
        pass(1000)
        clock.timeline = SubtitleTimeline(listOf(Timed(0, 5000, "other")))
        clock.timeline = null
        assertEquals(listOf("a", "other", "-"), shown)
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `the same words of another file are handed over anew`() {
        clock.timeline = cues
        pass(1000)
        clock.timeline = SubtitleTimeline(listOf(Timed(0, 5000, String(charArrayOf('a')))))
        assertEquals(listOf("a", "a"), shown)
    }

    @Test
    fun `at the film's end nothing shows, and what was there comes back when the viewer goes back`() {
        clock.timeline = SubtitleTimeline(listOf(Timed(0, 60_000, "last")))
        film.isOver = true
        clock.look()
        film.isOver = false
        clock.look()
        assertEquals(listOf("last", "-", "last"), shown)
    }

    @Test
    fun `after the last cue nothing wakes any more`() {
        clock.timeline = cues
        seek(700_000)
        assertEquals(0, alarms.waiting)
    }
}
