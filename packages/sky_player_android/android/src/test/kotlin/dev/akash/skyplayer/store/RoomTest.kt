package dev.akash.skyplayer.store

import java.io.File
import java.io.IOException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
internal class RoomTest {
    @get:Rule
    val folder = TemporaryFolder()

    private fun rooms() = listOf(FileRoom(File(folder.root, "film"), 100, 3), MemoryRoom(100, 3), HeapRoom(100, 3))

    private fun Room.reads(slot: Int, at: Int, count: Int) = ByteArray(count + 2).also { read(slot, at, it, 1, count) }

    @Test
    fun `each slot keeps what was written to it`() {
        for (room in rooms()) {
            val slots = List(3) { room.take()!! }
            assertNull("there is no more", room.take())
            slots.forEach { room.write(it, 90, ByteArray(20) { _ -> (it + 1).toByte() }, 10) }
            slots.forEach { slot ->
                val expected = ByteArray(6) { if (it in 1..4) (slot + 1).toByte() else 0 }
                assertArrayEquals("$room", expected, room.reads(slot, 95, 4))
            }
            room.give(slots[1])
            assertEquals("it is there for others", slots[1], room.take())
            room.close()
        }
    }

    @Test
    fun `its file can't be left over, and what others have left is cleared`() {
        val place = File(folder.root, "film").apply { mkdirs() }
        File(place, "old").writeText("left by an app that was killed")
        val room = FileRoom(place, 100, 3)
        assertEquals(emptyList<String>(), place.list()!!.toList())
        room.write(room.take()!!, 0, byteArrayOf(5), 1)
        assertEquals(5, room.reads(0, 0, 1)[1].toInt())
        val other = FileRoom(place, 100, 3)
        assertEquals("the first one still has what is its own", 5, room.reads(0, 0, 1)[1].toInt())
        room.close()
        other.close()
        assertThrows(IOException::class.java) { room.write(0, 0, byteArrayOf(5), 1) }
    }

    @Test
    fun `a stretch says where its bytes are, and gives back what lies behind`() {
        val room = HeapRoom(100, 4)
        val stretch = Stretch(room, mostBytes = 300).apply { begin(1_050) }
        fun fill(bytes: Int) {
            var left = bytes
            while (left > 0) {
                val spot = stretch.end()!!
                val count = minOf(spot.count, left)
                stretch.wrote(count)
                left -= count
            }
        }
        fill(300)
        assertNull("it has all that it may", stretch.end())
        assertEquals(1_050L to 1_350L, stretch.from to stretch.to)
        assertTrue(1_349L in stretch && 1_350L !in stretch && 1_049L !in stretch)
        assertEquals(Triple(1, 25, 75), stretch.spot(1_175)!!.run { Triple(slot, at, count) })
        stretch.dropBefore(1_249)
        assertEquals("only whole slots go", 1_150L, stretch.from)
        fill(100)
        assertEquals("the first one again", 0, stretch.spot(1_449)!!.slot)
        assertEquals("it ends with the film", 100, stretch.spot(1_350)!!.count)
        stretch.cutTo(250)
        assertEquals("what is farthest goes", 1_150L to 1_350L, stretch.from to stretch.to)
        stretch.dropBefore(5_000)
        assertEquals(0L, stretch.bytes)
        assertNull(stretch.spot(1_350))
        fill(10)
        assertEquals(1_350L to 1_360L, stretch.from to stretch.to)
        stretch.begin(7)
        assertEquals("all are there again", listOf(0, 1, 2, 3), List(4) { room.take() }.sortedBy { it })
    }
}
