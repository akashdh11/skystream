package dev.akash.skyplayer.net

import android.content.Context
import android.os.Handler
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.decoder.CryptoConfig
import androidx.media3.decoder.DecoderException
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.decoder.VideoDecoderOutputBuffer
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeRenderer
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.NothingDecoder
import dev.akash.skyplayer.RealPlayer
import dev.akash.skyplayer.SoftPictures
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.newSurface
import java.util.concurrent.CopyOnWriteArrayList
import mockwebserver3.MockResponse
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Automatic quality of an HLS stream on a link that becomes too slow for what plays. */
@RunWith(RobolectricTestRunner::class)
internal class LadderTest {
    @get:Rule
    val net = NetworkBench()

    @get:Rule
    val players = RealPlayer(speed = 10)

    private val speed = Speed(kilobits = 3_000.0)
    private val errors = mutableListOf<PlaybackException>()

    /** What each picture's decoder got, in order. */
    private val fed = CopyOnWriteArrayList<Fed>()

    private data class Fed(val height: Int, val atMs: Long, val isWhole: Boolean)

    @After
    fun over() {
        speed.isOver = true
    }

    private inner class Pictures(main: Handler, listener: VideoRendererEventListener) : SoftPictures(main, listener) {
        override fun supportsFormat(format: Format) =
            if (format.sampleMimeType == MimeTypes.VIDEO_H264) {
                RendererCapabilities.create(
                    C.FORMAT_HANDLED,
                    RendererCapabilities.ADAPTIVE_SEAMLESS,
                    RendererCapabilities.TUNNELING_NOT_SUPPORTED,
                )
            } else {
                super.supportsFormat(format)
            }

        override fun createDecoder(format: Format, cryptoConfig: CryptoConfig?) = object : NothingDecoder(format) {
            override fun decode(
                input: DecoderInputBuffer,
                output: VideoDecoderOutputBuffer,
                reset: Boolean,
            ): DecoderException? {
                fed += Fed(format.height, input.timeUs / 1_000, input.isKeyFrame)
                return super.decode(input, output, reset)
            }
        }
    }

    private fun play(liveTargetOffsetMs: Long? = null): ExoPlayer {
        val context = ApplicationProvider.getApplicationContext<Context>()
        // One slow segment is enough for it, as one of a real size is for Media3's own.
        val meter = DefaultBandwidthMeter.Builder(context).setInitialBitrateEstimate(1_000_000)
            .setSlidingWindowMaxWeight(300).build()
        val source = sourceOf(net.origin.at("/master.m3u8"), StreamKind.HLS)
        val renderers = RenderersFactory { main, video, _, _, _ ->
            arrayOf(Pictures(main, video), FakeRenderer(C.TRACK_TYPE_AUDIO))
        }
        val exo = players.build(around = { renderers }, meter = meter)
        exo.addListener(object : Player.Listener {
            override fun onPlayerError(error: PlaybackException) {
                errors += error
            }
        })
        exo.setVideoSurface(newSurface())
        // What a film that plays does about a load that fails.
        val outage = Outage(isTorrent = false, SystemClock::elapsedRealtime)
        val factory = SourceFactory(source, net.open(source), outage, liveTargetOffsetMs = liveTargetOffsetMs)
        exo.setMediaSource(factory.create())
        exo.playWhenReady = true
        exo.prepare()
        return exo
    }

    private fun Ladder.slowFrom(segment: String, kilobits: Double = 300.0) {
        onAsked = {
            if (it == segment) speed.kilobits = kilobits
            null
        }
    }

    private fun ExoPlayer.runToEnd() =
        players.runUntil("the film is over") { playbackState == Player.STATE_ENDED || errors.isNotEmpty() }

    @Test
    fun `a film on a link that became too slow goes on with the lower picture at the next segment`() {
        val ladder = Ladder(net.origin, speed, segments = 5).apply { slowFrom("high 1") }
        play().runToEnd()
        assertEquals(listOf("high 0", "high 1", "low 2", "low 3", "low 4"), ladder.asked)
        assertEquals(emptyList<PlaybackException>(), errors)
    }

    @Test
    fun `so does a live stream, and it stays in its window`() {
        val ladder = Ladder(net.origin, speed, segments = 20, isLive = true)
        ladder.slowFrom("high 5")
        val exo = play()
        players.runUntil("it has played the lower picture for a while") {
            ladder.asked.count { it.startsWith("low") } >= 6 || errors.isNotEmpty()
        }
        assertEquals(emptyList<PlaybackException>(), errors)
        val slow = ladder.asked.dropWhile { it != "high 5" }
        assertTrue("$slow", slow.drop(1).take(6).all { it.startsWith("low") })
        assertTrue(exo.isCurrentMediaItemLive)
    }

    @Test
    fun `a segment that begins with half a picture shows none before the next whole one`() {
        val ladder = Ladder(net.origin, speed, segments = 5, wholeAt = 7).apply { slowFrom("high 1") }
        play().runToEnd()
        assertEquals("low 2", ladder.asked[2])
        assertEquals(emptyList<PlaybackException>(), errors)
        val first = fed.first { it.height == LOW }
        assertTrue("$first", first.isWhole && first.atMs >= 8_700)
    }

    @Test
    fun `a live stream leaves no segment out where the window has moved between two playlists`() {
        for (lowAhead in listOf(1, 0, -1)) {
            fed.clear()
            val ladder = Ladder(net.origin, speed, segments = 20, isLive = true, lowAhead = lowAhead)
            speed.kilobits = 3_000.0
            ladder.slowFrom("high 5")
            val exo = play()
            players.runUntil("it has played the lower picture for a while") {
                ladder.asked.count { it.startsWith("low") } >= 3 || errors.isNotEmpty()
            }
            exo.stop()
            assertEquals(emptyList<PlaybackException>(), errors)
            val numbers = ladder.asked.map { it.substringAfter(' ').toInt() }
            assertEquals("$lowAhead: ${ladder.asked}", numbers.indices.map { numbers.first() + it }, numbers)
        }
    }

    @Test
    fun `where the qualities are cut at different places the picture goes on without a stop`() {
        // The decoder is still seven seconds before the low one's whole picture when that is asked for. Were it past
        // that, it would have to wait for the next, and Media3 has nothing else.
        val ladder = Ladder(net.origin, speed, segments = 8, isCutApart = true).apply { slowFrom("high 4", 450.0) }
        play().runToEnd()
        assertEquals(emptyList<PlaybackException>(), errors)
        assertEquals(listOf("high 4", "low 5"), ladder.asked.drop(4).take(2))
        val steps = fed.map { it.atMs }.zipWithNext { one, next -> next - one }
        assertTrue("$steps", steps.all { it in 1..200 })
        assertTrue(fed.first { it.height == LOW }.isWhole)
    }

    @Test
    fun `a segment that breaks off and then is gone goes on in the other quality, and nothing is played twice`() {
        val ladder = Ladder(net.origin, speed, segments = 5)
        ladder.onAsked = {
            when {
                it != "high 2" -> null
                ladder.asked.count { "high 2" == it } == 1 -> ladder.brokenOff(2)
                else -> MockResponse(code = 404)
            }
        }
        play().runToEnd()
        assertEquals(emptyList<PlaybackException>(), errors)
        assertEquals(listOf("high 0", "high 1", "high 2", "high 2", "low 2"), ladder.asked.take(5))
        val twice = fed.map { it.atMs }.zipWithNext().filter { (one, next) -> next <= one }
        assertEquals(emptyList<Pair<Long, Long>>(), twice)
        assertTrue(fed.first { it.height == LOW }.isWhole)
    }

    @Test
    fun `a channel plays as far behind its end as the app wants it, and otherwise as Media3 does`() {
        for ((wishMs, placeMs) in listOf(null to 12_000L, 8_000L to 16_000L)) {
            Ladder(net.origin, speed, segments = 20, isLive = true)
            val exo = play(wishMs)
            players.runUntil("it plays") { exo.playbackState == Player.STATE_READY || errors.isNotEmpty() }
            assertEquals("$wishMs", placeMs.toDouble(), exo.currentPosition.toDouble(), 2_000.0)
            exo.stop()
        }
    }

    @Test
    fun `neither a late server nor a wrong clock changes that place`() {
        for (lateMs in listOf(0L, 20_000L, -3_600_000L)) {
            Ladder(net.origin, speed, segments = 20, isLive = true, lateMs = lateMs)
            val exo = play(liveTargetOffsetMs = 8_000)
            players.runUntil("it plays") { exo.playbackState == Player.STATE_READY || errors.isNotEmpty() }
            assertEquals("$lateMs", 16_000.0, exo.currentPosition.toDouble(), 2_000.0)
            exo.stop()
        }
    }

    private companion object {
        /** The lines of the lower picture. */
        const val LOW = 36
    }
}
