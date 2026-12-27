package dev.akash.skyplayer.store

import dev.akash.skyplayer.MainClock
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.SkyPlayer
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.FAILED
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val GIB = 1L shl 30
private const val MINUTE_MS = 60_000L

/** What is loaded of the film that was closed last. */
@RunWith(RobolectricTestRunner::class)
internal class KeptFilmTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()

    @get:Rule
    val folder = TemporaryFolder()

    /** The main thread's own clock stands still while the device sleeps, and the other goes on. */
    private val clock = object : MainClock {
        override var nowMs = 5 * MINUTE_MS
        private var awakeMs = 0L
        val due = mutableMapOf<Runnable, Long>()

        override fun later(delayMs: Long, what: Runnable) {
            due[what] = awakeMs + delayMs
        }

        override fun cancel(what: Runnable) {
            due -= what
        }

        fun pass(ms: Long) = repeat((ms / 1_000).toInt()) {
            nowMs += 1_000
            awakeMs += 1_000
            for (what in due.filterValues { it <= awakeMs }.keys) {
                due -= what
                what.run()
            }
        }
    }
    private var freeBytes = 20 * GIB
    private val kept = KeptFilm(clock) { freeBytes }

    /** Somebody plays a film with [player], and closes it. */
    private fun closed(player: Any, isMemory: Boolean = false): FilmStore {
        kept.take(player)?.close()
        val film = playedFilm(folder.root, isMemory)
        return film.store!!.also { kept.keep(film, closer = player) }
    }

    @Test
    fun `it stays for ten minutes, and whoever opens a film within them gets it`() {
        val store = closed(player = 1)
        clock.pass(9 * MINUTE_MS)
        assertTrue(!store.isGone && kept.diskBytes > 0)
        val left = kept.take(2)!!
        assertEquals("nobody looks after it any more", emptyMap<Runnable, Long>(), clock.due)
        assertEquals(0, kept.diskBytes)
        clock.pass(9 * MINUTE_MS)
        assertTrue(!store.isGone)

        kept.keep(left, closer = 2)
        clock.pass(10 * MINUTE_MS)
        assertTrue(store.isGone)
        assertNull(kept.take(3))
        assertEquals(emptyMap<Runnable, Long>(), clock.due)
    }

    @Test
    fun `the time while the device sleeps counts`() {
        val store = closed(player = 1)
        clock.nowMs += 60 * MINUTE_MS
        assertNull("also for whoever is there before the next look", kept.take(2))
        assertTrue(store.isGone)
        val next = closed(player = 3)
        clock.nowMs += 60 * MINUTE_MS
        clock.pass(MINUTE_MS)
        assertTrue(next.isGone)
    }

    @Test
    fun `it goes when the storage is short, at once and later`() {
        val store = closed(player = 1)
        clock.pass(MINUTE_MS)
        assertTrue(!store.isGone)
        freeBytes = GIB
        clock.pass(MINUTE_MS)
        assertTrue(store.isGone)
        assertTrue(closed(player = 2).isGone)
    }

    @Test
    fun `there is never more than one, and none beside a film that plays`() {
        kept.take(1)
        val (first, second) = List(2) { playedFilm(folder.root) }
        val (firsts, seconds) = listOf(first.store!!, second.store!!)
        kept.take(2)
        kept.keep(first, closer = 1)
        assertTrue("the second one was opened before the first was closed", firsts.isGone)
        kept.keep(second, closer = 2)
        assertTrue(!seconds.isGone)
        // Nothing of this one is a file.
        kept.take(3)!!.close()
        kept.keep(null, closer = 3)
        assertNull(kept.take(4))
    }

    @Test
    fun `what takes memory goes, and all of it goes when nobody is to find it any more`() {
        assertTrue(closed(player = 1, isMemory = true).isGone)
        val store = closed(player = 2)
        kept.forget()
        assertTrue(store.isGone)
        assertNull(kept.take(3))
    }

    // From here on whole players: the app lets go of one with its page, and makes another for the next.

    private val links = RunsOut(net, bench)

    private fun next(startMs: Long, uri: String = net.origin.at(OLD)) = SkyPlayer(bench.tools, bench.sink).also {
        it.open(bench.request(openId = 2, startMs, isLocal = false, uri = uri))
    }

    private fun playsOn(isSo: () -> Boolean = { true }) =
        bench.runUntil("it plays") { bench.now.openId == 2L && bench.now.playing && isSo() }

    /** Plays all of the film, and closes it. Gives what there is of it. */
    private fun closes(): FilmStore {
        links.hasRunOut.set(false)
        links.open(openId = 1, OLD)
        bench.runUntil(ENDED)
        return links.stores.single()!!.also { bench.player.release() }
    }

    private val otherFilm = longFilm(clusters = 24).bytes
    private fun servesOther() = net.origin.on("/other") { Origin.part(otherFilm, it).build() }

    @Test
    fun `a film that is closed and opened again is asked what it is, and for nothing that is here`() {
        val store = closes()
        assertTrue(!store.isGone)
        val asked = links.asked(OLD).size
        val player = next(startMs = 30_000)
        playsOn()
        assertTrue("${bench.now}", bench.now.positionMs in 28_000..36_000)
        assertSame(store, links.stores.last())
        bench.runUntil(ENDED)
        assertEquals(listOf("bytes=0-${links.telling - 1}"), net.origin.askedFor(OLD).drop(asked).map { it.headers["Range"] })
        player.release()
    }

    @Test
    fun `so is one that has failed before it was closed`() {
        links.open(openId = 1, OLD)
        bench.runUntil(FAILED)
        val store = links.stores.single()
        bench.player.release()
        bench.pass(60_000)
        links.hasRunOut.set(false)
        val asked = links.asked(OLD).size
        val player = next(startMs = 30_000)
        bench.runUntil(ENDED)
        assertEquals(listOf(0, links.end), links.asked(OLD).drop(asked))
        assertSame(store, links.stores.last())
        player.release()
    }

    private fun storeThreads() = Thread.getAllStackTraces().keys.filter { it.name == "SkyPlayer store" }.toSet()

    @Test
    fun `while it is kept it has no connection, and nothing is loaded`() {
        val others = storeThreads()
        links.open(openId = 1, OLD)
        bench.runUntil("it plays") { bench.now.playing }
        val store = links.stores.single()!!
        bench.player.release()
        bench.runUntil("no connection is in use") { net.appClient.connectionPool.run { connectionCount() == idleConnectionCount() } }
        val asked = links.asked(OLD).size
        bench.pass(5 * MINUTE_MS)
        assertEquals(asked, links.asked(OLD).size)
        assertTrue("it is still here", !store.isGone)
        assertEquals(setOf(Thread.State.WAITING), (storeThreads() - others).map { it.state }.toSet())
    }

    @Test
    fun `another film doesn't get it, and it is gone then`() {
        val store = closes()
        servesOther()
        val player = next(startMs = 0, uri = net.origin.at("/other"))
        playsOn { store.isGone }
        assertTrue(store !== links.stores.last())
        player.release()
    }

    /** Plays an episode whose beginning was loaded ahead, and closes it. Gives what there is of it. */
    private fun closesEpisode(episode: OpenRequest): FilmStore {
        links.hasRunOut.set(false)
        links.open(openId = 1, OLD)
        bench.openNetwork = { net.open(it, diskCacheBytes = 100_000_000) }
        bench.runUntil("it plays") { bench.now.playing }
        bench.player.preload(episode.source, episode.budget)
        bench.runUntil("the next one is asked for") { net.origin.askedFor("/other").isNotEmpty() }
        bench.runUntil("it is ready") { Thread.getAllStackTraces().keys.none { it.isAlive && it.name == "ExoPlayer:Playback" } }
        bench.player.open(episode)
        playsOn()
        bench.runUntil(ENDED)
        return links.stores.last()!!.also { bench.player.release() }
    }

    @Test
    fun `an episode whose beginning was loaded ahead is taken up like any other, and not where it has changed`() {
        servesOther()
        val episode = bench.request(openId = 2, startMs = 0, isLocal = false, uri = net.origin.at("/other"))
            .run { copy(budget = budget.copy(diskCacheBytes = 1)) }
        val store = closesEpisode(episode)
        fun again(openId: Long) = SkyPlayer(bench.tools, bench.sink).run {
            open(episode.copy(openId = openId))
            bench.runUntil("it is over") { bench.now.openId == openId && bench.now.state == ENDED }
            links.stores.last()!!.also { release() }
        }
        val asked = net.origin.askedFor("/other").size
        assertSame(store, again(openId = 3))
        assertEquals(listOf("bytes=0-${links.telling - 1}"), net.origin.askedFor("/other").drop(asked).map { it.headers["Range"] })

        val changed = longFilm(clusters = 26).bytes
        net.origin.on("/other") { Origin.part(changed, it).build() }
        SkyPlayer(bench.tools, bench.sink).run {
            open(episode.copy(openId = 4))
            bench.runUntil("it is over") { bench.now.openId == 4L && bench.now.state == ENDED }
            val first = ByteArray(links.telling)
            val count = links.stores.last()!!.also { assertEquals(changed.size.toLong(), it.filmBytes) }.peek(0, first, 0, first.size)
            assertArrayEquals(changed.copyOf(count), first.copyOf(count))
            release()
        }
        assertTrue(store.isGone)
    }

    @Test
    fun `a stop lets go of it at once, as ever`() {
        links.hasRunOut.set(false)
        links.open(openId = 1, OLD)
        bench.runUntil("it plays") { bench.now.playing }
        bench.player.stop()
        assertEquals(0, links.stores.single()!!.peek(0, ByteArray(1), 0, 1))
        bench.player.release()
        assertNull(bench.tools.kept.take(this))
    }
}
