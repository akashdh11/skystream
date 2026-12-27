package dev.akash.skyplayer

import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.source.ForwardingTimeline
import androidx.media3.exoplayer.source.MaskingMediaSource.PlaceholderTimeline
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import dev.akash.skyplayer.errors.SourceFacts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * The port's positions for Media3's, over every change of a window, case by case. StreamsTest has Media3's
 * own sources and a server.
 */
@RunWith(RobolectricTestRunner::class)
internal class LiveClockTest {
    private var nowMs = 1_000_000L
    private var clock = LiveClock(isLiveHint = null)

    /** Media3 has [timeline], [passedMs] after the one before. */
    private fun comes(timeline: Timeline, passedMs: Long = 0) {
        nowMs += passedMs
        clock.timeline(timeline, 0, nowMs)
    }

    private fun assertWindow(startMs: Long?, endMs: Long?) =
        assertEquals(listOf(startMs, endMs), listOf(clock.seekableStartMs, clock.seekableEndMs))

    private fun assertPlace(portMs: Long, media3Ms: Long) = assertEquals(portMs, clock.toPort(media3Ms))

    // Films.

    @Test
    fun `a film counts from its start, and has a length`() {
        assertEquals(listOf(false, null, null), clock.run { listOf(isLive, lengthMs, seekableEndMs) })
        assertPlace(30_000, 30_000)
        for (again in 1..2) {
            comes(film(60_000), passedMs = 5_000)
            clock.started(0, 0, nowMs)
            assertPlace(30_000, 30_000)
            assertEquals(30_000, clock.toMedia3(30_000))
            assertEquals(listOf(false, 60_000L), clock.run { listOf(isLive, lengthMs) })
            assertWindow(null, null)
            assertEquals(null, clock.behindMs(30_000, nowMs))
            clock.preparedAnew()
        }
    }

    @Test
    fun `a film that says when it was on air is one too, also when that time changes`() {
        fun recording(startTimeMs: Long): Timeline = SinglePeriodTimeline(
            startTimeMs, startTimeMs, C.TIME_UNSET, 60_000_000, 60_000_000, 0, 0,
            /* isSeekable = */ true, /* isDynamic = */ false, null, MediaItem.EMPTY, null,
        )
        comes(recording(START_MS))
        clock.preparedAnew()
        comes(recording(START_MS + 7_000), passedMs = 5_000)
        assertPlace(30_000, 30_000)
        assertEquals(listOf(false, 60_000L), clock.run { listOf(isLive, lengthMs) })
    }

    @Test
    fun `what only holds the place says nothing`() {
        comes(window(movedMs = 0))
        comes(Timeline.EMPTY, passedMs = 1_000)
        comes(PlaceholderTimeline(MediaItem.EMPTY), passedMs = 1_000)
        assertWindow(0, 60_000)
        comes(window(movedMs = 4_000), passedMs = 2_000)
        assertWindow(4_000, 64_000)
    }

    @Test
    fun `nor does a source that was stopped`() {
        comes(window(movedMs = 0))
        clock.preparedAnew()
        // Media3 shows its last window on, and its periods only hold the place.
        val stopped = object : ForwardingTimeline(window(movedMs = 0)) {
            override fun getPeriod(periodIndex: Int, period: Timeline.Period, setIds: Boolean) =
                super.getPeriod(periodIndex, period, setIds).apply { isPlaceholder = true }
        }
        comes(stopped, passedMs = 10)
        // Prepared again it counts from zero, and calls its period by the old name.
        comes(window(movedMs = 0), passedMs = 30_000)
        assertWindow(30_010, 90_010)
    }

    // A window that slides.

    @Test
    fun `positions count from the first window's start`() {
        comes(window(movedMs = 0))
        assertPlace(40_000, 40_000)
        assertWindow(0, 60_000)
        comes(window(movedMs = 6_000), passedMs = 6_000)
        comes(window(movedMs = 10_000), passedMs = 4_000)
        // What played stands 10 s nearer to the window's start now.
        assertPlace(40_000, 30_000)
        assertWindow(10_000, 70_000)
        assertEquals(30_000, clock.toMedia3(40_000))
        assertEquals(listOf(true, null), clock.run { listOf(isLive, lengthMs) })
    }

    @Test
    fun `whoever was away for a while is where they were, as long as the window reaches back that far`() {
        comes(window(movedMs = 0))
        comes(window(movedMs = 10_000), passedMs = 10_000)
        assertEquals("just now", 30_000, clock.toMedia3(40_000, nowMs))
        assertEquals("20 s later", 10_000, clock.toMedia3(40_000, nowMs + 20_000))
        assertEquals(false, clock.hasLeft(40_000, nowMs + 29_000))
        assertEquals(true, clock.hasLeft(40_000, nowMs + 31_000))
    }

    @Test
    fun `an event whose beginning stays loses no place`() {
        comes(window(movedMs = 0))
        assertEquals(40_000, clock.toMedia3(40_000, nowMs + 300_000))
        assertEquals(false, clock.hasLeft(40_000, nowMs + 300_000))
    }

    @Test
    fun `nothing leaves a film`() {
        comes(film(60_000))
        assertEquals(30_000, clock.toMedia3(30_000, nowMs + 3_600_000))
        assertEquals(false, clock.hasLeft(30_000, nowMs + 3_600_000))
    }

    @Test
    fun `a target outside of the window is its nearest end`() {
        comes(window(movedMs = 0))
        comes(window(movedMs = 10_000), passedMs = 10_000)
        assertEquals(0, clock.toMedia3(3_000))
        assertEquals(60_000, clock.toMedia3(90_000))
    }

    @Test
    fun `times that jump while it is prepared move neither the position nor the window`() {
        for (jumpMs in listOf(HOUR_MS, -HOUR_MS)) {
            clock = LiveClock(null)
            comes(window(movedMs = 0, startTimeMs = START_MS))
            assertPlace(40_000, 40_000)
            // Media3's HLS source moves the window in its period by what the times say.
            comes(window(movedMs = 6_000 + jumpMs, startTimeMs = START_MS + 6_000 + jumpMs), passedMs = 6_000)
            assertPlace(46_000, 46_000 - 6_000 - jumpMs)
            assertWindow(6_000, 66_000)
            assertEquals(0L, clock.behindMs(46_000, nowMs))
            // It goes on like that.
            comes(window(movedMs = 10_000 + jumpMs, startTimeMs = START_MS + 10_000 + jumpMs), passedMs = 4_000)
            assertPlace(50_000, 50_000 - 10_000 - jumpMs)
            assertWindow(10_000, 70_000)
            // A seek leads into the window as it is now.
            assertEquals(20_000, clock.toMedia3(30_000))
            assertPlace(30_000, 20_000)
        }
    }

    @Test
    fun `times that come only later change nothing`() {
        comes(window(movedMs = 0))
        comes(window(movedMs = START_MS + 6_000, startTimeMs = START_MS + 6_000), passedMs = 6_000)
        assertPlace(46_000, 46_000 - START_MS - 6_000)
        assertWindow(6_000, 66_000)
    }

    @Test
    fun `an hour without a playlist is no jump`() {
        comes(window(movedMs = 0))
        comes(window(movedMs = HOUR_MS), passedMs = HOUR_MS)
        assertPlace(40_000, 40_000 - HOUR_MS)
        assertWindow(HOUR_MS, HOUR_MS + 60_000)
    }

    @Test
    fun `a channel that had nothing to send for a while doesn't jump when it goes on`() {
        comes(window(movedMs = 0))
        assertPlace(50_000, 50_000)
        comes(window(movedMs = 6_000), passedMs = 90_000)
        assertPlace(50_000, 44_000)
        assertWindow(6_000, 66_000)
    }

    // Prepared again.

    @Test
    fun `after a new prepare the times tell how far it has moved`() {
        comes(window(movedMs = 0, startTimeMs = START_MS))
        comes(window(movedMs = 30_000, startTimeMs = START_MS + 30_000), passedMs = 30_000)
        clock.preparedAnew()
        // Media3 counts from this window's start again, and keeps the period's name.
        comes(window(movedMs = 0, startTimeMs = START_MS + 47_000), passedMs = 15_000)
        assertPlace(47_000, 0)
        assertWindow(47_000, 107_000)
        comes(window(movedMs = 5_000, startTimeMs = START_MS + 52_000), passedMs = 5_000)
        assertPlace(52_000, 0)
    }

    @Test
    fun `without times that can be believed the time that has passed tells it`() {
        for ((what, startTimeMs) in listOf(
            "none" to null,
            "five hours on" to START_MS + 5 * HOUR_MS,
            "an hour back" to START_MS - HOUR_MS,
            "a minute and a second more" to START_MS + 45_000 + 61_000,
        )) {
            clock = LiveClock(null)
            comes(window(movedMs = 0, startTimeMs = START_MS))
            comes(window(movedMs = 30_000, startTimeMs = START_MS + 30_000), passedMs = 30_000)
            clock.preparedAnew()
            comes(window(movedMs = 0, startTimeMs = startTimeMs), passedMs = 15_000)
            assertEquals(what, 45_000, clock.toPort(0))
            assertEquals(what, listOf(45_000L, 105_000L), clock.run { listOf(seekableStartMs, seekableEndMs) })
        }
    }

    @Test
    fun `a window that comes back shorter or longer ends where the time says`() {
        comes(window(movedMs = 0))
        clock.preparedAnew()
        comes(window(movedMs = 0, lengthMs = 24_000), passedMs = 10_000)
        assertWindow(46_000, 70_000)
        clock.preparedAnew()
        comes(window(movedMs = 0, lengthMs = 90_000), passedMs = 1_000)
        assertPlace(-19_000, 0)
        assertWindow(0, 71_000)
    }

    @Test
    fun `a window that only grows starts where it did`() {
        comes(window(movedMs = 0, lengthMs = 60_000))
        comes(window(movedMs = 0, lengthMs = 66_000), passedMs = 6_000)
        assertWindow(0, 66_000)
        clock.preparedAnew()
        comes(window(movedMs = 0, lengthMs = 80_000), passedMs = 14_000)
        assertWindow(0, 80_000)
        assertPlace(40_000, 40_000)
    }

    // Without a window. What tells that it is a channel is further down.

    private fun known() = LiveClock(isLiveHint = true)

    @Test
    fun `going live asks a stream without a window for itself anew, and leaves a window alone`() {
        clock = known()
        comes(stream)
        clock.started(0, 0, nowMs)
        // It was paused for fifty seconds.
        nowMs += 60_000
        assertEquals(50_000L, clock.behindMs(10_000, nowMs))
        assertEquals("there is only the beginning", 0, clock.toMedia3(10_000))
        clock.goesLive()
        clock.started(10_000, 0, nowMs)
        assertPlace(10_000, 0)
        assertEquals(0L, clock.behindMs(10_000, nowMs))

        clock = LiveClock(isLiveHint = null)
        comes(window(movedMs = 0))
        clock.started(40_000, 40_000, nowMs)
        clock.goesLive()
        // The same period, thirty seconds on. That counts, and not what the clock on the wall says.
        comes(window(movedMs = 30_000), passedMs = 31_000)
        assertPlace(40_000, 10_000)
    }

    @Test
    fun `a stream that begins anew goes on from its last place`() {
        clock = known()
        comes(stream)
        // Wherever it was asked to start, it does so at zero.
        clock.started(600_000, 0, nowMs)
        assertPlace(1_000, 1_000)
        assertEquals(listOf(true, null), clock.run { listOf(isLive, lengthMs) })
        assertWindow(null, null)
        for (round in 1..3) {
            clock.preparedAnew()
            comes(stream, passedMs = 60_000)
            // The first of it may already have played when that is seen.
            clock.started(50_000L * round, 120, nowMs)
            assertPlace(50_000L * round + 1_000, 1_120)
        }
    }

    @Test
    fun `a start that is only told again changes nothing`() {
        clock = known()
        comes(stream)
        clock.started(0, 0, nowMs)
        clock.preparedAnew()
        clock.started(50_000, 0, nowMs)
        nowMs += 9_000
        clock.started(53_000, 3_000, nowMs)
        clock.started(58_000, 9_000, nowMs)
        assertPlace(59_000, 9_000)
        assertEquals(0L, clock.behindMs(59_000, nowMs))
    }

    @Test
    fun `it falls behind by what it didn't play since it came`() {
        clock = known()
        comes(stream)
        assertEquals("not known yet", null, clock.behindMs(0, nowMs))
        nowMs += 2_000
        clock.started(0, 0, nowMs)
        assertEquals(0L, clock.behindMs(0, nowMs))
        nowMs += 30_000
        assertEquals("it played all the while", 0L, clock.behindMs(30_000, nowMs))
        assertEquals("it stood for twelve seconds", 12_000L, clock.behindMs(18_000, nowMs))
        assertEquals("a clock that is a little fast", 0L, clock.behindMs(30_100, nowMs))
        clock.preparedAnew()
        nowMs += 60_000
        clock.started(18_000, 0, nowMs)
        assertEquals("on air again", 0L, clock.behindMs(18_000, nowMs))
    }

    // How far behind.

    @Test
    fun `it is behind the place that going live leads to`() {
        comes(window(movedMs = 0, heldBackMs = 20_000))
        assertEquals(0L, clock.behindMs(40_000, nowMs))
        assertEquals("nearer to the end than that", 0L, clock.behindMs(50_000, nowMs))
        assertEquals(35_000L, clock.behindMs(5_000, nowMs))
        // That place moves on, also while no new window comes.
        nowMs += 4_000
        assertEquals(4_000L, clock.behindMs(40_000, nowMs))
        comes(window(movedMs = 6_000, heldBackMs = 20_000), passedMs = 2_000)
        assertEquals("the same place, and a new window", 6_000L, clock.behindMs(40_000, nowMs))
        nowMs += 60_000
        assertEquals("not beyond what is known of", 26_000L, clock.behindMs(40_000, nowMs))
    }

    @Test
    fun `a programme that is over moves no more`() {
        comes(window(movedMs = 0, isDynamic = false))
        nowMs += 30_000
        assertEquals(0L, clock.behindMs(40_000, nowMs))
        assertEquals("a DASH channel may say so from the first", true, clock.isLive)
    }

    @Test
    fun `an event that is over is a film, if its beginning is still there`() {
        val over = window(movedMs = 0, lengthMs = 66_000, isDynamic = false)
        comes(window(movedMs = 0))
        comes(over, passedMs = 6_000)
        for (again in 1..2) {
            assertEquals(listOf(false, 66_000L, null), clock.run { listOf(isLive, lengthMs, behindMs(30_000, nowMs)) })
            assertWindow(null, null)
            assertPlace(30_000, 30_000)
            assertEquals(30_000, clock.toMedia3(30_000))
            clock.preparedAnew()
            comes(over, passedMs = 40 * 60_000)
        }

        clock = LiveClock(isLiveHint = null)
        comes(window(movedMs = 0))
        comes(window(movedMs = 6_000, isDynamic = false), passedMs = 6_000)
        assertEquals("its bar would jump", listOf(true, null), clock.run { listOf(isLive, lengthMs) })
        assertWindow(6_000, 66_000)

        clock = LiveClock(isLiveHint = true)
        comes(window(movedMs = 0))
        comes(over, passedMs = 6_000)
        assertEquals("who opens it knows better", listOf(true, null), clock.run { listOf(isLive, lengthMs) })
    }

    @Test
    fun `a programme that is over keeps its places, however much later it is prepared again`() {
        for (startTimeMs in listOf(null, START_MS)) {
            fun over(movedMs: Long) =
                window(movedMs, startTimeMs = startTimeMs?.let { it + 6_000 }, isDynamic = false)
            clock = LiveClock(isLiveHint = null)
            comes(window(movedMs = 0, startTimeMs = startTimeMs))
            comes(over(movedMs = 6_000), passedMs = 6_000)
            assertPlace(40_000, 34_000)
            clock.preparedAnew()
            // Media3 counts anew, from the same place.
            comes(over(movedMs = 0), passedMs = 40 * 60_000)
            assertPlace(40_000, 34_000)
            assertWindow(6_000, 66_000)
        }
    }

    // What it is.

    private val signs = Signs()

    /** Looks once a second for [seconds]. So much of it has come by then. */
    private fun watch(seconds: Int, loadedMs: (Int) -> Long = { 0 }) = repeat(seconds) {
        nowMs += 1_000
        signs.listReadAtMs = signs.listReadAtMs?.let { nowMs }
        clock.look(signs, loadedMs(it + 1), nowMs)
    }

    /** What there is of a list by now can be sought in, up to its last segment, which begins at [lastMs]. */
    private fun assertInDoubt(lastMs: Long? = null) = clock.run {
        assertEquals(listOf(true, false, true), listOf(playsAsLive, isLive, isInDoubt))
        assertEquals(listOf(null, null, lastMs != null), listOf(lengthMs, behindMs(0, nowMs), isSeekable))
        assertWindow(if (lastMs == null) null else 0, lastMs)
    }

    @Test
    fun `what comes in one piece is live once it has kept pace with the time`() {
        comes(stream)
        clock.look(signs, 0, nowMs)
        assertInDoubt()
        clock.started(0, 0, nowMs)
        watch(60) { 12_000L + it * 1_000 }
        assertInDoubt()
        assertFalse("it is heard of by itself", clock.isToWatch)
        watch(5) { 72_000L + it * 1_000 }
        assertEquals(listOf(true, false, null), clock.run { listOf(isLive, isInDoubt, lengthMs) })
        clock.preparedAnew()
        comes(stream)
        assertTrue("whatever happens", clock.isLive)
    }

    @Test
    fun `also where another programme begins, and the stream's own clock jumps with it`() {
        comes(stream)
        clock.started(0, 0, nowMs)
        for (jumpMs in listOf(0L, 15_000L, 33_000L, 3_600_000L)) {
            signs.jumps = { jumpMs }
            watch(20) { nowMs + jumpMs }
        }
        assertTrue(clock.isLive)
    }

    @Test
    fun `and where its sound does so a while behind the picture`() {
        val facts = SourceFacts { nowMs }
        signs.jumps = facts::jumpedMs
        comes(stream)
        clock.started(0, 0, nowMs)
        watch(20) { 12_000L + it * 1_000 }
        for (second in 0..35) facts.read(second * 1_000L)
        facts.read(3_600_000L + 35_040)
        // What is loaded ends where the first of the two does.
        watch(2) { 32_000L + it * 1_000 }
        watch(50) { 3_600_000L + 34_000 + it * 1_000 }
        assertTrue(clock.isLive)
    }

    @Test
    fun `not where the buffer is full, before it begins, or while it is prepared again`() {
        comes(stream)
        watch(30) { it * 1_000L }
        assertInDoubt()
        clock.started(0, 0, nowMs)
        signs.rests = true
        watch(90) { it * 1_000L }
        signs.rests = false
        assertInDoubt()
        watch(50) { it * 1_000L }
        clock.preparedAnew()
        watch(50) { (it + 50) * 1_000L }
        assertInDoubt()
        comes(stream)
        clock.started(100_000, 0, nowMs)
        watch(50) { it * 1_000L }
        assertInDoubt()
    }

    @Test
    fun `a film is none, however it comes`() {
        signs.isFilm = true
        comes(stream)
        clock.started(0, 0, nowMs)
        watch(90) { it * 1_000L }
        val said = clock.run { listOf(playsAsLive, isLive, isInDoubt, isSeekable, lengthMs) }
        assertEquals(listOf(false, false, false, false, null), said)
    }

    @Test
    fun `while it is read anew its server has said nothing, and it stays a film`() {
        signs.isFilm = true
        comes(stream)
        clock.started(0, 0, nowMs)
        watch(1)
        signs.isFilm = false
        watch(90) { it * 1_000L }
        assertEquals(listOf(false, false), clock.run { listOf(playsAsLive, isLive) })
    }

    @Test
    fun `a playlist that was taken for a file is no film for that`() {
        signs.isFilm = true
        clock.look(signs, 0, nowMs)
        signs.isFilm = false
        signs.isFile = false
        signs.isChannel = true
        comes(list(segments = 10, first = 100))
        clock.look(signs, 0, nowMs)
        assertEquals(listOf(true, true), clock.run { listOf(isLive, isSeekable) })
    }

    @Test
    fun `what is proven stays, whatever its server sends then`() {
        comes(stream)
        clock.started(0, 0, nowMs)
        watch(65) { it * 1_000L }
        assertTrue(clock.isLive)
        signs.isFilm = true
        clock.preparedAnew()
        comes(film(20_000))
        watch(5)
        assertEquals(listOf(true, null), clock.run { listOf(isLive, lengthMs) })
    }

    @Test
    fun `what comes by a way of channels only is one at once`() {
        signs.isChannel = true
        comes(film(60_000))
        clock.look(signs, 0, nowMs)
        assertEquals("a recording", listOf(false, 60_000L), clock.run { listOf(isLive, lengthMs) })
        clock = LiveClock(null)
        comes(stream)
        clock.look(signs, 0, nowMs)
        assertTrue(clock.isLive)
    }

    @Test
    fun `one without a size that has come to its end is a film, also when it went on in between`() {
        comes(stream)
        clock.started(0, 0, nowMs)
        watch(3) { it * 20_000L }
        comes(film(60_000, isSeekable = false))
        assertEquals(listOf(false, false, 60_000L), clock.run { listOf(isLive, playsAsLive, lengthMs) })

        clock = LiveClock(null)
        comes(stream)
        clock.started(0, 0, nowMs)
        clock.preparedAnew()
        comes(stream, passedMs = 5_000)
        clock.started(6_000, 0, nowMs)
        comes(film(20_000, isSeekable = false))
        assertEquals("the place where it ends", listOf(false, 26_000L), clock.run { listOf(isLive, lengthMs) })
    }

    @Test
    fun `where only the connection was closed nobody says that this was all`() {
        comes(stream)
        clock.started(0, 0, nowMs)
        watch(3) { it * 20_000L }
        signs.isEndUnsure = true
        watch(1) { 60_000 }
        comes(film(60_000, isSeekable = false))
        clock.look(signs, 60_000, nowMs)
        assertEquals(listOf(false, false, null), clock.run { listOf(isLive, isInDoubt, lengthMs) })
    }

    private fun list(segments: Int, first: Int = 0, isDynamic: Boolean = true) = window(
        movedMs = first * 6_000L, lengthMs = segments * 6_000L, isDynamic = isDynamic, manifest = listed(segments, first),
    )

    @Test
    fun `a playlist that has let go of its beginning is a channel's, and the number that it begins with says nothing`() {
        for (first in listOf(0, 1, 5, 4_000)) {
            clock = LiveClock(null)
            comes(list(segments = 10, first = first))
            clock.look(signs, 0, nowMs)
            assertInDoubt(54_000)
            assertTrue(clock.isToWatch)
        }
        comes(list(segments = 10, first = 4_001), passedMs = 6_000)
        signs.isChannel = true
        clock.look(signs, 0, nowMs)
        assertEquals(listOf(true, true, false), clock.run { listOf(isLive, isSeekable, isToWatch) })
        assertWindow(6_000, 66_000)
    }

    @Test
    fun `what lies behind its last segment has yet to come, and its beginning never`() {
        comes(list(segments = 10))
        assertEquals(listOf(false, false, true), listOf(0L, 59_999, 60_000).map(clock::hasYetToCome))
        clock = LiveClock(null)
        comes(list(segments = 0))
        assertEquals(listOf(false, true), listOf(0L, 6_000).map(clock::hasYetToCome))
    }

    @Test
    fun `in what is in doubt a place behind its last segment's beginning is that beginning`() {
        comes(list(segments = 10))
        assertEquals(listOf(0L, 30_000L, 54_000L, 54_000L), listOf(0L, 30_000, 55_000, 600_000).map(clock::nearest))
        clock = LiveClock(null)
        comes(list(segments = 1))
        assertWindow(0, 0)
        clock = LiveClock(true)
        comes(list(segments = 10))
        assertEquals("a channel's is its edge", 58_000, clock.nearest(58_000))
        clock = LiveClock(null)
        comes(stream)
        assertEquals("nobody goes anywhere in it", 58_000, clock.nearest(58_000))
    }

    @Test
    fun `one that stands is a film's, if it has been read since`() {
        signs.listReadAtMs = nowMs
        comes(list(segments = 10))
        clock.look(signs, 0, nowMs)
        watch(17)
        assertInDoubt(54_000)
        watch(1)
        val said = clock.run { listOf(isLive, playsAsLive, lengthMs, isSeekable, isToWatch, seekableEndMs) }
        assertEquals(listOf(false, true, 60_000L, true, false, null), said)
        assertEquals(40_000L, clock.toMedia3(40_000))
        // It goes on all the same.
        comes(list(segments = 11), passedMs = 2_000)
        clock.look(signs, 0, nowMs)
        assertInDoubt(60_000)

        clock = LiveClock(null)
        comes(list(segments = 10))
        val readAtMs = nowMs
        repeat(60) {
            nowMs += 1_000
            signs.listReadAtMs = readAtMs
            clock.look(signs, 0, nowMs)
        }
        assertInDoubt(54_000)
    }

    @Test
    fun `one that grows as fast as the time is a channel's, and all in it stays where it was`() {
        comes(list(segments = 5))
        assertPlace(12_000, 12_000)
        for (more in 1..11) {
            watch(5)
            assertInDoubt((3 + more) * 6_000L)
            comes(list(segments = 5 + more), passedMs = 1_000)
        }
        // Each is seen a second after it has come.
        watch(1)
        assertTrue(clock.isLive)
        assertWindow(0, 96_000)
        assertPlace(12_000, 12_000)
    }

    @Test
    fun `one that is prepared again after a while and has its beginning hasn't moved`() {
        comes(list(segments = 10))
        clock.started(20_000, 20_000, nowMs)
        clock.preparedAnew()
        comes(list(segments = 10), passedMs = 30_000)
        assertPlace(20_000, 20_000)
        watch(20)
        assertEquals(60_000L, clock.lengthMs)
    }

    // What the app knows of it.

    @Test
    fun `who opens it has the last word on whether it is live`() {
        clock = LiveClock(isLiveHint = true)
        assertEquals("at once", true, clock.isLive)
        comes(film(60_000))
        assertEquals(listOf(true, null), clock.run { listOf(isLive, lengthMs) })

        clock = LiveClock(isLiveHint = false)
        comes(window(movedMs = 0))
        assertEquals(listOf(false, null, null), clock.run { listOf(isLive, lengthMs, behindMs(40_000, nowMs)) })
        assertWindow(null, null)
        assertFalse("a manifest says that it is a channel's", clock.isToWatch)
        clock = LiveClock(isLiveHint = false)
        comes(list(segments = 10))
        signs.listReadAtMs = nowMs
        assertTrue(clock.isToWatch)
        watch(20)
        assertEquals("a playlist that lacks its last line", listOf(false, 60_000L), clock.run { listOf(isLive, lengthMs) })
        comes(window(movedMs = 6_000), passedMs = 6_000)
        assertPlace(40_000, 34_000)
    }

    private companion object {
        const val START_MS = 1_700_000_000_000L
        const val HOUR_MS = 3_600_000L
    }
}
