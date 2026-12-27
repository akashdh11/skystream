package dev.akash.skyplayer.decode

import android.content.Context
import android.os.Looper
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.test.utils.FakeMediaSource
import androidx.media3.test.utils.FakeTimeline
import androidx.media3.test.utils.TestExoPlayerBuilder
import androidx.test.core.app.ApplicationProvider
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowAudioTrack

/** All of it inside a real ExoPlayer, put together as our player does it. */
@RunWith(RobolectricTestRunner::class)
class InExoPlayerTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val written = ByteArrayOutputStream()
    private val listener =
        ShadowAudioTrack.OnAudioDataWrittenListener { _, data, _ -> written.write(data) }
    private val players = mutableListOf<ExoPlayer>()

    @Before
    fun listen() = ShadowAudioTrack.addAudioDataListener(listener)

    @After
    fun release() {
        players.forEach { it.release() }
        ShadowAudioTrack.removeAudioDataListener(listener)
    }

    private fun player(factory: SkyRenderersFactory) =
        TestExoPlayerBuilder(context).setRenderersFactory(factory).build().also { players += it }

    /** Lets the player work until [done]. Its clock runs by itself, but it tells on this thread. */
    private fun ExoPlayer.workUntil(done: ExoPlayer.() -> Boolean) {
        val deadline = System.nanoTime() + 30_000_000_000
        while (!done()) {
            playerError?.let { throw it }
            check(System.nanoTime() < deadline) { "it doesn't get there" }
            shadowOf(Looper.getMainLooper()).idle()
            Thread.yield()
        }
    }

    /** A sound file: 48 kHz, mono, 16 bits. */
    private fun wav(samples: ShortArray): ByteArray {
        val file = ByteBuffer.allocate(44 + samples.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        file.put("RIFF".toByteArray()).putInt(36 + samples.size * 2).put("WAVE".toByteArray())
        file.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(1)
        file.putInt(48_000).putInt(96_000).putShort(2).putShort(16)
        file.put("data".toByteArray()).putInt(samples.size * 2)
        for (sample in samples) file.putShort(sample)
        return file.array()
    }

    @Test
    fun `a file plays to its end, louder and faster`() {
        val factory = SkyRenderersFactory(context, planFor(), FakeFfmpeg)
        val player = player(factory)
        val ways = mutableListOf<SoundOut>()
        player.addAnalyticsListener(object : AnalyticsListener {
            override fun onAudioTrackInitialized(
                eventTime: AnalyticsListener.EventTime,
                audioTrackConfig: AudioSink.AudioTrackConfig,
            ) {
                ways += soundOut(audioTrackConfig)
            }
        })
        val file = wav(ShortArray(96_000) { 5_000 })
        player.setMediaSource(
            ProgressiveMediaSource.Factory({ ByteArrayDataSource(file) })
                .createMediaSource(MediaItem.fromUri("memory:sound.wav")),
        )
        factory.boost.gain = 2f
        player.playbackParameters = PlaybackParameters(1.5f)
        player.prepare()
        player.play()
        player.workUntil { playbackState == Player.STATE_ENDED }

        val out = ByteBuffer.wrap(written.toByteArray()).order(ByteOrder.nativeOrder()).shorts()
        assertEquals("two thirds of the time", 64_000.0, out.size.toDouble(), 1_000.0)
        assertEquals("twice as loud", 10_000.0, out[out.size / 2].toDouble(), 1.0)
        assertEquals(listOf(SoundOut.PLAIN), ways)
    }

    @Test
    fun `what nobody can decode is told as soon as the tracks are known`() {
        val picture = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H264).build()
        // FFmpeg knows the picture, but not this sound. A JVM has no decoders of a device.
        val sound = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AC4).build()
        fun tracks(factory: SkyRenderersFactory) = player(factory).run {
            setMediaSource(FakeMediaSource(FakeTimeline(), picture, sound))
            prepare()
            workUntil { currentTracks != Tracks.EMPTY }
            currentTracks
        }
        val both = tracks(SkyRenderersFactory(context, planFor(), FakeFfmpeg))
        assertEquals(Unplayable("audio/ac4", locked = false), unplayable(both))
        val neither = tracks(SkyRenderersFactory(context, planFor()))
        assertEquals(Unplayable("video/avc", locked = false), unplayable(neither))
    }
}
