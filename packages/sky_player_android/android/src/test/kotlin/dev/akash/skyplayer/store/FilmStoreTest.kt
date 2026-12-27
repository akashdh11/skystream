package dev.akash.skyplayer.store

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSpec
import dev.akash.skyplayer.errors.Errors
import dev.akash.skyplayer.errors.FailedLoad
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.errors.OutageTimes
import dev.akash.skyplayer.errors.PatientSource
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.IOException
import java.io.InterruptedIOException
import java.util.Random
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import kotlin.concurrent.thread
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val KIB = 1L shl 10
private const val MIB = 1L shl 20
private const val FILM = 40 * MIB

/** The film is 400 s long, so a second of it has about 100 KiB. */
private const val LENGTH_MS = 400_000L

@RunWith(RobolectricTestRunner::class)
internal class FilmStoreTest {
    private val host = FakeHost(FILM)
    private val rests = CopyOnWriteArrayList<Boolean>()
    private val stores = mutableListOf<FilmStore>()
    private val outage = outage()

    /** 1 MiB of the beginning, 1 of the end, and 6 between them: a third of that may lie behind, and 3.75 ahead. */
    private val size = StoreSize(
        isMemory = false,
        roomBytes = 8 * MIB,
        slotBytes = (256 * KIB).toInt(),
        headBytes = MIB,
        tailBytes = MIB,
        aheadMs = 60_000,
        media3Bytes = 0,
    )

    private fun outage() = Outage(
        isTorrent = false,
        nowMs = { System.nanoTime() / 1_000_000 },
        times = OutageTimes(
            patienceMs = 600, againMs = listOf(0, 5), standingMs = 5, firstMs = 5, refusedMs = listOf(5), refusedShortMs = 5,
        ),
    ).also {
        it.pictures(areThere = true)
        it.wanted(true)
    }

    /** As on a TV: an eighth of what is between the film's beginning and its end may lie behind. */
    private val inMemory = size.copy(isMemory = true)

    private fun way(outage: Outage = this.outage, host: FakeHost = this.host) =
        Way(
            sources = { PatientSource(host.createDataSource(), outage, isFile = true) },
            outage,
            hangUp = host::hangUp,
            sendsWhole = { sendsWhole },
            onRest = { rests += it },
        )

    private var sendsWhole = false

    /** As a loader of Media3's: opens somewhere, reads on, and looks at each byte. */
    private inner class Reader(val store: FilmStore, private val way: Way, private var number: Int) {
        var at = 0L

        fun goTo(place: Long, vararg headers: Pair<String, String>): Reader {
            at = place
            val spec = DataSpec.Builder().setUri(FakeHost.FILM).setPosition(place).setHttpRequestHeaders(mapOf(*headers))
            number = store.open(spec.build(), way)!!
            return this
        }

        fun reads(bytes: Long): Reader {
            val piece = ByteArray(32 shl 10)
            var left = bytes
            while (left > 0) {
                val count = store.read(number, piece, 0, minOf(left, piece.size.toLong()).toInt())
                assertTrue("the film is over at $at", count > 0)
                FakeHost.assertIsFilm(at, piece, count)
                at += count
                left -= count
            }
            return this
        }

        fun next(): Int = store.read(number, ByteArray(1), 0, 1)

        /** On a thread of its own. */
        fun waits(): Thread = thread { runCatching { next() } }
    }

    private fun begin(
        size: StoreSize = this.size,
        room: Room = HeapRoom(size.slotBytes, size.slots),
        way: Way = way(),
        lengthMs: Long = LENGTH_MS,
        longestRestMs: Long = 60_000,
        tookMs: Long = host.answersAfterMs,
    ): Reader {
        // Android's clock stands still in a test.
        val store = FilmStore(room, size, longestRestMs, nowMs = { System.nanoTime() / 1_000_000 })
        stores += store
        val source = way.source()
        val spec = DataSpec(FakeHost.FILM)
        val bytes = source.open(spec)
        store.lengthMs = lengthMs
        return Reader(store, way, store.begin(source, spec, bytes, tookMs, way))
    }

    @After
    fun `nothing is left over`() {
        host.hangUp()
        stores.forEach(FilmStore::close)
        await("all threads have ended") { Thread.getAllStackTraces().keys.none { it.name == "SkyPlayer store" } }
        assertEquals("open connections", 0, host.openNow)
        assertTrue("one connection at a time", host.mostOpen <= 1)
    }

    @Test
    fun `it gives the film as it is, over one connection`() {
        val reader = begin().reads(FILM)
        assertEquals(C.RESULT_END_OF_INPUT, reader.next())
        assertEquals(listOf(0L), host.asked)
        assertEquals(FILM, reader.store.filmBytes)
        assertEquals("video/mp4", reader.store.headers["Content-Type"]?.single())
    }

    @Test
    fun `it loads as much ahead as it is to, and goes on when there is room for more`() {
        val reader = begin()
        await("it rests") { reader.store.rests }
        val wanted = 60L * FILM / 400
        assertEquals("a minute, or what there is room for", minOf(wanted, 3_840 * KIB).toDouble(), host.sentTo.toDouble(), 64.0 * KIB)
        val hadAll = host.sentTo
        reader.reads(MIB)
        Thread.sleep(50)
        assertEquals("not for so little", hadAll, host.sentTo)
        reader.reads(MIB)
        await("it goes on") { host.sentTo > hadAll }
        await("it rests again") { reader.store.rests }
        assertEquals(listOf(false, true, false, true), rests)
        assertEquals(1, host.asked.size)
        assertEquals("${reader.store.aheadMs}", hadAll * LENGTH_MS / FILM.toDouble(), reader.store.aheadMs.toDouble(), 2_000.0)
    }

    @Test
    fun `a film whose index is at its end is asked for three times, and what has come of its beginning stays`() {
        host.gives = 200 * KIB
        val reader = begin(lengthMs = 0).reads(1_000)
        await("no more comes") { host.sentTo == 200 * KIB }
        val waits = reader.goTo(FILM - 700 * KIB).waits()
        await("it is asked for its end") { host.asked.size == 2 }
        host.gives = Long.MAX_VALUE
        waits.join()
        reader.goTo(FILM - 700 * KIB).reads(700 * KIB)
        assertEquals(C.RESULT_END_OF_INPUT, reader.next())
        reader.goTo(737).reads(2 * MIB)
        assertEquals(listOf(0L, FILM - 700 * KIB, 200 * KIB), host.asked)
        // And the end is still there when the film comes to it.
        reader.goTo(FILM - 900 * KIB).reads(900 * KIB)
        assertEquals(4, host.asked.size)
    }

    @Test
    fun `a jump inside of what is here asks nobody`() {
        val reader = begin().reads(3 * MIB)
        await("it rests") { reader.store.rests }
        reader.goTo(5 * MIB).reads(100 * KIB)
        reader.goTo(2 * MIB).reads(100 * KIB)
        reader.goTo(0).reads(100 * KIB)
        assertEquals(1, host.asked.size)
    }

    @Test
    fun `a jump to anywhere else goes over another connection, once the old one is closed`() {
        val reader = begin().reads(3 * MIB).goTo(30 * MIB).reads(3 * MIB)
        assertEquals(listOf(0L, 30 * MIB), host.asked)
        reader.goTo(20 * MIB).reads(MIB)
        assertEquals(listOf(0L, 30 * MIB, 20 * MIB), host.asked)
        reader.goTo(0).reads(MIB / 2)
        assertEquals("the beginning is here", 0L, host.asked.last() % MIB)
    }

    @Test
    fun `whoever comes back before anything of the new place is here finds all as it was`() {
        val reader = begin().reads(2 * MIB)
        await("it rests") { reader.store.rests }
        host.gives = 0
        val waits = reader.goTo(30 * MIB).waits()
        await("it is asked for") { host.asked.size == 2 }
        waits.interrupt()
        waits.join()
        host.gives = Long.MAX_VALUE
        Thread.sleep(50)
        reader.goTo(2 * MIB).reads(3 * MIB)
        reader.reads(3 * MIB)
        assertEquals(3, host.asked.size)
    }

    @Test
    fun `a jump a little ahead waits for the connection that runs, if that is there sooner`() {
        host.answersAfterMs = 1_000
        host.pieceMs = 5
        val reader = begin()
        reader.reads(MIB)
        reader.goTo(host.sentTo + 2 * MIB).reads(100 * KIB)
        assertEquals(1, host.asked.size)
    }

    @Test
    fun `what a connection could do before a rest it can still do after it`() {
        host.answersAfterMs = 1_000
        host.pieceMs = 20
        val reader = begin().reads(MIB)
        await("it rests") { reader.store.rests }
        Thread.sleep(3_000)
        reader.goTo(host.sentTo + 2 * MIB).reads(100 * KIB)
        assertEquals(1, host.asked.size)
    }

    @Test
    fun `it asks anew where the connection that runs is too slow for that`() {
        host.pieceMs = 100
        val reader = begin().reads(700 * KIB)
        val sinceNs = System.nanoTime()
        reader.goTo(host.sentTo + 6 * MIB).reads(1)
        assertEquals(2, host.asked.size)
        assertTrue("it didn't wait for ten seconds", System.nanoTime() - sinceNs < 2_000_000_000)
    }

    @Test
    fun `where the server only sends the film from its start, whoever jumps ahead waits for the connection that runs`() {
        sendsWhole = true
        val reader = begin().reads(MIB)
        reader.goTo(30 * MIB).reads(MIB)
        assertEquals(1, host.asked.size)
        reader.goTo(15 * MIB).reads(MIB)
        assertEquals("there is no way back over that", listOf(0L, 15 * MIB), host.asked)
    }

    @Test
    fun `whoever jumps beyond a window that is full doesn't wait until the connection has rested`() {
        host.pieceMs = 20
        val reader = begin().reads(4 * MIB)
        await("it rests") { reader.store.rests }
        val sinceNs = System.nanoTime()
        reader.goTo(host.sentTo + MIB).reads(MIB)
        assertEquals(1, host.asked.size)
        assertTrue("it takes a second", System.nanoTime() - sinceNs < 5_000_000_000)
    }

    @Test
    fun `a connection that breaks is asked for the missing byte, and whoever reads doesn't notice`() {
        val places = listOf(300 * KIB, 5 * MIB, 5 * MIB + 1, 20 * MIB)
        host.breaksAt += places
        begin().reads(FILM)
        assertEquals(listOf(0L) + places, host.asked)
    }

    @Test
    fun `where we have hung up ourselves it asks again, and nobody hears of a failure`() {
        val told = CopyOnWriteArrayList<FailedLoad>()
        outage.onFailure = { told += it }
        host.breaksWith = { HungUp() }
        host.breaksAt += listOf(2 * MIB, 5 * MIB)
        begin().reads(8 * MIB)
        assertEquals(listOf(0L, 2 * MIB, 5 * MIB), host.asked)
        assertEquals(emptyList<FailedLoad>(), told)
    }

    @Test
    fun `where nobody trusts its connection any more the missing byte is asked for at once over another, also without room for it`() {
        val reader = begin().reads(MIB)
        val store = reader.store
        await("it rests") { store.rests }
        val next = host.sentTo
        store.askAnew()
        await("it is asked") { host.asked.size == 2 }
        await("it rests again") { store.rests }
        reader.reads(6 * MIB)
        assertEquals(listOf(0L, next), host.asked)
        // And in the middle of a load.
        host.pieceMs = 20
        reader.reads(3 * MIB)
        store.askAnew()
        await("it is asked") { host.asked.size == 3 }
        reader.reads(6 * MIB)
        assertEquals(3, host.asked.size)
    }

    @Test
    fun `while it sleeps that waits until somebody is back`() {
        val reader = begin().reads(MIB)
        await("it rests") { reader.store.rests }
        val next = host.sentTo
        reader.store.sleep()
        reader.store.askAnew()
        await("nobody is there") { host.openNow == 0 }
        Thread.sleep(50)
        assertEquals(1, host.asked.size)
        reader.store.goOn()
        await("it is asked") { host.asked.size == 2 }
        assertEquals(next, host.asked.last())
    }

    @Test
    fun `a server that refuses for a while is asked again meanwhile, and what is here plays on`() {
        host.breaksAt += 3 * MIB
        host.refusalsThen += List(20) { Errors.status(403) }
        val reader = begin().reads(2 * MIB)
        await("it is asked again") { host.asked.size > 5 }
        reader.reads(6 * MIB)
        assertEquals(List(21) { 3 * MIB }, host.asked.drop(1))
    }

    @Test
    fun `an error that counts comes where the film breaks off, as it was, and another try asks again`() {
        host.breaksAt += 3 * MIB
        val gone = Errors.status(404)
        host.refusalsThen += gone
        val reader = begin()
        await("it has failed") { host.asked.size == 2 }
        reader.reads(3 * MIB)
        assertSame(gone, assertThrows(IOException::class.java) { reader.next() })
        assertSame(gone, outage.hasCounted)
        assertEquals("nobody asks again by itself", 2, host.asked.size)
        reader.goTo(3 * MIB).reads(MIB)
        assertEquals(3, host.asked.size)
    }

    @Test
    fun `whoever jumps away from a server that is silent doesn't wait for it`() {
        host.silentAt = 2 * MIB
        val reader = begin().reads(2 * MIB)
        host.silentAt = 35 * MIB
        reader.goTo(30 * MIB).reads(MIB)
        assertEquals(listOf(0L, 30 * MIB), host.asked)
    }

    @Test
    fun `a jump ends the wait for a server that refuses`() {
        host.breaksAt += 2 * MIB
        host.refusalsThen += Errors.status(429, "Retry-After" to "30")
        val reader = begin().reads(2 * MIB)
        await("it waits") { host.asked.size == 2 }
        val sinceNs = System.nanoTime()
        reader.goTo(30 * MIB).reads(MIB)
        assertTrue(System.nanoTime() - sinceNs < 5_000_000_000)
    }

    @Test
    fun `after a long rest it lets go of the connection, and asks for the missing byte when it goes on`() {
        val reader = begin(longestRestMs = 50)
        await("it has let go") { reader.store.rests && host.openNow == 0 }
        val had = host.sentTo
        Thread.sleep(100)
        assertEquals("nobody asks without a reason", 1, host.asked.size)
        reader.store.goOn()
        await("it asks at once") { host.asked.size == 2 }
        assertEquals(had, host.asked.last())
        await("it lets go again") { host.openNow == 0 }
        assertEquals("there is no room for more", had, host.sentTo)
        reader.reads(6 * MIB)
        assertEquals("$had", had, host.asked[1])
    }

    @Test
    fun `while nobody is there it has no connection, and what is here stays`() {
        val reader = begin().reads(MIB)
        await("it rests") { reader.store.rests }
        reader.store.sleep()
        await("it lets go") { host.openNow == 0 }
        val asked = host.asked.size
        reader.reads(500 * KIB)
        assertEquals(asked, host.asked.size)
        reader.goTo(reader.at).reads(6 * MIB)
        assertEquals(asked + 1, host.asked.size)
    }

    @Test
    fun `where the server ends too early the film does too, and another try asks again`() {
        host.endsAt = 5 * MIB
        val reader = begin().reads(5 * MIB)
        assertEquals(C.RESULT_END_OF_INPUT, reader.next())
        Thread.sleep(50)
        assertEquals("once", 1, host.asked.size)
        host.endsAt = Long.MAX_VALUE
        reader.goTo(5 * MIB).reads(MIB)
        assertEquals(2, host.asked.size)
    }

    @Test
    fun `where the storage fails the film goes on without a store`() {
        for (failsAfter in listOf(0, 10, 70)) {
            host.asked.clear()
            val room = object : HeapRoom(size.slotBytes, size.slots) {
                var writes = 0

                override fun write(slot: Int, at: Int, bytes: ByteArray, count: Int) {
                    if (++writes > failsAfter) throw IOException("No space left on device")
                    super.write(slot, at, bytes, count)
                }
            }
            val reader = begin(room = room).reads(FILM)
            assertEquals("after $failsAfter", 2, host.asked.size)
            reader.store.close()
            await("it has ended") { host.openNow == 0 }
        }
    }

    @Test
    fun `what can't be read from the storage any more is asked for again`() {
        val room = object : HeapRoom(size.slotBytes, size.slots) {
            override fun read(slot: Int, at: Int, bytes: ByteArray, offset: Int, count: Int) {
                if (at > 1_000) throw IOException("I/O error")
                super.read(slot, at, bytes, offset, count)
            }
        }
        begin(room = room).reads(10 * MIB)
        assertEquals(2, host.asked.size)
    }

    @Test
    fun `where memory is short it keeps what comes next`() {
        val reader = begin().reads(4 * MIB)
        await("it rests") { reader.store.rests }
        val had = host.sentTo
        reader.store.shrinkTo(4 * MIB)
        val asked = host.asked.size
        reader.reads(MIB)
        assertEquals("it was here", asked, host.asked.size)
        reader.reads(10 * MIB)
        assertTrue("${host.asked}", host.asked.size <= asked + 1 && host.asked.last() < had)
    }

    @Test
    fun `another player goes on with what is here, and the last one is told off`() {
        val first = begin().reads(2 * MIB)
        await("it rests") { first.store.rests }
        val next = Reader(first.store, way(), 0).goTo(0).reads(3 * MIB)
        assertThrows(InterruptedIOException::class.java) { first.next() }
        next.reads(MIB)
        assertEquals(1, host.asked.size)
    }

    @Test
    fun `whoever reads the index once more loses nothing of what lies ahead, nor the connection`() {
        val first = begin()
        await("it rests") { first.store.rests }
        first.goTo(20 * MIB).reads(2 * MIB)
        await("it rests again") { first.store.rests }
        assertEquals(listOf(0L, 20 * MIB), host.asked)
        val next = Reader(first.store, way(), 0).goTo(0).reads(500)
        Thread.sleep(50)
        assertEquals("what is missing of the beginning isn't needed yet", 2, host.asked.size)
        next.goTo(21 * MIB).reads(5 * MIB)
        assertEquals("over the same connection", 2, host.asked.size)
    }

    @Test
    fun `nor where the connection that was to come by the index breaks before it is there`() {
        val reader = begin().goTo(25 * MIB).reads(MIB)
        await("it rests") { reader.store.rests && host.asked.size == 2 }
        val had = host.sentTo
        host.breaksAt += had
        reader.goTo(FILM - 700 * KIB).reads(700 * KIB)
        assertEquals(listOf(0L, 25 * MIB, FILM - 700 * KIB), host.asked)
        reader.goTo(26 * MIB).reads(had - 26 * MIB)
        assertTrue("only what is missing: ${host.asked}", host.asked.drop(3).all { it == had })
    }

    @Test
    fun `the next open goes on with what the last one has left, and asks for the missing byte over its own connection`() {
        val first = begin().reads(MIB).goTo(20 * MIB).reads(2 * MIB)
        await("it rests") { first.store.rests && host.asked.size == 2 }
        val had = host.sentTo
        first.store.leave(outage)
        await("it hangs up") { host.openNow == 0 }
        assertThrows(InterruptedIOException::class.java) { first.next() }
        val other = outage()
        val next = Reader(first.store, way(other), 0).goTo(0).reads(MIB)
        // The last one's word may come late.
        first.store.leave(outage)
        next.goTo(21 * MIB).reads(MIB)
        assertTrue("${host.asked}", host.asked.drop(2).all { it == had })
        next.reads(5 * MIB)
        assertEquals(listOf(0L, 20 * MIB, had), host.asked)
    }

    @Test
    fun `the next open doesn't wait for the last one's connection, whatever has become of that`() {
        host.silentAt = 3 * MIB
        val first = begin().reads(3 * MIB)
        val waits = first.waits()
        // For the connections that come. This one stays silent.
        host.silentAt = Long.MAX_VALUE
        val next = Reader(first.store, way(outage()), 0).goTo(0).reads(MIB)
        waits.join(5_000)
        assertTrue("the last one is told off", !waits.isAlive)
        next.reads(4 * MIB)
        assertEquals(3 * MIB, host.asked.last())
    }

    @Test
    fun `what is missing is asked for without a condition, whatever Media3 has asked for, and nobody hears of a mark`() {
        val reader = begin().reads(MIB)
        assertEquals(null, reader.store.headers["ETag"])
        reader.goTo(30 * MIB, "If-Range" to "\"1a2b\"", "X-Key" to "7").reads(3 * MIB)
        reader.goTo(10 * MIB, "if-range" to "\"1a2b\"").reads(3 * MIB)
        assertEquals(3, host.asked.size)
        assertEquals(emptyList<String>(), host.conditions)
    }

    /** Whoever resumes a film reads its beginning up to where that names the index, that, and then on in the middle. */
    private fun resumed(size: StoreSize): Reader {
        // Never any more: on a busy Mac the first connection would go on before the reader has left it.
        host.startGives = 200 * KIB
        val reader = begin(size = size).reads(1_000)
        await("no more comes") { host.sentTo == 200 * KIB }
        host.gives = FILM - 600 * KIB
        reader.goTo(FILM - 700 * KIB).reads(1_000)
        await("no more comes") { host.sentTo == FILM - 600 * KIB }
        host.gives = Long.MAX_VALUE
        reader.goTo(20 * MIB).reads(MIB)
        await("it rests") { reader.store.rests }
        assertEquals(listOf(0L, FILM - 700 * KIB, 20 * MIB), host.asked)
        return reader
    }

    @Test
    fun `a player that is built anew leaves the connection of the film that it goes on with`() {
        for (size in listOf(size, inMemory)) {
            host.asked.clear()
            val first = resumed(size)
            val next = Reader(first.store, way(), 0).goTo(0).reads(100 * KIB)
            next.goTo(FILM - 700 * KIB).reads(50 * KIB)
            Thread.sleep(50)
            assertEquals("what is missing of both isn't needed", 3, host.asked.size)
            assertTrue("the film is still there", next.store.peek(21 * MIB, ByteArray(1), 0, 1) == 1)
            next.goTo(21 * MIB).reads(5 * MIB)
            assertEquals("over the same connection", 3, host.asked.size)
            next.store.close()
            await("it has ended") { host.openNow == 0 }
        }
    }

    @Test
    fun `who does want the beginning gets it, and with it all that follows`() {
        val resumed = resumed(size)
        // Whoever reads is through with the beginning before the first piece behind it is here.
        host.pieceMs = 20
        val reader = resumed.goTo(0).reads(3 * MIB)
        assertEquals("over one connection", 200 * KIB, host.asked.last())
        reader.goTo(FILM - 700 * KIB).reads(700 * KIB)
        assertEquals(listOf(200 * KIB, FILM - 600 * KIB), host.asked.takeLast(2))
        assertEquals(5, host.asked.size)
    }

    @Test
    fun `in memory hardly anything stays behind whoever reads, and all of it is counted`() {
        val reader = begin(size = inMemory)
        await("it rests") { reader.store.rests }
        assertTrue("${reader.store.heldBytes}", reader.store.heldBytes in 4 * MIB..8 * MIB)
        reader.goTo(MIB).reads(9 * MIB)
        // What lies behind goes as soon as more comes, and until then it is in nobody's way.
        val sent = host.sentTo
        while (host.sentTo == sent) reader.reads(256 * KIB)
        await("it rests again") { reader.store.rests }
        val kept = (1L..9 * MIB / (256 * KIB)).count { reader.store.peek(reader.at - it * 256 * KIB, ByteArray(1), 0, 1) == 1 }
        assertTrue("$kept slots are behind it", kept in 2..4)
        reader.store.close()
        await("it has ended") { host.openNow == 0 }
        assertEquals("only memory counts", 0L, begin().reads(MIB).store.heldBytes)
    }

    @Test
    fun `whoever goes elsewhere while the old connection is closed is asked for that place alone`() {
        val reader = begin().reads(MIB)
        await("it rests") { reader.store.rests }
        val closes = AtomicBoolean(true)
        host.whenClosed = { if (closes.getAndSet(false)) reader.goTo(10 * MIB) }
        val waits = reader.goTo(30 * MIB).waits()
        await("it is closed") { host.openNow == 0 }
        waits.join()
        reader.reads(3 * MIB)
        assertEquals(listOf(0L, 10 * MIB), host.asked)
    }

    @Test
    fun `a word that comes late says nothing about whoever is back by then`() {
        val reader = begin().reads(MIB)
        val who = reader.store.reader
        reader.goTo(2 * MIB)
        reader.store.sleep(who)
        assertTrue("nor does it close the film", !reader.store.closeFor(who))
        reader.reads(8 * MIB)
        assertEquals(1, host.asked.size)
        assertTrue(reader.store.closeFor(reader.store.reader))
        assertEquals("there is nothing to open any more", null, reader.store.open(DataSpec(FakeHost.FILM), way()))
    }

    @Test
    fun `how long another connection takes is known from the last one, where the first answer lay on the device`() {
        host.answersAfterMs = 1_000
        host.pieceMs = 5
        val reader = begin(tookMs = 0).goTo(30 * MIB).reads(MIB)
        reader.goTo(host.sentTo + 2 * MIB).reads(100 * KIB)
        assertEquals(listOf(0L, 30 * MIB), host.asked)
    }

    @Test
    fun `where another file lies there by now the film ends with that, and one that grows goes on`() {
        for ((says, breaks) in listOf(5 * MIB to true, FILM + 7 to false)) {
            val by = object : FakeHost(says) {}
            val reader = begin().reads(MIB)
            await("it rests") { reader.store.rests }
            val had = host.sentTo
            val next = Reader(reader.store, way(outage(), by), 0).goTo(MIB).reads(had - MIB)
            if (breaks) {
                val error = assertThrows(IOException::class.java) { next.next() }
                assertEquals(FailureKindMessage.EXPIRED, failureOf(error).kind)
            } else {
                next.reads(MIB)
            }
            assertEquals(setOf(had), by.asked.toSet())
            next.store.close()
            await("it has ended") { host.openNow + by.openNow == 0 }
            host.asked.clear()
        }
    }

    private val otherLink = Uri.parse("https://mirror.example/film.mp4")

    /** The same film from [by], as somebody has it who has just looked whether it is that. */
    private fun Reader.goesOnFrom(by: FakeHost, at: Long): Boolean {
        val way = way(host = by)
        val source = way.source()
        source.open(DataSpec(otherLink, at, C.LENGTH_UNSET.toLong()))
        return store.goOnFrom(otherLink, way, source, at)
    }

    @Test
    fun `another link takes over in front of what is missing, and is asked from then on`() {
        host.breaksAt += 3 * MIB
        host.refusalsThen += List(1_000) { Errors.status(403) }
        val reader = begin().reads(MIB)
        await("it is refused") { host.asked.size > 2 }
        val piece = reader.store.piece(most = 100_000, least = 1)!!
        assertEquals(3 * MIB to 100_000, piece.end to piece.bytes.size)
        FakeHost.assertIsFilm(piece.place, piece.bytes)

        val other = FakeHost(FILM)
        assertTrue(reader.goesOnFrom(other, piece.end))
        await("the old one is closed") { host.openNow == 0 }
        val asked = host.asked.size
        reader.reads(6 * MIB)
        assertEquals("over the connection that it has", listOf(3 * MIB), other.asked)
        // Media3 still names the old one.
        reader.goTo(30 * MIB).reads(MIB)
        assertEquals(listOf(3 * MIB, 30 * MIB), other.asked)
        assertEquals("one at a time", 1, other.mostOpen)
        assertEquals("the old one is left alone", asked, host.asked.size)
        assertEquals(otherLink, reader.store.address)
        reader.store.close()
        await("it has ended") { other.openNow == 0 }
    }

    @Test
    fun `whoever has heard that the film breaks off is past help, until they open it anew`() {
        host.breaksAt += 3 * MIB
        host.refusalsThen += List(1_000) { Errors.status(404) }
        val reader = begin().reads(3 * MIB)
        val other = FakeHost(FILM)
        assertThrows(IOException::class.java) { reader.next() }
        assertTrue(!reader.goesOnFrom(other, 3 * MIB))
        reader.goTo(2 * MIB)
        assertTrue(reader.goesOnFrom(other, 3 * MIB))
        reader.reads(4 * MIB)
        assertEquals("over the connection that came with it", 2, other.asked.size)

        other.endsAt = 8 * MIB
        val last = begin(way = way(host = other)).reads(8 * MIB)
        assertEquals(C.RESULT_END_OF_INPUT, last.next())
        assertTrue("an early end is one too", !last.goesOnFrom(FakeHost(FILM), 8 * MIB))
    }

    @Test
    fun `a connection that comes at the wrong place is closed, and the right one is asked for`() {
        val reader = begin().reads(MIB)
        await("it rests") { reader.store.rests }
        val had = host.sentTo
        val other = FakeHost(FILM)
        assertTrue(reader.goesOnFrom(other, 20 * MIB))
        reader.reads(6 * MIB)
        assertEquals(listOf(20 * MIB, had), other.asked)
        assertTrue(reader.goesOnFrom(other, 20 * MIB))
        reader.store.close()
        await("whatever was given is closed with it") { other.openNow == 0 }
        assertTrue("and what is over takes no more", !reader.goesOnFrom(other, 20 * MIB))
        other.hangUp()
    }

    @Test
    fun `the next open is asked by its own link again`() {
        val reader = begin().reads(MIB)
        assertTrue(reader.goesOnFrom(FakeHost(FILM), 20 * MIB))
        reader.goTo(30 * MIB).reads(MIB)
        assertEquals(1, host.asked.size)
        val next = Reader(reader.store, way(outage()), 0).goTo(10 * MIB).reads(MIB)
        assertEquals(listOf(0L, 10 * MIB), host.asked)
        assertEquals(FakeHost.FILM, next.store.address)
    }

    @Test
    fun `where nothing is here in front of what is missing another piece tells of the film, and where all is, its last`() {
        val reader = begin().reads(2 * MIB)
        host.gives = 0
        reader.goTo(30 * MIB)
        val piece = reader.store.piece(most = 1_000, least = 1_000)!!
        FakeHost.assertIsFilm(piece.place, piece.bytes)
        assertEquals(null, reader.store.piece(most = 1_000, least = 1_001))
        host.gives = Long.MAX_VALUE
        reader.goTo(FILM - 1_000)
        reader.reads(1_000)
        assertEquals(FILM, reader.store.piece(most = 1_000, least = 1)!!.end)
    }

    @Test
    fun `whoever waits is let go when Media3 interrupts them, and when the film is over`() {
        host.gives = MIB
        val reader = begin().reads(MIB)
        val got = AtomicReference<Throwable>()
        fun waits() = thread { got.set(runCatching { reader.next() }.exceptionOrNull()) }
        val loader = waits()
        await("it waits") { loader.state in listOf(Thread.State.WAITING, Thread.State.TIMED_WAITING) }
        loader.interrupt()
        loader.join()
        assertTrue("${got.get()}", got.getAndSet(null) is InterruptedIOException)
        val last = waits()
        await("it waits") { last.state in listOf(Thread.State.WAITING, Thread.State.TIMED_WAITING) }
        reader.store.close()
        last.join(5_000)
        assertTrue("${got.get()}", got.get() is InterruptedIOException)
    }

    @Test
    fun `the pictures on the seek bar take what is here, and ask for nothing`() {
        val reader = begin().reads(2 * MIB)
        await("it rests") { reader.store.rests }
        val bytes = ByteArray(1_000)
        val count = reader.store.peek(3 * MIB - 500, bytes, 0, 1_000)
        assertTrue("$count", count in 1..1_000)
        FakeHost.assertIsFilm(3 * MIB - 500, bytes, count)
        assertEquals(0, reader.store.peek(30 * MIB, bytes, 0, 1_000))
        reader.reads(MIB)
        assertEquals(1, host.asked.size)
    }

    /** Whatever comes together, what is read is the film. */
    @Test
    fun `a viewer who jumps about on a bad server sees the right film`() = jumpsAbout(size)

    @Test
    fun `so it is where all of it is in memory`() = jumpsAbout(inMemory)

    private fun jumpsAbout(size: StoreSize) {
        for (seed in 1L..12) {
            val chance = Random(seed)
            host.breaksAt.clear()
            repeat(20) { host.breaksAt += (chance.nextDouble() * FILM).toLong() }
            // Short ones hide it where the thread rests although somebody waits.
            val longestRestMs = if (seed % 4 == 0L) 60_000 else seed * 5
            val reader = begin(lengthMs = if (seed % 3 == 0L) 0 else LENGTH_MS, longestRestMs = longestRestMs, size = size)
            repeat(60) {
                val place = when (chance.nextInt(4)) {
                    0 -> reader.at + chance.nextInt(2 * MIB.toInt())
                    1 -> reader.at - chance.nextInt(2 * MIB.toInt())
                    2 -> FILM - chance.nextInt(MIB.toInt()) - 1
                    else -> (chance.nextDouble() * FILM).toLong()
                }.coerceIn(0, FILM - 1)
                reader.goTo(place).reads(minOf(FILM - place, chance.nextInt(700 * KIB.toInt()).toLong()))
                if (chance.nextInt(15) == 0) reader.store.sleep()
                if (chance.nextInt(40) == 0) reader.store.shrinkTo((3 + chance.nextInt(5)) * MIB)
            }
            reader.store.close()
            await("it has ended") { host.openNow == 0 }
        }
    }
}
