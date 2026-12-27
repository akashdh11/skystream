package dev.akash.skyplayer.screen

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.PositionHolder
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.PICTURE
import dev.akash.skyplayer.RealPlayer
import dev.akash.skyplayer.SOUND
import dev.akash.skyplayer.mediaOf
import dev.akash.skyplayer.newSurface
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage.ALWAYS
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage.OFF
import dev.akash.skyplayer.pigeon.FrameRateMatchingMessage.SEAMLESS_ONLY
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** One open over a real ExoPlayer: what it waits for, and what is asked of the display. */
@RunWith(RobolectricTestRunner::class)
internal class OpenFrameRateTest {
    @get:Rule
    val real = RealPlayer()
    private val tv = FakeTv(23.976f, 24f, 50f, 59.94f, 60f)
    private val activity = tv.newActivity()
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val display = FrameRateMatcher(context).apply { attach(activity) }

    private lateinit var rate: OpenFrameRate
    private lateinit var exo: ExoPlayer
    private var openedAtMs = 0L

    private fun open(
        format: Format? = PICTURE,
        wish: FrameRateMatchingMessage? = ALWAYS,
        isTv: Boolean = true,
        lengthMs: Long = 60_000,
    ) {
        rate = OpenFrameRate(wish, isTv, display, player = this)
        build(format, lengthMs)
    }

    private fun build(format: Format?, lengthMs: Long = 60_000) {
        exo = real.build(rate::over)
        rate.follow(exo)
        exo.setVideoSurface(newSurface())
        exo.setMediaSource(mediaOf(lengthMs, formats = listOfNotNull(format, SOUND)))
        exo.playWhenReady = true
        exo.prepare()
        openedAtMs = real.nowMs
    }

    private fun named(rate: Double) = PICTURE.buildUpon().setFrameRate(rate.toFloat()).build()

    private val asked get() = activity.asked.last()

    /** Until it plays, and says how long it took from [fromMs]. Until then it loads, as far as anybody sees. */
    private fun untilItPlays(fromMs: Long = openedAtMs): Long {
        real.runUntil("it plays", each = { assertTrue(exo.playWhenReady) }) { exo.isPlaying }
        return real.nowMs - fromMs
    }

    /** What an extractor finds in the stream: [count] pictures, 25 a second. */
    private fun read(count: Int) {
        lateinit var output: ExtractorOutput
        val extractor = object : Extractor {
            override fun sniff(input: ExtractorInput) = true
            override fun init(into: ExtractorOutput) {
                output = into
            }

            override fun read(input: ExtractorInput, seekPosition: PositionHolder) = Extractor.RESULT_END_OF_INPUT
            override fun seek(position: Long, timeUs: Long) = Unit
            override fun release() = Unit
        }
        rate.pictures!!.over(ExtractorsFactory { arrayOf(extractor) }).createExtractors(Uri.EMPTY, emptyMap())
            .single().init(FakeExtractorOutput())
        val track = output.track(0, C.TRACK_TYPE_VIDEO)
        track.format(PICTURE)
        repeat(count) { track.sampleMetadata(it * 40_000L, 0, 0, 0, null) }
    }

    @Test
    fun `it loads until the display has the film's rate, and plays then`() {
        open(named(23.976))
        real.runUntil("the window asks") { asked != 0 }
        assertEquals(tv.idOf(23.976f), asked)
        real.run(400)
        assertEquals(Player.STATE_BUFFERING, exo.playbackState)
        tv.switchTo(23.976f)
        val changedAtMs = real.nowMs
        val tookMs = untilItPlays(changedAtMs)
        assertTrue("It took $tookMs ms", tookMs in 900..1_900)
        assertTrue("From the beginning, not from ${exo.currentPosition}", exo.currentPosition < 500)
    }

    @Test
    fun `it plays after two seconds whatever the display does`() {
        open(named(24.0))
        real.runUntil("the window asks") { asked != 0 }
        val tookMs = untilItPlays(real.nowMs)
        assertTrue("It took $tookMs ms", tookMs in 1_900..2_900)
    }

    @Test
    fun `a TV that loses its sound while it changes doesn't pause the film`() {
        fun soundIsGone() = context.sendBroadcast(Intent(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
        open(named(24.0))
        exo.setHandleAudioBecomingNoisy(true)
        real.runUntil("the window asks") { asked != 0 }
        soundIsGone()
        real.run(300)
        assertTrue(exo.playWhenReady)
        // Also not in an ExoPlayer that comes meanwhile.
        rate.leave()
        exo.stop()
        build(named(24.0))
        soundIsGone()
        untilItPlays()
        soundIsGone()
        real.runUntil("headphones were pulled out") { !exo.playWhenReady }
    }

    @Test
    fun `back on the screen in the middle of a change it waits for the new one`() {
        open(named(24.0))
        real.runUntil("the window asks") { asked != 0 }
        real.run(1_000)
        rate.comesBack()
        val fromMs = real.nowMs
        val tookMs = untilItPlays(fromMs)
        assertTrue("It took $tookMs ms", tookMs in 1_500..3_500)
    }

    @Test
    fun `it doesn't wait where nothing changes`() {
        // 60 is right for 30.
        open(named(30.0))
        assertTrue(untilItPlays() < 1_500)
        assertEquals(listOf(0), activity.asked)
    }

    @Test
    fun `sound alone plays at once`() {
        open(format = null)
        assertTrue(untilItPlays() < 1_500)
        assertEquals(listOf(0), activity.asked)
    }

    @Test
    fun `a rate that nobody named is measured before the film plays`() {
        open()
        real.run(500)
        read(47)
        real.run(300)
        assertEquals(Player.STATE_BUFFERING, exo.playbackState)
        assertEquals(listOf(0), activity.asked)
        read(48)
        real.runUntil("the window asks") { asked != 0 }
        assertEquals(tv.idOf(50f), asked)
        tv.switchTo(50f)
        untilItPlays()
    }

    @Test
    fun `a rate that no film has is measured too`() {
        // An MP4 says what its pictures come to on average.
        open(named(23.4))
        read(48)
        real.runUntil("the window asks") { asked != 0 }
        assertEquals(tv.idOf(50f), asked)
    }

    @Test
    fun `one that names it isn't measured, even where the times come first`() {
        rate = OpenFrameRate(ALWAYS, isTv = true, display, player = this)
        read(48)
        real.run(100)
        assertEquals(listOf(0), activity.asked)
        build(named(24.0))
        real.runUntil("the window asks") { asked != 0 }
        assertEquals(tv.idOf(24f), asked)
    }

    @Test
    fun `what there is after two seconds has to do`() {
        open()
        read(30)
        real.runUntil("the window asks") { asked != 0 }
        assertEquals(tv.idOf(50f), asked)
    }

    @Test
    fun `without any times it plays as it is, to its end`() {
        open(lengthMs = 6_000)
        val tookMs = untilItPlays()
        assertTrue("It took $tookMs ms", tookMs in 1_900..3_500)
        read(48)
        exo.seekTo(5_000)
        real.runUntil("it is over") { exo.playbackState == Player.STATE_ENDED }
        assertEquals(listOf(0), activity.asked)
    }

    @Test
    fun `it is decided once in an open`() {
        open(named(24.0))
        untilItPlays()
        rate.leave()
        exo.stop()
        // Another ExoPlayer, and what it plays now has another rate.
        build(named(50.0))
        val tookMs = untilItPlays()
        assertTrue("It took $tookMs ms", tookMs < 1_500)
        assertEquals(listOf(0, tv.idOf(24f)), activity.asked)
    }

    @Test
    fun `one that is over asks for nothing any more`() {
        open()
        real.run(200)
        rate.end()
        read(48)
        real.run(5_000)
        assertEquals(listOf(0), activity.asked)
    }

    @Test
    fun `who asks for a rate, by the wish and the device`() {
        fun strategy(wish: FrameRateMatchingMessage?, isTv: Boolean): Int {
            open(named(24.0), wish, isTv)
            return exo.videoChangeFrameRateStrategy.also { rate.end() }
        }
        val media3 = C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_ONLY_IF_SEAMLESS
        val nobodyHere = C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF
        for (isTv in listOf(true, false)) {
            assertEquals(nobodyHere, strategy(OFF, isTv))
            assertEquals(media3, strategy(SEAMLESS_ONLY, isTv))
            // Dart's own default.
            assertEquals(media3, strategy(null, isTv))
        }
        assertEquals("The window does", nobodyHere, strategy(ALWAYS, isTv = true))
        assertEquals("Its display changes without going black", media3, strategy(ALWAYS, isTv = false))
        FakeTv(60f)
        assertEquals("There is nothing to choose from", media3, strategy(ALWAYS, isTv = true))
    }

    @Test
    fun `on a phone nothing is measured, asked for or waited for`() {
        open(named(24.0), isTv = false)
        assertNull(rate.pictures)
        assertTrue(untilItPlays() < 1_500)
        assertEquals(listOf(0), activity.asked)
        assertNotNull(OpenFrameRate(ALWAYS, isTv = true, display, player = this).pictures)
    }

    @Test
    fun `a new wish counts at once for Media3, and for the display from the next open`() {
        open(named(24.0), SEAMLESS_ONLY)
        untilItPlays()
        rate.configure(OFF)
        assertEquals(C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF, exo.videoChangeFrameRateStrategy)
        rate.configure(ALWAYS)
        real.run(500)
        assertEquals(listOf(0), activity.asked)
        rate.end()
        open(named(24.0), ALWAYS)
        untilItPlays()
        rate.configure(SEAMLESS_ONLY)
        assertEquals("The mode is still the window's", C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF, exo.videoChangeFrameRateStrategy)
        assertEquals(tv.idOf(24f), asked)
        rate.end()
        open(named(24.0), SEAMLESS_ONLY)
        assertEquals("Now it is given back", 0, asked)
    }
}
