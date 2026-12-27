package dev.akash.skyplayer

import android.os.SystemClock
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.extract.info
import dev.akash.skyplayer.extract.seconds
import dev.akash.skyplayer.extract.tracks
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.store.StoreSize
import dev.akash.skyplayer.store.StoredFilm
import java.io.File
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okio.Buffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film.mkv"

/** So much of the film a second takes. */
private const val SECOND_BYTES = 30_000

/** What the viewer sees of a jump in a Matroska film that has no index, or whose server only sends it from its start. */
@RunWith(RobolectricTestRunner::class)
internal class WithoutIndexTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player
    private val origin get() = net.origin
    private val nowMs get() = SystemClock.elapsedRealtime()
    private var seeks = 0L
    private var opens = 0L

    /** Where the film was asked for, request after request. */
    private val asked get() = origin.askedFor(FILM).map { it.from() ?: 0 }
    private val failures get() = bench.events.filter { it.kind == EventKindMessage.FAILED && it.openId == opens }

    /** A key frame each four seconds, at the start of each second cluster. */
    private fun film(seconds: Int, saysSeconds: Int = seconds) = MatroskaFile(
        info(saysSeconds * 1_000.0),
        tracks(),
        *seconds(0 until seconds, pictureBytes = SECOND_BYTES) { it % 4 == 0 },
    )

    /** Five minutes in nine megabytes. */
    private val film by lazy { film(300) }

    private fun MockResponse.Builder.paced() = throttleBody(100_000, 10, TimeUnit.MILLISECONDS)

    /** Sends all of the film, whatever part was asked for. */
    private fun sendsAll(film: MatroskaFile = this.film, instead: (RecordedRequest) -> MockResponse? = { null }) =
        origin.on(FILM) { instead(it) ?: MockResponse.Builder().body(Buffer().write(film.bytes)).paced().build() }

    private fun sendsParts(film: MatroskaFile = this.film) =
        origin.on(FILM) { Origin.part(film.bytes, it).addHeader("Accept-Ranges", "bytes").paced().build() }

    private fun open(startMs: Long? = null, uri: String = origin.at(FILM), isLocal: Boolean = false) {
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.speed = 20
        origin.asked.clear()
        player.open(bench.request(++opens, startMs, isLocal = isLocal, uri = uri))
    }

    private fun awaitPlaying(atS: Int = 0) = bench.runUntil("it plays at $atS s") {
        bench.now.run { openId == opens && seekId == seeks && playing && positionMs in atS * 1_000L..atS * 1_000L + 20_000 }
    }

    /** Goes to a second of the film, and gives how long that took. */
    private fun jump(toS: Int, isFast: Boolean = false): Long {
        val sinceMs = nowMs
        player.seekTo(++seeks, toS * 1_000L, isFast)
        awaitPlaying(toS)
        return nowMs - sinceMs
    }

    /** Each open has had one, and that was prepared once. */
    private fun assertOneExoPlayer() {
        assertEquals(opens.toInt(), bench.builds.size)
        assertEquals(opens.toInt(), bench.happened.count { "has the decoder" in it })
    }

    @After
    fun `no failure ends in silence, and none is final twice`() = bench.assertFailuresEndWell()

    @Test
    fun `on a server without ranges a jump reads through to its place, and what is known is found at once`() {
        sendsAll()
        open()
        awaitPlaying()
        assertTrue(bench.now.isSeekable)
        assertEquals(300_000, bench.now.durationMs)
        assertTrue("it takes a while", jump(toS = 250) > 3_000)
        jump(toS = 101)
        assertEquals(film["second100"].toInt(), asked.last())
        jump(toS = 200)
        assertEquals(film["second200"].toInt(), asked.last())
        assertEquals(emptyList<Any>(), failures)
        assertOneExoPlayer()
    }

    @Test
    fun `a fast jump goes to where it was wanted, and not to the last place that is known`() {
        sendsParts()
        open()
        awaitPlaying()
        jump(toS = 250, isFast = true)
        assertTrue("$asked", asked.last() < film["second250"])
        // By now the film is known there, and a fast jump goes to the next key frame.
        player.seekTo(++seeks, 203_000, true)
        bench.runUntil("it plays there") { bench.now.run { seekId == seeks && playing } }
        assertTrue("${bench.now}", bench.snapshots.first { it.seekId == seeks && it.playing }.positionMs in 204_000..206_000)
        assertOneExoPlayer()
    }

    @Test
    fun `a place far from the start is refused before anybody waits for it, whatever the server can`() {
        for ((what, serve) in mapOf("whole" to { sendsAll() }, "parts" to { sendsParts() })) {
            serve()
            open(startMs = 250_000)
            bench.runUntil("$what: it says no") { failures.isNotEmpty() }
            val failure = failures.single()
            assertEquals(what, FailureKindMessage.WHOLE_FILE_ONLY to false, failure.failureKind to failure.recoverable)
            assertTrue("$what: $asked", asked.all { it <= film["second0"] })
            // From the start the app may have it.
            open()
            awaitPlaying()
        }
    }

    @Test
    fun `a place near the start is read through to`() {
        sendsAll()
        open(startMs = 100_000)
        awaitPlaying(100)
        assertEquals(emptyList<Any>(), failures)
        assertOneExoPlayer()
    }

    @Test
    fun `a film on the device begins wherever it was left`() {
        val file = File(bench.context.cacheDir, "film.mkv").apply { writeBytes(film.bytes) }
        open(startMs = 250_000, uri = "file://${file.path}", isLocal = true)
        awaitPlaying(250)
        assertEquals(emptyList<Any>(), failures)
        jump(toS = 50)
        assertOneExoPlayer()
    }

    @Test
    fun `behind other apps it keeps its ExoPlayer, for another would have to read through once more`() {
        sendsAll()
        open()
        awaitPlaying()
        jump(toS = 250)
        player.setOnScreen(false)
        bench.pass(30_000)
        assertNotNull(player.playback!!.exo)
        val requests = asked.size
        player.setOnScreen(true)
        awaitPlaying(250)
        assertEquals(requests, asked.size)
        assertOneExoPlayer()
    }

    @Test
    fun `a connection that breaks on the way goes on where it was`() {
        for (isWhole in listOf(true, false)) {
            var isBroken = false
            fun breaks(request: RecordedRequest): MockResponse? {
                if (isBroken || request.from() == null) return null
                isBroken = true
                return (if (isWhole) MockResponse.Builder().body(Buffer().write(film.bytes)) else Origin.part(film.bytes, request))
                    .paced().onResponseBody(SocketEffect.ShutdownConnection).build()
            }
            if (isWhole) sendsAll { breaks(it) } else origin.on(FILM) { breaks(it) ?: Origin.part(film.bytes, it).paced().build() }
            open()
            awaitPlaying()
            jump(toS = 290)
            assertTrue(isBroken)
            assertTrue("$isWhole: $asked", asked.last() > asked[asked.size - 2] + 1_000_000)
            assertTrue("$failures", failures.all { it.recoverable == true })
            assertOneExoPlayer()
        }
    }

    @Test
    fun `a length that is wrong ends the way at the film's end`() {
        sendsAll(film(seconds = 100, saysSeconds = 1_000))
        open()
        awaitPlaying()
        player.seekTo(++seeks, 990_000, false)
        bench.runUntil("it is over") { bench.now.state == PlaybackStateMessage.ENDED }
        assertEquals(emptyList<Any>(), failures)
        jump(toS = 40)
    }

    /** That has more of the film than Media3 has read in any case. */
    @Test
    fun `what its store has costs no wait, and what it has yet to load does`() {
        val long = film(600)
        val size = StoreSize(
            isMemory = false, roomBytes = 4L shl 20, slotBytes = 4_096, headBytes = 1L shl 16, tailBytes = 1L shl 16,
            aheadMs = 120_000, media3Bytes = 0, leastFilmBytes = 0,
        )
        val folder = File(bench.context.cacheDir, StoredFilm.FOLDER)
        bench.tools.newStore = { _, _, _, _, last -> StoredFilm(size, folder, last) }
        sendsParts(long)
        open(startMs = 550_000)
        bench.runUntil("it says no") { failures.isNotEmpty() }
        assertEquals(FailureKindMessage.WHOLE_FILE_ONLY, failures.single().failureKind)
        open()
        awaitPlaying()
        jump(toS = 550)
        jump(toS = 300)
        assertEquals(emptyList<Any>(), failures)
    }
}
