package dev.akash.skyplayer.buffer

import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Timeline
import androidx.media3.common.util.Clock
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.upstream.Allocation
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.pigeon.BudgetMessage
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The real `DefaultLoadControl` is in every one of these. */
@RunWith(RobolectricTestRunner::class)
class SkyLoadControlTest {
    private val player = PlayerId("film")

    @Test
    fun `the byte target is a hard cap and never time over size`() {
        for (uri in listOf("https://example.com/film", "file:///storage/film.mkv")) {
            val (control, _) = started(budget(32))
            val held = control.getAllocator(player)
            // As a file does it: a MiB, and then the question again.
            val segments = List(32) {
                assertTrue(uri, control.shouldContinueLoading(ahead(5, uri)))
                held.take(1)
            }
            assertFalse(uri, control.shouldContinueLoading(ahead(0, uri)))
            assertFalse(uri, control.shouldContinueLoading(ahead(5, uri)))
            assertEquals(32L * MIB, control.bufferedBytes)
            held.release(segments[0][0])
            assertTrue(uri, control.shouldContinueLoading(ahead(5, uri)))
        }
    }

    @Test
    fun `it loads up to the most, rests, and goes on 20 seconds below it`() {
        val (control, _) = started(budget(64))
        assertTrue(control.shouldContinueLoading(ahead(0)))
        assertTrue(control.shouldContinueLoading(ahead(59)))
        assertFalse(control.shouldContinueLoading(ahead(60)))
        assertFalse(control.shouldContinueLoading(ahead(41)))
        assertTrue(control.shouldContinueLoading(ahead(39)))
        assertTrue(control.shouldContinueLoading(ahead(59)))
    }

    @Test
    fun `asked to, it lets one load in while it rests, and never over the bytes`() {
        val (control, _) = started(budget(2))
        assertTrue(control.shouldContinueLoading(ahead(0)))
        assertFalse(control.shouldContinueLoading(ahead(60)))
        control.asksNow = true
        assertTrue(control.shouldContinueLoading(ahead(60)))
        assertFalse("once", control.shouldContinueLoading(ahead(60)))
        val held = control.getAllocator(player)
        val all = held.take(2)
        control.asksNow = true
        assertFalse(control.shouldContinueLoading(ahead(50)))
        held.release(all[0])
        assertTrue("as soon as there is room", control.shouldContinueLoading(ahead(50)))
        assertFalse(control.shouldContinueLoading(ahead(50)))
    }

    @Test
    fun `what a segment takes beyond 16 MiB must be free before the next one begins`() {
        val (control, _) = started(budget(48))
        val held = control.getAllocator(player)
        val before = List(44) {
            assertTrue(control.shouldContinueLoading(ahead(5)))
            held.take(1)
        }.flatten()
        // One segment of the picture begins. The sound asks meanwhile, and gets no, but the picture goes
        // on to its end.
        assertTrue(control.shouldContinueLoading(ahead(5)))
        held.take(4)
        assertFalse(control.shouldContinueLoading(ahead(5)))
        held.take(24)
        control.segmentLoaded(28L * MIB)
        // The next one may be as large, so it begins below 36: with it that makes 48 and 16.
        before.take(36 * PER_MIB).forEach(held::release)
        assertEquals(36L * MIB, control.bufferedBytes)
        assertFalse(control.shouldContinueLoading(ahead(5)))
        held.release(before.last())
        assertTrue(control.shouldContinueLoading(ahead(5)))
    }

    @Test
    fun `a smaller segment doesn't make it forget the large ones, but several do`() {
        val (control, _) = started(budget(48))
        val held = control.getAllocator(player)
        assertTrue(control.shouldContinueLoading(ahead(5)))
        val large = held.take(28)
        control.segmentLoaded(28L * MIB)
        assertTrue(control.shouldContinueLoading(ahead(5)))
        held.take(15)
        control.segmentLoaded(15L * MIB)
        // There were 28 MiB in one, so the next one may have 21, and 43 are too many for that.
        assertFalse(control.shouldContinueLoading(ahead(5)))
        // The quality has changed: they are small now, and all of the budget can be used again.
        large.forEach(held::release)
        repeat(33) {
            assertTrue("$it", control.shouldContinueLoading(ahead(5)))
            held.take(1)
            control.segmentLoaded(1L * MIB)
        }
        assertEquals(48L * MIB, control.bufferedBytes)
        assertFalse(control.shouldContinueLoading(ahead(5)))
    }

    @Test
    fun `a buffer that one stream has filled lets the one go on that has nothing yet`() {
        val (control, _) = started(budget(32))
        val held = control.getAllocator(player)
        assertTrue(control.shouldContinueLoading(ahead(0)))
        // One segment of the picture. The sound's playlist came late, and it has no segment yet.
        val picture = held.take(40)
        // After this no Media3 throws away what lies behind, and asks again at once.
        assertFalse(control.shouldContinueLoading(ahead(0)))
        assertTrue(control.shouldContinueLoading(ahead(0)))
        held.take(1)
        assertFalse(control.shouldContinueLoading(ahead(10)))
        // It was no yes for ever: the next time begins with a no, too.
        assertFalse(control.shouldContinueLoading(ahead(0)))
        // And where the no has made room, all is as always.
        picture.forEach(held::release)
        assertTrue(control.shouldContinueLoading(ahead(0)))
        held.take(31)
        assertFalse(control.shouldContinueLoading(ahead(0)))
    }

    @Test
    fun `a file whose sound never comes doesn't fill the memory`() {
        val (control, _) = started(budget(32))
        val held = control.getAllocator(player)
        held.take(32)
        assertFalse(control.shouldContinueLoading(ahead(0)))
        // 16 MiB over the budget, and four times more: see the next test.
        repeat(16 + 4) {
            assertTrue("$it", control.shouldContinueLoading(ahead(0)))
            held.take(1)
        }
        repeat(3) { assertFalse(control.shouldContinueLoading(ahead(0))) }
        assertEquals(52L * MIB, control.bufferedBytes)
    }

    @Test
    fun `a film that stands still with enough ahead has half of the heap and one segment at the most`() {
        // The heap, the cap, the size of a segment, and what is held in the end, in MiB: ten seconds each, and no picture.
        val rows = listOf(
            listOf(48, 16, 10, 30),
            listOf(48, 16, 5, 25),
            listOf(64, 21, 10, 40),
            // A box with little memory and the heap limit of a large one.
            listOf(256, 48, 10, 70),
            listOf(256, 48, 20, 80),
        )
        for ((heap, cap, size, most) in rows) {
            val (control, _) = started(budget(cap).copy(heapBytes = heap * MIB.toLong()))
            val held = control.getAllocator(player)
            var ahead = 0L
            repeat(1_000) {
                if (control.shouldContinueLoading(ahead(ahead, atMs = 7_000))) {
                    control.segmentBegins()
                    held.take(size)
                    control.segmentLoaded(size * MIB.toLong())
                    ahead += 10
                }
            }
            assertEquals("$heap, $cap, $size", most * MIB.toLong(), control.bufferedBytes)
        }
    }

    @Test
    fun `a film that went on and stands again gets a segment again, and one that was moved only below 16 MiB too much`() {
        val budget = budget(16).copy(heapBytes = 48L * MIB)
        val parts = bufferParts(budget, MemoryWatch(ApplicationProvider.getApplicationContext(), budget))
        val control = parts.loadControl.also(::start)
        val held = control.getAllocator(player)
        val period = parts.around(ShowSource(Show(600, 8.0, 0, 0, 40.0, 100), Clock.DEFAULT))
            .createPeriod(MediaPeriodId("film"), held, 0)
        val holds = ArrayDeque(held.take(20))
        control.segmentLoaded(10L * MIB)
        /** How many segments of 10 MiB it lets in while the film stands there. */
        fun standsAt(second: Long) = (1..200).count {
            control.shouldContinueLoading(ahead(10, atMs = second * 1_000)).also { yes ->
                if (!yes) return@also
                control.segmentBegins()
                holds += held.take(10)
            }
        }
        // 20 MiB, and 30, 40 and 50 after them.
        assertEquals(1, standsAt(7))
        assertEquals(0, standsAt(7))
        assertEquals(1, standsAt(17))
        assertEquals(1, standsAt(27))
        // A film that never plays, and a viewer who looks for a place where it does: that doesn't fill the memory.
        period.seekToUs(60_000_000)
        assertEquals(0, standsAt(60))
        // It played on from there.
        assertEquals(1, standsAt(70))
        // Media3 lets go of what lies before a jump only after it.
        period.seekToUs(100_000_000)
        repeat(35 * PER_MIB) { held.release(holds.removeFirst()) }
        assertEquals(1, standsAt(100))
        assertEquals(0, standsAt(100))
    }

    @Test
    fun `beside a picture that is on its way the sound gets a key, an index and a segment`() {
        val (control, _) = started(budget(32))
        val held = control.getAllocator(player)
        assertTrue(control.shouldContinueLoading(ahead(0)))
        // Nobody can stop this segment, and it is larger than all that may be held.
        val picture = held.take(60)
        val answers = List(6) { control.shouldContinueLoading(ahead(0)) }
        assertEquals(listOf(false, true, true, true, true, false), answers)
        // It counts anew once there was room.
        picture.forEach(held::release)
        assertTrue(control.shouldContinueLoading(ahead(0)))
        held.take(60)
        assertEquals(answers, List(6) { control.shouldContinueLoading(ahead(0)) })
    }

    @Test
    fun `what a slow server needs for a segment is little, even in a full buffer`() {
        val (control, _) = started(budget(32))
        control.getAllocator(player).take(32)
        assertFalse(control.shouldContinueLoading(ahead(2)))
        assertTrue(control.shouldContinueLoading(ahead(2)))
        repeat(2) { assertFalse(control.shouldContinueLoading(ahead(4))) }
    }

    @Test
    fun `a player that waits at one place for a second has nothing to play, whatever is said to lie ahead`() {
        val (control, _) = started(budget(32))
        control.getAllocator(player).take(32)
        fun answers(position: (Int) -> Long, plays: Boolean = true) = List(200) {
            control.shouldContinueLoading(ahead(4, atMs = position(it), plays = plays))
        }
        // One that plays, and one that is paused.
        assertFalse(answers({ it + 1L }).any { it })
        assertFalse(answers({ 7_000 }, plays = false).any { it })
        // In a call Media3 still says that it plays.
        control.isHeld = true
        assertFalse(answers({ 7_000 }).any { it })
        control.isHeld = false
        // A hundred times the same place, and the no that comes before every yes.
        assertEquals(102, answers({ 8_000 }).indexOf(true))
    }

    @Test
    fun `so it is where only the time says that there is enough`() {
        val (control, _) = started(budget(32))
        fun answers(seconds: Long, atMs: Long = 7_000, plays: Boolean = true) =
            List(150) { control.shouldContinueLoading(ahead(seconds, atMs = atMs, plays = plays)) }
        // A minute of it, which may be parts that the channel goes on without.
        assertFalse(answers(60, atMs = 5_000, plays = false).any { it })
        assertEquals(101, answers(60).indexOf(true))
        // Each new part gets its second.
        assertEquals(101, answers(66).indexOf(true))
    }

    @Test
    fun `but once something has come it gets a second to begin with that`() {
        val (control, _) = started(budget(32))
        val held = control.getAllocator(player)
        held.take(32)
        fun answers(seconds: Long) = List(150) { control.shouldContinueLoading(ahead(seconds, atMs = 7_000)) }
        // The picture has filled the buffer, and a server that is busy keeps back the sound.
        assertTrue(answers(0).last())
        // Here it is, and the player needs a moment to begin.
        held.take(1)
        assertEquals(102, answers(6).indexOf(true))
        // That was less than it said, and so is the next.
        held.take(1)
        assertEquals(102, answers(12).indexOf(true))
    }

    @Test
    fun `a budget of little time stays one`() {
        val (control, _) = started(ByteBudget(32 * MIB, 1_000, 1_000, 500, 500, 0))
        repeat(3) { assertFalse(control.shouldContinueLoading(ahead(1))) }
    }

    @Test
    fun `a smaller cap holds at once, from whatever thread it comes`() {
        val (control, memory) = started(budget(48))
        control.getAllocator(player).take(30)
        assertTrue(control.shouldContinueLoading(ahead(5)))
        thread { memory.onTrimMemory(15) }.join()
        assertFalse(control.shouldContinueLoading(ahead(5)))
        assertFalse(control.shouldContinueLoading(ahead(0)))
    }

    @Test
    fun `what comes back over the cap goes to the system and not into the pool`() {
        val (control, memory) = started(budget(48))
        val held = control.getAllocator(player)
        val segments = held.take(48)
        memory.onTrimMemory(15)
        segments.take(30 * PER_MIB).forEachIndexed { i, segment ->
            held.release(segment)
            control.shouldContinueLoading(ahead(5, atMs = i.toLong()))
            assertTrue(control.taken <= maxOf(control.bufferedBytes, 24L * MIB))
        }
        assertEquals(18L * MIB, control.bufferedBytes)

        // After a seek far away all of it lies in the pool, and the next film minutes come slowly.
        val (other, runsLow) = started(budget(48))
        val gone = other.getAllocator(player)
        gone.take(48).forEach(gone::release)
        assertEquals(48L * MIB, other.taken)
        runsLow.onTrimMemory(15)
        assertTrue(other.shouldContinueLoading(ahead(0)))
        assertEquals(24L * MIB, other.taken)
    }

    /** What it holds and what lies ready in its pool: all that the system has to do without. */
    private val SkyLoadControl.taken get() = bufferedBytes + allocator.unusedBytesAllocated

    @Test
    fun `a full buffer starts, however many seconds the start asks for`() {
        val (control, memory) = started(budget(48, startMs = 5_000, afterMs = 10_000))
        val held = control.getAllocator(player)
        held.take(24)
        for (stalled in listOf(false, true)) {
            assertFalse(control.shouldStartPlayback(ahead(4, stalled = stalled)))
        }
        // What is held now is all that may be held, and there will never be more.
        memory.onTrimMemory(15)
        for (stalled in listOf(false, true)) {
            assertFalse(control.shouldContinueLoading(ahead(4, stalled = stalled)))
            assertTrue(control.shouldStartPlayback(ahead(4, stalled = stalled)))
        }
    }

    /**
     * The picture has filled it, and the sound's next segment is asked for all the same. A player that began with what is left
     * of the sound would stop at once, and begin again, for as long as the server is busy.
     */
    @Test
    fun `but not with next to nothing of one stream, for that is on its way`() {
        val (control, _) = started(budget(32, startMs = 1_000, afterMs = 2_000))
        control.getAllocator(player).take(32)
        fun starts(seconds: Long, stalled: Boolean) = control.shouldStartPlayback(ahead(seconds, stalled = stalled))
        assertEquals(listOf(false, true, true, true), (0L..3L).map { starts(it, stalled = false) })
        assertEquals(listOf(false, false, true, true), (0L..3L).map { starts(it, stalled = true) })
        // At twice the speed it is half as long.
        assertFalse(control.shouldStartPlayback(ahead(2, stalled = true, speed = 2f)))
    }

    /** Whether it starts with so much ahead, in the stall that began at [sinceMs]. The first question comes with nothing. */
    private fun SkyLoadControl.startsWith(seconds: List<Long>, sinceMs: Long, atMs: Long = 90_000): List<Boolean> {
        assertFalse(shouldStartPlayback(ahead(0, stalled = true, atMs = atMs, sinceMs = sinceMs)))
        return seconds.map { shouldStartPlayback(ahead(it, stalled = true, atMs = atMs, sinceMs = sinceMs)) }
    }

    @Test
    fun `after a second stall it waits for more, also in the next player of the same film`() {
        val budget = budget(64)
        val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
        val stalls = Stalls(budget)
        val control = SkyLoadControl(budget, memory, stalls).also(::start)
        assertEquals(listOf(false, true), control.startsWith(listOf(2, 3), sinceMs = 1_000))
        assertEquals(listOf(false, true), control.startsWith(listOf(5, 6), sinceMs = 2_000))
        val next = SkyLoadControl(budget, memory, stalls).also(::start)
        assertEquals(listOf(false, true), next.startsWith(listOf(9, 10), sinceMs = 3_000))
        assertTrue("a jump is no stall", next.shouldStartPlayback(ahead(1, atMs = 90_000)))
        next.getAllocator(player).take(64)
        assertEquals("a full buffer has no more", listOf(true), next.startsWith(listOf(4), sinceMs = 4_000))
    }

    @Test
    fun `where other tracks were chosen it is no stall, nor with enough ahead`() {
        val (control, _) = started(budget(64))
        repeat(3) { turn ->
            control.onTracksSelected(ahead(0, atMs = 90_000), TrackGroupArray.EMPTY, arrayOf())
            assertEquals(listOf(false, true), control.startsWith(listOf(2, 3), sinceMs = turn + 1L, atMs = 90_400))
        }
        assertTrue(control.shouldStartPlayback(ahead(4, stalled = true, atMs = 95_000, sinceMs = 50)))
        assertEquals(listOf(false, true), control.startsWith(listOf(2, 3), sinceMs = 60, atMs = 95_000))
        assertEquals(listOf(false, true), control.startsWith(listOf(5, 6), sinceMs = 70, atMs = 96_000))
    }

    /** Most channels don't say what time it is. One that comes as one file has no length either, and looks like a film. */
    @Test
    fun `also where it says no time, and what has no length waits as the first time`() {
        val (control, _) = started(budget(64))
        fun starts(turn: Int, seconds: Long, lengthS: Long?) = control.shouldStartPlayback(
            ahead(seconds, stalled = true, atMs = 90_000, sinceMs = turn + 1L, lengthS = lengthS, isLive = lengthS != null),
        )
        repeat(4) { turn ->
            assertFalse(starts(turn, 0, lengthS = 98))
            assertFalse("no less than the first time", starts(turn, 2, lengthS = 92))
            assertTrue("$turn", starts(turn, 4, lengthS = 98))
            assertFalse(starts(turn, 2, lengthS = null))
            assertTrue("$turn", starts(turn, 3, lengthS = null))
        }
        assertFalse("far behind it there is enough to wait for", starts(3, 14, lengthS = 900))
    }

    @Test
    fun `while the server gives nothing it goes on with what is enough the first time`() {
        val budget = budget(64)
        val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
        var isCalm = true
        val control = SkyLoadControl(budget, memory, isCalm = { isCalm }).also(::start)
        control.startsWith(listOf(3), sinceMs = 1_000)
        assertEquals(listOf(false, false), control.startsWith(listOf(3, 5), sinceMs = 2_000))
        isCalm = false
        assertEquals(listOf(false, true), control.startsWith(listOf(2, 3), sinceMs = 2_000))
        isCalm = true
        assertEquals("the row goes on", listOf(false, true), control.startsWith(listOf(9, 10), sinceMs = 3_000))
    }

    @Test
    fun `a channel waits for half of its way behind the edge at the most`() {
        val (control, _) = started(budget(64))
        repeat(4) { turn ->
            fun starts(seconds: Long) = control.shouldStartPlayback(
                ahead(
                    seconds, stalled = true, atMs = 90_000, sinceMs = turn + 1L, behindLiveMs = 10_000, lengthS = 900,
                    isLive = true,
                ),
            )
            assertFalse(starts(0))
            assertTrue("$turn", starts(5))
        }
    }

    @Test
    fun `what a stopped film gives back late doesn't make room for the next`() {
        val (control, _) = started(budget(32))
        val media3 = DefaultLoadControl.Builder()
            .setAllocator(DefaultAllocator(true, C.DEFAULT_BUFFER_SEGMENT_SIZE))
            .setTargetBufferBytes(32 * MIB)
            .setPrioritizeTimeOverSizeThresholds(false)
            .build()
            .also(::start)
        // Media3 counts for each player, and starts at zero again.
        for ((loads, goesOver) in listOf(media3 to true, control to false)) {
            val before = loads.getAllocator(player)
            val segments = before.take(32)
            loads.onStopped(player)
            start(loads)
            segments.forEach(before::release)
            loads.getAllocator(player).take(40)
            assertEquals("$loads", goesOver, loads.shouldContinueLoading(ahead(1)))
        }
    }

    @Test
    fun `no budget makes it throw`() {
        val odd = listOf(Long.MIN_VALUE, 0, 1, 20_000, Long.MAX_VALUE)
        for (a in odd) for (b in odd) for (c in odd) {
            val asked = BudgetMessage(a, b, c, a, b, c, 0)
            started(byteBudgetOf(asked, 256L * MIB, 0))
        }
    }

    @Test
    fun `it asks about the memory only when it lets something load`() {
        val questions = mutableListOf<Runnable>()
        val budget = budget(48)
        val memory = MemoryWatch(
            ApplicationProvider.getApplicationContext(),
            budget,
            asks = true,
            worker = { questions += it },
        )
        val control = SkyLoadControl(budget, memory).also(::start)
        assertFalse(control.shouldContinueLoading(ahead(60)))
        assertEquals(0, questions.size)
        assertTrue(control.shouldContinueLoading(ahead(30)))
        assertEquals(1, questions.size)
    }

    @Test
    fun `without a back buffer nothing is kept, not even back to a keyframe`() {
        val (kept, _) = started(budget(48))
        // What was asked for, and 2 s more: a jump back by just that much arrives a moment later.
        assertEquals(32_000_000, kept.getBackBufferDurationUs(player))
        assertTrue(kept.retainBackBufferFromKeyframe(player))
        val (none, _) = started(budget(48, backMs = 0))
        assertEquals(0, none.getBackBufferDurationUs(player))
        assertFalse(none.retainBackBufferFromKeyframe(player))
    }

    @Test
    fun `nothing of Media3's interface is left to its defaults`() {
        val left = LoadControl::class.java.methods
            .filter { !it.isAnnotationPresent(java.lang.Deprecated::class.java) }
            .filter { SkyLoadControl::class.java.getMethod(it.name, *it.parameterTypes) == it }
        assertEquals(emptyList<Any>(), left)
    }

    @Test
    fun `every build gets parts of its own, on whatever thread`() {
        val budget = budget(32)
        val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
        val first = bufferParts(budget, memory).loadControl.also(::start)
        // Its thread hangs, and so does all that it holds.
        first.getAllocator(player).take(32)
        var thrown: Throwable? = null
        thread {
            thrown = runCatching {
                val second = bufferParts(budget, memory).loadControl.also(::start)
                assertEquals(0, second.bufferedBytes)
                assertTrue(second.shouldContinueLoading(ahead(1)))
            }.exceptionOrNull()
        }.join()
        thrown?.let { throw it }
    }

    private fun started(budget: ByteBudget): Pair<SkyLoadControl, MemoryWatch> {
        val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
        return SkyLoadControl(budget, memory).also(::start) to memory
    }

    private fun start(control: LoadControl) {
        control.onPrepared(player)
        control.onTracksSelected(ahead(0), TrackGroupArray.EMPTY, arrayOf())
    }

    private fun budget(mib: Int, startMs: Int = 1_000, afterMs: Int = 3_000, backMs: Int = 30_000) =
        ByteBudget(mib * MIB, 40_000, 60_000, startMs, afterMs, backMs)

    private fun ahead(
        seconds: Long,
        uri: String = "https://example.com/film",
        stalled: Boolean = false,
        atMs: Long = 0,
        plays: Boolean = true,
        speed: Float = 1f,
        sinceMs: Long = 0,
        behindLiveMs: Long? = null,
        lengthS: Long? = 7_200,
        isLive: Boolean = false,
    ): LoadControl.Parameters {
        val lengthUs = lengthS?.times(1_000_000) ?: C.TIME_UNSET
        val timeline: Timeline = SinglePeriodTimeline(lengthUs, true, isLive, isLive, null, MediaItem.fromUri(uri))
        val period = MediaPeriodId(timeline.getUidOfPeriod(0))
        return LoadControl.Parameters(
            player, timeline, period, atMs * 1_000, seconds * 1_000_000, speed, plays, stalled,
            behindLiveMs?.times(1_000) ?: C.TIME_UNSET, sinceMs,
        )
    }

    private fun Allocator.take(mib: Int): List<Allocation> = List(mib * PER_MIB) { allocate() }

    private companion object {
        const val MIB = 1 shl 20
        const val PER_MIB = MIB / C.DEFAULT_BUFFER_SEGMENT_SIZE
    }
}
