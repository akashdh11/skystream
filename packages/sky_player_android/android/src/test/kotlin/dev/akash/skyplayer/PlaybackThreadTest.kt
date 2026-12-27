package dev.akash.skyplayer

import android.os.Handler
import android.os.Looper
import dev.akash.skyplayer.net.waitUntil
import java.io.File
import java.time.Duration
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class PlaybackThreadTest {
    /** What it told, in order. */
    private val heard = mutableListOf<String>()

    /** How often the thread has gone on, as the system counts it. A device may not say. */
    private var steps: Long? = null
    private val all = PlaybackThreads().apply { stepsOf = { steps } }
    private val playback = PlaybackThread(all, { heard += "free" }, { heard += "given up" }).apply { start() }
    private val first = playback.looper
    private val main = shadowOf(Looper.getMainLooper())

    /** The decoder hangs until this is counted down. */
    private val decoder = CountDownLatch(1)

    @After
    fun letTheDecoderGo() {
        decoder.countDown()
        playback.end()
    }

    /** Lets go as an ExoPlayer does: the call is over at once, and the decoder goes later. */
    private fun letGo() = playback.letGo { Handler(first).post(decoder::await) }

    private fun runUntil(what: String, isSo: () -> Boolean) = waitUntil(what) {
        main.idle()
        isSo()
    }

    private fun assertEnds(looper: Looper) = runUntil("the thread has ended") { !looper.thread.isAlive }

    @Test
    fun `it is free at first, and says nothing`() {
        main.idle()
        assertTrue(playback.isFree)
        assertSame(first, playback.looper)
        assertEquals(emptyList<String>(), heard)
    }

    @Test
    fun `it is free again when the old player has let go of its decoder, and nobody waits for that`() {
        letGo()
        main.idle()
        assertFalse(playback.isFree)
        assertEquals(emptyList<String>(), heard)

        decoder.countDown()
        runUntil("it is free") { heard.isNotEmpty() }
        assertTrue(playback.isFree)
        // Nor does anything come of the five seconds later.
        main.idleFor(Duration.ofMinutes(1))
        assertEquals(listOf("free"), heard)
        assertSame(first, playback.looper)
    }

    @Test
    fun `a decoder that hangs for five seconds keeps its thread, and another takes over`() {
        letGo()
        main.idleFor(Duration.ofMillis(4_999))
        assertFalse(playback.isFree)
        assertEquals(emptyList<String>(), heard)
        main.idleFor(Duration.ofMillis(1))
        assertEquals(listOf("given up", "free"), heard)
        assertTrue(playback.isFree)
        assertNotSame(first, playback.looper)
        assertTrue(first.thread.isAlive)

        // When it gets free after all it ends, and nobody takes it for the new one.
        val second = playback.looper
        decoder.countDown()
        assertEnds(first)
        main.idle()
        assertEquals(listOf("given up", "free"), heard)
        assertSame(second, playback.looper)
        assertTrue(second.thread.isAlive)
    }

    @Test
    fun `the old player still lets go of the rest, on a thread that was given up`() {
        val rest = CountDownLatch(1)
        playback.letGo {
            Handler(first).post(decoder::await)
            Handler(first).post(rest::countDown)
        }
        main.idleFor(Duration.ofSeconds(5))
        decoder.countDown()
        assertTrue(rest.await(10, TimeUnit.SECONDS))
    }

    @Test
    fun `at the end the thread ends`() {
        playback.end()
        assertEnds(first)
        assertEquals(emptyList<String>(), heard)
    }

    @Test
    fun `at the end the old player lets go first`() {
        letGo()
        playback.end()
        main.idle()
        assertTrue(first.thread.isAlive)
        decoder.countDown()
        assertEnds(first)
        assertEquals("nobody wants it", emptyList<String>(), heard)
    }

    @Test
    fun `a decoder that hangs at the end is given up too, and nothing takes over`() {
        letGo()
        playback.end()
        main.idleFor(Duration.ofSeconds(5))
        assertEquals(listOf("given up"), heard)
        decoder.countDown()
        assertEnds(first)
    }

    @Test
    fun `an end and a new start while the old player lets go change nothing`() {
        letGo()
        playback.end()
        playback.start()
        decoder.countDown()
        runUntil("it is free") { heard.isNotEmpty() }
        assertEquals(listOf("free"), heard)
        assertSame(first, playback.looper)
        assertTrue(first.thread.isAlive)
    }

    @Test
    fun `it waits for another player's too, and that one's end is told to whoever waits`() {
        val other = PlaybackThread(all, { heard += "the other is free" }, { heard += "the other is given up" })
        assertTrue(playback.isFree)
        letGo()
        playback.end()
        // Somebody leaves the film for the next one, in a player of its own.
        other.start()
        val looper = other.looper
        assertFalse(other.isFree)
        main.idle()
        assertEquals(emptyList<String>(), heard)
        decoder.countDown()
        assertEnds(first)
        assertEquals(listOf("the other is free"), heard)
        assertTrue(other.isFree)
        assertSame(looper, other.looper)
        other.end()
        assertEnds(looper)
    }

    @Test
    fun `it waits for another player's no longer than for its own, and ends without it`() {
        val other = PlaybackThread(all, { heard += "the other is free" }, { heard += "the other is given up" })
        letGo()
        other.start()
        val looper = other.looper
        main.idleFor(Duration.ofMillis(4_999))
        assertFalse(other.isFree)
        main.idleFor(Duration.ofMillis(1))
        assertEquals(listOf("given up", "free", "the other is free"), heard)
        val second = playback.looper
        val decoder = CountDownLatch(1)
        playback.letGo { Handler(second).post(decoder::await) }
        other.end()
        assertEnds(looper)
        decoder.countDown()
    }

    @Test
    fun `it starts again after its end`() {
        playback.end()
        playback.start()
        assertTrue(playback.isFree)
        assertNotSame(first, playback.looper)
        assertTrue(playback.looper.thread.isAlive)
    }

    @Test
    fun `settling waits for all that the thread was given`() {
        var isDone = false
        Handler(first).post {
            decoder.await()
            isDone = true
        }
        val mainThread = Thread.currentThread()
        val helper = thread {
            waitUntil("the main thread waits") { mainThread.state == Thread.State.TIMED_WAITING }
            decoder.countDown()
        }
        assertTrue(playback.settle(limitMs = 10_000))
        assertTrue(isDone)
        helper.join()
    }

    @Test
    fun `settling has a limit, and a thread that hangs costs it once`() {
        letGo()
        assertFalse(playback.settle(limitMs = 20))
        // Whoever waited ten seconds here would be through before that.
        val begin = System.nanoTime()
        assertFalse(playback.settle(limitMs = 10_000))
        assertTrue(System.nanoTime() - begin < TimeUnit.SECONDS.toNanos(5))

        decoder.countDown()
        runUntil("it is free") { heard.isNotEmpty() }
        assertTrue(playback.settle(limitMs = 10_000))
    }

    @Test
    fun `there is nothing to settle behind a thread that was given up, nor without one`() {
        letGo()
        assertFalse(playback.settle(limitMs = 0))
        main.idleFor(Duration.ofSeconds(5))
        assertTrue(playback.settle(limitMs = 10_000))
        playback.end()
        assertTrue(playback.settle(limitMs = 0))
    }

    /** Watches it. The decoder can hang by itself then, without anybody who lets go. */
    private fun watch() = playback.watch { heard += "hangs" }

    @Test
    fun `a thread that gives no sign for ten seconds hangs, which is told once`() {
        watch()
        main.idleFor(Duration.ofSeconds(60))
        assertEquals("it has answered each time", emptyList<String>(), heard)

        Handler(first).post(decoder::await)
        main.idleFor(Duration.ofSeconds(9))
        assertEquals("a weak device takes its time", emptyList<String>(), heard)
        main.idleFor(Duration.ofSeconds(6))
        assertEquals(listOf("hangs"), heard)
        main.idleFor(Duration.ofMinutes(1))
        assertEquals(listOf("hangs"), heard)
    }

    /** Watches it, and has it held up after its first sign. It is asked again after two and a half seconds. */
    private fun watchHeldUp() {
        watch()
        assertTrue(playback.settle(limitMs = 10_000))
        Handler(first).post(decoder::await)
    }

    /** Lets [seconds] pass, in each of which the thread that is held up gets a step further. */
    private fun getOnFor(seconds: Int) = repeat(seconds) {
        main.idleFor(Duration.ofSeconds(1))
        steps = (steps ?: 0) + 1
    }

    @Test
    fun `a thread that gets on with its work, however slowly, doesn't hang until it stops`() {
        watchHeldUp()
        // A device with too much to do takes a second or more for each step to a new decoder.
        getOnFor(seconds = 14)
        main.idleFor(Duration.ofSeconds(9))
        assertEquals("ten seconds from its last step", emptyList<String>(), heard)
        main.idleFor(Duration.ofSeconds(4))
        assertEquals(listOf("hangs"), heard)
    }

    @Test
    fun `one that stands is told of ten seconds after it was asked, whatever it had done before`() {
        steps = 7
        watchHeldUp()
        main.idleFor(Duration.ofMillis(12_499))
        assertEquals(emptyList<String>(), heard)
        main.idleFor(Duration.ofMillis(1))
        assertEquals(listOf("hangs"), heard)
    }

    @Test
    fun `one that has given no sign for half a minute hangs, whatever it does`() {
        watchHeldUp()
        getOnFor(seconds = 32)
        assertEquals(emptyList<String>(), heard)
        getOnFor(seconds = 1)
        assertEquals(listOf("hangs"), heard)
    }

    @Test
    fun `whoever sees the film stand still hears of a slow one too, and that has its time to let go`() {
        watchHeldUp()
        getOnFor(seconds = 9)
        assertTrue(playback.isSilent())
        playback.letGo {}
        main.idleFor(Duration.ofMillis(4_999))
        assertFalse(playback.isFree)
        decoder.countDown()
        runUntil("it is free") { heard.isNotEmpty() }
        assertEquals(listOf("free"), heard)
        assertSame(first, playback.looper)
    }

    @Test
    fun `how far a thread has got stands in its status`() {
        val status = File.createTempFile("status", null)
        try {
            status.writeText("Name:\tSkyPlayer\nvoluntary_ctxt_switches:\t150\nnonvoluntary_ctxt_switches:\t27\n")
            assertEquals(177L, stepsIn(status))
            status.writeText("Name:\tSkyPlayer\n")
            assertNull(stepsIn(status))
        } finally {
            status.delete()
        }
        assertNull("there is none", stepsIn(status))
    }

    @Test
    fun `each sign that it gives begins the half minute anew`() {
        watch()
        repeat(3) {
            val slow = CountDownLatch(1)
            Handler(first).post(slow::await)
            getOnFor(seconds = 20)
            slow.countDown()
            assertTrue(playback.settle(limitMs = 10_000))
        }
        assertEquals(emptyList<String>(), heard)
    }

    @Test
    fun `whoever lets go of one that hangs doesn't wait for it again`() {
        watch()
        Handler(first).post(decoder::await)
        main.idleFor(Duration.ofSeconds(15))
        heard.clear()
        playback.letGo {}
        assertFalse("not within the call", playback.isFree)
        main.idle()
        assertEquals(listOf("given up", "free"), heard)
        assertNotSame(first, playback.looper)

        // The new one has its five seconds again.
        val second = playback.looper
        playback.letGo { Handler(second).post(decoder::await) }
        main.idleFor(Duration.ofMillis(4_999))
        assertFalse(playback.isFree)
        decoder.countDown()
    }

    @Test
    fun `whoever sees the film stand still hears after five seconds whether the thread hangs`() {
        watch()
        assertTrue(playback.settle(limitMs = 1_000))
        Handler(first).post(decoder::await)
        // It was last asked after two and a half seconds.
        main.idleFor(Duration.ofSeconds(7))
        assertFalse(playback.isSilent())
        main.idleFor(Duration.ofSeconds(1))
        assertTrue(playback.isSilent())
        assertEquals("only those who ask hear it", emptyList<String>(), heard)
        playback.letGo {}
        main.idle()
        assertEquals(listOf("given up", "free"), heard)
    }

    @Test
    fun `a surface that goes doesn't wait for one that hangs`() {
        watch()
        Handler(first).post(decoder::await)
        main.idleFor(Duration.ofSeconds(15))
        val fromNs = System.nanoTime()
        assertFalse(playback.settle(limitMs = 60_000))
        assertTrue(System.nanoTime() - fromNs < 30_000_000_000)
    }

    @Test
    fun `once somebody has let go, nobody watches`() {
        watch()
        letGo()
        decoder.countDown()
        runUntil("it is free") { heard.isNotEmpty() }
        val hangs = CountDownLatch(1)
        Handler(first).post(hangs::await)
        main.idleFor(Duration.ofMinutes(1))
        hangs.countDown()
        assertEquals(listOf("free"), heard)
    }
}
