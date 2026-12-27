package dev.akash.skyplayer

import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.hls.HlsDataSourceFactory
import androidx.media3.exoplayer.hls.HlsManifest
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy
import dev.akash.skyplayer.extract.SkyExtractors
import dev.akash.skyplayer.net.IndependentSegments
import dev.akash.skyplayer.net.LettingGo
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Role
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.net.hlsRole
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import java.io.IOException
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import mockwebserver3.MockResponse
import mockwebserver3.MockResponseBody
import mockwebserver3.SocketEffect
import okio.Buffer
import okio.BufferedSink
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * What Dart is told of streams that a server really sends, through our network, Media3's own sources and a
 * real ExoPlayer.
 */
@RunWith(RobolectricTestRunner::class)
internal class StreamsTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val player = RealPlayer(speed = 4)

    private val heard = Heard { player.nowMs }
    private lateinit var exo: ExoPlayer
    private lateinit var reports: Reports
    private var signs = Signs()

    private fun play(path: String, kind: StreamKind, isLiveHint: Boolean? = null) {
        val source = sourceOf(net.origin.at(path), kind, isLiveHint = isLiveHint)
        exo = player.build()
        reports = Reports(1, Opened(source.isLocal, source.isLiveHint), null, 0, heard, Surroundings(), LooperClock())
        signs = Signs()
        reports.follow(exo, signs)
        exo.setMediaSource(mediaSource(path, kind))
        exo.prepare()
        exo.play()
        reports.tell()
    }

    /** A connection that broke off isn't mended here: that is the business of others. */
    private fun mediaSource(path: String, kind: StreamKind): MediaSource {
        val network = net.open(sourceOf(net.origin.at(path), kind))
        val item = MediaItem.fromUri(net.origin.at(path))
        return when (kind) {
            StreamKind.HLS -> HlsMediaSource.Factory(HlsDataSourceFactory { network.source(hlsRole(it)).createDataSource() })
                .setPlaylistParserFactory(LettingGo(IndependentSegments()) { signs.isChannel = true })
            StreamKind.DASH -> DashMediaSource.Factory(
                DefaultDashChunkSource.Factory(network.source(Role.MEDIA)),
                network.source(Role.PLAYLIST),
            )
            StreamKind.FILE ->
                ProgressiveMediaSource.Factory(network.file { _, _ -> IOException("It hung up") }, SkyExtractors())
                    .setLoadErrorHandlingPolicy(NeverAgain)
        }.createMediaSource(item)
    }

    private object NeverAgain : DefaultLoadErrorHandlingPolicy() {
        override fun getRetryDelayMsFor(loadErrorInfo: LoadErrorHandlingPolicy.LoadErrorInfo) = C.TIME_UNSET
    }

    private fun awaitPlaying() = player.runUntil("it plays") { heard.now.playing }

    /** The connection breaks, stays away for five seconds, and the same is prepared again. */
    private fun prepareAgain(each: () -> Unit) {
        exo.stop()
        player.run(5_000)
        assertEquals(BUFFERING, heard.now.state)
        exo.prepare()
        player.runUntil("it plays again", each) { heard.now.playing }
        player.run(4_000, each)
    }

    /** Where the port says that Media3 is now. */
    private val place get() = reports.clock.toPort(exo.currentPosition)

    private fun assertDartIsThere() {
        assertTrue("Dart at ${heard.positionMs}, it at $place", heard.isAt(place))
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 30)
    }

    /**
     * Checks at every step whether positions are true, where [windowMs] tells how far on air the window
     * starts. They count from the start of the first one.
     */
    private inner class Truth(private val windowMs: () -> Long) {
        private var firstMs: Long? = null

        /** The most that a position was wrong by. */
        var wrongByMs = 0L

        /** Where the window truly starts now. */
        val startMs get() = windowMs() - firstMs!!

        fun check() {
            if (!exo.hasRealTimeline) return
            if (firstMs == null) firstMs = windowMs()
            wrongByMs = maxOf(wrongByMs, abs(place - (startMs + exo.currentPosition)))
        }
    }

    // HLS.

    private val channel by lazy { HlsChannel(net.origin) }

    /** The number of its first segment tells where a playlist truly starts. */
    private val hls = Truth { (exo.currentManifest as HlsManifest).mediaPlaylist.mediaSequence * SEGMENT_MS }

    private fun playHls(ms: Long, saysTime: (trueMs: Long) -> Long?) {
        channel.saysTime = saysTime
        play(channel.path, StreamKind.HLS)
        player.runUntil("it plays", hls::check) { heard.now.playing }
        player.run(ms, hls::check)
    }

    private fun assertWindowIsTrue() {
        assertTrue("it didn't move", hls.startMs >= 4 * SEGMENT_MS)
        val now = heard.now
        assertEquals(listOf(true, true, true, 0L), now.run { listOf(isLive, atLiveEdge, isSeekable, durationMs) })
        assertTrue("${now.liveOffsetMs} ms behind", now.liveOffsetMs!! <= 2 * SEGMENT_MS)
        // The last message may be a second old, and by the clock alone it is right to a segment.
        assertEquals(hls.startMs.toDouble(), now.seekableStartMs!!.toDouble(), 2.0 * SEGMENT_MS)
        assertEquals(8 * SEGMENT_MS, now.seekableEndMs!! - now.seekableStartMs!!)
        assertDartIsThere()
        assertTrue("on by ${heard.setOnMs} ms", heard.setOnMs <= 250)
    }

    @Test
    fun `a window that slides carries positions along`() {
        playHls(12_000) { null }
        assertTrue("wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= 1)
        assertWindowIsTrue()
    }

    @Test
    fun `so does one with times`() {
        playHls(12_000) { it }
        assertTrue("wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= 1)
        assertWindowIsTrue()
    }

    @Test
    fun `times that jump move neither the position nor the window`() {
        var jumpsAt = Long.MAX_VALUE
        playHls(3_000) {
            if (jumpsAt == Long.MAX_VALUE) jumpsAt = it + 4 * SEGMENT_MS
            if (it < jumpsAt) it else it + HOUR_MS
        }
        // Media3 believes them: its window is suddenly an hour away from where it plays.
        player.runUntil("its position jumps") { exo.currentPosition < -HOUR_MS / 2 }
        player.run(2_500)
        assertWindowIsTrue()
    }

    @Test
    fun `a playlist with times that is prepared again keeps true positions`() {
        playHls(6_000) { it }
        prepareAgain(hls::check)
        prepareAgain(hls::check)
        assertTrue("wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= 1)
        assertDartIsThere()
    }

    @Test
    fun `one without times that is prepared again is right to a segment`() {
        playHls(6_000) { null }
        assertTrue("before it: wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= 1)
        prepareAgain(hls::check)
        assertTrue("wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= SEGMENT_MS + 300)
        assertDartIsThere()
    }

    @Test
    fun `so is one that comes back with false times`() {
        playHls(6_000) { it }
        channel.saysTime = { it + 5 * HOUR_MS }
        prepareAgain(hls::check)
        assertTrue("wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= SEGMENT_MS + 300)
        assertDartIsThere()
    }

    @Test
    fun `a programme that grows is live, and all of it can be sought`() {
        channel.names = { 0 until it + 8 }
        playHls(8_000) { null }
        player.runUntil("it is known", hls::check) { heard.now.isLive }
        assertTrue("wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= 1)
        assertEquals(listOf(true, 0L, 0L), heard.now.run { listOf(isLive, durationMs, seekableStartMs) })
        assertTrue("${heard.now}", heard.now.seekableEndMs!! >= 11 * SEGMENT_MS)
        prepareAgain(hls::check)
        assertEquals(0.0, heard.now.seekableStartMs!!.toDouble(), SEGMENT_MS + 300.0)
        assertTrue("wrong by ${hls.wrongByMs} ms", hls.wrongByMs <= SEGMENT_MS + 300)
    }

    @Test
    fun `an event that is over becomes a film, and stays one when it is prepared again`() {
        channel.names = { 0 until minOf(it + 8, 50) }
        channel.isOver = { it >= 42 }
        play(channel.path, StreamKind.HLS)
        awaitPlaying()
        player.runUntil("it is known") { heard.now.isLive }
        assertEquals(0L, heard.now.durationMs)
        exo.seekTo(1_000)
        reports.seeking(1, 1_000)
        player.runUntil("it is over") { !heard.now.isLive }
        fun assertIsFilm() {
            val film = heard.now.run { listOf(isLive, durationMs, seekableStartMs, seekableEndMs, liveOffsetMs) }
            assertEquals(listOf(false, 50 * SEGMENT_MS, null, null, null), film)
            assertEquals("counted from its start", exo.currentPosition, place)
            assertDartIsThere()
        }
        awaitPlaying()
        assertIsFilm()
        prepareAgain {}
        assertIsFilm()
    }

    @Test
    fun `a paused channel falls behind by what passes, and a seek goes where it is told to`() {
        playHls(3_000) { null }
        player.runUntil("its beginning is gone") { heard.now.isLive }
        exo.pause()
        player.run(20)
        val paused = place
        val behind = heard.now.liveOffsetMs!!
        val from = player.nowMs
        val before = heard.snapshots.size
        player.run(6_000)
        assertEquals("it stands", paused, place)
        // In no saw's teeth, though a new playlist comes only every two seconds.
        for ((snapshot, at) in heard.snapshots.zip(heard.times).drop(before)) {
            val expected = behind + at - from
            val told = snapshot.liveOffsetMs!!.toDouble()
            assertEquals("after ${at - from} ms", expected.toDouble(), told, SEGMENT_MS + 100.0)
        }
        assertTrue("${heard.now}", heard.now.atLiveEdge)
        player.run(7_000)
        assertFalse("${heard.now}", heard.now.atLiveEdge)

        // Where it stood is no longer in the window.
        val targetMs = heard.now.seekableStartMs!! + 5_000
        exo.seekTo(reports.clock.toMedia3(targetMs))
        reports.seeking(1, targetMs)
        exo.play()
        awaitPlaying()
        assertTrue("${heard.now}", heard.now.positionMs in targetMs..targetMs + 1_000)
    }

    // DASH.

    private val window = Timeline.Window()

    /** Its manifest always tells when a window starts. */
    private val dash = Truth { exo.currentTimeline.getWindow(0, window).windowStartTimeMs }

    @Test
    fun `a DASH that drops its first period keeps true positions, and so does one prepared again`() {
        play(DashChannel(net.origin).path, StreamKind.DASH)
        player.runUntil("it plays", dash::check) { heard.now.playing }
        assertEquals(2, exo.currentTimeline.periodCount)
        val firstPeriod = exo.currentTimeline.getUidOfPeriod(0)
        player.runUntil("the first period is gone", dash::check) {
            exo.currentTimeline.getIndexOfPeriod(firstPeriod) == C.INDEX_UNSET
        }
        player.run(2_000, dash::check)
        assertEquals(listOf(true, true, 0L), heard.now.run { listOf(isLive, atLiveEdge, durationMs) })
        assertTrue("wrong by ${dash.wrongByMs} ms", dash.wrongByMs <= 1)
        assertDartIsThere()

        prepareAgain(dash::check)
        assertTrue("prepared again: wrong by ${dash.wrongByMs} ms", dash.wrongByMs <= 1)
        assertDartIsThere()
    }

    @Test
    fun `when the period it is paused in is dropped, it stands where Media3 goes`() {
        play(DashChannel(net.origin).path, StreamKind.DASH)
        player.runUntil("it plays", dash::check) { heard.now.playing }
        exo.pause()
        val paused = place
        player.runUntil("it can't stay", dash::check) { place > paused + 5_000 }
        player.run(1_000, dash::check)
        assertTrue("wrong by ${dash.wrongByMs} ms", dash.wrongByMs <= 1)
        assertTrue("Dart at ${heard.positionMs}, it at $place", heard.isAt(place))
        assertTrue("${heard.now}", heard.now.atLiveEdge && heard.now.paused)
    }

    // A channel over plain HTTP.

    /** One for each time the channel hangs up. */
    private val hangsUp = Semaphore(0)

    /**
     * Serves a channel that hangs up after six seconds, and is on again with [second]. All of it comes at once, but the
     * connection holds until [hangsUp]: Media3 throws away what has come if it breaks before the decoders are ready.
     */
    private fun serveChannel(second: ByteArray) {
        val answers = mutableListOf(transportStream(fromMs = 100_000, ms = 6_016), second)
        net.origin.on("/channel.ts") {
            val bytes = answers.removeAt(0)
            MockResponse.Builder()
                .addHeader("Connection", "close")
                .body(object : MockResponseBody {
                    override val contentLength = -1L

                    override fun writeTo(sink: BufferedSink) {
                        sink.write(bytes).flush()
                        hangsUp.tryAcquire(20, TimeUnit.SECONDS)
                    }
                })
                .onResponseEnd(SocketEffect.ShutdownConnection)
                .build()
        }
    }

    private fun assertGoesOn(fromMs: Long) {
        serveChannel(transportStream(fromMs, ms = 8_000))
        play("/channel.ts", StreamKind.FILE, isLiveHint = true)
        awaitPlaying()
        hangsUp.release()
        player.runUntil("it hung up, and what had come is through") { exo.playerError != null }
        val end = heard.now
        assertEquals(listOf(BUFFERING, true, 0L, false), end.run { listOf(state, isLive, durationMs, isSeekable) })
        assertEquals(6_016.0, end.positionMs.toDouble(), 150.0)
        assertEquals(listOf(null, null), end.run { listOf(seekableStartMs, seekableEndMs) })

        player.run(2_000)
        // From the start, or Media3 asks twice: it can't begin elsewhere.
        exo.seekTo(0)
        exo.prepare()
        player.runUntil("it plays again") { heard.now.playing }
        hangsUp.release()
        val again = heard.now
        assertEquals(end.positionMs.toDouble(), again.positionMs.toDouble(), 150.0)
        assertTrue("it is on air again: $again", again.atLiveEdge && again.liveOffsetMs!! <= 150)
        player.run(3_000)
        assertEquals(end.positionMs + 3_000.0, heard.positionMs.toDouble(), 250.0)
        assertDartIsThere()
        assertEquals(listOf(OPENING, READY, BUFFERING), heard.snapshots.map { it.state }.distinct())
        assertEquals(2, net.origin.askedFor("/channel.ts").size)
    }

    @Test
    fun `a channel that is on again after it hung up goes on from where it was`() = assertGoesOn(fromMs = 106_016)

    @Test
    fun `also when its time starts lower`() = assertGoesOn(fromMs = 3_000)

    @Test
    fun `who is told that it isn't live says so`() {
        serveChannel(ByteArray(0))
        play("/channel.ts", StreamKind.FILE, isLiveHint = false)
        awaitPlaying()
        hangsUp.release()
        assertEquals(listOf(false, false, null), heard.now.run { listOf(isLive, atLiveEdge, liveOffsetMs) })
    }

    // A film.

    @Test
    fun `a film whose length grows as it comes has none`() {
        val parts = List(20) { mp4Fragment(it * 2_000L) }
        val film = parts.fold(mp4Front(), ByteArray::plus)
        // Two fragments come at a time. The server doesn't say that it can begin elsewhere, so nobody asks it for the end.
        net.origin.on("/film.mp4") {
            val from = it.from() ?: 0
            MockResponse.Builder()
                .apply { if (from > 0) code(206).addHeader("Content-Range", "bytes $from-${film.lastIndex}/${film.size}") }
                .body(Buffer().write(film, from, film.size - from))
                .throttleBody(2L * parts[0].size, 100, TimeUnit.MILLISECONDS)
                .build()
        }
        play("/film.mp4", StreamKind.FILE)
        player.runUntil("all of it has come") { exo.duration == 40_000L }
        player.run(1_000)
        assertEquals(listOf(0L, false, true), heard.now.run { listOf(durationMs, isLive, isSeekable) })
        // A first length may have been told, and never another one.
        val lengths = heard.snapshots.map { it.durationMs }.dropWhile { it == 0L }
        assertTrue("$lengths", lengths.dropWhile { it != 0L }.all { it == 0L })
        assertTrue("$lengths", lengths.filter { it != 0L }.distinct().size <= 1)
    }

    private companion object {
        const val HOUR_MS = 3_600_000L
    }
}
