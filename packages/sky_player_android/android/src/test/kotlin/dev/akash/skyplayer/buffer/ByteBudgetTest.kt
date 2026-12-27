package dev.akash.skyplayer.buffer

import dev.akash.skyplayer.pigeon.BudgetMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ByteBudgetTest {
    @Test
    fun `what the app asks for holds, where the device has it`() = assertEquals(
        ByteBudget(
            capBytes = 64 * MIB,
            resumeBelowMs = 40_000,
            maxBufferMs = 60_000,
            startBufferMs = 1_000,
            afterRebufferMs = 3_000,
            backBufferMs = 30_000,
            heapBytes = 256L * MIB,
        ),
        byteBudgetOf(asked(), heapBytes = 256L * MIB, deviceBytes = 2048L * MIB),
    )

    @Test
    fun `the bytes stay within a third of the heap`() {
        val heaps = mapOf(96 to 32 * MIB, 128 to 128 * MIB / 3, 192 to 64 * MIB, 512 to 100 * MIB)
        for ((heap, bytes) in heaps) {
            val budget = byteBudgetOf(asked(100L * MIB), heap.toLong() * MIB, 4096L * MIB)
            assertEquals("$heap MiB of heap", bytes, budget.capBytes)
        }
    }

    @Test
    fun `up to Android 7 Flutter's two pictures of the screen lie in the heap as well`() {
        val phone = 1080L * 2400
        assertEquals(112L * MIB - 2 * phone * 4, heapToShare(112L * MIB, phone, level = 25))
        assertEquals(112L * MIB, heapToShare(112L * MIB, phone, level = 26))
        // Even where that leaves next to nothing the film gets what the loader needs to go on.
        assertEquals(MIB, byteBudgetOf(asked(), heapToShare(16L * MIB, phone, level = 24), 1024L * MIB).capBytes)
    }

    @Test
    fun `a heap out of all proportion to the device doesn't count`() {
        val much = asked(1024L * MIB)
        assertEquals(128 * MIB, byteBudgetOf(much, 512L * MIB, 1024L * MIB).capBytes)
        // Nobody said how much memory there is.
        assertEquals(512 * MIB / 3, byteBudgetOf(much, 512L * MIB, 0).capBytes)
    }

    @Test
    fun `the loader never rests for more than 20 seconds`() {
        val times = mapOf(
            15 to 60 to 40,
            15 to 180 to 160,
            15 to 360 to 340,
            15 to 1800 to 1780,
            // Never below what the app wants ahead at the least.
            15 to 30 to 15,
            50 to 60 to 50,
            15 to 15 to 15,
        )
        for ((asked, resume) in times) {
            val (min, max) = asked
            val budget = budget(asked(minMs = min * 1000L, maxMs = max * 1000L))
            assertEquals("$asked", resume * 1000, budget.resumeBelowMs)
            assertEquals("$asked", max * 1000, budget.maxBufferMs)
        }
    }

    @Test
    fun `any nonsense comes out in an order that Media3 accepts`() {
        val odd = listOf(Long.MIN_VALUE, -1, 0, 1, 999, 20_000, 60_000, 3_000_000_000, Long.MAX_VALUE)
        for (min in odd) for (max in odd) for (start in odd) for (after in odd) for (back in odd) {
            val asked = BudgetMessage(start, min, max, start, after, back, 0)
            val budget = budget(asked)
            val isRight = 0 <= budget.startBufferMs &&
                0 <= budget.afterRebufferMs &&
                budget.startBufferMs <= budget.resumeBelowMs &&
                budget.afterRebufferMs <= budget.resumeBelowMs &&
                budget.resumeBelowMs <= budget.maxBufferMs &&
                0 <= budget.backBufferMs &&
                // Less can't be loaded: the loader asks after every MiB.
                budget.capBytes in MIB..256 * MIB / 3
            assertTrue("$asked became $budget", isRight)
        }
    }

    @Test
    fun `which of Android's levels mean that memory runs low`() {
        val levels = mapOf(
            // Running, and the system does well enough.
            5 to false,
            10 to true,
            15 to true,
            // The app went off the screen, as with every trip to Home.
            20 to false,
            // Off the screen for a while: then the player lets go of everything (Task 14).
            40 to false,
            60 to true,
            80 to true,
            // Android may put others in between.
            12 to true,
            30 to false,
            50 to false,
            70 to true,
            90 to true,
        )
        for ((level, isLow) in levels) assertEquals("$level", isLow, saysMemoryIsLow(level))
    }

    @Test
    fun `short of memory, half of it is left, and 16 MiB at the least`() {
        val halves = mapOf(64 to 32, 48 to 24, 32 to 16, 24 to 16, 17 to 16, 16 to 16)
        for ((from, to) in halves) assertEquals("$from MiB", to * MIB, halved(from * MIB))
        // A small budget never grows by it.
        assertEquals(10 * MIB, halved(10 * MIB))
        assertEquals(MIB, halved(MIB))
    }

    @Test
    fun `a third of it may lie behind`() = assertEquals(16 * MIB, shareBehind(48 * MIB))

    private fun budget(asked: BudgetMessage) = byteBudgetOf(asked, 256L * MIB, 2048L * MIB)

    private fun asked(bytes: Long = 64L * MIB, minMs: Long = 15_000, maxMs: Long = 60_000) =
        BudgetMessage(bytes, minMs, maxMs, 1_000, 3_000, 30_000, 0)

    private companion object {
        const val MIB = 1 shl 20
    }
}
