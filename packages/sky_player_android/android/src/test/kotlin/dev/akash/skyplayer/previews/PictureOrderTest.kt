package dev.akash.skyplayer.previews

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val MINUTE = 60_000L

/** Which picture is made next, and which are kept. */
class PictureOrderTest {
    private val length = 120 * MINUTE

    /** Makes all that is wanted now, and tells which places those were. */
    private fun PictureOrder.makeAll(): List<Long> =
        generateSequence { next()?.also(::made) }.take(100).toList()

    @Test
    fun `first a row of twelve over the length, without the black at both ends`() {
        val order = PictureOrder(length)
        val row = order.makeAll()
        assertEquals(12, row.size)
        assertNull("nobody has asked for more", order.next())
        assertEquals((0 until 12).map { (10L * it + 5) * MINUTE }, row.sorted())
        val farApart = row.take(3).sorted().zipWithNext { a, b -> b - a }
        assertTrue("the first ones are far apart: $farApart", farApart.all { it >= 20 * MINUTE })
    }

    @Test
    fun `where the finger is comes before what is left of the row, and that begins there`() {
        val order = PictureOrder(length)
        repeat(2) { order.made(order.next()!!) }
        order.asks(97 * MINUTE)
        assertEquals(listOf(97L, 95L, 105L, 85L), List(4) { order.next()!!.also(order::made) / MINUTE })
        order.asks(31 * MINUTE)
        assertEquals(31 * MINUTE, order.next())
    }

    @Test
    fun `then where the finger is, and what lies the way it moves`() {
        val order = PictureOrder(length).apply { makeAll() }
        order.asks(40 * MINUTE)
        assertEquals("no way yet", listOf(40L, 41L, 39L, 42L, 38L), order.makeAll().map { it / MINUTE })
        order.asks(60 * MINUTE)
        assertEquals("onwards", listOf(60L, 61L, 62L, 63L, 59L), order.makeAll().map { it / MINUTE })
        order.asks(20 * MINUTE)
        assertEquals("back", listOf(20L, 19L, 18L, 17L, 21L), order.makeAll().map { it / MINUTE })
        order.asks(20 * MINUTE + 2_000)
        assertNull("a hair's breadth on is the same place", order.next())
        assertTrue(order.isMade(20 * MINUTE + 2_000))
    }

    @Test
    fun `at both ends it stays within the film`() {
        val order = PictureOrder(length).apply { makeAll() }
        order.asks(0)
        val first = order.makeAll()
        order.asks(length)
        val last = order.makeAll()
        assertEquals(5_000L, first.min())
        assertEquals(length - 5_000, last.max())
    }

    @Test
    fun `in a short film a picture speaks for less of it`() {
        assertEquals(MINUTE, PictureOrder(length).reachMs)
        assertEquals(30_000L, PictureOrder(10 * MINUTE).reachMs)
        assertEquals(12, PictureOrder(MINUTE).makeAll().distinct().size)
    }

    @Test
    fun `what had to go is made again only where somebody asks`() {
        val order = PictureOrder(length)
        order.forget(order.makeAll())
        assertNull(order.next())
        order.asks(5 * MINUTE)
        assertEquals(5 * MINUTE, order.next())
    }

    private fun shot(atMs: Long, bytes: Int = 1) = Shot(atMs, ByteArray(bytes) { atMs.toByte() })

    @Test
    fun `the nearest picture is the answer, if it is near enough`() {
        val store = PictureStore()
        for (at in listOf(10L, 20L, 40L)) store.put(shot(at), place = at, finger = 0)
        assertArrayEquals(shot(20).jpeg, store.nearest(29, withinMs = 10))
        assertArrayEquals(shot(40).jpeg, store.nearest(31, withinMs = 10))
        assertArrayEquals(shot(10).jpeg, store.nearest(0, withinMs = 10))
        assertNull(store.nearest(51, withinMs = 10))
        assertNotNull(store.nearest(50, withinMs = 10))
        assertNull(PictureStore().nearest(0, withinMs = 10))
    }

    @Test
    fun `over the limit the ones farthest from the finger go`() {
        val store = PictureStore(mostBytes = 30)
        for (at in listOf(1L, 2L, 3L)) assertEquals(emptyList<Long>(), store.put(shot(at, 10), at * 100, finger = 3))
        assertEquals(listOf(100L), store.put(shot(4, 10), 400, finger = 3))
        assertEquals(listOf(400L), store.put(shot(0, 10), 0, finger = 0))
        assertEquals(30, store.bytes)
        assertEquals("the same picture again", emptyList<Long>(), store.put(shot(2, 5), 200, finger = 0))
        assertEquals(25, store.bytes)
        store.clear()
        assertEquals(0, store.bytes)
        assertNull(store.nearest(2, withinMs = 10))
    }

    @Test
    fun `eight megabytes are the most`() {
        val store = PictureStore()
        for (at in 0L until 1_000) store.put(shot(at, 20_000), at, finger = at)
        assertTrue("${store.bytes}", store.bytes in (8 shl 20) - 20_000..(8 shl 20))
    }
}
