package dev.akash.skyplayer.decode

import android.content.Context
import android.media.AudioTrack.PLAYSTATE_PAUSED
import android.media.AudioTrack.PLAYSTATE_PLAYING
import android.media.AudioTrack.PLAYSTATE_STOPPED
import androidx.media3.common.C
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.audio.AudioOutputProvider.FormatConfig
import androidx.media3.exoplayer.audio.AudioSink.AudioSinkConfig
import androidx.media3.exoplayer.audio.AudioTrackAudioOutputProvider
import androidx.test.core.app.ApplicationProvider
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowSystemClock
import org.robolectric.util.ReflectionHelpers

@RunWith(RobolectricTestRunner::class)
class LastingOutputTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val sound = Util.getPcmFormat(C.ENCODING_PCM_16BIT, 2, 48_000)
    private val media3 = AudioTrackAudioOutputProvider.Builder(context).build().run {
        getAudioOutput(getOutputConfig(FormatConfig.Builder(sound).build()))
    }
    private val track = media3.audioTrack
    private val output = LastingOutput(media3)

    private fun letPass(ms: Long) {
        ShadowSystemClock.advanceBy(Duration.ofMillis(ms))
        output.getPositionUs()
    }

    @Test
    fun `sound that Android has paused starts again, as often as it takes`() {
        output.play()
        letPass(300)
        repeat(3) {
            // So does `PlayerBase.java` for Android's audio service.
            track.pause()
            letPass(300)
            assertEquals(PLAYSTATE_PLAYING, track.playState)
        }
    }

    @Test
    fun `sound that the player has paused or stopped stays so`() {
        output.play()
        output.pause()
        letPass(1_000)
        assertEquals(PLAYSTATE_PAUSED, track.playState)
        output.play()
        output.stop()
        letPass(1_000)
        assertEquals(PLAYSTATE_STOPPED, track.playState)
    }

    @Test
    fun `the player's sound goes out through it`() {
        val sink = SkyRenderersFactory(context, planFor())
            .buildAudioSink(context, enableFloatOutput = false, enableAudioOutputPlaybackParams = false)
        sink.configure(AudioSinkConfig.Builder(sound).build())
        sink.handleBuffer(ByteBuffer.allocateDirect(19_200).order(ByteOrder.nativeOrder()), 0, 1)
        val used = ReflectionHelpers.getField<Any>(sink, "audioOutput")
        assertTrue("$used", used is LastingOutput)
    }
}
