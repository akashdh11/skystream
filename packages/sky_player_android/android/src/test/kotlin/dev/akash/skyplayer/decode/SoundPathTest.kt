package dev.akash.skyplayer.decode

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.AudioSink.AudioSinkConfig
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.cs3.DynamicRangeCompressor
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.PassthroughModeMessage
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.time.Duration
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowAudioTrack
import org.robolectric.shadows.ShadowSystemClock

/** Media3's real sink as the factory builds it, down to what it writes to the device. */
@RunWith(RobolectricTestRunner::class)
class SoundPathTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val written = ByteArrayOutputStream()
    private val listener = ShadowAudioTrack.OnAudioDataWrittenListener { _, data, _ -> written.write(data) }

    @Before
    fun listen() = ShadowAudioTrack.addAudioDataListener(listener)

    @After
    fun stopListening() = ShadowAudioTrack.removeAudioDataListener(listener)

    /** The sink as Media3 asks for it when it makes the renderers. */
    private fun SkyRenderersFactory.sink() =
        buildAudioSink(context, enableFloatOutput = false, enableAudioOutputPlaybackParams = false)

    private fun sink(plan: DecoderPlan, volume: Float = 1f) =
        SkyRenderersFactory(context, plan).apply { boost.gain = volume }.sink()

    /** All that comes out for this sound, 48 kHz mono. [halfway] is called in the middle of it. */
    private fun play(
        sink: AudioSink,
        samples: ShortArray,
        rate: Float = 1f,
        skipSilence: Boolean = false,
        halfway: () -> Unit = {},
    ): ShortArray {
        written.reset()
        sink.setListener(object : AudioSink.Listener {
            override fun onPositionDiscontinuity() = Unit
            override fun onUnderrun(size: Int, sizeMs: Long, sinceMs: Long) = Unit
            override fun onSkipSilenceEnabledChanged(enabled: Boolean) = Unit
        })
        sink.playbackParameters = PlaybackParameters(rate)
        sink.skipSilenceEnabled = skipSilence
        sink.configure(AudioSinkConfig.Builder(Util.getPcmFormat(PCM_16, 1, 48_000)).build())
        sink.play()
        var timeUs = 0L
        val parts = samples.toList().chunked(4_800)
        for ((i, part) in parts.withIndex()) {
            if (i == parts.size / 2) halfway()
            val buffer = part.toShortArray().toBuffer()
            var tries = 0
            while (!sink.handleBuffer(buffer, timeUs, 1)) {
                check(tries++ < 1_000) { "the sink takes nothing more" }
            }
            timeUs += part.size * 1_000_000L / 48_000
        }
        var tries = 0
        do {
            check(tries++ < 1_000) { "the sink doesn't come to an end" }
            sink.playToEndOfStream()
            // What is written has to be heard, too.
            ShadowSystemClock.advanceBy(Duration.ofMillis(100))
        } while (!sink.isEnded)
        return ByteBuffer.wrap(written.toByteArray()).order(ByteOrder.nativeOrder()).shorts()
    }

    private fun tone(samples: Int, level: Double = 0.2) =
        ShortArray(samples) { (sin(2 * PI * 480 * it / 48_000) * level * 32_767).toInt().toShort() }

    /** Without the beginning, where Media3 lets the sound fade in. */
    private fun ShortArray.settled() = copyOfRange(4_800, size)

    /** How often the sound swings in a second. */
    private fun ShortArray.pitch(): Double {
        val rises = (1 until size).count { this[it - 1] < 0 && this[it] >= 0 }
        return rises * 48_000.0 / size
    }

    @Test
    fun `at 100 percent and at its own speed every bit reaches the device`() {
        val sound = tone(48_000)
        assertArrayEquals(sound.settled(), play(sink(planFor()), sound).settled())
    }

    @Test
    fun `one and a half times the speed takes two thirds of the time, at the same pitch`() {
        for (plan in listOf(planFor(), planFor(compressor = COMPRESSOR))) {
            val out = play(sink(plan, volume = 1.5f), tone(144_000), rate = 1.5f)
            assertEquals(96_000.0, out.size.toDouble(), 1_000.0)
            assertEquals(480.0, out.pitch(), 5.0)
            assertTrue("louder too", out.maxOf { abs(it.toInt()) } > 9_000)
        }
    }

    @Test
    fun `Media3 can still skip silence`() {
        val sound = tone(48_000) + ShortArray(96_000) + tone(48_000)
        assertEquals(sound.size, play(sink(planFor()), sound).size)
        val shorter = play(sink(planFor(), volume = 2f), sound, skipSilence = true).size
        assertTrue("$shorter of ${sound.size}", shorter < 150_000)
    }

    @Test
    fun `the compressor comes first, then the volume`() {
        val sound = tone(48_000, level = 0.9)
        fun compressor() = DynamicRangeCompressor(COMPRESSOR).begin()
        fun boost() = BoostProcessor().apply { gain = 2f }.begin()
        val inOrder = boost().run(compressor().run(sound))
        assertFalse("the order matters", inOrder.contentEquals(compressor().run(boost().run(sound))))
        val out = play(sink(planFor(compressor = COMPRESSOR), volume = 2f), sound)
        assertArrayEquals(inOrder.settled(), out.settled())
    }

    @Test
    fun `the volume can change while it plays`() {
        val factory = SkyRenderersFactory(context, planFor())
        val out = play(factory.sink(), ShortArray(96_000) { 5_000 }) { factory.boost.gain = 2f }
        assertEquals(96_000, out.size)
        assertEquals(5_000, out[47_000].toInt())
        assertEquals(10_000, out.last().toInt())
    }

    // Passthrough

    private fun sound(mimeType: String) =
        Format.Builder().setSampleMimeType(mimeType).setChannelCount(6).setSampleRate(48_000).build()

    /** An amplifier on HDMI that says it can decode these. */
    @Suppress("DEPRECATION")
    private fun plugInAmplifier() = context.sendStickyBroadcast(
        Intent(AudioManager.ACTION_HDMI_AUDIO_PLUG)
            .putExtra(AudioManager.EXTRA_AUDIO_PLUG_STATE, 1)
            .putExtra(AudioManager.EXTRA_MAX_CHANNEL_COUNT, 8)
            .putExtra(
                AudioManager.EXTRA_ENCODINGS,
                intArrayOf(PCM_16, C.ENCODING_AC3, C.ENCODING_E_AC3, C.ENCODING_DTS, C.ENCODING_AC4),
            ),
    )

    private val encoded = listOf(MimeTypes.AUDIO_AC3, MimeTypes.AUDIO_E_AC3, MimeTypes.AUDIO_DTS)

    @Test
    fun `an amplifier gets the sound as it is in the file, if nobody has to work on it`() {
        plugInAmplifier()
        val media3 = DefaultAudioSink.Builder(context).build()
        for (mimeType in encoded) {
            assertTrue("this device can: $mimeType", media3.supportsFormat(sound(mimeType)))
            assertTrue(mimeType, sink(planFor()).supportsFormat(sound(mimeType)))
        }
    }

    @Test
    fun `of sound that only the amplifier can decode it is known that nobody here can`() {
        plugInAmplifier()
        fun decodes(mode: DecoderModeMessage, mimeType: String, asked: String = mimeType): Boolean {
            val factory = SkyRenderersFactory(context, planFor(mode), FakeFfmpeg, { _, _, _ -> emptyList() })
            assertTrue(mimeType, factory.sink().supportsFormat(sound(mimeType)))
            return factory.decodes(sound(asked))
        }
        assertTrue("FFmpeg can", decodes(DecoderModeMessage.AUTO, MimeTypes.AUDIO_DTS))
        assertFalse("FFmpeg may not", decodes(DecoderModeMessage.HW_ONLY, MimeTypes.AUDIO_DTS))
        assertTrue(
            "an AAC beside it",
            decodes(DecoderModeMessage.HW_ONLY, MimeTypes.AUDIO_DTS, asked = MimeTypes.AUDIO_AAC),
        )
        assertFalse("FFmpeg doesn't know it", decodes(DecoderModeMessage.AUTO, MimeTypes.AUDIO_AC4))
        val factory = SkyRenderersFactory(context, planFor(), FakeFfmpeg, { _, _, _ -> emptyList() })
        assertTrue("what a decoder plays can be decoded", factory.decodes(sound(MimeTypes.AUDIO_AC4)))
    }

    @Test
    fun `sound that ends within a frame plays to its end, and holds nothing up`() {
        for (plan in listOf(planFor(), planFor(compressor = COMPRESSOR))) {
            val sink = sink(plan, volume = 1.5f)
            written.reset()
            sink.configure(AudioSinkConfig.Builder(Util.getPcmFormat(PCM_16, 2, 48_000)).build())
            sink.play()
            repeat(20) { i ->
                // A damaged film: a thousand frames, and one more byte.
                val buffer = ShortArray(2_001) { 1_000 }.toBuffer()
                buffer.limit(4_001)
                var tries = 0
                while (!sink.handleBuffer(buffer, i * 1_000_000L / 48, 1)) {
                    check(tries++ < 1_000) { "the sink takes nothing more" }
                }
            }
            sink.playToEndOfStream()
            assertEquals(0, written.size() % 4)
            assertTrue("${written.size()}", written.size() >= 19 * 4_000)
        }
    }

    @Test
    fun `it gets decoded sound where passthrough is off, or the sound has to be worked on`() {
        plugInAmplifier()
        val plans = mapOf(
            "off" to planFor(passthrough = PassthroughModeMessage.OFF),
            "compressor" to planFor(compressor = COMPRESSOR),
            "another speed" to planFor().forRate(1.5, SoundOut.ENCODED)!!,
            "a stuck clock" to planFor().after(Trouble.Clock, 0) { true }!!.plan,
        )
        for ((why, plan) in plans) {
            val sink = sink(plan)
            for (mimeType in encoded) assertFalse("$why, $mimeType", sink.supportsFormat(sound(mimeType)))
            assertTrue(why, sink.supportsFormat(Util.getPcmFormat(PCM_16, 6, 48_000)))
            val tone = tone(48_000)
            assertEquals("$why: decoded sound plays", tone.size, play(sink, tone).size)
        }
    }
}
