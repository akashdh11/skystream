package dev.akash.skyplayer

import android.net.ConnectivityManager
import android.net.Network
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.Clock
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.ExoTimeoutException
import androidx.media3.exoplayer.source.BehindLiveWindowException
import dev.akash.skyplayer.buffer.Show
import dev.akash.skyplayer.buffer.ShowSource
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.ErrorBench.Companion.slowly
import dev.akash.skyplayer.errors.ErrorBench.Companion.status
import dev.akash.skyplayer.errors.OutageTimes
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.errors.pack
import dev.akash.skyplayer.errors.playlist
import dev.akash.skyplayer.errors.sound
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.WholeFileInstead
import dev.akash.skyplayer.net.brokenConnection
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.FAILED
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import java.util.concurrent.atomic.AtomicBoolean
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okio.Buffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowLog
import org.robolectric.shadows.ShadowNetwork

private const val FILM = "/film"

/** What the viewer sees when a server, a connection or a file lets the player down, and what Dart hears of it. */
@RunWith(RobolectricTestRunner::class)
internal class RecoveringTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player
    private val origin get() = net.origin

    private val failures get() = bench.events.filter { it.kind == EventKindMessage.FAILED }
    private val states get() = bench.snapshots.map { it.state }
    private val nowMs get() = SystemClock.elapsedRealtime()
    private val picture get() = bench.builds.last().picture

    /** How often an ExoPlayer was prepared and got as far as to its decoder. */
    private val tries get() = bench.happened.count { "has the decoder" in it }

    private fun ends() = states.zipWithNext().count { (a, b) -> a != b && b == ENDED }

    /** Opens what the server has at [FILM]. */
    private fun open(
        type: MediaTypeMessage = MediaTypeMessage.PROGRESSIVE,
        openId: Long = 1,
        startMs: Long? = null,
        kind: SourceKindMessage = SourceKindMessage.REMOTE,
        isLiveHint: Boolean? = null,
        maxBufferMs: Long = 2_000,
        times: OutageTimes = if (type == MediaTypeMessage.PROGRESSIVE) ErrorBench.TIMES else ErrorBench.STREAM_TIMES,
    ) {
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.speed = 20
        bench.tools.outageTimes = times
        val request =
            bench.request(openId, startMs, isLocal = false, uri = origin.at(FILM), type = type, maxBufferMs = maxBufferMs)
        player.open(request.copy(source = request.source.copy(kind = kind, isLiveHint = isLiveHint)))
    }

    /** Opens a film that is always there. What stops it a test puts into its [picture]. */
    private fun play(openId: Long = 1, startMs: Long? = 10_000) {
        bench.speed = 10
        bench.open(openId, startMs = startMs)
        awaitPlaying(openId)
    }

    private fun awaitPlaying(openId: Long = 1) =
        bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }

    private fun run(ms: Long) {
        val end = nowMs + ms
        bench.runUntil("$ms ms are over") { nowMs >= end }
    }

    private fun awaitStanding() = bench.runUntil("the picture stands") { bench.now.state == BUFFERING }

    /** Where the pictures of [servePictures] end after two pieces, and not where a slow computer has yet to load. */
    private fun awaitGap() = bench.runUntil("the picture stands where it ends") {
        bench.now.state == BUFFERING && bench.now.positionMs >= 3_400
    }

    private fun EventMessage.says() = Triple(failureKind, httpStatus, recoverable)

    /** Nothing that was told since [from] has jumped back, or lost what was known. */
    private fun assertSteady(from: Int = 0, byMs: Long = 50) {
        val told = bench.told.drop(from).filterIsInstance<SnapshotMessage>()
        for ((before, it) in told.zipWithNext()) {
            assertTrue("$before\n$it", it.positionMs >= before.positionMs - byMs || it.seekId != before.seekId)
            assertTrue("$before\n$it", it.durationMs >= before.durationMs)
        }
    }

    /**
     * What Dart is promised of every failure, so each test here ends with it: after one that can be mended the
     * engine plays on, or says one that can't. And after that one nothing is said of the open any more.
     */
    @After
    fun `no failure ends in silence, and none is final twice`() = bench.assertFailuresEndWell()

    // An outage.

    private val isAway = AtomicBoolean()

    /** Three segments of ten seconds, of which only the first can be had while the server [isAway]. */
    private fun serveSegments(isAwayWith: Int = 503) {
        origin.serve(FILM, playlist(3))
        for (number in 0..2) origin.on("/$number.aac") {
            if (number > 0 && isAway.get()) status(isAwayWith) else Origin.part(sound(10), it).build()
        }
    }

    @Test
    fun `an outage is told once, when the picture stops for it, and then it plays on from there`() {
        isAway.set(true)
        serveSegments()
        open(MediaTypeMessage.HLS)
        awaitPlaying()
        run(4_000)
        assertEquals("what is there plays on, and nobody hears of it", emptyList<Any>(), failures)
        awaitStanding()
        val stands = bench.now
        run(30_000)
        assertEquals(listOf(Triple(FailureKindMessage.NETWORK, 503L, true)), failures.map { it.says() })
        assertEquals(BUFFERING, bench.now.state)
        assertEquals(stands.positionMs to 30_000L, bench.now.positionMs to bench.now.durationMs)
        assertTrue("$stands", stands.positionMs in 9_000..10_500)

        isAway.set(false)
        bench.runUntil(ENDED)
        assertEquals(1, failures.size)
        assertEquals(1, bench.builds.size)
        // Without a picture Media3's own clock is seldom looked at.
        assertSteady(byMs = 1_300)
    }

    @Test
    fun `it gives up after a minute, and then nothing is left`() {
        isAway.set(true)
        serveSegments()
        open(MediaTypeMessage.HLS)
        bench.runUntil("it is told") { failures.isNotEmpty() }
        val sinceMs = nowMs
        bench.runUntil(FAILED)
        assertTrue("${nowMs - sinceMs}", nowMs - sinceMs in 59_000..62_000)
        assertEquals(listOf(true, false), failures.map { it.recoverable })
        assertEquals(Triple(FailureKindMessage.NETWORK, 503L, false), failures.last().says())
        assertTrue("${bench.now}", bench.now.positionMs in 9_000..10_500)

        assertNull(player.playback)
        bench.runUntil("the thread has ended") { bench.threads.isEmpty() }
        val asked = origin.asked.size
        run(60_000)
        assertEquals(asked, origin.asked.size)
        val words = failures.joinToString { it.message!! } + ShadowLog.getLogs().joinToString { "${it.msg} ${it.throwable}" }
        assertFalse(words, "films.example" in words || "127.0.0.1" in words || ".aac" in words)
    }

    @Test
    fun `paused a busy server is asked every eight seconds, off the screen soon no more, and never given up`() {
        isAway.set(true)
        serveSegments()
        open(MediaTypeMessage.HLS)
        bench.runUntil("it is told") { failures.isNotEmpty() }
        // Off the screen its ExoPlayer goes after half a minute, and then nothing asks any more.
        val nobodyWaits = listOf<Pair<() -> Unit, IntRange>>(player::pause to 22..28, { player.setOnScreen(false) } to 0..9)
        for ((leave, times) in nobodyWaits) {
            leave()
            run(10_000)
            origin.asked.clear()
            bench.speed = 60
            run(200_000)
            bench.speed = 20
            assertTrue("${origin.asked.size}", origin.asked.size in times)
            assertEquals(BUFFERING, bench.now.state)
            // Back for a moment, and it is still away.
            player.setOnScreen(true)
            player.play()
            run(30_000)
        }
        assertTrue(failures.all { it.recoverable == true })
        isAway.set(false)
        awaitPlaying()
        assertSteady(byMs = 1_300)
    }

    @Test
    fun `a link that has expired in the middle is told at once, and it is over a minute after the picture stands`() {
        isAway.set(true)
        serveSegments(isAwayWith = 403)
        // It wants more than the first part, and so it asks for the second one at once.
        open(MediaTypeMessage.HLS, maxBufferMs = 20_000)
        awaitPlaying()
        run(1_000)
        val isRefused = Triple(FailureKindMessage.EXPIRED, 403L, true)
        assertEquals("what is there still plays", listOf(isRefused), failures.map { it.says() })
        awaitStanding()
        val standsAtMs = nowMs
        bench.runUntil(FAILED)
        assertEquals(60_000.0, (nowMs - standsAtMs).toDouble(), 2_000.0)
        assertEquals(listOf(isRefused, isRefused.copy(third = false)), failures.map { it.says() })
        assertTrue("where what was loaded is over: ${bench.now}", bench.now.positionMs in 9_000..10_500)
    }

    @Test
    fun `a film that is refused for a while plays on from there, and is asked for less and less often`() {
        isAway.set(true)
        serveSegments(isAwayWith = 403)
        open(MediaTypeMessage.HLS)
        awaitStanding()
        run(30_000)
        assertEquals(BUFFERING, bench.now.state)
        // At once and after 0.5 and 1 s, then it runs short: at once, every five seconds, and every ten.
        val tries = origin.askedFor("/1.aac").size
        assertTrue("$tries", tries in 6..14)
        isAway.set(false)
        awaitPlaying()
        bench.runUntil(ENDED)
        assertEquals(listOf(true), failures.map { it.recoverable })
        assertSteady()
    }

    @Test
    fun `while it is paused a refused film isn't asked for, and at once when it goes on`() {
        isAway.set(true)
        serveSegments(isAwayWith = 403)
        open(MediaTypeMessage.HLS)
        awaitPlaying()
        player.pause()
        run(5_000)
        val before = origin.askedFor("/1.aac").size
        run(600_000)
        assertEquals(before, origin.askedFor("/1.aac").size)
        isAway.set(false)
        player.play()
        bench.runUntil(ENDED)
        assertEquals(before + 1, origin.askedFor("/1.aac").size)
        assertEquals(1, ends())
    }

    /** Many servers say 403 of a file that they don't have. */
    @Test
    fun `a channel whose parts are refused is found again at its edge, by its playlist`() {
        val channel = HlsChannel(origin, FILM)
        run(30_000)
        open(MediaTypeMessage.HLS)
        awaitPlaying()
        // So far behind the edge that the parts there are others, once what is loaded has played.
        player.pause()
        run(10_000)
        player.play()
        val lost = channel.aired + 9
        channel.refuses = { number -> 403.takeIf { number in lost..lost + 2 } }
        awaitStanding()
        awaitPlaying()
        assertEquals("nobody hears of it", emptyList<Any>(), failures)
        // Where the edge is by then is a matter of how long it has taken.
        val asked = origin.asked.mapNotNull { it.url.encodedPath.removeSurrounding("/", ".aac").toIntOrNull() }
        assertTrue("$lost of $asked", asked.any { it > lost + 2 })
    }

    @Test
    fun `a viewer at a channel's edge goes on behind a part that is refused, without a word`() =
        assertGoesOnBehindGap(403, FILM)

    @Test
    fun `a viewer at a channel's edge goes on behind one that is gone, too`() = assertGoesOnBehindGap(404, FILM)

    @Test
    fun `a viewer at a channel's edge goes on behind one that no quality has`() =
        assertGoesOnBehindGap(404, "/low.m3u8", "/high.m3u8")

    /** What is left out counts as loaded, and here a part or two are all that may lie ahead. */
    @Test
    fun `but a channel whose parts are all refused, or gone, is told once, and is over after a minute`() {
        for ((i, status) in listOf(403, 404).withIndex()) {
            val openId = i + 1L
            val channel = HlsChannel(origin, FILM)
            run(30_000)
            open(MediaTypeMessage.HLS, openId)
            awaitPlaying(openId)
            channel.refuses = { status }
            bench.runUntil("the picture stands") { bench.now.openId == openId && bench.now.state == BUFFERING }
            val fromMs = nowMs
            bench.runUntil(FAILED)
            val told = failures.filter { it.openId == openId }.map { it.httpStatus to it.recoverable }
            // Another link may help where the server refuses, so that is told before.
            assertEquals(if (status == 403) listOf(403L to true, 403L to false) else listOf(404L to false), told)
            assertTrue("$status: ${nowMs - fromMs} ms", nowMs - fromMs <= 120_000)
        }
    }

    /** The channel has a playlist at each of the [paths], and one part is in none of them. */
    private fun assertGoesOnBehindGap(status: Int, vararg paths: String) {
        val lists = paths.map { HlsChannel(origin, it) }
        if (lists.size > 1) origin.serve(FILM, qualities(paths.asList()))
        run(30_000)
        // It loads each part as soon as that is on air.
        open(MediaTypeMessage.HLS, maxBufferMs = 30_000)
        awaitPlaying()
        val lost = lists.first().aired + 8
        for (list in lists) list.refuses = { number -> status.takeIf { number == lost } }
        bench.runUntil("the part behind it is asked for") { origin.askedFor("/${lost + 1}.aac").isNotEmpty() }
        run(10_000)
        awaitPlaying()
        assertEquals("nobody hears of it", emptyList<Any>(), failures)
        val asked = origin.askedFor("/$lost.aac").size
        assertTrue("$asked", asked in 4..3 + lists.size)
        val log = ShadowLog.getLogs().mapNotNull { it.msg }.filter { "FreshPlaylist" in it }
        assertEquals("nor does it begin anew", emptyList<String>(), log)
    }

    private fun qualities(lists: List<String>) = lists.withIndex().joinToString("\n", "#EXTM3U\n", "\n") { (i, path) ->
        "#EXT-X-STREAM-INF:BANDWIDTH=${64_000 * (i + 1)},CODECS=\"mp4a.40.2\"\n$path"
    }.encodeToByteArray()

    @Test
    fun `a channel that is refused at its edge too is tried for a minute, every few seconds`() =
        assertTriedAtItsEdge(inMp4 = false)

    /** There something comes with each try: what the refused part begins with. */
    @Test
    fun `also in MP4, and nobody hears of it twice`() = assertTriedAtItsEdge(inMp4 = true)

    private fun assertTriedAtItsEdge(inMp4: Boolean) {
        val channel = HlsChannel(origin, FILM, inMp4)
        run(30_000)
        // No loader waits by the real clock here: each try is another playlist.
        open(MediaTypeMessage.HLS, times = OutageTimes())
        awaitPlaying()
        channel.refuses = { 403 }
        awaitStanding()
        // Until then it has asked for one part four times, and for one at the edge.
        bench.runUntil("it is told") { failures.isNotEmpty() }
        val before = origin.asked.size
        run(35_000)
        assertEquals(listOf(Triple(FailureKindMessage.EXPIRED, 403L, true)), failures.map { it.says() })
        val asked = origin.asked.drop(before).count { ".aac" in it.url.encodedPath || ".m4s" in it.url.encodedPath }
        // Every five seconds until it has stood for twenty, and then every ten.
        assertTrue("$asked", asked in 4..7)
        channel.refuses = { null }
        awaitPlaying()
        channel.refuses = { 403 }
        run(10_000)
        bench.runUntil(FAILED)
        assertEquals(FailureKindMessage.EXPIRED to false, failures.last().let { it.failureKind to it.recoverable })
    }

    @Test
    fun `that a server has only the whole film is told where another place was asked for, and only there`() {
        bench.prepare = { it.picture.error = WholeFileInstead() }
        val starts = listOf(null to FailureKindMessage.NETWORK, 0L to FailureKindMessage.NETWORK,
            60_000L to FailureKindMessage.WHOLE_FILE_ONLY)
        for ((i, start) in starts.withIndex()) {
            val (startMs, kind) = start
            bench.open(openId = i + 1L, startMs = startMs)
            bench.runUntil("$startMs fails") { bench.now.openId == i + 1L && bench.now.state == FAILED }
            assertEquals("$startMs", Triple(kind, null, false), failures.last().says())
        }
    }

    @Test
    fun `it is told too where a film breaks off that began at its start`() {
        play(startMs = null)
        bench.prepare = { it.picture.error = WholeFileInstead() }
        picture.error = WholeFileInstead()
        bench.runUntil(FAILED)
        assertEquals(Triple(FailureKindMessage.WHOLE_FILE_ONLY, null, false), failures.last().says())
    }

    /** The first page of an Ogg file, with the header of a Theora picture in it. */
    private val theora = "OggS".toByteArray() + byteArrayOf(0, 2) + ByteArray(20) + byteArrayOf(1, 42, 0x80.toByte()) +
        "theora".toByteArray() + ByteArray(35)

    @Test
    fun `the app can tell whether the server gives as much as the film needs`() {
        val film = longFilm(30)
        origin.on(FILM) { Origin.part(film.bytes, it).slowly(bytes = film.bytes.size / 200L).build() }
        open()
        awaitPlaying()
        run(2_000)
        val extra = player.stats().extra
        assertEquals((film.bytes.size * 8L / 60).toDouble(), extra.getValue("filmBitsPerSecond").toDouble(), 100.0)
        assertTrue("$extra", extra.getValue("networkBytesPerSecond").toLong() > 0)
        bench.runUntil("it has loaded what it wants") { "networkRests" in player.stats().extra }
        player.stop()
        assertEquals(emptyMap<String, String>(), player.stats().extra)
    }

    @Test
    fun `a film that no reader takes is told as one that the engine can't read, and not as a broken one`() {
        origin.serve(FILM, theora)
        open()
        bench.runUntil(FAILED)
        assertEquals(listOf(Triple(FailureKindMessage.UNSUPPORTED, null, false)), failures.map { it.says() })
    }

    @Test
    fun `a file that is no film fails at once, and is never called live`() {
        val picture = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A) + ByteArray(4_000)
        val photo = byteArrayOf(-1, 0xD8.toByte(), -1, 0xE0.toByte(), 0, 16) + "JFIF".toByteArray() + ByteArray(4_000)
        var openId = 0L
        for ((what, bytes) in listOf("a ZIP" to pack(), "a picture" to picture, "a photo" to photo)) {
            for (hasLength in listOf(true, false)) {
                openId++
                origin.asked.clear()
                origin.on(FILM) { if (hasLength) Origin.part(bytes, it).build() else Origin.withoutLength(bytes, it) }
                open(openId = openId)
                bench.runUntil("$what, with a length: $hasLength") { bench.now.openId == openId && bench.now.state == FAILED }
                val told = bench.snapshots.filter { it.openId == openId }
                assertEquals(what, listOf(OPENING, FAILED), told.map { it.state }.distinct())
                assertTrue(what, told.none { it.isLive || it.durationMs != 0L })
                val failure = failures.single { it.openId == openId }
                assertEquals(what, Triple(FailureKindMessage.SOURCE, null, false), failure.says())
                assertEquals("$what is asked for once", 1, origin.asked.size)
            }
        }
    }

    @Test
    fun `a torrent may take its time before the first picture`() {
        val film = longFilm(30)
        origin.on(FILM) { if (origin.asked.size < 8) status(500) else Origin.part(film.bytes, it).build() }
        open(kind = SourceKindMessage.TORRENT)
        awaitPlaying()
        assertTrue("${failures.map { it.says() }}", failures.all { it.recoverable == true })
        assertEquals(1, bench.builds.size)
    }

    // A channel without a window.

    /** Six seconds of a radio station, and then its server hangs up. It never says how long that will be. */
    private fun radio(request: RecordedRequest) =
        Origin.withoutLength(sound(6), request).newBuilder().slowly(bytes = 500).build()

    @Test
    fun `a channel whose server hangs up again and again never ends, and its clock goes on`() {
        origin.on(FILM, ::radio)
        open()
        bench.runUntil("three times it has gone on") { origin.askedFor(FILM).size >= 4 && bench.now.positionMs > 18_000 }
        awaitPlaying()
        // Nobody can know that it has no end: it never comes for long enough.
        assertTrue("${bench.now}", ENDED !in states && bench.now.run { !isLive && durationMs == 0L })
        // By the clock, six seconds came with each connection at most.
        assertTrue("${bench.now}", bench.now.positionMs <= origin.askedFor(FILM).size * 6_100L)
        assertSteady(byMs = 1_300)
        assertTrue("${failures.map { it.says() }}", failures.all { it.recoverable == true })
        assertTrue("any other place than its start costs a second connection", origin.asked.all { it.headers["Range"] == null })
        assertEquals(1, bench.builds.size)

        player.pause()
        run(5_000)
        val asked = origin.asked.size
        val at = bench.now.positionMs
        run(120_000)
        assertEquals("a paused channel is left alone", asked, origin.asked.size)
        player.play()
        awaitPlaying()
        bench.runUntil("it goes on") { bench.now.positionMs > at + 7_000 }
        assertSteady(byMs = 1_300)
    }

    /** As a server sends a film whose size it doesn't know. Where it [isCut] the connection breaks in the middle. */
    private fun inPieces(bytes: ByteArray, isCut: Boolean = false, tag: String = "a", code: Int = 200) =
        MockResponse.Builder().code(code).chunkedBody(Buffer().write(bytes), 1_000).addHeader("ETag", "\"$tag\"")
            .apply { if (isCut) onResponseBody(SocketEffect.CloseSocket()) }.slowly(bytes = 2_000).build()

    @Test
    fun `a film without a size goes on where its connection broke, with its rest or with all of it again`() {
        val film = sound(20)
        val answers = listOf<(from: Int) -> MockResponse>(
            { Origin.range(film, it, film.lastIndex).build() },
            { inPieces(film.copyOfRange(it, film.size), code = 206) },
            { inPieces(film) },
        )
        for ((index, rest) in answers.withIndex()) {
            val openId = index + 1L
            origin.asked.clear()
            origin.on(FILM) { it.from()?.let(rest) ?: inPieces(film, isCut = true) }
            open(openId = openId, isLiveHint = false)
            bench.runUntil("$index is over") { bench.now.openId == openId && bench.now.state == ENDED }
            val told = bench.snapshots.filter { it.openId == openId }
            for ((a, b) in told.zipWithNext()) assertTrue("$index: $a\n$b", b.positionMs >= a.positionMs - 50)
            // Its last answer has said that this was all.
            assertEquals("$index: ${bench.now}", 20_000.0, bench.now.durationMs.toDouble(), 500.0)
            val asked = origin.asked.map { it.from() ?: 0 }
            assertEquals("$index: $asked", 2, asked.size)
            assertEquals("$index: $asked", film.size / 2.0, asked.last().toDouble(), film.size / 10.0)
        }
        assertEquals(emptyList<Any>(), failures)
        assertEquals(answers.size, bench.builds.size)
    }

    @Test
    fun `a film without a size whose server just lets go plays on to its end, and that is asked for`() {
        val film = sound(20)
        for ((openId, cut) in listOf(1L to film.size / 2, 2L to film.size)) {
            origin.asked.clear()
            origin.on(FILM) {
                when (it.from()) {
                    null -> Origin.withoutLength(film.copyOf(cut), it).newBuilder().slowly(bytes = 2_000).build()
                    in 0 until film.size -> Origin.withoutLength(film, it)
                    else -> Origin.part(film, it).build()
                }
            }
            open(openId = openId, isLiveHint = false)
            bench.runUntil("$cut is over") { bench.now.openId == openId && bench.now.state == ENDED }
            assertEquals("$cut: ${bench.now}", 20_000.0, bench.now.positionMs.toDouble(), 500.0)
            assertEquals("no answer has said how long it is", 0L, bench.now.durationMs)
            assertEquals("$cut", listOf(0, cut, film.size).distinct(), origin.asked.map { it.from() ?: 0 })
        }
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `where another file has come in its place, it ends with an error there and never shows the start`() {
        val film = sound(20)
        origin.on(FILM) { if (it.from() == null) inPieces(film, isCut = true) else inPieces(film, tag = "b") }
        open(isLiveHint = false)
        bench.runUntil(FAILED)
        assertEquals(FailureKindMessage.EXPIRED to false, failures.last().run { failureKind to recoverable })
        assertEquals("${bench.now}", 10_000.0, bench.now.positionMs.toDouble(), 1_500.0)
        assertSteady()
        assertTrue(ENDED !in states)
    }

    @Test
    fun `a film that could only begin at its start again is given up, or it would do so in the middle`() {
        // No connection gets any further than the first.
        origin.on(FILM) { inPieces(sound(20), isCut = true) }
        open(isLiveHint = false)
        bench.runUntil(FAILED)
        assertEquals(FailureKindMessage.NETWORK to false, failures.last().run { failureKind to recoverable })
        assertTrue("${bench.now}", bench.now.positionMs > 5_000)
        assertSteady()
        assertTrue(ENDED !in states)
    }

    // What a source really is, and where it ends.

    @Test
    fun `a playlist that is declared as a file plays, and so does a file declared as a playlist`() {
        serveSegments()
        open(MediaTypeMessage.PROGRESSIVE)
        awaitPlaying()
        assertEquals(2, bench.builds.size)

        origin.serve(FILM, longFilm(30).bytes)
        open(MediaTypeMessage.HLS, openId = 2, startMs = 20_000)
        awaitPlaying(openId = 2)
        assertTrue("${bench.now}", bench.now.positionMs in 20_000..26_000)
        assertEquals(4, bench.builds.size)
        assertEquals("nobody hears of it", emptyList<Any>(), failures)
        assertEquals(listOf(OPENING, READY), bench.snapshots.filter { it.openId == 2L }.map { it.state }.distinct())
    }

    @Test
    fun `a film that was cut off fails where its data ends, and never ends`() {
        origin.serve(FILM, longFilm(clusters = 10, seconds = 60).bytes)
        open()
        bench.runUntil(FAILED)
        assertEquals(listOf(Triple(FailureKindMessage.SOURCE, null, false)), failures.map { it.says() })
        assertTrue("${bench.now}", bench.now.positionMs in 17_000..21_500)
        assertTrue(ENDED !in states)
    }

    @Test
    fun `a film that lacks little ends with its last picture, and can be seen again from there`() {
        origin.serve(FILM, longFilm(clusters = 30, seconds = 64).bytes)
        open(startMs = 50_000)
        bench.runUntil(ENDED)
        val end = bench.now
        assertTrue("$end", end.positionMs in 57_000..61_500)
        assertEquals(64_000L, end.durationMs)
        run(20_000)
        assertEquals("nothing moves after it", end.positionMs, bench.now.positionMs)
        player.pause()
        player.play()
        run(2_000)
        assertEquals(1, ends())

        player.seekTo(seekId = 1, positionMs = 52_000, keyframe = false)
        assertEquals(BUFFERING to 52_000L, bench.now.state to bench.now.positionMs)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 51_900..54_000)
        bench.runUntil(ENDED)
        assertEquals(2, ends())
        assertEquals(emptyList<Any>(), failures)
        assertEquals(1, bench.builds.size)
    }

    /** At 80 Mbit/s, on a fast link: a few seconds of its picture fill any buffer once the sound is over. */
    private fun silentAtTheEnd(seconds: Int) = Show(
        seconds = 100, megabits = 80.0, pictures = 0, sounds = 0, link = 800.0, latencyMs = 0, silent = seconds,
    )

    @Test
    fun `credits without sound are the end, and a film that falls silent in the middle is broken`() {
        bench.speed = 20
        for ((openId, silentS) in listOf(1L to 9, 2L to 40)) {
            bench.newParts = { needs ->
                val parts = bench.newBuild(needs).parts
                val show = needs.buffers.around(ShowSource(silentAtTheEnd(silentS), Clock.DEFAULT))
                PlayerParts(parts.renderers, parts.loadControl, parts.trackSelector) { show }
            }
            player.open(bench.request(openId, isLocal = false))
            bench.runUntil("$openId is over") { bench.now.openId == openId && bench.now.state in listOf(ENDED, FAILED) }
            assertTrue("${bench.now}", bench.now.positionMs / 1_000 in 99 - silentS..101 - silentS)
        }
        assertEquals(1, ends())
        assertEquals(listOf(2L to FailureKindMessage.SOURCE), failures.map { it.openId to it.failureKind })
    }

    // An error that stops the player itself. The film goes on when it is taken away.

    private fun breakNow(error: Exception = brokenConnection()) {
        picture.error = error
        awaitStanding()
    }

    @Test
    fun `an error of the connection that stops the player is mended where it stood`() {
        play()
        val said = bench.told.size
        breakNow()
        run(6_000)
        picture.error = null
        awaitPlaying()
        assertSteady(from = said)
        assertEquals(listOf(Triple(FailureKindMessage.NETWORK, null, true)), failures.map { it.says() })
        assertEquals(1, bench.builds.size)
        run(3_000)
        assertEquals(READY, bench.now.state)
    }

    @Test
    fun `where it comes again and again that has an end too, and waits between two tries`() {
        play()
        breakNow()
        val sinceMs = nowMs
        val before = tries
        bench.runUntil(FAILED)
        assertTrue("${nowMs - sinceMs}", nowMs - sinceMs in 59_000..63_000)
        assertTrue("${tries - before} tries", tries - before in 8..16)
        assertEquals(listOf(true, false), failures.map { it.recoverable })
    }

    @Test
    fun `paused it is only noted, and a seek tries once`() {
        play()
        player.pause()
        breakNow()
        val before = tries
        bench.speed = 60
        run(300_000)
        assertEquals(before, tries)
        assertEquals(emptyList<Any>(), failures)
        player.seekTo(seekId = 1, positionMs = 30_000, keyframe = false)
        run(60_000)
        assertEquals(before + 1, tries)
        bench.speed = 10
        assertEquals(30_000L, bench.now.positionMs)

        picture.error = null
        player.seekTo(seekId = 2, positionMs = 40_000, keyframe = false)
        bench.runUntil("it shows that place") { bench.now.state == READY }
        assertTrue("${bench.now}", bench.now.paused && bench.now.positionMs == 40_000L)
        breakNow()
        picture.error = null
        player.play()
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 40_000..42_000)
    }

    @Test
    fun `a pause within a wait holds it up, and a seek within it leads there`() {
        play()
        breakNow()
        run(8_000)
        player.pause()
        val before = tries
        run(30_000)
        assertEquals(before, tries)
        player.play()
        run(8_000)
        picture.error = null
        player.seekTo(seekId = 1, positionMs = 30_000, keyframe = false)
        val said = bench.told.size
        assertEquals(BUFFERING to 30_000L, bench.now.state to bench.now.positionMs)
        awaitPlaying()
        assertSteady(from = said)
        assertTrue("${bench.now}", bench.now.positionMs in 30_000..31_500)
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `another ExoPlayer within a wait takes its place`() {
        play()
        breakNow()
        run(8_000)
        val said = bench.told.size
        player.playback!!.rebuild()
        awaitPlaying()
        val before = tries
        run(10_000)
        assertEquals("nothing is left of the old one's plans", before to 2, tries to bench.builds.size)
        assertSteady(from = said)
        assertEquals(READY, bench.now.state)
    }

    @Test
    fun `an open within a wait is the end of it`() {
        play()
        breakNow()
        run(8_000)
        play(openId = 2, startMs = 40_000)
        val said = bench.told.size
        run(90_000)
        assertTrue(bench.told.drop(said).none { it is EventMessage })
        assertEquals(2L, bench.now.openId)
        assertEquals(2, bench.builds.size)
        assertEquals(1, failures.size)
    }

    private fun undecodable(renderer: String = "MediaCodecRenderer") = ExoPlaybackException.createForRenderer(
        IllegalStateException(), renderer, 0, PlayerBench.PICTURE, C.FORMAT_HANDLED, null, false,
        PlaybackException.ERROR_CODE_DECODING_FAILED,
    )

    @Test
    fun `a decoder that fails while the connection is broken gets its other one, and the minute goes on`() {
        play()
        breakNow()
        val sinceMs = nowMs
        run(20_000)
        bench.prepare = { it.picture.error = brokenConnection() }
        picture.error = undecodable()
        bench.runUntil("another is built") { bench.builds.size == 2 }
        assertEquals(listOf(FailureKindMessage.NETWORK, FailureKindMessage.DECODER), failures.map { it.failureKind })
        bench.runUntil(FAILED)
        assertTrue("${nowMs - sinceMs}", nowMs - sinceMs in 59_000..63_000)
        assertEquals(2, bench.builds.size)
        run(90_000)
        assertEquals("two that could be mended, and one end", listOf(true, true, false), failures.map { it.recoverable })
    }

    // A picture that comes only after the start, in HLS.

    /**
     * Segments of two seconds, each with a picture or without one. The times break off at each change. The last part of each
     * is empty: who stops where the sound ends stands clearly before the next one.
     */
    private fun servePictures(vararg has: Boolean, inMp4: Boolean, at: String = FILM, each: String = "") = origin.serve(
        at,
        buildString {
            append("#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:2\n")
            for ((i, isThere) in has.withIndex()) {
                if (i > 0 && isThere != has[i - 1]) append("#EXT-X-DISCONTINUITY\n")
                if (inMp4) append("#EXT-X-MAP:URI=\"/$isThere.mp4\"\n")
                val name = if (inMp4) "$each$i.m4s" else "$each$i.ts"
                append("#EXTINF:2,\n/$name\n")
                val picture = if (isThere) arrayOf(0x1B to BLACK_H264) else emptyArray()
                val fromMs = i * 2_000L
                origin.serve(
                    "/$name",
                    if (!inMp4) transportStream(fromMs, 1_600, *picture)
                    // The picture first, as ffmpeg does it: sound in front of it would be heard before anybody knows of it.
                    else (if (isThere) mp4Fragment(fromMs, track = 2, pieces = 40, ms = 1_600) else byteArrayOf()) +
                        mp4Fragment(fromMs, pieces = 40, ms = 1_600),
                )
            }
            append("#EXT-X-ENDLIST\n")
        }.encodeToByteArray(),
    ).also {
        origin.serve("/false.mp4", mp4Front())
        origin.serve("/true.mp4", mp4Front("H263"))
    }

    /** Between two of them there is no ExoPlayer for a moment. */
    private val showsPicture get() = player.playback?.exo?.currentTracks?.containsType(C.TRACK_TYPE_VIDEO) == true

    private fun assertPictureComes(inMp4: Boolean) {
        servePictures(false, false, true, true, true, inMp4 = inMp4)
        open(MediaTypeMessage.HLS)
        awaitPlaying()
        assertFalse(showsPicture)
        bench.runUntil("the picture is there") { showsPicture }
        assertTrue("what was there has been heard: ${bench.now}", bench.now.positionMs in 3_000..4_500)
        assertEquals(2, bench.builds.size)
        bench.runUntil(ENDED)
        assertEquals(2, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
        assertSteady(byMs = 1_300)
        val before = origin.askedFor(if (inMp4) "/1.m4s" else "/1.ts").size
        assertEquals("the second began before the picture, and had to wait for it", 2, before)
    }

    @Test
    fun `a film whose picture comes only after its start gets it without a word`() = assertPictureComes(inMp4 = false)

    @Test
    fun `also in an MP4, whose list of tracks is a piece of its own`() = assertPictureComes(inMp4 = true)

    /** Without a word in the playlist, as Apple once asked for it: something for links that carry no picture. */
    @Test
    fun `so does a stream whose first quality is its sound alone`() {
        servePictures(*BooleanArray(12), inMp4 = false, at = "/sound.m3u8", each = "sound-")
        servePictures(*BooleanArray(12) { true }, inMp4 = false, at = "/film.m3u8", each = "film-")
        val qualities = "#EXT-X-STREAM-INF:BANDWIDTH=64000\n/sound.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=400000\n/film.m3u8\n"
        origin.serve(FILM, "#EXTM3U\n$qualities".encodeToByteArray())
        open(MediaTypeMessage.HLS, maxBufferMs = 30_000)
        // How much is heard before that is the link's matter: a better quality is taken once ten seconds are loaded.
        bench.runUntil("the picture is there") { showsPicture }
        assertTrue("it began with the first one", origin.askedFor("/sound-0.ts").isNotEmpty())
        bench.runUntil(ENDED)
        assertEquals(2, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `it comes back each time that it was there in between`() {
        servePictures(false, false, true, true, false, false, true, true, inMp4 = false)
        open(MediaTypeMessage.HLS, maxBufferMs = 30_000)
        bench.runUntil("the picture is there") { showsPicture && bench.now.playing }
        bench.runUntil("it is over for now") { bench.now.positionMs > 8_500 }
        breakNow()
        picture.error = null
        awaitPlaying()
        assertFalse(showsPicture)
        bench.runUntil("the picture is there again") { showsPicture }
        bench.runUntil(ENDED)
        assertEquals(3, bench.builds.size)
        assertEquals(listOf(true), failures.map { it.recoverable })
    }

    /** Its gap is longer than what is loaded ahead, so nothing of the picture is there while the player stands. */
    @Test
    fun `a stream whose picture stops goes on with its sound, and has the picture again when that comes back`() {
        servePictures(true, true, *BooleanArray(9), true, true, inMp4 = false)
        open(MediaTypeMessage.HLS, maxBufferMs = 12_000)
        bench.runUntil("the picture is there") { showsPicture && bench.now.playing }
        awaitGap()
        val standsSince = nowMs
        val stands = bench.now
        // The last picture that Media3 can hand on is at 3 472 ms: only the next one ends it.
        assertTrue("$stands", stands.positionMs in 3_400..4_500)
        awaitPlaying()
        assertFalse(showsPicture)
        assertTrue("${nowMs - standsSince} ms", nowMs - standsSince in 4_000..9_000)
        bench.runUntil("the picture is there again") { showsPicture }
        assertTrue("${bench.now}", bench.now.positionMs in 21_000..22_500)
        bench.runUntil(ENDED)
        assertEquals(3, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
        assertSteady(byMs = 1_300)
    }

    /** Each of its gaps is longer than what is loaded ahead. */
    @Test
    fun `it does so each time that the picture stops`() {
        val gap = BooleanArray(9)
        servePictures(true, true, *gap, true, true, *gap, true, inMp4 = false)
        val since = nowMs
        open(MediaTypeMessage.HLS, maxBufferMs = 12_000)
        bench.runUntil(ENDED)
        assertEquals(5, bench.builds.size)
        // The film lasts for 46 s, and before each of the two gaps it stands for a few.
        assertTrue("${nowMs - since} ms", nowMs - since < 80_000)
        assertEquals(emptyList<Any>(), failures)
    }

    private fun openUntilItStops(standsForMs: Long) {
        open(MediaTypeMessage.HLS, maxBufferMs = 12_000)
        bench.runUntil("the picture is there") { showsPicture && bench.now.playing }
        awaitGap()
        run(standsForMs)
    }

    /** Nobody would hear there that the picture is back. */
    @Test
    fun `it stands where the sound has segments of its own`() {
        servePictures(true, true, *BooleanArray(9), true, true, inMp4 = false, at = "/picture.m3u8")
        for (i in 0L..12L) origin.serve("/sound$i.ts", transportStream(i * 2_000, 2_000))
        val sounds = (0..12).joinToString("") { "#EXTINF:2,\n/sound$it.ts\n" }
        val list = "#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:2\n$sounds#EXT-X-ENDLIST\n"
        origin.serve("/sound.m3u8", list.encodeToByteArray())
        val sound = "#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"a\",NAME=\"One\",DEFAULT=YES,AUTOSELECT=YES,URI=\"/sound.m3u8\"\n"
        val all = "#EXTM3U\n$sound#EXT-X-STREAM-INF:BANDWIDTH=900000,AUDIO=\"a\"\n/picture.m3u8\n"
        origin.serve(FILM, all.encodeToByteArray())
        openUntilItStops(standsForMs = 12_000)
        assertEquals(1, bench.builds.size)
        assertEquals(BUFFERING, bench.now.state)
    }

    /** Pictures that can't be read without one before them. Media3 gives none of them on until one can. */
    @Test
    fun `and where the first picture is still to come`() {
        servePictures(*BooleanArray(12) { true }, inMp4 = false)
        val key = BLACK_H264.toList().windowed(4).indexOf(listOf<Byte>(0, 0, 1, 0x65)) + 3
        val more = BLACK_H264.copyOf().also { it[key] = 0x41; it[key + 1] = 0x9A.toByte() }
        for (i in 0L..9L) origin.serve("/$i.ts", transportStream(i * 2_000, 1_600, 0x1B to more))
        open(MediaTypeMessage.HLS, maxBufferMs = 12_000)
        bench.runUntil("its picture is known") { showsPicture }
        run(12_000)
        assertEquals(1, bench.builds.size)
        assertFalse(bench.now.playing)
    }

    /** Whoever comes back finds the picture there, or the sound going on. */
    @Test
    fun `and while it is paused`() {
        servePictures(true, true, *BooleanArray(9), true, true, inMp4 = false)
        openUntilItStops(standsForMs = 1_000)
        player.pause()
        run(12_000)
        assertEquals(1, bench.builds.size)
        player.play()
        awaitPlaying()
        assertEquals(2, bench.builds.size)
    }

    /** What Dart hears of the tracks. */
    private val toldPictures: List<Int>
        get() = bench.told.filterIsInstance<EventMessage>().mapNotNull { it.tracks }
            .map { all -> all.count { it.type == TrackTypeMessage.VIDEO } }

    /**
     * A channel in segments of two seconds whose picture is away in those of these numbers, and that [names] it all the same: in
     * its playlist, in the lists of its segments, or in both.
     */
    private fun serveChannel(away: IntRange, names: Names, inMp4: Boolean = false): HlsChannel {
        val inSegments = names != Names.IN_THE_PLAYLIST
        val channel = HlsChannel(origin, "/channel.m3u8", inMp4, picture = "H263") { number ->
            val fromMs = number * 2_000L
            when {
                inMp4 -> (if (number in away) byteArrayOf() else mp4Fragment(fromMs, track = 2, pieces = 40, ms = 2_000)) +
                    mp4Fragment(fromMs, pieces = 40, ms = 2_000)
                number !in away -> transportStream(fromMs, 2_000, 0x1B to BLACK_H264)
                inSegments -> transportStream(fromMs, 2_000, 0x1B to byteArrayOf())
                else -> transportStream(fromMs, 2_000)
            }
        }
        val codecs = if (names != Names.IN_THE_SEGMENTS) ",CODECS=\"avc1.42c00a,mp4a.40.34\"" else ""
        val all = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=900000$codecs\n/channel.m3u8\n"
        origin.serve(FILM, all.encodeToByteArray())
        return channel
    }

    private enum class Names { IN_THE_PLAYLIST, IN_THE_SEGMENTS, IN_BOTH }

    /** The app's own patience ends after 25 s. */
    private fun assertBeginsWithout(name: String, picture: IntRange, names: Names, inMp4: Boolean = false) {
        serveChannel(away = picture, names, inMp4)
        val since = nowMs
        open(MediaTypeMessage.HLS, maxBufferMs = 12_000)
        awaitPlaying()
        assertFalse(name, showsPicture)
        assertTrue("$name: ${nowMs - since} ms", nowMs - since in 4_000..15_000)
        assertEquals(name, 0, toldPictures.last())
        assertEquals(name, 2, bench.builds.size)
        bench.runUntil("the picture is there") { showsPicture && bench.now.playing }
        assertTrue("$name: ${toldPictures.last()}", toldPictures.last() > 0)
        assertEquals(name, 3, bench.builds.size)
        assertEquals(name, emptyList<Any>(), failures)
    }

    @Test
    fun `a channel whose picture is away as somebody opens it plays its sound, and has the picture as soon as that comes`() =
        assertBeginsWithout("both", 0..18, Names.IN_BOTH)

    @Test
    fun `also where only its playlist names one`() = assertBeginsWithout("playlist", 0..18, Names.IN_THE_PLAYLIST)

    @Test
    fun `and in an MP4, which names it with nothing behind`() =
        assertBeginsWithout("MP4", 0..18, Names.IN_THE_SEGMENTS, inMp4 = true)

    /** The player that begins there anew has shown the picture before, and waits for it as another would. */
    @Test
    fun `so does one that has to begin anew while its picture is away`() {
        serveChannel(away = 8..30, Names.IN_BOTH)
        open(MediaTypeMessage.HLS, maxBufferMs = 12_000)
        bench.runUntil("the picture is there") { showsPicture && bench.now.playing }
        awaitStanding()
        breakNow(BehindLiveWindowException())
        picture.error = null
        val since = nowMs
        awaitPlaying()
        assertFalse(showsPicture)
        assertTrue("${nowMs - since} ms", nowMs - since < 15_000)
        assertEquals(0, toldPictures.last())
        bench.runUntil("the picture is there again") { showsPicture && bench.now.playing }
        assertEquals(emptyList<Any>(), failures)
    }

    /** Its picture is only late. A film that began without would have to be told from one that nobody can see. */
    @Test
    fun `a film whose playlist names a picture that isn't there waits for it as before`() {
        servePictures(*BooleanArray(12), inMp4 = false, at = "/pictures.m3u8")
        for (i in 0L..11L) origin.serve("/$i.ts", transportStream(i * 2_000, 1_600, 0x1B to byteArrayOf()))
        val all = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=900000,CODECS=\"avc1.42c00a,mp4a.40.34\"\n/pictures.m3u8\n"
        origin.serve(FILM, all.encodeToByteArray())
        open(MediaTypeMessage.HLS, maxBufferMs = 12_000)
        run(15_000)
        assertEquals(1, bench.builds.size)
        assertFalse(bench.now.playing)
    }

    /** Something of the picture comes there, and nobody can make one of it. */
    @Test
    fun `a channel whose picture is there and can't be seen never plays as its sound alone`() {
        for (inOneFile in listOf(false, true)) {
            val broken = arrayOf(0x1B to ByteArray(60) { 5 })
            if (inOneFile) {
                origin.on(FILM) { Origin.withoutLength(transportStream(0, 60_000, *broken), it) }
            } else {
                serveChannel(away = 1..0, Names.IN_BOTH)
                HlsChannel(origin, "/channel.m3u8") { transportStream(it * 2_000L, 2_000, *broken) }
            }
            val builds = bench.builds.size
            open(if (inOneFile) MediaTypeMessage.PROGRESSIVE else MediaTypeMessage.HLS, isLiveHint = true, maxBufferMs = 12_000)
            run(15_000)
            assertEquals("$inOneFile", builds + 1, bench.builds.size)
            assertFalse("$inOneFile", bench.snapshots.any { it.playing })
        }
    }

    /** Its picture comes after eight seconds, and by then every new connection has it. */
    private fun serveLateInOneFile() {
        val late = transportStream(0, 8_000, 0x1B to byteArrayOf()) + transportStream(8_000, 30_000, 0x1B to BLACK_H264)
        origin.on(FILM) { request ->
            val isFirst = origin.askedFor(FILM).size <= 1
            Origin.withoutLength(if (isFirst) late else transportStream(8_000, 60_000, 0x1B to BLACK_H264), request)
        }
    }

    @Test
    fun `a channel in one endless file does the same`() {
        serveLateInOneFile()
        open(isLiveHint = true, maxBufferMs = 12_000)
        awaitPlaying()
        assertFalse(showsPicture)
        assertEquals(0, toldPictures.last())
        bench.runUntil("the picture is there") { showsPicture && bench.now.playing }
        assertEquals(2, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
    }

    /** The next player would show the first one with no more than this one does, and begin again for the other, for ever. */
    @Test
    fun `a second picture that comes late never lets a channel with one begin again`() {
        val channel = transportStream(0, 8_000, 0x1B to BLACK_H264, 0x1B to byteArrayOf()) +
            transportStream(8_000, 30_000, 0x1B to BLACK_H264, 0x1B to BLACK_H264)
        origin.on(FILM) { request -> Origin.withoutLength(channel, request) }
        open(isLiveHint = true, maxBufferMs = 12_000)
        awaitPlaying()
        assertTrue(showsPicture)
        bench.runUntil("it plays on behind the other one's first") { bench.now.positionMs >= 15_000 || bench.builds.size > 1 }
        assertEquals(1, bench.builds.size)
        assertTrue(showsPicture)
        assertEquals(emptyList<Any>(), failures)
    }

    /** It would have to begin at its start again for its picture. */
    @Test
    fun `a film without a length waits for its picture`() {
        serveLateInOneFile()
        open(isLiveHint = false, maxBufferMs = 12_000)
        awaitPlaying()
        assertTrue(showsPicture)
        assertEquals(1, bench.builds.size)
    }

    /** That one begins before the picture as well. */
    @Test
    fun `it is waited for still by the player that another decoder needs`() {
        servePictures(false, false, true, true, inMp4 = false)
        bench.prepare = { if (bench.builds.size == 1) it.picture.error = undecodable() }
        open(MediaTypeMessage.HLS)
        bench.runUntil("the picture is there") { bench.builds.size == 3 && showsPicture }
        bench.runUntil(ENDED)
        assertEquals(3, bench.builds.size)
        assertEquals("the decoder's, and none for the picture", listOf(true), failures.map { it.recoverable })
    }

    /** The first of them needs another decoder there, whose player finds no picture before that place either. */
    @Test
    fun `whoever jumps back before it is there gets it later all the same`() {
        servePictures(false, false, true, true, inMp4 = false)
        bench.prepare = { if (bench.builds.size == 1) it.picture.error = undecodable() }
        open(MediaTypeMessage.HLS)
        bench.runUntil("another is built") { bench.builds.size == 2 }
        player.seekTo(seekId = 1, positionMs = 0, keyframe = false)
        bench.runUntil("it plays from its start") { bench.builds.size == 3 && bench.now.seekId == 1L && bench.now.playing }
        assertFalse(showsPicture)
        bench.runUntil("the picture is there") { showsPicture }
        bench.runUntil(ENDED)
        assertEquals(4, bench.builds.size)
        assertEquals(listOf(true), failures.map { it.recoverable })
    }

    // A channel with a window.

    private fun playChannel() {
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isLive = true, startMs = 40_000)
        bench.speed = 10
        val request = bench.request(openId = 1)
        player.open(request.copy(source = request.source.copy(isLiveHint = true)))
        awaitPlaying()
        player.seekTo(seekId = 1, positionMs = 10_000, keyframe = false)
        awaitPlaying()
    }

    @Test
    fun `whoever has fallen out of the live window is led to its edge, and hears nothing of it`() {
        playChannel()
        val said = bench.told.size
        breakNow(BehindLiveWindowException())
        assertTrue("until it is there: ${bench.now}", bench.now.positionMs in 10_000..12_000)
        picture.error = null
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs >= 40_000 && bench.now.atLiveEdge)
        assertSteady(from = said)
        assertEquals(emptyList<Any>(), bench.told.drop(said).filterIsInstance<EventMessage>())
    }

    /** The [errors] take turns, and each time a picture flashes up before the next one. */
    private fun assertGivesUpAfter(errors: List<Exception>) {
        val sinceMs = nowMs
        val before = tries
        var turn = 0
        bench.runUntil("it gives up") {
            when (bench.now.state) {
                READY -> if (picture.error == null) picture.error = errors[turn++ % errors.size]
                BUFFERING -> picture.error = null
                else -> Unit
            }
            bench.now.state == FAILED || nowMs - sinceMs > 150_000
        }
        assertEquals(FailureKindMessage.NETWORK to false, failures.last().run { failureKind to recoverable })
        assertTrue("${nowMs - sinceMs}", nowMs - sinceMs in 55_000..75_000)
        assertTrue("$turn turns, ${tries - before} tries", tries - before in 5..25)
    }

    @Test
    fun `two kinds of error that take turns come to an end, though a picture flashes up in between`() {
        playChannel()
        assertGivesUpAfter(listOf(brokenConnection(), BehindLiveWindowException()))
    }

    @Test
    fun `so does a connection that breaks each time a picture has flashed up`() {
        play()
        assertGivesUpAfter(listOf(brokenConnection()))
    }

    @Test
    fun `a surface that takes too long costs another ExoPlayer, once`() {
        fun late() = ExoPlaybackException.createForUnexpected(
            ExoTimeoutException(ExoTimeoutException.TIMEOUT_OPERATION_DETACH_SURFACE), PlaybackException.ERROR_CODE_TIMEOUT,
        )
        play()
        val said = bench.told.size
        picture.error = late()
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertSteady(from = said)
        assertEquals(emptyList<Any>(), failures)
        picture.error = late()
        bench.runUntil(FAILED)
        assertEquals(2, bench.builds.size)
        assertEquals(listOf(false), failures.map { it.recoverable })
    }

    @Test
    fun `without a network it waits for ever, and then goes on`() {
        val android = shadowOf(bench.context.getSystemService(ConnectivityManager::class.java))
        val wifi = ShadowNetwork.newInstance(1)
        bench.speed = 10
        bench.open(openId = 1, startMs = 10_000, isLocal = false)
        awaitPlaying()
        android.networkCallbacks.toList().forEach { it.onLost(wifi) }
        breakNow()
        bench.speed = 40
        run(400_000)
        assertEquals(BUFFERING, bench.now.state)
        bench.speed = 10
        android.networkCallbacks.toList().forEach {
            it.onAvailable(wifi)
            it.onBlockedStatusChanged(wifi, false)
        }
        run(30_000)
        picture.error = null
        awaitPlaying()
        assertEquals(1, bench.builds.size)
        assertTrue(failures.all { it.recoverable == true })
        player.stop()
        assertEquals("nobody listens any more", 0, android.networkCallbacks.size)
    }

    // Connections that nobody can trust any more.

    /**
     * Five minutes, then so much that is no film that the loader looks up and rests behind it, with its request open,
     * and five more. It goes on by itself with 80 s ahead: a busy Mac has more than three minutes of the film's clock
     * until then. What is left is so little that the first request that comes has all of it.
     */
    private val resting by lazy { longFilm(clusters = 300, gap = 5_000_000, gapAfter = 150) }

    /** Opens a film at [FILM], and lets it play until its loader rests. */
    private fun openUntilItRests(kind: SourceKindMessage = SourceKindMessage.REMOTE, openId: Long = 1) {
        open(openId = openId, kind = kind, maxBufferMs = 100_000)
        // Little of the film may be over by then.
        bench.speed = 5
        awaitPlaying(openId)
        bench.runUntil("its loader rests") { bench.now.bufferedMs > 295_000 && !bench.exo.isLoading }
    }

    private val connections get() = origin.asked.map { it.connectionIndex }

    /**
     * The film has been asked for once more at the end of [work], over a new connection, and nobody has seen anything.
     */
    private fun assertAsksAnew(what: String, work: () -> Unit) {
        val before = connections
        val from = bench.told.size
        bench.speed = 20
        work()
        // The film's clock is the test's, but the server's is the Mac's.
        bench.speed = 1
        bench.runUntil("it is asked for: $what") { origin.asked.size > before.size }
        assertTrue("by itself it asks with 80 s ahead: $what", bench.exo.totalBufferedDuration > 80_500)
        assertFalse("$what: $connections", connections.last() in before)
        val place = checkNotNull(origin.asked.last().headers["Range"]).removePrefix("bytes=").removeSuffix("-").toInt()
        assertTrue("$what: goes on at $place", place > resting["gap"])
        awaitPlaying(bench.now.openId)
        run(3_000)
        assertEquals("$what: $connections", before.size + 1, connections.size)
        val told = bench.told.drop(from)
        assertTrue("$what: $told", told.filterIsInstance<SnapshotMessage>().none { it.state != READY })
        assertEquals(what, emptyList<Any>(), failures)
        assertSteady(from)
    }

    private fun pauseFor(ms: Long) {
        player.pause()
        run(ms)
        player.play()
    }

    @Test
    fun `after a minute's pause what comes next is asked for over a new connection, while the loaded film plays`() {
        origin.serve(FILM, resting.bytes)
        openUntilItRests()
        val asked = origin.asked.size
        pauseFor(50_000)
        awaitPlaying()
        run(3_000)
        assertEquals("it was there all the time", asked, origin.asked.size)
        assertAsksAnew("a pause") { pauseFor(62_000) }
    }

    @Test
    fun `so it is when somebody is back after as long, where all is asked for by another ExoPlayer`() {
        serveSegments()
        open(MediaTypeMessage.HLS)
        awaitPlaying()
        run(2_000)
        val before = connections
        assertEquals("what is over leaves its connection to the next request", 1, before.distinct().size)
        player.setOnScreen(isOnScreen = false, isOff = true)
        run(62_000)
        val asked = origin.asked.size
        player.setOnScreen(isOnScreen = true)
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        val since = connections.drop(asked)
        assertTrue("$before, $since", since.isNotEmpty() && since.none { it in before })
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `and for a viewer who seeks in a film that has been paused for as long`() {
        origin.serve(FILM, resting.bytes)
        openUntilItRests()
        bench.speed = 20
        player.pause()
        run(62_000)
        val before = connections
        player.seekTo(seekId = 1, bench.now.positionMs + 5_000, keyframe = false)
        bench.runUntil("it is asked for") { origin.asked.size > before.size }
        assertFalse("$connections", connections.last() in before)
        player.play()
        awaitPlaying()
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `a load that has heard nothing for a minute isn't waited for`() {
        val film = longFilm(60)
        val fallsSilent = AtomicBoolean(true)
        origin.on(FILM) {
            val isMedia = (it.from() ?: 0) in 1..<film["cues"].toInt()
            // In the middle of its answer.
            if (isMedia && fallsSilent.getAndSet(false)) {
                Origin.part(film.bytes, it).onResponseBody(SocketEffect.Stall).build()
            } else {
                Origin.part(film.bytes, it).build()
            }
        }
        open(maxBufferMs = 100_000)
        awaitPlaying()
        run(2_000)
        assertTrue("it still loads", bench.exo.isLoading)
        val before = connections
        pauseFor(62_000)
        bench.runUntil("it is asked for") { origin.asked.size > before.size }
        assertFalse("$connections", connections.last() in before)
        awaitPlaying()
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `a torrent, whose server is on this device, keeps its connection through both`() {
        origin.serve(FILM, resting.bytes)
        openUntilItRests(SourceKindMessage.TORRENT)
        val asked = origin.asked.size
        pauseFor(62_000)
        comes(ShadowNetwork.newInstance(1))
        comes(ShadowNetwork.newInstance(2))
        run(3_000)
        assertEquals(asked, origin.asked.size)
    }

    private val android by lazy { shadowOf(bench.context.getSystemService(ConnectivityManager::class.java)) }

    /** The device goes over [network] from now on. */
    private fun comes(network: Network) = android.networkCallbacks.toList().forEach {
        it.onAvailable(network)
        it.onBlockedStatusChanged(network, false)
    }

    @Test
    fun `on another network it is asked for at once, while the loaded film plays`() {
        val (wifi, mobile) = ShadowNetwork.newInstance(1) to ShadowNetwork.newInstance(2)
        val changes = listOf(
            "mobile data" to { comes(mobile) },
            "the same Wi-Fi after a break" to {
                android.networkCallbacks.toList().forEach { it.onLost(wifi) }
                comes(wifi)
            },
        )
        origin.serve(FILM, resting.bytes)
        for ((index, change) in changes.withIndex()) {
            openUntilItRests(openId = index + 1L)
            val asked = origin.asked.size
            repeat(2) { comes(wifi) }
            run(3_000)
            assertEquals("the one it has", asked, origin.asked.size)
            assertAsksAnew(change.first, change.second)
        }
    }

    @Test
    fun `a channel in one endless file goes on after a pause, and on another network begins again without a word`() {
        origin.on(FILM) { Origin.withoutLength(sound(900), it).newBuilder().slowly(bytes = 1_000).build() }
        open(maxBufferMs = 20_000)
        awaitPlaying()
        comes(ShadowNetwork.newInstance(1))
        pauseFor(62_000)
        awaitPlaying()
        run(3_000)
        assertEquals("it would lose its place", 1, origin.asked.size)
        comes(ShadowNetwork.newInstance(2))
        val at = bench.now.positionMs
        bench.runUntil("it is asked for") { origin.asked.size == 2 }
        assertTrue("it has played what it had", bench.now.positionMs > at + 20_000)
        val again = bench.now.positionMs
        bench.runUntil("it goes on") { bench.now.positionMs > again + 5_000 }
        assertEquals(emptyList<Any>(), failures)
        assertEquals(1, bench.builds.size)
        assertSteady(byMs = 1_300)
    }

    @Test
    fun `a way to the source that is never ready is given up after thirty seconds, and closed when it comes`() {
        val network = bench.hold()
        bench.openNetwork = { source -> bench.networkTo(source).also { network.await() } }
        bench.open(openId = 1)
        bench.idleUntil("it is on its way") { bench.openNetworks == 1 }
        bench.pass(29_000)
        assertEquals(OPENING, bench.now.state)
        bench.pass(1_500)
        assertEquals(FAILED, bench.now.state)
        assertEquals(listOf(Triple(FailureKindMessage.UNKNOWN, null, false)), failures.map { it.says() })
        network.countDown()
        bench.runUntil("it is closed") { bench.openNetworks == 0 }
        assertEquals(0, bench.builds.size)
        assertEquals(1, failures.size)
    }
}
