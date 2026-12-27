package dev.akash.skyplayer.store

import android.net.ConnectivityManager
import android.net.Network
import android.os.SystemClock
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.File
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import mockwebserver3.MockResponse
import mockwebserver3.MockResponseBody
import mockwebserver3.RecordedRequest
import okio.BufferedSink
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowNetwork

private const val FILM = "/film"
private const val MIB = 1L shl 20

/**
 * Somebody comes back to a film that has a store, presses play after a long pause, or has another network. Media3 has long
 * had enough then, and it is the store that asks the server.
 */
@RunWith(RobolectricTestRunner::class)
internal class BackAtTheStoreTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player
    private val origin get() = net.origin
    private val films = mutableListOf<StoredFilm>()
    private val store get() = checkNotNull(films.last().store)

    /**
     * Seven minutes in 24 MB. Media3 has enough after the first of them, and the store long before the end. With a MiB more for
     * Media3 the store still has no room, as in any real film: it doesn't ask for that alone.
     */
    private val film by lazy { longFilm(clusters = 200, padding = 120_000) }

    private val asked get() = origin.askedFor(FILM)

    /** How often the server has heard that somebody doesn't want the rest. */
    private val hungUp = AtomicInteger()
    private val refusals get() = bench.events.filter { it.kind == EventKindMessage.FAILED }

    private fun open() {
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.tools.outageTimes = ErrorBench.TIMES
        val folder = File(bench.context.cacheDir, StoredFilm.FOLDER)
        // What Media3 holds lies behind whoever reads, and stays: its next ExoPlayer needs that again.
        val size = smallStore(film).copy(roomBytes = 4 * MIB, slotBytes = 4_096, media3Bytes = MIB + MIB / 4)
        bench.tools.newStore = { _, _, _, _, last -> StoredFilm(size, folder, last).also(films::add) }
        bench.speed = 5
        player.open(bench.request(openId = 1, isLocal = false, uri = origin.at(FILM), maxBufferMs = 15_000))
        bench.runUntil("it plays") { bench.now.playing }
        bench.runUntil("Media3 has enough") { !bench.exo.isLoading }
        bench.speed = 20
    }

    private fun run(ms: Long) {
        val end = SystemClock.elapsedRealtime() + ms
        bench.runUntil("$ms ms are over") { SystemClock.elapsedRealtime() >= end }
    }

    private fun pauseForAMinute() {
        player.pause()
        run(60_000)
        // Whether something comes over the connection is judged by the last seconds. At full speed they are over before a busy
        // Mac's server gets its turn.
        bench.speed = 4
        run(4_000)
        player.play()
        bench.speed = 20
    }

    private fun openUntilTheStoreRests(first: () -> Unit = {}) {
        open()
        first()
        // Near its beginning, or the film would soon have played on to what lies behind the store's window.
        player.pause()
        bench.runUntil("the store has enough") { store.rests }
        player.play()
        bench.runUntil("it plays") { bench.now.playing }
    }

    /** What is missing is asked for at once after [work], over another connection, though minutes of film are here. */
    private fun assertAsksAnew(work: () -> Unit) {
        val before = asked
        work()
        // The film's clock is the test's, but the server's is the Mac's.
        bench.speed = 1
        bench.runUntil("it is asked for") { asked.size > before.size }
        assertTrue("${store.aheadMs}", store.aheadMs > 20_000)
        val last = asked.last()
        assertFalse(last.connectionIndex in before.map { it.connectionIndex })
        assertTrue("goes on at ${last.from()}", (last.from() ?: 0) > 2 * MIB)
        run(3_000)
        assertEquals("once", before.size + 1, asked.size)
        player.play()
        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(emptyList<Any>(), refusals)
        bench.speed = 20
    }

    @Test
    fun `after a minute's pause a store that loads all the time keeps its connection`() {
        origin.on(FILM) { atARate(it, pieceBytes = 1_000) }
        open()
        val before = asked.size
        pauseForAMinute()
        run(3_000)
        assertFalse("it still loads", store.rests)
        assertEquals("the one that it has is good: ${asked.map { it.from() }}", before, asked.size)
        assertTrue(bench.now.playing)
        assertEquals(emptyList<Any>(), refusals)
    }

    @Test
    fun `one that rests asks for what is missing at once, after such a pause and on another network`() {
        origin.serve(FILM, film.bytes)
        openUntilTheStoreRests { comes(ShadowNetwork.newInstance(1)) }
        assertAsksAnew(::pauseForAMinute)
        // Or the film plays on, faster than a busy Mac's server sends, and the store soon asks because it has room again.
        player.pause()
        // Media3 may still take a piece. Then there is room again, and the store asks for that alone.
        run(1_000)
        bench.runUntil("it rests again") { store.rests && !bench.exo.isLoading && store.aheadMs > 20_000 }
        assertAsksAnew { comes(ShadowNetwork.newInstance(2)) }
    }

    /**
     * What Media3 wants comes at once, and then a piece every 20 ms. With small ones the store loads for most of a minute,
     * also when it has had so much twice. And the film's index has a connection of its own, as in any large film: here it is too far for the first one.
     */
    private fun atARate(request: RecordedRequest, pieceBytes: Int): MockResponse {
        val from = request.from() ?: 0
        val atOnce = minOf(film.bytes.size - from, 9 * MIB.toInt() / 8)
        return Origin.part(film.bytes, request).body(object : MockResponseBody {
            override val contentLength = film.bytes.size - from.toLong()

            override fun writeTo(sink: BufferedSink) {
                try {
                    sink.write(film.bytes, from, atOnce).flush()
                    for (at in from + atOnce until film.bytes.size step pieceBytes) {
                        Thread.sleep(20)
                        sink.write(film.bytes, at, minOf(pieceBytes, film.bytes.size - at)).flush()
                    }
                } catch (e: IOException) {
                    hungUp.incrementAndGet()
                    throw e
                }
            }
        }).build()
    }

    /** The device goes over [network] from now on. */
    private fun comes(network: Network) {
        val android = shadowOf(bench.context.getSystemService(ConnectivityManager::class.java))
        android.networkCallbacks.toList().forEach {
            it.onAvailable(network)
            it.onBlockedStatusChanged(network, false)
        }
    }

    @Test
    fun `whoever is back after more than a minute has the link looked at before they press play, and loses nothing`() {
        val hasRunOut = AtomicBoolean(false)
        origin.on(FILM) {
            if (hasRunOut.get() && (it.from() ?: 0) > 0) ErrorBench.status(403) else atARate(it, pieceBytes = 40_000)
        }
        openUntilTheStoreRests()
        player.pause()
        run(1_000)
        val before = asked.size
        comesBackAfter(minutes = 5)
        run(5_000)
        val since = asked.drop(before).map { it.from() ?: 0 }
        assertTrue("only for what is missing: $since", since.size == 1 && since.single() > 2 * MIB)
        assertEquals(emptyList<Any>(), refusals)
        hasRunOut.set(true)
        comesBackAfter(minutes = 11)
        bench.runUntil("the app hears that it has run out") { refusals.isNotEmpty() }
        assertEquals(FailureKindMessage.EXPIRED to true, refusals.first().run { failureKind to recoverable })
        assertTrue("${bench.now}", bench.now.paused)
    }

    private fun comesBackAfter(minutes: Long) {
        player.setOnScreen(isOnScreen = false, isOff = true)
        val before = hungUp.get()
        bench.pass(60_000)
        // The film's clock leaps, and the store's thread doesn't.
        if (minutes == 5L) bench.idleUntil("the store lets go of its connection") { hungUp.get() > before }
        bench.pass((minutes - 1) * 60_000)
        player.setOnScreen(isOnScreen = true)
    }
}
