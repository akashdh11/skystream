package dev.akash.skyplayer.buffer

import androidx.media3.common.C
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.WrappingMediaSource
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * Films behind a link that is a tenth faster than they are, played by Media3's own player, with
 * Media3's own load control, allocator and sample queues. Every one begins with a full buffer.
 */
@RunWith(RobolectricTestRunner::class)
class BufferSimulationTest {
    @Test
    fun `Media3's own back buffer eats what lies ahead`() {
        for (every in listOf(2, 10)) {
            val steady = play(Film(300, every, 25.0), 48, withMedia3 = true)
            assertTrue("$steady", steady.leastAhead < 0.5)
            val stopping = play(Film(300, every, 25.0), 48, stops = true, withMedia3 = true)
            assertTrue("$stopping", stopping.stalls >= 4)
        }
    }

    @Test
    fun `ours leaves it alone`() {
        for (every in listOf(2, 10)) {
            val steady = play(Film(300, every, 25.0), 48)
            assertTrue("$steady", steady.leastAhead >= 8)
            // 48 MiB are 16 seconds of it, and two seconds at the most stay behind.
            assertTrue("$steady", steady.settledAhead >= 12.5)
            assertEquals("$steady", 0, steady.stalls)
            val stopping = play(Film(300, every, 25.0), 48, stops = true)
            assertTrue("$stopping", stopping.leastAhead >= 4)
            assertEquals("$stopping", 0, stopping.stalls)
        }
    }

    @Test
    fun `what was played takes a third of the budget at the most, and begins at a keyframe`() {
        /** Seconds kept at the least and at the most, once the film runs. */
        val rows = listOf(
            // A quiet film: the 30 s that were asked for and 2 s more, back to the keyframe before it.
            Row(5, 2, 128, 32.0, 34.0),
            Row(5, 10, 128, 32.0, 42.0),
            Row(5, 2, 64, 32.0, 34.0),
            Row(5, 10, 64, 25.8, 35.8),
            Row(5, 2, 32, 15.9, 17.9),
            Row(5, 10, 32, 7.9, 17.9),
            Row(25, 2, 128, 12.3, 14.3),
            Row(25, 10, 128, 4.3, 14.3),
            Row(10, 2, 48, 11.4, 13.4),
            // Ten seconds of it don't fit: only the group of pictures that plays stays.
            Row(10, 2, 32, 0.0, 2.0),
            Row(25, 2, 64, 0.0, 2.0),
            Row(25, 2, 32, 0.0, 2.0),
            Row(60, 2, 128, 0.0, 2.0),
            Row(60, 2, 64, 0.0, 2.0),
            // Not even that fits, so all of the budget lies ahead.
            Row(25, 10, 64, 0.0, 0.0),
            Row(25, 10, 32, 0.0, 0.0),
            Row(60, 10, 128, 0.0, 0.0),
            Row(60, 10, 64, 0.0, 0.0),
            Row(60, 2, 32, 0.0, 0.0),
            Row(60, 10, 32, 0.0, 0.0),
        )
        for (row in rows) {
            val run = play(Film(200, row.keyframeEvery, row.megabits.toDouble()), row.mib)
            assertTrue("$row: $run", run.behind <= row.mib / 3.0 + ROUGHLY)
            assertEquals("$row: $run", row.least, run.leastKept, 0.6)
            assertEquals("$row: $run", row.most, run.mostKept, 0.6)
            assertEquals("$row: $run", 0, run.stalls)
        }
    }

    private data class Row(
        val megabits: Int,
        val keyframeEvery: Int,
        val mib: Int,
        val least: Double,
        val most: Double,
    )

    @Test
    fun `it holds for a film that is quiet and loud by turns`() {
        // The link follows the film here: what counts is where the bytes lie.
        for ((quiet, loud) in listOf(10.0 to 60.0, 4.0 to 40.0)) for (every in listOf(2, 5)) {
            val film = Film(300, every) { if (it / 20 % 2 == 0) quiet else loud }
            val run = play(film, 48, megabits = loud * 1.1)
            assertTrue("$run", run.behind <= 16 + ROUGHLY)
            assertTrue("$run", run.leastAhead >= 32 * 8.389 / loud - 0.5)
            assertEquals("$run", 0, run.stalls)
        }
    }

    @Test
    fun `segments are loaded to their end, and the budget still holds to within 16 MiB`() {
        for (megabits in listOf(8.0, 20.0, 25.0)) for (segment in listOf(6, 10)) {
            for (mib in listOf(32, 48)) for (link in listOf(1.1, 10.0)) {
                val run = play(Film(200, 2, megabits), mib, megabits * link, segment = segment)
                val what = "$segment s of $megabits Mbit/s in $mib MiB: $run"
                assertTrue(what, run.held <= mib + 16 + ROUGHLY)
                assertTrue(what, run.behind <= mib / 3.0 + ROUGHLY)
                assertTrue(what, run.leastAhead >= 4)
                assertEquals(what, 0, run.stalls)
            }
        }
    }

    @Test
    fun `a broadcast, whose length nobody knows`() {
        val run = play(Film(200, 2, 25.0), 48, isBroadcast = true)
        assertTrue("$run", run.leastAhead >= 8)
        assertEquals("$run", 0, run.stalls)
    }

    @Test
    fun `a film with a keyframe every second, and one with a single keyframe`() {
        val all = play(Film(200, 1, 10.0), 48)
        assertTrue("$all", all.leastAhead >= 8 && all.behind in 10.0..16.0 + ROUGHLY)
        val one = play(Film(200, 200, 25.0), 48)
        assertTrue("$one", one.leastAhead >= 8 && one.mostKept < 0.4)
    }

    @Test
    fun `a budget far too small for what the start asks for still plays to the end`() {
        // 16 MiB are two seconds of it, and the start wants five.
        val run = play(Film(120, 2, 60.0), 16, startMs = 5_000)
        assertEquals("$run", 0, run.stalls)
        // One MiB, as in the port's own tests.
        val least = play(Film(120, 2, 5.0), 1, startMs = 1_000)
        assertEquals("$least", 0, least.stalls)
    }

    @Test
    fun `half the memory in the middle of a film, and half of that again`() {
        val run = play(Film(300, 2, 25.0), 48, startMs = 5_000, shrinksAt = listOf(100, 200))
        assertEquals("$run", 16, run.cap)
        assertEquals("$run", 0, run.stalls)
        assertTrue("$run", run.held <= 16 + 1)
        assertTrue("$run", run.behind <= 16 / 3.0 + ROUGHLY)
        assertTrue("$run", run.leastAhead >= 2)
    }

    @Test
    fun `what is discarded beyond what Media3 asks for has been played, too`() {
        val films = listOf<(Int) -> Double>(
            { 25.0 },
            { if (it / 20 % 2 == 0) 25.0 else 60.0 },
            // All of the 30 s fit in for a while.
            { if (it < 80) 4.0 else 40.0 },
        )
        for (every in listOf(2, 10)) for (megabits in films) {
            val budget = ByteBudget(48 shl 20, 40_000, 60_000, 1_000, 3_000, 30_000)
            val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
            val parts = bufferParts(budget, memory)
            /** What Media3 asked for, and then what arrived for it. */
            val discards = mutableListOf(mutableListOf<Pair<Long, Boolean>>())
            Screening(parts.loadControl).use { screening ->
                val film = Film(120, every, megabits)
                val source = FilmSource(film, Link(66.0), screening.clock) { to, toKeyframe ->
                    discards.last() += to to toKeyframe
                }
                val asking = Asking(parts.around(source)) { to, toKeyframe ->
                    discards += mutableListOf(to to toKeyframe)
                }
                screening.fill(asking)
                screening.playToTheEnd(
                    50 to { screening.player.seekTo(48_000) },
                    70 to { memory.onTrimMemory(15) },
                )
            }
            for (discard in discards.drop(1)) {
                val (asked, first) = discard
                assertEquals(asked, first)
                // It asks for so much before what plays.
                val played = asked.first..asked.first + budget.keptBehindMs * 1_000L
                assertTrue("$discard", discard.all { it.first in played })
            }
            assertTrue(discards.any { it.size > 2 })
        }
    }

    /** Hears what Media3 asks for, before our source does. */
    private class Asking(
        source: MediaSource,
        private val hears: (positionUs: Long, toKeyframe: Boolean) -> Unit,
    ) : WrappingMediaSource(source) {
        override fun createPeriod(
            id: MediaSource.MediaPeriodId,
            allocator: Allocator,
            startPositionUs: Long,
        ): MediaPeriod = Period(super.createPeriod(id, allocator, startPositionUs))

        override fun releasePeriod(mediaPeriod: MediaPeriod) =
            super.releasePeriod((mediaPeriod as Period).period)

        private inner class Period(val period: MediaPeriod) : MediaPeriod by period {
            override fun discardBuffer(positionUs: Long, toKeyframe: Boolean) {
                hears(positionUs, toKeyframe)
                period.discardBuffer(positionUs, toKeyframe)
            }
        }
    }

    /** How one film went. The bytes are in MiB, and the times in seconds. */
    private class Run(seen: Seen, val stalls: Int, val leastAhead: Double, val cap: Int) {
        val leastKept = seen.keptUs.least / 1e6
        val mostKept = seen.keptUs.most / 1e6
        val behind = seen.behind.most / 1048576.0
        val held = seen.held.most / 1048576.0

        /** The least ahead once the film has run for a minute. */
        val settledAhead = seen.aheadUs.least / 1e6

        override fun toString() = ("%.2f s ahead at the least, %.2f later, %d stalls, %.1f to %.1f s kept, " +
            "%.1f MiB of it, %.1f MiB held")
            .format(leastAhead, settledAhead, stalls, leastKept, mostKept, behind, held)
    }

    private fun play(
        film: Film,
        mib: Int,
        megabits: Double = film.megabits(0) * 1.1,
        stops: Boolean = false,
        segment: Int = 0,
        isBroadcast: Boolean = false,
        startMs: Int = 1_000,
        shrinksAt: List<Int> = emptyList(),
        withMedia3: Boolean = false,
    ): Run {
        val budget = ByteBudget(mib shl 20, 40_000, 60_000, startMs, maxOf(startMs, 3_000), 30_000)
        val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
        val parts = bufferParts(budget, memory)
        val link = Link(megabits) { stops && it % 60 in 50..54 }
        Screening(if (withMedia3) media3(budget) else parts.loadControl).use { screening ->
            val source = FilmSource(film, link, screening.clock, segment, isBroadcast)
            screening.fill(if (withMedia3) source else parts.around(source))
            source.period.measure()
            var least = Long.MAX_VALUE
            val settled = {
                least = minOf(least, source.period.seen.aheadUs.least)
                source.period.measure()
            }
            screening.playToTheEnd(
                // What is kept behind has grown to its size by then.
                60 to settled,
                *shrinksAt.flatMap {
                    listOf(it to { memory.onTrimMemory(15) }, it + 40 to settled)
                }.toTypedArray(),
            )
            val seen = source.period.seen
            val run = Run(
                seen,
                screening.stalls,
                minOf(least, seen.aheadUs.least) / 1e6,
                memory.capBytes shr 20,
            )
            return run
        }
    }

    private companion object {
        /** One keyframe and what the queues hold beyond their samples, in MiB. */
        const val ROUGHLY = 0.5

        /** What Media3 does with the budget by itself: the settings of the plan, no more. */
        fun media3(budget: ByteBudget) = DefaultLoadControl.Builder()
            .setAllocator(DefaultAllocator(true, C.DEFAULT_BUFFER_SEGMENT_SIZE))
            .setTargetBufferBytes(budget.capBytes)
            .setPrioritizeTimeOverSizeThresholds(false)
            .setBufferDurationsMs(
                budget.resumeBelowMs,
                budget.maxBufferMs,
                budget.startBufferMs,
                budget.afterRebufferMs,
            )
            .setBackBuffer(budget.backBufferMs, true)
            .build()
    }
}
