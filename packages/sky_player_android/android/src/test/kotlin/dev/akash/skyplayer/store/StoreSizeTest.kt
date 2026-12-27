package dev.akash.skyplayer.store

import dev.akash.skyplayer.pigeon.BudgetMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val MIB = 1L shl 20
private const val GIB = 1L shl 30

internal class StoreSizeTest {
    private fun asked(diskBytes: Long = GIB) = BudgetMessage(
        maxBytes = 700 * MIB,
        minBufferMs = 15_000,
        maxBufferMs = 120_000,
        startBufferMs = 1_000,
        afterRebufferMs = 3_000,
        backBufferMs = 30_000,
        diskCacheBytes = diskBytes,
    )

    private fun size(
        isTv: Boolean = false,
        deviceGib: Double = 8.0,
        freeMemory: Long = 2 * GIB,
        freeStorage: Long = 100 * GIB,
        diskBytes: Long = GIB,
    ) = storeSizeOf(asked(diskBytes), 85 * MIB, StorePlace(isTv, (deviceGib * GIB).toLong(), freeMemory, freeStorage))

    @Test
    fun `a phone has it on its storage, as large as the app has said, and never more than a twentieth of what is free`() {
        val size = size()!!
        assertEquals(false to GIB, size.isMemory to size.roomBytes)
        assertEquals(1_024, size.slots)
        assertEquals("the index of a long film", 16 * MIB to 16 * MIB, size.headBytes to size.tailBytes)
        assertEquals(120_000L, size.aheadMs)
        assertEquals(256 * MIB, size(diskBytes = 256 * MIB)!!.roomBytes)
        assertEquals(4 * GIB / 20, size(freeStorage = 4 * GIB)!!.roomBytes)
    }

    @Test
    fun `where the storage is nearly full or the app wants none, it is memory`() {
        assertEquals(true to 128 * MIB, size(freeStorage = 2 * GIB - 1)!!.run { isMemory to roomBytes })
        assertEquals(true to 128 * MIB, size(diskBytes = 0)!!.run { isMemory to roomBytes })
    }

    @Test
    fun `a television has memory by what is built in, and only where four times as much is free`() {
        fun tv(gib: Double, free: Long) = size(isTv = true, deviceGib = gib, freeMemory = free)?.roomBytes
        assertEquals(32 * MIB, tv(0.95, 400 * MIB))
        assertEquals(64 * MIB, tv(1.9, 400 * MIB))
        assertEquals(128 * MIB, tv(3.7, 600 * MIB))
        assertEquals(64 * MIB, tv(3.7, 400 * MIB))
        assertEquals(32 * MIB, tv(1.9, 200 * MIB))
        assertNull(tv(1.9, 100 * MIB))
        assertTrue(size(isTv = true)!!.isMemory)
    }

    @Test
    fun `the beginning and the end leave most of it for what comes`() {
        val onTvs = listOf(1.0, 2.0, 4.0).map { size(isTv = true, deviceGib = it)!! }
        val onPhones = listOf(50, 256, 777, 1_024).map { size(diskBytes = it * MIB)!! }
        for (size in onTvs + onPhones) {
            assertTrue("$size", (size.headBytes + size.tailBytes) * 8 <= size.roomBytes)
            assertEquals(0, size.headBytes % size.slotBytes)
            assertEquals(0, size.tailBytes % size.slotBytes)
        }
    }
}
