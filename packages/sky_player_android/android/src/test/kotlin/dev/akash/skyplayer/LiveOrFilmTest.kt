package dev.akash.skyplayer

import android.os.SystemClock
import dev.akash.skyplayer.errors.ErrorBench.Companion.status
import dev.akash.skyplayer.errors.sound
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.extract.cluster
import dev.akash.skyplayer.extract.info
import dev.akash.skyplayer.extract.tracks
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.FAILED
import dev.akash.skyplayer.pigeon.SnapshotMessage
import java.util.concurrent.atomic.AtomicInteger
import mockwebserver3.MockResponse
import mockwebserver3.MockResponseBody
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okio.Buffer
import okio.BufferedSink
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film"
private const val LIST = "/film.m3u8"

/** Seconds of a segment. */
private const val SEGMENT = 6

/**
 * What Dart hears of streams that don't say where they end, and that nobody has called live. "Live" is said of one
 * that is known to have no end, and of nothing else.
 */
@RunWith(RobolectricTestRunner::class)
internal class LiveOrFilmTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player
    private val origin get() = net.origin
    private val nowMs get() = SystemClock.elapsedRealtime()

    @Volatile
    private var isOver = false

    @After
    fun `the servers stop sending`() {
        isOver = true
    }

    private fun open(
        path: String,
        startMs: Long? = null,
        openId: Long = 1,
        maxBufferMs: Long = 30_000,
        maxBytes: Long = 16_000_000,
    ) {
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.speed = 8
        val type = if (path == LIST) MediaTypeMessage.HLS else MediaTypeMessage.PROGRESSIVE
        val uri = origin.at(path)
        player.open(
            bench.request(openId, startMs, isLocal = false, uri = uri, type = type, maxBytes = maxBytes, maxBufferMs = maxBufferMs),
        )
    }

    private fun awaitPlaying(openId: Long = 1) =
        bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }

    private fun run(ms: Long) {
        val end = nowMs + ms
        bench.runUntil("$ms ms are over") { nowMs >= end }
    }

    /** Plays for [ms], in which nobody may say that it is live. */
    private fun assertNeverLive(what: String, ms: Long) {
        awaitPlaying()
        run(ms)
        assertTrue("$what stands: ${bench.now}", bench.now.positionMs > ms / 2)
        val live = bench.snapshots.filter { it.isLive || it.atLiveEdge || it.liveOffsetMs != null }
        assertEquals(what, emptyList<SnapshotMessage>(), live)
    }

    /** As long as nobody knows what it is, it is said to have no length, and nothing in a file can be sought. */
    private fun assertUnknown(told: SnapshotMessage) {
        assertUnknownList(told)
        assertEquals("$told", listOf(false, null), told.run { listOf(isSeekable, seekableEndMs) })
    }

    /** In a list what is there by now can be sought. A channel may have let go of its beginning before that is said. */
    private fun assertUnknownList(told: SnapshotMessage) {
        val said = told.run { listOf(isLive, atLiveEdge, durationMs, liveOffsetMs) }
        assertEquals("$told", listOf(false, false, 0L, null), said)
        assertEquals("$told", told.isSeekable && told.state != FAILED, told.seekableEndMs != null && told.state != FAILED)
        assertTrue("$told", told.seekableEndMs?.let { told.seekableStartMs!! in 0..it } ?: (told.seekableStartMs == null))
    }

    /** The one end that was told of so far, and the only one. */
    private fun runUntilEnded(openId: Long = 1): SnapshotMessage {
        bench.runUntil("$openId has ended") { bench.now.openId == openId && bench.now.state == ENDED }
        val states = bench.snapshots.filter { it.openId == openId }.map { it.state }
        assertEquals("$states", 1, states.zipWithNext().count { (a, b) -> a != b && b == ENDED })
        // An outage is told of, and is over.
        assertTrue("nothing failed", bench.events.none { it.kind == EventKindMessage.FAILED && it.recoverable != true })
        return bench.now
    }

    /** Nothing jumps back, and nobody hears that it is live. */
    private fun assertGoesOn(openId: Long = 1) {
        val told = bench.snapshots.filter { it.openId == openId }
        assertTrue(told.none { it.isLive })
        for ((a, b) in told.zipWithNext()) assertTrue("$a\n$b", b.positionMs >= a.positionMs - 100)
    }

    /**
     * Sends [bytes] of which [perS] make a second, without a length: the first [rushS] seconds at once, and all else no
     * sooner than its time has come. Then the connection is closed. Where it [saysItsEnd] the server says before that that
     * this was all, as one does that only passes a channel on.
     */
    private fun onAir(bytes: ByteArray, perS: Int, rushS: Int, saysItsEnd: Boolean = false) = MockResponse.Builder()
        .addHeader("Connection", "close")
        .apply { if (saysItsEnd) addHeader("Transfer-Encoding", "chunked") }
        .body(object : MockResponseBody {
            override val contentLength = -1L

            override fun writeTo(sink: BufferedSink) {
                val beganAtMs = nowMs
                val piece = perS / 4
                for (at in bytes.indices step piece) {
                    val dueMs = beganAtMs + (at + piece) * 1_000L / perS - rushS * 1_000
                    while (nowMs < dueMs && !isOver) Thread.sleep(1)
                    if (isOver) return
                    val count = minOf(piece, bytes.size - at)
                    if (saysItsEnd) sink.writeHexadecimalUnsignedLong(count.toLong()).writeUtf8("\r\n")
                    sink.write(bytes, at, count)
                    if (saysItsEnd) sink.writeUtf8("\r\n")
                    sink.flush()
                }
                if (saysItsEnd) sink.writeUtf8("0\r\n\r\n").flush()
            }
        })
        .onResponseEnd(SocketEffect.ShutdownConnection)
        .build()

    // One file.

    private val radio by lazy { sound(150) }
    private val radioPerS get() = radio.size / 150

    /** Without its length, as a server makes one while it sends it. Two seconds are in each cluster. */
    private val mkv by lazy { MatroskaFile(info(durationMs = null), tracks(), *Array(60) { cluster(it) }).bytes }

    @Test
    fun `a file without a size is never live, however fast it comes`() {
        origin.on(FILM) { Origin.withoutLength(radio, it) }
        // The buffer is full soon, and from then on it takes as much as is played.
        open(FILM)
        assertNeverLive("a sound", ms = 90_000)
        bench.snapshots.filter { it.durationMs == 0L }.forEach(::assertUnknown)
    }

    @Test
    fun `an MKV is never live, not even one that comes no faster than it is played`() {
        origin.on(FILM) { onAir(mkv, perS = mkv.size / 120, rushS = 12) }
        open(FILM)
        assertNeverLive("an MKV", ms = 90_000)
        bench.snapshots.forEach(::assertUnknown)
    }

    @Test
    fun `a channel in one piece is found out by its pace, and all of that is said at once`() {
        origin.on(FILM) { onAir(radio, radioPerS, rushS = 12) }
        open(FILM)
        awaitPlaying()
        val fromMs = nowMs
        bench.runUntil("it is live") { bench.now.isLive }
        assertTrue("after ${nowMs - fromMs} ms", nowMs - fromMs in 55_000..80_000)
        val (before, since) = bench.snapshots.partition { !it.isLive }
        before.forEach(::assertUnknown)
        assertTrue("${since.first()}", since.first().run { liveOffsetMs != null && durationMs == 0L && !isSeekable })
        run(15_000)
        assertTrue("it stays so", bench.now.run { isLive && playing })
    }

    /** As a server sends a film whose size it doesn't know. It says when that was all. */
    private fun inChunks(bytes: ByteArray) = MockResponse.Builder().chunkedBody(Buffer().write(bytes), 8_192).build()

    @Test
    fun `a film without a size ends once, and with its length where its server says that this was all`() {
        val short = MatroskaFile(info(durationMs = null), tracks(), *Array(20) { cluster(it) }).bytes
        val films = listOf("an MKV" to short to 40_000.0, "a sound" to sound(60) to 60_000.0)
        for ((index, it) in films.withIndex()) {
            val (film, lengthMs) = it
            origin.asked.clear()
            origin.on(FILM) { inChunks(film.second) }
            open(FILM, openId = index + 1L, maxBufferMs = 60_000)
            val end = runUntilEnded(index + 1L)
            assertEquals("${film.first}: $end", lengthMs, end.durationMs.toDouble(), 1_000.0)
            // The MKV's last picture begins a second before its end, and nothing says how long it shows.
            assertEquals("${film.first}: $end", end.durationMs.toDouble(), end.positionMs.toDouble(), 1_500.0)
            assertGoesOn(index + 1L)
            assertEquals(film.first, 1, origin.asked.size)
        }
        // The connection was only closed: maybe in the middle.
        origin.asked.clear()
        origin.on(FILM) { Origin.withoutLength(short, it) }
        open(FILM, openId = 3)
        assertEquals(39_000.0, runUntilEnded(openId = 3).positionMs.toDouble(), 500.0)
        assertTrue(bench.snapshots.none { it.openId == 3L && it.durationMs != 0L })
        assertEquals("and once for what may lie behind that", listOf(0, short.size), origin.asked.map { it.from() ?: 0 })
    }

    @Test
    fun `it ends also where the buffer holds a few seconds of it only`() {
        // 384 kB a second.
        origin.on(FILM) { inChunks(sound(40, frame = 8_191)) }
        open(FILM, maxBufferMs = 60_000, maxBytes = 6_000_000)
        assertEquals(40_000.0, runUntilEnded().durationMs.toDouble(), 1_000.0)
        assertEquals(1, origin.asked.size)
    }

    @Test
    fun `what may be a channel is opened again when its server says that this was all`() {
        // One whose first seconds come at once and all else at its pace, one that is gone before anybody knows it, and one
        // that comes at once, whose connection is only closed then.
        val channels = listOf<Pair<(RecordedRequest) -> MockResponse, Boolean>>(
            { _: RecordedRequest -> onAir(sound(110), radioPerS, rushS = 15, saysItsEnd = true) } to true,
            { _: RecordedRequest -> inChunks(sound(9)) } to false,
            { it: RecordedRequest -> Origin.withoutLength(sound(60), it) } to false,
        )
        for ((index, it) in channels.withIndex()) {
            val (channel, isKnown) = it
            val openId = index + 1L
            origin.asked.clear()
            origin.on(FILM) { channel(it) }
            open(FILM, openId = openId, maxBufferMs = 60_000)
            bench.runUntil("$index is asked for again") { origin.asked.size == 2 }
            awaitPlaying(openId)
            assertEquals("$index", isKnown, bench.now.isLive)
            assertTrue("$index", bench.snapshots.none { it.openId == openId && (it.state == ENDED || it.durationMs != 0L) })
        }
    }

    // A playlist.

    /** A playlist without its last line, of [segments] from [first] on, [seconds] each. It says that they have [most]. */
    private fun list(first: Int = 0, segments: Int, seconds: Int = SEGMENT, most: Int = seconds): MockResponse {
        val bytes = if (seconds == SEGMENT) segment else sound(seconds)
        val lines = (first until first + segments).joinToString("") {
            origin.serve("/$it.aac", bytes)
            "#EXTINF:$seconds,\n/$it.aac\n"
        }
        val head = "#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:$most\n#EXT-X-MEDIA-SEQUENCE:$first\n"
        return MockResponse.Builder().body(head + lines).build()
    }

    private val segment = sound(SEGMENT)

    /** So many segments have come since [fromMs], where there is one in every [everyMs]. */
    private fun grownBy(fromMs: Long, everyMs: Long = SEGMENT * 1_000L) = ((nowMs - fromMs) / everyMs).toInt()

    @Test
    fun `who jumps to its beginning before it is there begins there`() {
        origin.on(LIST) {
            Thread.sleep(500)
            list(segments = 10)
        }
        open(LIST)
        player.seekTo(1, 0, keyframe = false)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs < 2_000)
    }

    @Test
    fun `a playlist that doesn't grow is a film's, and has a length then`() {
        origin.on(LIST) { list(segments = 10) }
        open(LIST, startMs = 0)
        awaitPlaying()
        assertTrue("from its beginning", bench.now.positionMs < 2_000)
        assertUnknownList(bench.now)
        bench.runUntil("it is known") { bench.now.durationMs > 0 }
        assertTrue("after ${bench.now.positionMs} ms", bench.now.positionMs in 14_000..30_000)
        assertEquals(listOf(60_000L, true, null), bench.now.run { listOf(durationMs, isSeekable, seekableEndMs) })
        player.seekTo(2, 40_000, keyframe = false)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 40_000..45_000)
        val end = runUntilEnded()
        assertEquals("$end", listOf(60_000L, true), end.run { listOf(durationMs, isSeekable) })
        assertEquals("$end", 60_000.0, end.positionMs.toDouble(), 1_000.0)
        assertTrue(bench.snapshots.none { it.isLive })
        player.seekTo(3, 10_000, keyframe = false)
        awaitPlaying()
        assertTrue("it can be seen again: ${bench.now}", bench.now.positionMs in 10_000..15_000)
    }

    /** Media3 has settled where it begins by the time that such a playlist is there. */
    @Test
    fun `one that takes its time begins at its beginning, too`() {
        origin.on(LIST) {
            Thread.sleep(500)
            list(segments = 10)
        }
        open(LIST, startMs = 0)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs < 2_000)
    }

    @Test
    fun `before that what it has can be sought in, up to its last segment's beginning`() {
        origin.on(LIST) { list(segments = 10) }
        open(LIST, startMs = 0)
        awaitPlaying()
        player.seekTo(1, 30_000, keyframe = false)
        assertEquals("${bench.now}", listOf(1L, 30_000L), bench.now.run { listOf(seekId, positionMs) })
        bench.runUntil("it plays there") { bench.now.run { playing && positionMs > 30_500 } }
        player.seekTo(2, 3_600_000, keyframe = false)
        assertEquals("${bench.now}", listOf(2L, 54_000L), bench.now.run { listOf(seekId, positionMs) })
        bench.runUntil("it plays there too") { bench.now.run { playing && positionMs > 55_000 } }
        assertUnknownList(bench.now)
        // From there a step on would be one back.
        player.seekTo(3, 65_000, keyframe = false)
        assertTrue("${bench.now}", bench.now.run { seekId == 3L && positionMs in 55_000..60_000 })
        player.seekTo(4, 45_000, keyframe = false)
        assertEquals("${bench.now}", 45_000L, bench.now.positionMs)
    }

    @Test
    fun `where it is over before that is known, it waits there, and ends`() {
        // Media3 gives a playlist up that stands for three and a half segments: for seven seconds here.
        origin.on(LIST) { list(segments = 4, seconds = 2) }
        open(LIST, startMs = 0)
        awaitPlaying()
        val fromMs = nowMs
        val end = runUntilEnded()
        assertTrue("after ${nowMs - fromMs} ms", nowMs - fromMs in 14_000..30_000)
        assertEquals("$end", 8_000L, end.durationMs)
        assertEquals("$end", 8_000.0, end.positionMs.toDouble(), 1_000.0)
        assertGoesOn()
    }

    @Test
    fun `and it goes on from there when there is more`() {
        val fromMs = nowMs
        // Before it has stood for a quarter of a minute. Then it would be over.
        origin.on(LIST) { list(segments = if (nowMs - fromMs < 12_000) 4 else 14, seconds = 2) }
        open(LIST, startMs = 0)
        awaitPlaying()
        val end = runUntilEnded()
        assertEquals("$end", 28_000L, end.durationMs)
        assertGoesOn()
    }

    @Test
    fun `also where it stands in a pause`() {
        origin.on(LIST) { list(segments = 10) }
        open(LIST, startMs = 0)
        awaitPlaying()
        player.pause()
        bench.runUntil("it is known") { bench.now.durationMs > 0 }
        assertEquals(listOf(true, 60_000L, true), bench.now.run { listOf(paused, durationMs, isSeekable) })
    }

    @Test
    fun `one that can't be had for a while says nothing by that`() {
        var asked = 0
        origin.on(LIST) { if (asked++ > 0) status(503) else list(segments = 10) }
        open(LIST, startMs = 0)
        awaitPlaying()
        run(30_000)
        bench.snapshots.filter { it.state != FAILED }.forEach(::assertUnknownList)
    }

    @Test
    fun `and it goes on where it was when its server has been away for longer than it had ahead`() {
        val fromMs = nowMs
        fun isAway() = nowMs - fromMs in 5_000..50_000
        fun segments() = repeat(20) { number ->
            origin.on("/$number.aac") { if (isAway()) status(503) else Origin.part(segment, it).build() }
        }
        origin.on(LIST) { if (isAway()) status(503) else list(segments = 20).also { segments() } }
        open(LIST, startMs = 0)
        awaitPlaying()
        bench.runUntil("it stands") { bench.now.state == BUFFERING }
        val stoodAtMs = bench.now.positionMs
        assertTrue("$stoodAtMs", stoodAtMs in 10_000..60_000)
        bench.runUntil("it goes on") { bench.now.playing && bench.now.positionMs > stoodAtMs }
        assertEquals(stoodAtMs.toDouble(), bench.now.positionMs.toDouble(), 2_000.0)
        assertEquals(120_000L, runUntilEnded().durationMs)
        assertTrue(bench.snapshots.none { it.isLive })
    }

    @Test
    fun `a film that is still being made isn't live`() {
        val fromMs = nowMs
        // Three times as fast as it is played.
        origin.on(LIST) { list(segments = 10 + grownBy(fromMs, everyMs = 2_000)) }
        open(LIST, startMs = 0)
        assertNeverLive("it grows", ms = 90_000)
        bench.snapshots.forEach(::assertUnknownList)
        // Its last segment, and what comes after it.
        player.seekTo(1, 3_600_000, keyframe = false)
        val end = bench.now
        assertTrue("$end", end.positionMs == end.seekableEndMs && end.positionMs >= 90_000)
        bench.runUntil("it plays on from there") { bench.now.run { playing && positionMs > end.positionMs + 8_000 } }
        player.seekTo(2, 0, keyframe = false)
        bench.runUntil("and from its beginning") { bench.now.run { playing && seekId == 2L && positionMs < 5_000 } }
        bench.snapshots.forEach(::assertUnknownList)
    }

    @Test
    fun `a young channel is one after a while, and can be sought in from then on`() {
        val fromMs = nowMs
        origin.on(LIST) { list(segments = 5 + grownBy(fromMs)) }
        open(LIST)
        awaitPlaying()
        val playsAtMs = nowMs
        player.seekToLiveEdge()
        bench.runUntil("it is live") { bench.now.isLive }
        assertTrue("after ${nowMs - playsAtMs} ms", nowMs - playsAtMs in 50_000..90_000)
        val (before, since) = bench.snapshots.partition { !it.isLive }
        before.forEach(::assertUnknownList)
        val first = since.first()
        assertEquals("$first", listOf(true, 0L, 0L), first.run { listOf(isSeekable, seekableStartMs, durationMs) })
        assertTrue("$first", first.seekableEndMs!! >= 36_000 && first.liveOffsetMs != null)
        // The place didn't change with the word.
        assertEquals(before.last().positionMs.toDouble(), first.positionMs.toDouble(), 1_500.0)
    }

    @Test
    fun `also one whose segments are shorter than it says`() {
        val fromMs = nowMs
        origin.on(LIST) { list(segments = 8 + grownBy(fromMs, everyMs = 4_000), seconds = 4, most = 6) }
        open(LIST)
        awaitPlaying()
        val playsAtMs = nowMs
        bench.runUntil("it is live") { bench.now.isLive }
        assertTrue("after ${nowMs - playsAtMs} ms", nowMs - playsAtMs in 30_000..120_000)
        bench.snapshots.filter { !it.isLive }.forEach(::assertUnknownList)
    }

    /** Media3 would wait for that place, however long it takes. */
    @Test
    fun `one that hasn't come as far as was asked for begins near its end`() {
        origin.on(LIST) {
            Thread.sleep(500)
            list(segments = 10)
        }
        open(LIST, startMs = 40 * 60_000)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 35_000..50_000)
        assertEquals(60_000L, runUntilEnded().durationMs)
        assertTrue(bench.snapshots.none { it.isLive })
    }

    @Test
    fun `one that lets go of its beginning is a channel from its second copy on, and goes to its edge whatever was asked for`() {
        val fromMs = nowMs
        origin.on(LIST) {
            Thread.sleep(200)
            list(first = 100 + grownBy(fromMs), segments = 10)
        }
        for ((openId, startMs) in listOf(1L to 0L, 2L to 20_000L, 3L to 40 * 60_000L, 4L to null)) {
            open(LIST, startMs, openId)
            awaitPlaying(openId)
            val playsAtMs = nowMs
            bench.runUntil("$startMs: it is live") { bench.now.isLive }
            assertTrue("$startMs: after ${nowMs - playsAtMs} ms", nowMs - playsAtMs < 3 * SEGMENT * 1_000)
            bench.snapshots.filter { it.openId == openId && !it.isLive }.forEach(::assertUnknownList)
            bench.runUntil("$startMs: it is at its edge") { bench.now.playing && bench.now.atLiveEdge }
            assertTrue("$startMs: ${bench.now}", bench.now.isSeekable && bench.now.positionMs in 35_000..75_000)
            // Once: from then on it is the viewer's.
            val seekId = openId + 10
            player.seekTo(seekId, bench.now.seekableStartMs!! + 20_000, keyframe = false)
            bench.runUntil("$startMs: it is back") { bench.now.seekId == seekId && bench.now.playing }
            run(15_000)
            assertFalse("$startMs: ${bench.now}", bench.now.atLiveEdge)
        }
    }

    /** What has been told since it was live. */
    private val sinceLive get() = bench.snapshots.dropWhile { !it.isLive }

    @Test
    fun `it isn't sent there again where somebody has asked for that before it was there`() {
        val fromMs = nowMs
        origin.on(LIST) {
            Thread.sleep(500)
            list(first = 100 + grownBy(fromMs), segments = 10)
        }
        open(LIST, startMs = 0)
        player.seekToLiveEdge()
        awaitPlaying()
        bench.runUntil("it is live") { bench.now.isLive }
        run(10_000)
        assertTrue("$sinceLive", sinceLive.none { it.state == BUFFERING })
    }

    @Test
    fun `nor from where somebody has jumped to`() {
        val gone = AtomicInteger()
        origin.on(LIST) { list(first = 5 + gone.get(), segments = 10) }
        open(LIST, startMs = 0)
        awaitPlaying()
        // It has stood for so long that it was taken for a film.
        bench.runUntil("it can be sought in") { bench.now.isSeekable }
        player.seekTo(1, 20_000, keyframe = false)
        gone.set(1)
        bench.runUntil("it is live") { bench.now.isLive }
        run(3_000)
        assertTrue("${bench.now}", bench.now.run { playing && !atLiveEdge && positionMs in 20_000..35_000 })
    }

    @Test
    fun `nor where its pace had shown what it is`() {
        val fromMs = nowMs
        val gone = AtomicInteger()
        origin.on(LIST) { gone.get().let { list(first = it, segments = 5 + grownBy(fromMs) - it) } }
        open(LIST, startMs = 0)
        awaitPlaying()
        bench.runUntil("it is live") { bench.now.isLive }
        gone.set(2)
        bench.runUntil("its beginning is gone") { bench.now.seekableStartMs!! > 0 }
        run(5_000)
        assertTrue("$sinceLive", sinceLive.none { it.state == BUFFERING })
    }

    @Test
    fun `a film may count its segments from any number`() {
        origin.on(LIST) { list(first = 5, segments = 10) }
        for ((openId, startMs) in listOf(1L to 0L, 2L to 40_000L)) {
            open(LIST, startMs, openId)
            awaitPlaying(openId)
            assertEquals("${bench.now}", startMs.toDouble(), bench.now.positionMs.toDouble(), 2_000.0)
            val end = runUntilEnded(openId)
            assertEquals("$end", 60_000L, end.durationMs)
            assertEquals("$end", 60_000.0, end.positionMs.toDouble(), 1_000.0)
            assertGoesOn(openId)
        }
    }

    @Test
    fun `a channel that nobody has called one is built anew at its edge, once it has left the place of a pause behind`() {
        val fromMs = nowMs
        origin.on(LIST) { list(first = 100 + grownBy(fromMs), segments = 10) }
        open(LIST)
        awaitPlaying()
        player.pause()
        run(90_000)
        player.playback!!.rebuild()
        player.play()
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.run { isLive && atLiveEdge })
    }
}
