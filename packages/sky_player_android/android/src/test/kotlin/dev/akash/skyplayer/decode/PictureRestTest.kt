package dev.akash.skyplayer.decode

import android.os.Handler
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.decoder.CryptoConfig
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.decoder.VideoDecoderOutputBuffer
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeMediaPeriod.TrackDataFactory
import androidx.media3.test.utils.FakeMediaSource
import androidx.media3.test.utils.FakeRenderer
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem
import dev.akash.skyplayer.KEYFRAME_MS
import dev.akash.skyplayer.NothingDecoder
import dev.akash.skyplayer.PICTURE
import dev.akash.skyplayer.RealPlayer
import dev.akash.skyplayer.SOUND
import dev.akash.skyplayer.SoftPictures
import dev.akash.skyplayer.Stats
import dev.akash.skyplayer.film
import dev.akash.skyplayer.mediaOf
import dev.akash.skyplayer.newSurface
import java.util.concurrent.CopyOnWriteArrayList
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What is only heard, with a real ExoPlayer and Media3's own renderer for pictures. */
@RunWith(RobolectricTestRunner::class)
internal class PictureRestTest {
    @get:Rule
    val player = RealPlayer(speed = 3)

    private val rest = PictureRest()
    private lateinit var exo: ExoPlayer
    private lateinit var picture: WatchedPicture

    /** When each picture belongs that was drawn, and by a decoder for which format. */
    private val shown = CopyOnWriteArrayList<Pair<Long, Format>>()
    private val shownMs get() = shown.map { it.first }

    /** How long a decoder takes for a picture. */
    @Volatile
    private var takesMs = 0L

    /** What Media3 has told since the film played, each once. */
    private val told = mutableListOf<String>()

    /** How many pictures a decoder was given. */
    private val taken: Int
        get() = exo.videoDecoderCounters?.run {
            ensureUpdated()
            queuedInputBufferCount
        } ?: 0

    private inner class Pictures(main: Handler, listener: VideoRendererEventListener) : SoftPictures(main, listener) {
        private var format = PICTURE

        override fun createDecoder(format: Format, cryptoConfig: CryptoConfig?): NothingDecoder {
            this.format = format
            return object : NothingDecoder(format) {
                override fun decode(input: DecoderInputBuffer, output: VideoDecoderOutputBuffer, reset: Boolean) =
                    super.decode(input, output, reset).also { if (takesMs > 0) Thread.sleep(takesMs) }
            }
        }

        override fun renderOutputBufferToSurface(outputBuffer: VideoDecoderOutputBuffer, surface: Surface) {
            shown += outputBuffer.timeUs / 1_000 - OFFSET_MS to format
            super.renderOutputBufferToSurface(outputBuffer, surface)
        }
    }

    private fun play(vararg media: MediaSource, sound: Renderer = FakeRenderer(C.TRACK_TYPE_AUDIO)) {
        player.pictures = ::Pictures
        player.sound = { _, _ -> sound }
        exo = player.build({ made ->
            val over = WatchedPicture.over(made, rest)
            RenderersFactory { main, video, audio, text, metadata ->
                over.createRenderers(main, video, audio, text, metadata).also { picture = it.first() as WatchedPicture }
            }
        })
        exo.setVideoSurface(newSurface())
        exo.setMediaSources(media.toList())
        exo.prepare()
        exo.play()
        playUntil(1_000)
        exo.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                told += "state $state"
            }

            override fun onTracksChanged(tracks: Tracks) {
                told += "tracks"
            }

            override fun onPositionDiscontinuity(old: Player.PositionInfo, new: Player.PositionInfo, reason: Int) {
                told += "jump $reason"
            }
        })
    }

    /** A minute whose first picture comes at [firstMs]. */
    private fun minute(firstMs: Long = 0, keyframeMs: Long = KEYFRAME_MS): MediaSource {
        val samples = TrackDataFactory { format, id ->
            val fromUs = if (format.sampleMimeType == PICTURE.sampleMimeType) firstMs * 1_000 else 0
            TrackDataFactory
                .samplesWithRateDurationAndKeyframeInterval(fromUs, 20f, 60_000_000, (keyframeMs / 50).toInt())
                .create(format, id)
        }
        return FakeMediaSource(film(60_000), DrmSessionManager.DRM_UNSUPPORTED, samples, PICTURE, SOUND)
    }

    private fun playUntil(ms: Long) = player.runUntil("it is at $ms ms") { exo.currentPosition >= ms }

    /** Has the picture rest, and waits until the decoder gets nothing any more. */
    private fun rest() {
        rest.set(exo, true)
        exo.clearVideoSurface()
        player.run(KEYFRAME_MS + 500)
    }

    /** Somebody looks again. Returns when. */
    private fun comeBack(): Long {
        shown.clear()
        rest.set(exo, false)
        exo.setVideoSurface(newSurface())
        return exo.currentPosition
    }

    private fun awaitPicture(): Long {
        player.runUntil("a picture is there") { shown.isNotEmpty() }
        return shownMs.first()
    }

    private fun assertComesBackAt(ms: Long) {
        val first = awaitPicture()
        assertTrue("$first for $ms", first in ms - 100..ms + 1_000)
        player.run(1_000)
        val times = shownMs
        assertEquals("one after the other", times.sorted(), times)
        assertTrue("it is with the sound: ${times.last()}, ${exo.currentPosition}", exo.currentPosition - times.last() < 300)
    }

    @Test
    fun `a picture that rests isn't decoded, and the film goes on as if nothing were`() {
        play(mediaOf(120_000))
        rest()
        val before = taken
        val fromMs = exo.currentPosition
        val clockMs = player.nowMs
        player.run(8_000)
        assertEquals(before, taken)
        assertTrue("${exo.currentPosition - fromMs}", exo.currentPosition - fromMs >= player.nowMs - clockMs - 100)
        assertEquals(PICTURE.height, exo.videoFormat?.height)
        assertComesBackAt(comeBack())
        assertEquals(emptyList<String>(), told)
    }

    @Test
    fun `it stops at a key frame, so whoever is back at once has it without a gap`() {
        play(mediaOf(120_000))
        for (away in listOf(50L, 400, 900, 1_500)) {
            player.run(1_000)
            rest.set(exo, true)
            player.run(away)
            shown.clear()
            val at = exo.currentPosition
            rest.set(exo, false)
            player.run(3_000)
            val gaps = (listOf(at) + shownMs).zipWithNext { a, b -> b - a }
            assertTrue("$away ms, from $at: $shownMs", gaps.all { it <= 300 })
        }
        assertEquals(emptyList<String>(), told)
    }

    @Test
    fun `the film ends while it is heard, and not before its last picture`() {
        play(mediaOf(14_000, pictureMs = 10_000))
        rest()
        playUntil(9_500)
        assertFalse(picture.isEnded)
        playUntil(10_500)
        assertTrue(picture.isEnded)
        assertEquals(emptyList<String>(), told)
        player.runUntil("it has ended") { exo.playbackState == Player.STATE_ENDED }
        assertTrue("${exo.currentPosition}", exo.currentPosition >= 14_000)
    }

    /** As the parts of a DASH film do. */
    @Test
    fun `what comes behind it begins in time`() {
        var secondAtMs: Long? = null
        val sound = object : FakeRenderer(C.TRACK_TYPE_AUDIO) {
            private var streams = 0

            override fun render(positionUs: Long, elapsedRealtimeUs: Long) {
                super.render(positionUs, elapsedRealtimeUs)
                if (streams == 2 && secondAtMs == null) secondAtMs = positionUs / 1_000 - OFFSET_MS
            }

            override fun onStreamChanged(
                formats: Array<Format>,
                startPositionUs: Long,
                offsetUs: Long,
                mediaPeriodId: MediaSource.MediaPeriodId,
            ) {
                super.onStreamChanged(formats, startPositionUs, offsetUs, mediaPeriodId)
                streams++
            }
        }
        play(mediaOf(8_000), mediaOf(60_000), sound = sound)
        rest()
        player.runUntil("the second plays") { exo.currentMediaItemIndex == 1 }
        assertTrue("$secondAtMs", secondAtMs!! < 7_900)
        assertFalse(told.any { it.startsWith("state") })
        player.run(3_000)
        val before = taken
        player.run(2_500)
        assertEquals("nor is that decoded", before, taken)
        comeBack()
        val first = awaitPicture()
        assertTrue("$first", first in 8_000 + exo.currentPosition - 1_500..8_000 + exo.currentPosition + 100)
        assertFalse(told.any { it.startsWith("state") })
    }

    @Test
    fun `another format on the way is the decoder's when it is back`() {
        val small = PICTURE.buildUpon().setWidth(640).setHeight(360).build()
        val changesUs = 6_000_000L
        val samples = TrackDataFactory { format, id ->
            val all = TrackDataFactory
                .samplesWithRateDurationAndKeyframeInterval(0, 20f, 60_000_000, (KEYFRAME_MS / 50).toInt())
                .create(format, id)
            if (format.sampleMimeType != PICTURE.sampleMimeType) return@TrackDataFactory all
            val at = (changesUs / 50_000).toInt()
            all.take(at) + FakeSampleStreamItem.format(small) + all.drop(at)
        }
        play(FakeMediaSource(film(60_000), DrmSessionManager.DRM_UNSUPPORTED, samples, PICTURE, SOUND))
        rest()
        playUntil(9_000)
        assertComesBackAt(comeBack())
        assertEquals(setOf(small.height), shown.map { it.second.height }.toSet())
        assertEquals(small.height, exo.videoFormat?.height)
    }

    @Test
    fun `a jump while it rests goes there with the sound alone, and the picture comes there`() {
        play(mediaOf(120_000))
        rest()
        exo.seekTo(61_000)
        player.runUntil("it plays there") { exo.isPlaying && exo.currentPosition > 61_500 }
        val before = taken
        player.run(3_000)
        assertEquals(before, taken)
        assertComesBackAt(comeBack())
    }

    /** As a channel is that goes on at its edge: a segment begins a little before its first picture. */
    @Test
    fun `sent to where no picture is yet, the film doesn't wait for one`() {
        play(minute(firstMs = 80))
        rest()
        exo.stop()
        exo.seekTo(0)
        exo.prepare()
        playUntil(1_000)

        comeBack()
        awaitPicture()
        rest.set(exo, true)
        exo.seekTo(0)
        playUntil(1_000)
        player.run(KEYFRAME_MS + 500)
        val before = taken
        player.run(2_000)
        assertEquals("and it rests after all", before, taken)
    }

    @Test
    fun `what the decoder drops until it is with the sound says nothing of how fast it is`() {
        play(minute(keyframeMs = 12_000))
        val stats = Stats(isHardware = { null }, offMain = {}).apply { follow(exo, line = null, rest = rest) }
        fun dropped() = stats.read(network = null, heldBytes = null, budgetBytes = null, sizeBytes = null).droppedFrames
        rest.set(exo, true)
        exo.clearVideoSurface()
        playUntil(18_000)
        // Not twice as fast as the film, and six seconds behind it.
        takesMs = 8
        comeBack()
        var last = 0L
        player.run(10_000) {
            assertTrue("$last, then ${dropped()}", dropped() >= last)
            last = dropped()
        }
        val all = exo.videoDecoderCounters!!.apply { ensureUpdated() }.droppedBufferCount
        assertTrue("$all", all > 20)
        val left = dropped()
        assertTrue("$left of $all", left < 10)
        // A little slower than the film from here on.
        takesMs = 20
        player.run(6_000)
        val slow = dropped()
        assertTrue("$left, then $slow", slow > left + 5)
        stats.leave()
        assertEquals(slow, dropped())
    }

    @Test
    fun `paused and back it shows its place`() {
        play(mediaOf(120_000))
        rest()
        exo.pause()
        player.run(500)
        val at = comeBack()
        assertTrue(awaitPicture() in at - 100..at + 100)
    }

    @Test
    fun `the sound goes on without waiting for a slow decoder, but not for ever`() {
        play(mediaOf(120_000))
        rest()
        playUntil(5_500)
        // One and a half seconds of pictures to the place, at 50 ms each by the real clock.
        takesMs = 1_500
        comeBack()
        val backAt = player.nowMs
        player.runUntil("it waits") { exo.playbackState == Player.STATE_BUFFERING }
        assertTrue("${player.nowMs - backAt}", player.nowMs - backAt in 9_900..10_500)
        takesMs = 0
        player.runUntil("it goes on") { exo.isPlaying && shown.isNotEmpty() }
    }

    private companion object {
        /** Media3 begins to count there. */
        const val OFFSET_MS = 1_000_000_000L
    }
}
