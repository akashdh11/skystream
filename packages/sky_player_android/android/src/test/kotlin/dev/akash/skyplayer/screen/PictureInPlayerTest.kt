package dev.akash.skyplayer.screen

import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.decode.optionsWith
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage.ALWAYS
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage.OFF
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import java.util.concurrent.CountDownLatch

/** The whole player on a TV: what Dart hears while the display changes, and what one open leaves to the next. */
@RunWith(RobolectricTestRunner::class)
internal class PictureInPlayerTest {
    // The player asks as soon as it is made.
    private val context = ApplicationProvider.getApplicationContext<Context>().also {
        shadowOf(it.packageManager).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
    }
    private val tv = FakeTv(24f, 50f, 60f)
    private val activity = tv.newActivity()

    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player

    private fun open(openId: Long, rate: Float = 24f) {
        bench.tools.display.attach(activity)
        bench.tracks = listOf(PlayerBench.PICTURE.buildUpon().setFrameRate(rate).build(), PlayerBench.SOUND)
        bench.open(openId)
    }

    private fun untilReady(openId: Long) =
        bench.runUntil("$openId is ready") { bench.now.openId == openId && bench.now.state == READY }

    private fun play(openId: Long, rate: Float = 24f) {
        open(openId, rate)
        untilReady(openId)
    }

    @Test
    fun `Dart hears that it opens until the display is ready, and never of a pause`() {
        player.configure(optionsWith(frameRate = ALWAYS))
        bench.told.clear()
        open(openId = 1)
        bench.runUntil("the window asks") { activity.asked.size == 2 }
        bench.pass(1_000)
        untilReady(openId = 1)
        assertTrue(bench.snapshots.dropLast(1).all { it.state == OPENING })
        assertFalse(bench.snapshots.any { it.paused })
        assertTrue("From ${bench.now.positionMs}", bench.now.positionMs < 200)
        assertEquals(listOf(0, tv.idOf(24f)), activity.asked)
    }

    @Test
    fun `a channel that FFmpeg decodes is as wide as the stream says`() {
        val sd = PlayerBench.PICTURE.buildUpon().setWidth(720).setHeight(576).setPixelWidthHeightRatio(64f / 45).build()
        bench.tracks = listOf(sd, PlayerBench.SOUND)
        bench.open(1)
        untilReady(openId = 1)
        bench.builds.last().picture.listener.run {
            onVideoInputFormatChanged(sd, null)
            onVideoSizeChanged(VideoSize(720, 576))
        }
        bench.pass(300)
        assertEquals(1024L to 576L, bench.now.videoWidth to bench.now.videoHeight)
        assertEquals(1024f / 576, player.screen.subtitles.pictureRatio, 0.001f)
    }

    @Test
    fun `a pause while it waits stays one`() {
        player.configure(optionsWith(frameRate = ALWAYS))
        open(openId = 1)
        bench.runUntil("the window asks") { activity.asked.size == 2 }
        player.pause()
        untilReady(openId = 1)
        assertTrue(bench.now.paused && !bench.exo.playWhenReady)
    }

    @Test
    fun `a new ExoPlayer in the same open neither waits nor asks`() {
        player.configure(optionsWith(frameRate = ALWAYS))
        play(openId = 1)
        player.playback!!.rebuild()
        val fromMs = SystemClock.uptimeMillis()
        bench.runUntil("it is ready again") { bench.builds.size == 2 && bench.now.state == READY }
        assertTrue(SystemClock.uptimeMillis() - fromMs < 1_500)
        assertEquals(listOf(0, tv.idOf(24f)), activity.asked)
    }

    @Test
    fun `at the return it waits until the TV is as it was, and Dart hears of no pause`() {
        player.configure(optionsWith(frameRate = ALWAYS))
        play(openId = 1)
        for (awayMs in listOf(3_000L, 40_000L)) {
            player.setOnScreen(false)
            // Another app is on the screen, and Android goes by its window.
            tv.switchTo(60f)
            bench.pass(awayMs)
            val from = bench.told.size
            player.setOnScreen(true)
            bench.pass(500)
            assertFalse(bench.now.playing)
            tv.switchTo(24f)
            bench.pass(900)
            assertFalse("the TV is still black", bench.now.playing)
            bench.runUntil("it plays") { bench.now.playing }
            assertFalse(bench.told.drop(from).filterIsInstance<SnapshotMessage>().drop(1).any { it.paused })
        }
        assertEquals("nothing new is asked for", listOf(0, tv.idOf(24f)), activity.asked)
    }

    @Test
    fun `from one episode to the next the display stays, also over a stop or a failure between them`() {
        player.configure(optionsWith(frameRate = ALWAYS))
        play(openId = 1)
        play(openId = 2)
        player.stop()
        bench.pass(5_000)
        play(openId = 3)
        bench.failForGood(IllegalStateException("broken"))
        bench.pass(5_000)
        play(openId = 4)
        bench.pass(20_000)
        assertEquals(listOf(0, tv.idOf(24f)), activity.asked)
        play(openId = 5, rate = 50f)
        assertEquals(listOf(0, tv.idOf(24f), tv.idOf(50f)), activity.asked)
    }

    @Test
    fun `it is given back a while after a stop or a failure, and at once with the player`() {
        player.configure(optionsWith(frameRate = ALWAYS))
        val film = tv.idOf(24f)
        play(openId = 1)
        player.stop()
        bench.pass(11_000)
        assertEquals(listOf(0, film, 0), activity.asked)
        play(openId = 2)
        bench.failForGood(IllegalStateException("broken"))
        bench.pass(11_000)
        assertEquals(listOf(0, film, 0, film, 0), activity.asked)
        play(openId = 3)
        player.release()
        assertEquals(listOf(0, film, 0, film, 0, film, 0), activity.asked)
    }

    @Test
    fun `it is given back with the first open after the viewer has switched it off`() {
        player.configure(optionsWith(frameRate = ALWAYS))
        play(openId = 1)
        player.configure(optionsWith(frameRate = OFF))
        assertEquals("not in the middle of a scene", tv.idOf(24f), activity.asked.last())
        play(openId = 2)
        assertEquals(0, activity.asked.last())
    }

    // A run of seeks.

    private fun hasSound() = bench.exo.currentTracks.isTypeSelected(C.TRACK_TYPE_AUDIO)

    private val soundsTold get() = bench.events.mapNotNull { it.tracks }.map { tracks ->
        tracks.any { it.type == TrackTypeMessage.AUDIO && it.selected }
    }

    @Test
    fun `a run of seeks switches the sound off, and Dart hears of no other track`() {
        play(openId = 1)
        bench.runUntil("the tracks are told") { soundsTold.isNotEmpty() }
        player.setScrubbing(true)
        player.seekTo(seekId = 1, positionMs = 20_000, keyframe = true)
        bench.runUntil("it is there, without sound") { bench.now.seekId == 1L && bench.now.state == READY && !hasSound() }
        assertFalse("Nobody has paused it", bench.now.paused)
        player.setScrubbing(false)
        player.seekTo(seekId = 2, positionMs = 21_300, keyframe = false)
        bench.runUntil("it plays on, with sound") { bench.now.seekId == 2L && bench.now.playing && hasSound() }
        assertTrue("$soundsTold", soundsTold.all { it })
    }

    /** Ends a run of seeks whose sound takes its time to come back, and hears of a new quality meanwhile. */
    private fun endSlowly(): CountDownLatch {
        play(openId = 1)
        bench.runUntil("the tracks are told") { soundsTold.isNotEmpty() }
        player.setScrubbing(true)
        bench.runUntil("the sound is off") { !hasSound() }
        val isSlow = bench.hold()
        Handler(bench.exo.playbackLooper).post(isSlow::await)
        player.setScrubbing(false)
        bench.builds.last().picture.listener.onVideoInputFormatChanged(PlayerBench.PICTURE, null)
        bench.pass(100)
        return isSlow
    }

    @Test
    fun `until the sound is back after a run of seeks Dart hears nothing of it`() {
        val isSlow = endSlowly()
        assertFalse(hasSound())
        assertEquals("nothing is new", listOf(true), soundsTold)
        isSlow.countDown()
        bench.runUntil("the sound is back", ::hasSound)
        bench.pass(100)
        assertEquals("and still nothing is", listOf(true), soundsTold)
    }

    @Test
    fun `nor of a sound that no decoder is sure of`() {
        bench.prepare = { it.sound.support = C.FORMAT_EXCEEDS_CAPABILITIES }
        val isSlow = endSlowly()
        assertFalse(hasSound())
        isSlow.countDown()
        bench.runUntil("the sound is back", ::hasSound)
        assertEquals("nothing is new", listOf(true), soundsTold)
    }

    @Test
    fun `a sound that doesn't come back after a run of seeks is told of in the end`() {
        endSlowly()
        bench.runUntil("Dart hears it") { soundsTold == listOf(true, false) }
    }

    @Test
    fun `whoever switches the sound off right after a run of seeks hears so at once`() {
        endSlowly()
        player.selectTrack(TrackTypeMessage.AUDIO, "off")
        bench.pass(100)
        assertEquals(listOf(true, false), soundsTold)
    }

    @Test
    fun `it goes on with a new ExoPlayer, and ends with the next open`() {
        play(openId = 1)
        player.setScrubbing(true)
        player.playback!!.rebuild()
        bench.runUntil("it is built again") { bench.builds.size == 2 }
        assertTrue(bench.exo.isScrubbingModeEnabled)
        play(openId = 2)
        assertFalse(bench.exo.isScrubbingModeEnabled)
    }

    @Test
    fun `with tunneling each seek is made as it comes`() {
        player.configure(optionsWith(tunneling = true))
        play(openId = 1)
        assertTrue((bench.exo.trackSelectionParameters as DefaultTrackSelector.Parameters).tunnelingEnabled)
        player.setScrubbing(true)
        assertFalse(bench.exo.isScrubbingModeEnabled)
        player.seekTo(seekId = 1, positionMs = 20_000, keyframe = true)
        bench.runUntil("it is there") { bench.now.seekId == 1L && bench.now.state == READY }
    }

    @Test
    fun `without anything open these calls do nothing, and the picture's last`() {
        player.setScrubbing(true)
        player.setScrubbing(false)
        player.setVideoFit(VideoFitMessage.CROP)
        player.setVideoTransform(2.0, 0.1, 0.2)
        play(openId = 1)
        val framing = player.screen.framing
        assertEquals(Framing(1280f / 720, VideoFitMessage.CROP, 2.0, 0.1, 0.2), framing)
    }
}
