package dev.akash.skyplayer.store

import android.app.ActivityManager
import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSpec
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.Tools
import dev.akash.skyplayer.buffer.byteBudgetOf
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.pigeon.BudgetMessage
import java.io.IOException
import java.io.InterruptedIOException
import kotlin.concurrent.thread
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val MIB = 1L shl 20

@RunWith(RobolectricTestRunner::class)
internal class StoreSourceTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val outage = Outage(isTorrent = false, { 0 }).apply { pictures(areThere = true) }
    private val size = StoreSize(
        isMemory = false,
        roomBytes = 8 * MIB,
        slotBytes = MIB.toInt() / 4,
        headBytes = MIB,
        tailBytes = MIB,
        aheadMs = 60_000,
        media3Bytes = 0,
    )
    private val films = mutableListOf<StoredFilm>()

    private fun film(size: StoreSize = this.size, last: StoredFilm? = null) =
        StoredFilm(size, folder.root, last).also { films += it }

    /** What an open has left that has played the first 3 MiB of a film from [host]. */
    private fun left(host: FakeHost): StoredFilm = film().also {
        val source = source(it, host)
        source.open(from(0))
        await("it rests") { it.store!!.rests }
        // Nothing would stay behind whoever reads as long as nobody knows how long the film is.
        it.lengthMs = 120_000
        source.reads(0, 3 * MIB.toInt())
        source.close()
        it.leave(outage)
        await("it hangs up") { host.openNow == 0 }
    }

    /** The same film at another address, or another film where [change] makes it one. */
    private fun mirror(bytes: Long = 20 * MIB, change: (Long) -> Byte = { FakeHost.byteAt(it) }) = object : FakeHost(bytes) {
        override fun at(place: Long) = change(place)
    }

    private val otherOutage = Outage(isTorrent = false, { 0 }).apply { pictures(areThere = true) }
    private val otherLink: Uri = Uri.parse("https://mirror.example/film.mp4")
    private fun next(film: StoredFilm, host: FakeHost, interceptor: String? = null) =
        StoreSource(film, Way(host, otherOutage, host::hangUp, interceptor = interceptor))
    private fun source(film: StoredFilm, host: FakeHost) = StoreSource(film, Way(host, outage, host::hangUp))
    private fun from(place: Long, length: Long = C.LENGTH_UNSET.toLong()) = DataSpec(FakeHost.FILM, place, length)

    private fun StoreSource.reads(from: Long, count: Int) {
        val bytes = ByteArray(count)
        var got = 0
        while (got < count) got += read(bytes, got, count - got).also { assertTrue("$it at $got", it > 0) }
        FakeHost.assertIsFilm(from, bytes)
    }

    @After
    fun `all is closed`() = films.forEach(StoredFilm::close)

    @Test
    fun `the first request is its own, and all others are asked of the store`() {
        val host = FakeHost(20 * MIB)
        val film = film()
        val source = source(film, host)
        assertNull(film.store)
        assertEquals(20 * MIB, source.open(from(0)))
        assertNotNull(film.store)
        source.reads(0, 1_000)
        assertEquals(FakeHost.FILM to "video/mp4", source.uri to source.responseHeaders["Content-Type"]?.single())
        source.close()
        assertEquals("the store goes on", 1, host.openNow)
        val next = source(film, host)
        assertEquals(20 * MIB - 5_000, next.open(from(5_000)))
        next.reads(5_000, 1_000)
        assertEquals(FakeHost.FILM to "video/mp4", next.uri to next.responseHeaders["Content-Type"]?.single())
        assertEquals(1, host.asked.size)
    }

    @Test
    fun `what Media3 holds by itself, or what doesn't say how much it is, goes past the store`() {
        val small = FakeHost(8 * MIB - 1)
        val unsure = object : FakeHost(20 * MIB) {
            override val says get() = C.LENGTH_UNSET.toLong()
        }
        for (host in listOf(small, unsure)) {
            val film = film()
            val source = source(film, host)
            source.open(from(0))
            source.reads(0, 100_000)
            assertNull(film.store)
            source.close()
            assertEquals("its connection is closed with it", 0, host.openNow)
        }
    }

    @Test
    fun `a part of the film ends where it was to end, and behind the film there is nothing`() {
        val film = film()
        val source = source(film, FakeHost(20 * MIB))
        source.open(from(0))
        source.close()
        assertEquals(1_000, source.open(from(3_000, length = 1_000)))
        source.reads(3_000, 1_000)
        assertEquals(C.RESULT_END_OF_INPUT, source.read(ByteArray(10), 0, 10))
        assertEquals(0, source.open(from(20 * MIB)))
        assertEquals(C.RESULT_END_OF_INPUT, source.read(ByteArray(10), 0, 10))
        val error = assertThrows(IOException::class.java) { source.open(from(20 * MIB + 1)) }
        assertTrue("$error", DataSourceException.isCausedByPositionOutOfRange(error))
    }

    @Test
    fun `where no store can be made it plays without`() {
        val taken = StoredFilm(size, folder.newFile("not a folder")).also { films += it }
        val host = FakeHost(20 * MIB)
        val source = source(taken, host)
        source.open(from(0))
        source.reads(0, 100_000)
        assertNull(taken.store)
        source.close()
        assertEquals(0, host.openNow)
    }

    @Test
    fun `nobody makes a store any more when the film is over`() {
        val film = film()
        film.close()
        val host = FakeHost(20 * MIB)
        val source = source(film, host)
        source.open(from(0))
        assertNull(film.store)
        source.close()
    }

    @Test
    fun `the same address again asks nobody for what the last open has left`() {
        val host = FakeHost(20 * MIB)
        val last = left(host)
        val had = host.sentTo
        val store = last.store
        val film = film(last = last)
        val source = next(film, host)
        assertEquals(20 * MIB, source.open(from(0)))
        assertSame(store, film.store)
        source.reads(0, 5 * MIB.toInt())
        source.reads(5 * MIB, 3 * MIB.toInt())
        assertEquals(listOf(0L, had), host.asked)
    }

    /** What was left of a film that was closed. */
    private fun closed(host: FakeHost): Pair<StoredFilm, FilmStore> = left(host).let { film ->
        val store = film.store!!
        film.handOver()!!.also { films += it } to store
    }

    @Test
    fun `where the film was closed its server shows first that it still has it, and that is a small answer`() {
        val host = FakeHost(20 * MIB)
        val (last, store) = closed(host)
        val had = host.sentTo
        host.changed = "Tue, 29 Dec 2026 08:00:00 GMT"
        val film = film(last = last)
        val source = next(film, host)
        assertEquals(20 * MIB, source.open(from(0)))
        assertSame(store, film.store)
        source.reads(0, 8 * MIB.toInt())
        assertEquals("all of it, what it is, and what is missing", listOf(0L, 0L, had), host.asked)
        assertEquals(size.tellingBytes.toLong(), host.askedBytes[1])
        assertTrue("one connection", host.mostOpen <= 1)

        // From then on nobody doubts it: after a failure the address is enough again.
        source.close()
        film.leave(otherOutage)
        await("it hangs up") { host.openNow == 0 }
        val again = film(last = film)
        source(again, host).open(from(0))
        assertEquals(3, host.asked.size)
    }

    @Test
    fun `another file at the address of a film that was closed is loaded from its start, and nothing of the two is mixed`() {
        val others = listOf<Pair<String, FakeHost>>(
            "as large" to mirror { if (it == 60_000L) 0 else FakeHost.byteAt(it) },
            "larger" to mirror(20 * MIB + 1),
            "smaller" to mirror(19 * MIB),
            "alike in front, but with another mark" to mirror { if (it > MIB) 0 else FakeHost.byteAt(it) }.apply { mark = "\"3c4d\"" },
            "alike in front, but younger" to mirror { if (it > MIB) 0 else FakeHost.byteAt(it) }
                .apply { changed = "Tue, 29 Dec 2026 09:00:00 GMT" },
        )
        for ((what, other) in others) {
            val (last, store) = closed(FakeHost(20 * MIB).apply { changed = "Tue, 29 Dec 2026 08:00:00 GMT" })
            val film = film(last = last)
            val source = next(film, other)
            assertEquals(what, other.filmBytes, source.open(from(0)))
            assertNotSame(what, store, film.store)
            assertEquals("$what: the last one is gone", 0, store.peek(0, ByteArray(1), 0, 1))
            val bytes = ByteArray(2 * MIB.toInt())
            var got = 0
            while (got < bytes.size) got += source.read(bytes, got, bytes.size - got)
            for (place in bytes.indices) if (other.at(place.toLong()) != bytes[place]) throw AssertionError("$what: at $place")
            source.close()
        }
    }

    @Test
    fun `a closed film at another address is known by its size and its first bytes, whatever that server's marks are`() {
        val host = FakeHost(20 * MIB)
        val (last, store) = closed(host)
        val had = host.sentTo
        val mirror = mirror().apply { mark = "\"another server\"" }
        val film = film(last = last)
        val source = next(film, mirror)
        source.open(DataSpec(otherLink))
        assertSame(store, film.store)
        source.reads(0, 8 * MIB.toInt())
        assertEquals(listOf(0L, had), mirror.asked)
    }

    @Test
    fun `marks that say another thing with each answer say nothing, and it is no matter whether one is weak`() {
        val host = FakeHost(20 * MIB)
        fun says(mark: String, time: String) {
            host.mark = mark
            host.changed = time
            host.date = time
        }
        says("\"1\"", "Tue, 29 Dec 2026 08:00:00 GMT")
        val (last, store) = closed(host)
        says("\"2\"", "Tue, 29 Dec 2026 09:00:00 GMT")
        val film = film(last = last)
        next(film, host).open(from(0))
        assertSame(store, film.store)

        val other = FakeHost(20 * MIB)
        val (others, othersStore) = closed(other)
        other.mark = "W/${other.mark}"
        val again = film(last = others)
        next(again, other).open(from(0))
        assertSame(othersStore, again.store)
    }

    @Test
    fun `where a closed film was found at another address that server's marks count from then on`() {
        val (last, store) = closed(FakeHost(20 * MIB))
        val mirror = mirror().apply { mark = "\"another server\"" }
        val film = film(last = last)
        next(film, mirror).open(DataSpec(otherLink))
        assertSame(store, film.store)
        mirror.mark = "\"another file\""
        val again = film(last = film.handOver())
        next(again, mirror).open(DataSpec(otherLink))
        assertNotSame(store, again.store)
        assertTrue(store.isGone)
    }

    @Test
    fun `whoever still opens a film that is closed makes no store of it, and leaves the kept one alone`() {
        var (last, store) = closed(FakeHost(20 * MIB))
        val late = listOf(FakeHost(20 * MIB) to FakeHost.FILM, FakeHost(20 * MIB) to otherLink, FakeHost(30 * MIB) to otherLink)
        for ((host, address) in late) {
            host.answersAfterMs = 300
            val film = film(last = last)
            val source = next(film, host)
            val opens = thread { source.open(DataSpec(address)) }
            await("it asks") { host.asked.isNotEmpty() }
            last = film.handOver()!!.also { films += it }
            opens.join()
            assertNull(film.store)
            assertTrue("$address", !store.isGone && store.isDoubted)
            source.close()
            await("it hangs up") { host.openNow == 0 }
        }
    }

    @Test
    fun `whoever still opens a film when the next one is opened makes no store of it, and leaves what that has alone`() {
        for (before in listOf(null, left(FakeHost(20 * MIB)))) {
            val store = before?.store
            val host = FakeHost(30 * MIB).apply { answersAfterMs = 300 }
            val film = film(last = before)
            val source = next(film, host)
            val opens = thread { source.open(DataSpec(otherLink)) }
            await("it asks") { host.asked.isNotEmpty() }
            film.leave(otherOutage)
            val next = film(last = film)
            opens.join()
            assertNull(film.store)
            source.close()
            await("it hangs up") { host.openNow == 0 }
            if (store == null) continue
            assertTrue(!store.isGone)
            assertSame(store, next.ofLast(FakeHost.FILM, Way(host, outage)))
        }
    }

    @Test
    fun `a film that is left asks for nothing more, although the next one has its store at once`() {
        val host = FakeHost(20 * MIB).apply { gives = MIB }
        val film = film()
        val source = source(film, host)
        source.open(from(0))
        source.reads(0, 1_000)
        source.close()
        film.leave(outage)
        film(last = film)
        await("it hangs up") { host.openNow == 0 }
        assertEquals(listOf(0L), host.asked)
    }

    @Test
    fun `a store that is begun as its film is closed asks for nothing, and nobody of then wakes it`() {
        val host = FakeHost(20 * MIB)
        val film = film()
        val store = film.make()!!
        val way = Way(host, outage, host::hangUp)
        val kept = film.handOver()!!.also { films += it }
        val answer = host.createDataSource()
        store.begin(answer, from(0), answer.open(from(0)), tookMs = 1, way)
        await("it hangs up") { host.openNow == 0 }
        assertThrows(InterruptedIOException::class.java) { store.open(from(12 * MIB), way) }
        Thread.sleep(300)
        assertEquals(listOf(0L), host.asked)
        assertTrue(kept.diskBytes < MIB)
    }

    @Test
    fun `a server that refuses to show the film doesn't lose what is here`() {
        val host = FakeHost(20 * MIB)
        val (last, store) = closed(host)
        val film = film(last = last)
        host.refusals += IOException("refused")
        val source = next(film, host)
        assertThrows(IOException::class.java) { source.open(from(0)) }
        source.close()
        source.open(from(0))
        assertSame(store, film.store)
        source.reads(0, MIB.toInt())
    }

    @Test
    fun `another address with the same film goes on with it, and is asked for what is missing`() {
        val host = FakeHost(20 * MIB)
        val last = left(host)
        val had = host.sentTo
        val mirror = mirror()
        val store = last.store
        val film = film(last = last)
        val source = next(film, mirror)
        assertEquals(20 * MIB, source.open(DataSpec(otherLink)))
        assertSame(store, film.store)
        source.reads(0, 8 * MIB.toInt())
        assertEquals("the old one is left alone", 1, host.asked.size)
        assertEquals("what it is, and what is missing", listOf(0L, had), mirror.asked)
        assertTrue("one connection", mirror.mostOpen <= 1)
        assertEquals(otherLink, film.store!!.address)
    }

    /** What an open has left that went on in the middle, and came by no more than [count] bytes of the film's beginning. */
    private fun leftWith(count: Long, host: FakeHost): StoredFilm = film().also {
        host.startGives = count
        val source = source(it, host)
        source.open(from(0))
        source.reads(0, 1_000)
        await("no more comes") { host.sentTo == count }
        source.close()
        // So far that nobody waits for the first connection.
        source.open(from(18 * MIB))
        source.reads(18 * MIB, 1_000)
        source.close()
        it.leave(outage)
        await("it hangs up") { host.openNow == 0 }
    }

    @Test
    fun `a film that was resumed has little of its beginning, and that is enough to know it by another address`() {
        for ((count, isKnown) in listOf(8L shl 10 to true, 3L shl 10 to false)) {
            val last = leftWith(count, FakeHost(20 * MIB))
            val store = last.store
            val film = film(last = last)
            val source = next(film, mirror())
            source.open(DataSpec(otherLink))
            assertEquals("$count bytes", isKnown, film.store === store)
            source.reads(0, 100_000)
            source.close()
        }
    }

    @Test
    fun `where another interceptor has its hands in it the address alone says nothing`() {
        val host = FakeHost(20 * MIB)
        val last = left(host)
        val had = host.sentTo
        val store = last.store
        val film = film(last = last)
        val source = next(film, host, interceptor = "7")
        source.open(from(0))
        assertSame("it is the same by its first bytes", store, film.store)
        source.reads(0, 8 * MIB.toInt())
        assertEquals(listOf(0L, 0L, had), host.asked)
    }

    @Test
    fun `whoever looks for the film's kind finds it, however they write the name, and no mark of the server's`() {
        val source = source(film(), FakeHost(20 * MIB))
        source.open(from(0))
        assertEquals(List(2) { listOf("video/mp4") }, listOf("Content-Type", "content-type").map(source.responseHeaders::get))
        assertNull(source.responseHeaders["ETag"])
    }

    @Test
    fun `another film is another film, whatever it has in common with the last one`() {
        val others = listOf(
            "as large" to mirror { if (it == 60_000L) 0 else FakeHost.byteAt(it) },
            "larger" to mirror(20 * MIB + 1),
            "of no size" to object : FakeHost(20 * MIB) {
                override val says get() = C.LENGTH_UNSET.toLong()
            },
        )
        for ((what, other) in others) {
            val last = left(FakeHost(20 * MIB))
            val store = last.store!!
            val film = film(last = last)
            val source = next(film, other)
            source.open(DataSpec(otherLink))
            assertNotSame(what, store, film.store)
            assertEquals("$what: the last one is gone", 0, store.peek(0, ByteArray(1), 0, 1))
            val bytes = ByteArray(100_000)
            var got = 0
            while (got < bytes.size) got += source.read(bytes, got, bytes.size - got)
            for (place in bytes.indices) assertEquals("$what: at $place", other.at(place.toLong()), bytes[place])
            assertEquals("$what: over one connection", listOf(0L), other.asked)
            source.close()
        }
    }

    @Test
    fun `an open that never got to its film leaves what the one before had left`() {
        val host = FakeHost(20 * MIB)
        val store = left(host).store
        val between = film(last = films.last())
        assertThrows(IOException::class.java) {
            next(between, mirror().apply { refusals += IOException("refused") }).open(DataSpec(otherLink))
        }
        between.leave(otherOutage)
        val film = film(last = between)
        source(film, host).open(from(0))
        assertSame(store, film.store)
    }

    @Test
    fun `memory goes while nobody is there, and there is another store at the return`() {
        val film = film(size.copy(isMemory = true, media3Bytes = MIB))
        val host = FakeHost(20 * MIB)
        val source = source(film, host)
        source.open(from(0))
        source.reads(0, 1_000)
        source.close()
        val first = film.store
        film.rest()
        await("it has gone") { film.store == null && host.openNow == 0 }
        source.open(from(0))
        source.reads(0, 1_000)
        assertTrue(film.store != null && film.store !== first)
        assertTrue(film.heldBytes > 0)
        assertTrue("half goes", film.giveBack())
        await("no more is left at last") { !film.giveBack() }
        source.reads(1_000, 3_000_000)
        source.close()
    }

    private fun leftInMemory(): StoredFilm = film(size.copy(isMemory = true)).also {
        val host = FakeHost(20 * MIB)
        val source = source(it, host)
        source.open(from(0))
        source.reads(0, 1_000)
        await("it rests") { it.store!!.rests }
        source.close()
        it.leave(outage)
        await("it hangs up") { host.openNow == 0 }
    }

    @Test
    fun `what the last film has in memory is there for the next one`() {
        val last = leftInMemory()
        val asked = BudgetMessage(
            maxBytes = 700 * MIB,
            minBufferMs = 15_000,
            maxBufferMs = 120_000,
            startBufferMs = 1_000,
            afterRebufferMs = 3_000,
            backBufferMs = 30_000,
            diskCacheBytes = 0,
        )
        val memory = ActivityManager.MemoryInfo().apply {
            totalMem = 1_900 * MIB
            availMem = 4 * 64 * MIB - last.heldBytes
        }
        val tools = Tools(ApplicationProvider.getApplicationContext())
        fun next(last: StoredFilm?) = tools.newStore(asked, byteBudgetOf(asked, 96 * MIB, memory.totalMem), true, memory, last)!!
        assertEquals(64 * MIB, next(last).also { films += it }.size.roomBytes)
        assertEquals(32 * MIB, next(last = null).size.roomBytes)
    }

    @Test
    fun `memory of the last open goes too, as long as the next one hasn't found its film`() {
        for (what in listOf(StoredFilm::rest, { it.giveBack() })) {
            val film = film(size.copy(isMemory = true), last = leftInMemory())
            assertTrue("it counts", film.heldBytes > 0)
            what(film)
            await("it has gone") { film.heldBytes == 0L }
            assertTrue("there is no more", !film.giveBack())
        }
    }
}
