package dev.akash.skyplayer

import android.util.Log
import dev.akash.skyplayer.net.InterceptorGone
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import java.io.IOException
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowLog

/** An open, from the call to whatever ends it. */
@RunWith(RobolectricTestRunner::class)
internal class SkyPlayerTest {
    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player

    private fun states() = bench.snapshots.map { it.state }

    /** How long the main thread was held up. */
    private fun millisOf(work: () -> Unit): Long {
        val begin = System.nanoTime()
        work()
        return TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - begin)
    }

    // Opening.

    @Test
    fun `an open is answered before anything is built, and then it plays`() {
        bench.open(openId = 1, startMs = 5_000)
        val first = bench.snapshots.single()
        assertEquals(PlaybackStateMessage.OPENING, first.state)
        assertEquals(listOf(1L, 5_000L), listOf(first.openId, first.positionMs))
        assertFalse(first.paused || first.playing)
        assertEquals(0, bench.builds.size)

        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(PlaybackStateMessage.READY, bench.now.state)
        assertEquals(1, bench.builds.size)
        assertTrue("${bench.now}", bench.now.positionMs in 5_000..6_000)
        assertEquals(60_000L, bench.now.durationMs)
        assertTrue(bench.now.isSeekable)
        // Until the first `ready` it opens, and is where it is to start.
        val opening = bench.snapshots.takeWhile { it.state != PlaybackStateMessage.READY }
        assertEquals(setOf(PlaybackStateMessage.OPENING to 5_000L), opening.map { it.state to it.positionMs }.toSet())
    }

    @Test
    fun `without autoPlay it gets ready, and waits`() {
        bench.open(openId = 1, autoPlay = false)
        assertTrue(bench.now.paused)
        bench.runUntil(PlaybackStateMessage.READY)
        assertTrue(bench.now.paused)
        assertFalse(bench.now.playing)
        assertFalse(bench.exo.playWhenReady)
    }

    @Test
    fun `calls made before the player is built take effect, and the last of each wins`() {
        val network = bench.hold()
        bench.openNetwork = { source -> bench.networkTo(source).also { network.await() } }
        bench.open(openId = 1, startMs = 1_000)
        player.pause()
        player.play()
        player.pause()
        player.setRate(1.5)
        player.setRate(2.0)
        player.setVolume(0.7)
        player.setVolume(0.3)
        player.seekTo(seekId = 1, positionMs = 5_000, keyframe = false)
        player.seekTo(seekId = 2, positionMs = 20_000, keyframe = false)
        // Each shows at once.
        bench.now.run {
            assertEquals(PlaybackStateMessage.OPENING, state)
            assertTrue(paused)
            assertEquals(listOf(2.0, 0.3), listOf(rate, volume))
            assertEquals(listOf(2L, 20_000L), listOf(seekId, positionMs))
        }
        assertEquals(listOf(1L to 5_000L, 2L to 20_000L), bench.snapshots.takeLast(2).map { it.seekId to it.positionMs })

        network.countDown()
        bench.runUntil(PlaybackStateMessage.READY)
        assertEquals(1, bench.builds.size)
        bench.exo.run {
            assertFalse(playWhenReady)
            assertEquals(2f, playbackParameters.speed)
            assertEquals(0.3f, volume)
            assertEquals(20_000L, currentPosition)
        }
        bench.now.run {
            assertTrue(paused)
            assertEquals(listOf(2.0, 0.3), listOf(rate, volume))
            assertEquals(20_000L, positionMs)
        }
        player.play()
        bench.runUntil("it plays") { bench.now.playing }
    }

    @Test
    fun `speed and volume outlive an open, and the pause doesn't`() {
        player.setRate(1.5)
        player.setVolume(0.5)
        bench.open(openId = 1)
        player.pause()
        bench.runUntil(PlaybackStateMessage.READY)
        bench.open(openId = 2)
        assertFalse(bench.now.paused)
        bench.runUntil("the second plays") { bench.now.openId == 2L && bench.now.playing }
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
        assertEquals(0.5f, bench.exo.volume)
        assertEquals(listOf(1.5, 0.5), listOf(bench.now.rate, bench.now.volume))
    }

    @Test
    fun `each call shows at once, in one snapshot`() {
        bench.open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        val calls = listOf<Pair<() -> Unit, (SnapshotMessage) -> Boolean>>(
            { player.pause() } to { it.paused && !it.playing },
            { player.play() } to { !it.paused },
            { player.setRate(1.5) } to { it.rate == 1.5 },
            // As it was asked for, not as the nearest number of half the size.
            { player.setRate(1.1) } to { it.rate == 1.1 },
            { player.setVolume(0.2) } to { it.volume == 0.2 },
            { player.setVolume(0.0) } to { it.volume == 0.0 },
        )
        for ((index, entry) in calls.withIndex()) {
            val (call, shows) = entry
            val said = bench.told.size
            call()
            assertEquals("call $index", said + 1, bench.told.size)
            assertTrue("call $index: ${bench.now}", shows(bench.now))
        }
    }

    // One open after another.

    @Test
    fun `two opens while the network is still being prepared build one player`() {
        val network = bench.hold()
        val asked = bench.hold()
        bench.openNetwork = { source ->
            asked.countDown()
            bench.networkTo(source).also { network.await() }
        }
        bench.open(openId = 1)
        asked.await()
        bench.open(openId = 2)
        val saidOfTheFirst = bench.told.size
        network.countDown()
        bench.runUntil(PlaybackStateMessage.READY)
        assertEquals(1, bench.builds.size)
        assertEquals(setOf(2L), bench.snapshots.drop(saidOfTheFirst).map { it.openId }.toSet())
        bench.runUntil("the first's way to its source is closed") { bench.openNetworks == 1 }
    }

    @Test
    fun `the next player gets the decoder after the last has let go of it, and nobody waits for that`() {
        val decoder = bench.hold()
        bench.open(openId = 1)
        bench.runUntil("the first plays") { bench.now.playing }
        bench.builds.single().picture.letsGo = decoder::await

        bench.open(openId = 2)
        assertEquals(PlaybackStateMessage.OPENING, bench.now.state)
        bench.idleUntil("the second has its way to the source") { "network" in player.stats().extra }
        assertEquals("the first still has the decoder", 1, bench.builds.size)

        decoder.countDown()
        bench.runUntil("the second plays") { bench.now.playing }
        assertEquals(listOf("1 has the decoder", "1 has let go", "2 has the decoder"), bench.happened)
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `a decoder that hangs is given up after five seconds, and the next open plays`() {
        val decoder = bench.hold()
        bench.open(openId = 1)
        bench.runUntil("the first plays") { bench.now.playing }
        val hangs = bench.exo.playbackLooper
        bench.builds.single().picture.letsGo = decoder::await

        bench.open(openId = 2)
        bench.idleUntil("the second has its way to the source") { "network" in player.stats().extra }
        bench.pass(2_000)
        // What comes meanwhile doesn't wait from the beginning.
        bench.open(openId = 3)
        bench.idleUntil("the third has its way to the source") { "network" in player.stats().extra }
        bench.pass(2_999)
        assertEquals(1, bench.builds.size)
        bench.pass(1)
        assertEquals(2, bench.builds.size)
        bench.runUntil("the third plays") { bench.now.openId == 3L && bench.now.playing }
        assertNotSame(hangs, bench.exo.playbackLooper)

        // When the decoder gets free after all, nobody minds.
        val said = bench.told.size
        decoder.countDown()
        bench.runUntil("the old thread has ended") { !hangs.thread.isAlive }
        bench.idle()
        assertTrue(bench.snapshots.drop(said).all { it.openId == 3L })
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `no call waits for a decoder that hangs`() {
        val decoder = bench.hold()
        bench.prepare = { it.picture.letsGo = decoder::await }
        val ends = listOf<() -> Unit>(player::stop, player::release, { bench.open(openId = 99) })
        // Media3 by itself waits for half a second each time.
        val took = (0..5).sumOf { turn ->
            bench.open(openId = turn + 1L)
            bench.runUntil("it is built") { player.playback?.exo != null }
            millisOf(ends[turn % ends.size]).also { bench.pass(5_000) }
        }
        assertTrue("$took ms", took < 1_500)
    }

    @Test
    fun `an open that throws has let go of what was open`() {
        bench.open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        val headers = object : AbstractMap<String, String>() {
            override val entries: Set<Map.Entry<String, String>> get() = throw IllegalStateException("no headers")
        }
        assertThrows(IllegalStateException::class.java) { player.open(bench.request(openId = 2, headers = headers)) }
        bench.runUntil("the first has let go") { bench.builds.single().picture.isReleased }
        assertEquals(0, bench.openNetworks)
        assertEquals(setOf(2L), bench.snapshots.takeLastWhile { it.openId != 1L }.map { it.openId }.toSet())
        assertEquals(PlaybackStateMessage.OPENING, bench.now.state)
    }

    @Test
    fun `nothing of an old open is heard, whatever still comes of it`() {
        val network = bench.hold()
        bench.openNetwork = {
            network.await()
            throw IOException("too late")
        }
        bench.open(openId = 1)
        bench.openNetwork = bench::networkTo
        bench.open(openId = 2)
        val said = bench.told.size
        network.countDown()
        bench.runUntil("the second plays") { bench.now.playing }
        assertEquals(setOf(2L), bench.snapshots.drop(said).map { it.openId }.toSet())
        assertFalse(PlaybackStateMessage.FAILED in states())
    }

    // Its end.

    @Test
    fun `a film that plays to its end says so`() {
        bench.playShortFilm(lengthMs = 300)
        bench.open(openId = 1)
        bench.runUntil(PlaybackStateMessage.ENDED)
        assertFalse(bench.now.playing)
        assertTrue("${bench.now}", bench.now.positionMs in 300..400)
    }

    @Test
    fun `a stop is no end, nor is another open`() {
        bench.open(openId = 1)
        bench.runUntil("the first plays") { bench.now.playing }
        bench.open(openId = 2)
        bench.runUntil("the second plays") { bench.now.openId == 2L && bench.now.playing }
        player.stop()
        bench.now.run {
            assertEquals(PlaybackStateMessage.IDLE, state)
            assertEquals(listOf(2L, 0L, 0L), listOf(openId, positionMs, durationMs))
            assertFalse(paused || playing || isSeekable)
        }
        bench.runUntil("both have let go") { bench.builds.all { it.picture.isReleased } }
        bench.pass(1_000)
        assertEquals(PlaybackStateMessage.IDLE, bench.now.state)
        assertFalse(PlaybackStateMessage.ENDED in states())
    }

    @Test
    fun `a stop while it opens ends that too`() {
        val network = bench.hold()
        val asked = bench.hold()
        bench.openNetwork = { source ->
            asked.countDown()
            bench.networkTo(source).also { network.await() }
        }
        bench.open(openId = 1)
        asked.await()
        player.stop()
        network.countDown()
        bench.runUntil("the way to the source is closed") { bench.openNetworks == 0 }
        bench.idle()
        assertEquals(0, bench.builds.size)
        assertEquals(PlaybackStateMessage.IDLE, bench.now.state)
    }

    @Test
    fun `it plays again after a stop`() {
        bench.open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        player.stop()
        bench.open(openId = 2)
        bench.runUntil("it plays again") { bench.now.openId == 2L && bench.now.playing }
    }

    // What goes wrong.

    @Test
    fun `a second error of Media3's own ends the open, and nothing in it is Media3's or the source's`() {
        bench.open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        bench.failForGood(IllegalStateException("https://host.test/film.mp4?token=secret"))

        // The snapshot comes before the event, and nothing after both.
        val event = bench.events.last()
        assertSame(event, bench.told.last())
        assertEquals(PlaybackStateMessage.FAILED, bench.now.state)
        assertFalse(bench.now.playing)
        assertEquals(EventKindMessage.FAILED, event.kind)
        assertEquals(FailureKindMessage.UNKNOWN, event.failureKind)
        assertEquals(false, event.recoverable)
        assertEquals(1L, event.openId)

        bench.runUntil("it has let go") { bench.builds.all { it.picture.isReleased } }
        assertNull(player.playback)
        assertEquals(0, bench.openNetworks)
        val words = event.message + ShadowLog.getLogs().joinToString { "${it.msg} ${it.throwable}" }
        assertFalse(words, words.contains("secret") || words.contains("host.test"))
        assertTrue(event.message!!, event.message!!.length in 10..80)

        bench.open(openId = 2)
        bench.runUntil("the next plays") { bench.now.openId == 2L && bench.now.playing }
    }

    @Test
    fun `a source whose extension is gone has expired`() {
        bench.openNetwork = { throw InterceptorGone() }
        bench.open(openId = 1)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(FailureKindMessage.EXPIRED, bench.events.single().failureKind)
    }

    @Test
    fun `whatever is thrown on the way to the player is a failure, and no crash`() {
        val ends = listOf<() -> Unit>(
            { bench.openNetwork = { throw IllegalStateException("https://host.test/secret") } },
            { bench.openNetwork = { throw NoClassDefFoundError("https://host.test/secret") } },
            {
                bench.openNetwork = bench::networkTo
                bench.newParts = { throw IllegalStateException("https://host.test/secret") }
            },
            { bench.newParts = { throw UnsatisfiedLinkError("https://host.test/secret") } },
        )
        for ((index, end) in ends.withIndex()) {
            end()
            val openId = index + 1L
            bench.open(openId)
            bench.runUntil("$openId has failed") { bench.now.openId == openId && bench.now.state == PlaybackStateMessage.FAILED }
            assertEquals(FailureKindMessage.UNKNOWN, bench.events.last().failureKind)
            assertEquals(0, bench.openNetworks)
        }
        val words = bench.events.joinToString { it.message!! } + ShadowLog.getLogs().joinToString { "${it.msg} ${it.throwable}" }
        assertFalse(words, words.contains("secret"))
        assertTrue(ShadowLog.getLogs().any { it.type >= Log.WARN })
    }

    // What it keeps.

    @Test
    fun `an open holds its way to the source until it is over`() {
        bench.open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(1, bench.openNetworks)
        assertEquals(mapOf("network" to "none", "budget" to "15.3 MiB"), player.stats().extra)
        player.stop()
        assertEquals(0, bench.openNetworks)
        assertEquals(emptyMap<String, String>(), player.stats().extra)
    }

    @Test
    fun `an answer that is still owed doesn't outlive the open`() {
        val answers = mutableListOf<Boolean>()
        for (end in listOf<() -> Unit>({ bench.open(openId = 2) }, player::stop, player::release)) {
            bench.open(openId = 1)
            player.answers.once(false) { answers += it.getOrThrow() }
            end()
        }
        assertEquals(listOf(false, false, false), answers)
    }

    @Test
    fun `every step is in the log where somebody asks for it, and never an address`() {
        fun lines() = ShadowLog.getLogsForTag("SkyPlayer").map { it.msg }
        bench.open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue("${lines()}", lines().none { it.startsWith("state [") })

        ShadowLog.setLoggable("SkyPlayer", Log.VERBOSE)
        bench.open(openId = 2)
        bench.runUntil("it plays") { bench.now.openId == 2L && bench.now.playing }
        assertTrue("${lines()}", lines().any { it.startsWith("state [") && "READY" in it })
        bench.builds.last().picture.error = IllegalStateException("https://host.test/secret")
        bench.runUntil("it is built again") { bench.builds.size == 3 }
        assertTrue("${lines()}", lines().any { it.startsWith("playerFailed [") } && lines().none { "secret" in it })
    }

    @Test
    fun `nothing is left after a stop, an error or the end`() {
        val ends = mapOf<String, () -> Unit>(
            "a stop" to player::stop,
            "an error" to { bench.failForGood(IllegalStateException("broken")) },
            "the end" to player::release,
        )
        for ((name, end) in ends) {
            bench.open(openId = 1)
            bench.runUntil("it plays") { bench.now.playing }
            val thread = bench.exo.playbackLooper.thread
            end()
            bench.runUntil("the thread has ended after $name") { !thread.isAlive }
            bench.idle()
            assertNull(name, player.playback)
            assertTrue(name, bench.builds.last().run { picture.isReleased && sound.isReleased })
            bench.builds.last().source.assertReleased()
            assertEquals(name, 0, bench.openNetworks)
            assertTrue("$name leaves nothing to do", bench.isMainIdle)
            assertEquals(name, emptyList<String>(), bench.threads)
        }
    }
}
