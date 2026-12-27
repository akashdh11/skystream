package dev.akash.skyplayer.decode

import android.media.MediaCodec
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackException.ERROR_CODE_DECODING_FAILED
import androidx.media3.common.TrackGroup
import androidx.media3.common.Tracks
import androidx.media3.common.util.StuckPlayerException
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.AudioSink.AudioTrackConfig
import dev.akash.skyplayer.pigeon.FailureKindMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class DecoderReportsTest {
    private fun format(mimeType: String) = Format.Builder().setSampleMimeType(mimeType)

    private fun color(
        space: Int = Format.NO_VALUE,
        transfer: Int = Format.NO_VALUE,
        mastering: ByteArray? = null,
    ) = ColorInfo.Builder()
        .setColorSpace(space).setColorTransfer(transfer).setHdrStaticInfo(mastering).build()

    // Pictures

    @Test
    fun `a picture is what its format says`() {
        val film = format(MimeTypes.VIDEO_H264).setWidth(1920).setHeight(800).setFrameRate(23.976f).build()
        assertEquals(Picture(1920, 800, 23.976f, hdr = false), film.toPicture())
        val unknown = format(MimeTypes.VIDEO_H264).build().toPicture()
        assertTrue("$unknown", unknown.width <= 0 && unknown.height <= 0 && unknown.rate <= 0)
    }

    @Test
    fun `HDR is what FFmpeg would show in the wrong colours`() {
        fun hdr(color: ColorInfo?, mimeType: String = MimeTypes.VIDEO_H265) =
            format(mimeType).setColorInfo(color).build().toPicture().hdr
        assertTrue("HDR10", hdr(color(C.COLOR_SPACE_BT2020, C.COLOR_TRANSFER_ST2084)))
        assertTrue("HLG", hdr(color(C.COLOR_SPACE_BT2020, C.COLOR_TRANSFER_HLG)))
        assertTrue("named by its transfer only", hdr(color(transfer = C.COLOR_TRANSFER_ST2084)))
        assertTrue("wide colours, and nobody says how bright", hdr(color(C.COLOR_SPACE_BT2020)))
        assertTrue("the values of its mastering screen", hdr(color(mastering = ByteArray(25))))
        assertTrue("Dolby Vision", hdr(null, MimeTypes.VIDEO_DOLBY_VISION))
        assertFalse(hdr(color(C.COLOR_SPACE_BT709, C.COLOR_TRANSFER_SDR)))
        assertFalse("ten bits alone are no HDR", hdr(ColorInfo.Builder().setLumaBitdepth(10).build()))
        assertFalse("not said", hdr(null))
    }

    // Errors

    private fun error(
        renderer: String,
        mimeType: String,
        code: Int,
        cause: Exception = IllegalStateException(),
    ): PlaybackException = ExoPlaybackException.createForRenderer(
        cause,
        renderer,
        0,
        format(mimeType).setWidth(1280).setHeight(720).setFrameRate(25f).build(),
        C.FORMAT_HANDLED,
        null,
        false,
        code,
    )

    @Test
    fun `a failed decoder is named with what it was decoding`() {
        assertEquals(
            Trouble.Decoder(MimeTypes.VIDEO_H264, Picture(1280, 720, 25f, hdr = false), ffmpeg = false, listed = true),
            troubleIn(error("MediaCodecVideoRenderer", MimeTypes.VIDEO_H264, ERROR_CODE_DECODING_FAILED)),
        )
        assertEquals(
            Trouble.Decoder(MimeTypes.AUDIO_AC3, picture = null, ffmpeg = false, listed = true),
            troubleIn(error("MediaCodecAudioRenderer", MimeTypes.AUDIO_AC3, ERROR_CODE_DECODING_FAILED)),
        )
        assertEquals(
            Trouble.Decoder(MimeTypes.AUDIO_DTS, picture = null, ffmpeg = true, listed = true),
            troubleIn(error("FfmpegAudioRenderer", MimeTypes.AUDIO_DTS, ERROR_CODE_DECODING_FAILED)),
        )
    }

    @Test
    fun `only what the device says that it can decode is a promise that it broke`() {
        fun isListed(support: Int) = ExoPlaybackException.createForRenderer(
            IllegalStateException(), "MediaCodecVideoRenderer", 0, format(MimeTypes.VIDEO_H264).build(), support,
            null, false, ERROR_CODE_DECODING_FAILED,
        ).let { (troubleIn(it) as Trouble.Decoder).listed }
        assertTrue(isListed(C.FORMAT_HANDLED))
        assertFalse("too large, or too fast", isListed(C.FORMAT_EXCEEDS_CAPABILITIES))
        assertFalse(isListed(C.FORMAT_UNSUPPORTED_SUBTYPE))
    }

    @Test
    fun `a stream with a key is told apart`() {
        for (mimeType in listOf(MimeTypes.VIDEO_H264, MimeTypes.AUDIO_AC3)) {
            val locked = ExoPlaybackException.createForRenderer(
                IllegalStateException(),
                "MediaCodecRenderer",
                0,
                format(mimeType).setCryptoType(C.CRYPTO_TYPE_FRAMEWORK).build(),
                C.FORMAT_HANDLED, null, false, ERROR_CODE_DECODING_FAILED,
            )
            assertTrue(mimeType, (troubleIn(locked) as Trouble.Decoder).encrypted)
            val open = error("MediaCodecRenderer", mimeType, ERROR_CODE_DECODING_FAILED)
            assertFalse(mimeType, (troubleIn(open) as Trouble.Decoder).encrypted)
        }
    }

    @Test
    fun `one that breaks off in a stream with a key is about the key, and one that isn't to be had isn't`() {
        fun kind(code: Int, cryptoType: Int) = undecoded(
            ExoPlaybackException.createForRenderer(
                IllegalStateException(),
                "MediaCodecVideoRenderer",
                0,
                format(MimeTypes.VIDEO_H264).setCryptoType(cryptoType).build(),
                C.FORMAT_HANDLED, null, false, code,
            ),
        )?.kind
        assertEquals(FailureKindMessage.DRM, kind(ERROR_CODE_DECODING_FAILED, C.CRYPTO_TYPE_FRAMEWORK))
        assertEquals(FailureKindMessage.DECODER, kind(ERROR_CODE_DECODING_FAILED, C.CRYPTO_TYPE_NONE))
        val taken = PlaybackException.ERROR_CODE_DECODER_INIT_FAILED
        assertEquals(FailureKindMessage.DECODER, kind(taken, C.CRYPTO_TYPE_FRAMEWORK))
        assertNull(undecoded(PlaybackException("", null, PlaybackException.ERROR_CODE_TIMEOUT)))
    }

    @Test
    fun `whether it can be had again is in the code`() {
        val unavailable = (4001..4006).filter { code ->
            val failed = error("MediaCodecVideoRenderer", MimeTypes.VIDEO_H264, code)
            (troubleIn(failed) as Trouble.Decoder).unavailable
        }
        assertEquals(
            listOf(
                PlaybackException.ERROR_CODE_DECODER_INIT_FAILED,
                PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED,
            ),
            unavailable,
        )
    }

    @Test
    fun `sound that can't get out is no decoder's fault`() {
        for (code in 5001..5004) {
            for ((left, decoded) in listOf(MimeTypes.AUDIO_RAW to true, MimeTypes.AUDIO_AC3 to false)) {
                // What it was in the file is in the error, how it left is in the cause.
                val leaving = format(left).build()
                val causes = listOf(
                    AudioSink.InitializationException("", 0, leaving, false, null),
                    AudioSink.WriteException(-6, leaving, false),
                )
                for (cause in causes) {
                    val failed = error("MediaCodecAudioRenderer", MimeTypes.AUDIO_AC3, code, cause)
                    assertEquals("$code $left", Trouble.Output(decoded), troubleIn(failed))
                    assertEquals("$code $left", FailureKindMessage.UNKNOWN, undecoded(failed)!!.kind)
                }
            }
        }
    }

    @Test
    fun `a clock that stands still is told by its cause`() {
        fun stuck(type: Int) = ExoPlaybackException.createForUnexpected(
            StuckPlayerException(type, 10_000),
            PlaybackException.ERROR_CODE_TIMEOUT,
        )
        assertEquals(Trouble.Clock, troubleIn(stuck(StuckPlayerException.STUCK_PLAYING_NO_PROGRESS)))
        for (other in listOf(
            StuckPlayerException.STUCK_BUFFERING_NOT_LOADING,
            StuckPlayerException.STUCK_BUFFERING_NO_PROGRESS,
            StuckPlayerException.STUCK_PLAYING_NOT_ENDING,
            StuckPlayerException.STUCK_SUPPRESSED,
        )) {
            assertNull("$other", troubleIn(stuck(other)))
        }
    }

    @Test
    fun `what a decoder throws outside of decoding is told by where it comes from`() {
        fun thrownIn(className: String) = ExoPlaybackException.createForUnexpected(
            IllegalArgumentException("The surface has been released").apply {
                stackTrace = arrayOf(StackTraceElement(className, "native_setSurface", null, -1))
            },
            PlaybackException.ERROR_CODE_FAILED_RUNTIME_CHECK,
        )
        val refused = thrownIn("android.media.MediaCodec")
        assertEquals(Trouble.Refusal, troubleIn(refused))
        assertEquals("A decoder has broken off (error 1004)", decodingFailure(refused))
        assertNull(troubleIn(thrownIn("dev.akash.skyplayer.Playback")))
        val bare = IllegalStateException().apply { stackTrace = arrayOf() }
        assertNull(troubleIn(ExoPlaybackException.createForUnexpected(bare)))
        val key = MediaCodec.CryptoException(MediaCodec.CryptoException.ERROR_NO_KEY, "").apply {
            stackTrace = arrayOf(StackTraceElement("android.media.MediaCodec", "queueSecureInputBuffer", null, -1))
        }
        assertNull("a missing key is no fault of it", troubleIn(ExoPlaybackException.createForUnexpected(key)))
    }

    @Test
    fun `every other error is somebody else's`() {
        val source = ExoPlaybackException.createForSource(
            java.io.IOException(),
            PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
        )
        assertNull(troubleIn(source))
        assertNull(troubleIn(PlaybackException("", null, PlaybackException.ERROR_CODE_TIMEOUT)))
        val key = PlaybackException.ERROR_CODE_DRM_SYSTEM_ERROR
        assertNull(troubleIn(error("MediaCodecVideoRenderer", MimeTypes.VIDEO_H264, key)))
        assertNull(troubleIn(error("TextRenderer", MimeTypes.TEXT_SSA, ERROR_CODE_DECODING_FAILED)))
    }

    // Sound

    @Test
    fun `how the sound goes out is read from the track Media3 opened for it`() {
        fun track(encoding: Int, tunneling: Boolean = false) =
            AudioTrackConfig(encoding, 48_000, 12, tunneling, false, 10_000)
        assertEquals(SoundOut.PLAIN, soundOut(track(C.ENCODING_PCM_16BIT)))
        assertEquals(SoundOut.PLAIN, soundOut(track(C.ENCODING_PCM_FLOAT)))
        assertEquals(SoundOut.TUNNELED, soundOut(track(C.ENCODING_PCM_16BIT, tunneling = true)))
        assertEquals(SoundOut.ENCODED, soundOut(track(C.ENCODING_AC3)))
        val both = track(C.ENCODING_E_AC3, tunneling = true)
        assertEquals("it stays as it is, tunneled or not", SoundOut.ENCODED, soundOut(both))
    }

    // Tracks

    private fun group(support: Int, vararg formats: Format) =
        Tracks.Group(
            TrackGroup(*formats),
            /* adaptiveSupported= */ false,
            IntArray(formats.size) { support },
            BooleanArray(formats.size),
        )

    private val picture = format(MimeTypes.VIDEO_H264).setCodecs("avc1.640028").build()
    private val dolbyVision = format(MimeTypes.VIDEO_DOLBY_VISION).setCodecs("dvhe.05.06").build()
    private val dts = format(MimeTypes.AUDIO_DTS).build()
    private val trueHd = format(MimeTypes.AUDIO_TRUEHD).build()
    private val aac = format(MimeTypes.AUDIO_AAC).build()
    private val text = format(MimeTypes.TEXT_SSA).build()

    private fun unplayable(vararg groups: Tracks.Group) = unplayable(Tracks(groups.toList()))

    @Test
    fun `an unplayable track fails when it is the only one of its kind`() {
        val handled = group(C.FORMAT_HANDLED, picture)
        assertEquals(
            Unplayable("video/dolby-vision dvhe.05.06", locked = false),
            unplayable(group(C.FORMAT_UNSUPPORTED_SUBTYPE, dolbyVision), group(C.FORMAT_HANDLED, aac)),
        )
        assertEquals(
            Unplayable("audio/vnd.dts", locked = false),
            unplayable(handled, group(C.FORMAT_UNSUPPORTED_TYPE, dts)),
        )
        assertEquals(
            "all that there are",
            Unplayable("audio/vnd.dts, audio/true-hd", locked = false),
            unplayable(
                handled,
                group(C.FORMAT_UNSUPPORTED_TYPE, dts),
                group(C.FORMAT_UNSUPPORTED_SUBTYPE, trueHd),
            ),
        )
    }

    @Test
    fun `it plays while there is another, or a decoder that calls it too much`() {
        val handled = group(C.FORMAT_HANDLED, picture)
        assertNull(unplayable(handled, group(C.FORMAT_UNSUPPORTED_TYPE, dts), group(C.FORMAT_HANDLED, aac)))
        assertNull(unplayable(group(C.FORMAT_EXCEEDS_CAPABILITIES, picture)))
        assertNull("a picture without sound", unplayable(handled))
        assertNull("sound without a picture", unplayable(group(C.FORMAT_HANDLED, aac)))
        assertNull("subtitles don't count", unplayable(handled, group(C.FORMAT_UNSUPPORTED_TYPE, text)))
        assertNull("nothing is known yet", unplayable())
    }

    @Test
    fun `a stream whose key nobody has is told apart`() {
        val locked = group(C.FORMAT_UNSUPPORTED_DRM, picture)
        assertEquals(Unplayable("video/avc avc1.640028", locked = true), unplayable(locked))
        assertEquals(
            "a key wouldn't help the other",
            Unplayable("video/avc avc1.640028, video/dolby-vision dvhe.05.06", locked = false),
            unplayable(locked, group(C.FORMAT_UNSUPPORTED_SUBTYPE, dolbyVision)),
        )
    }
}
