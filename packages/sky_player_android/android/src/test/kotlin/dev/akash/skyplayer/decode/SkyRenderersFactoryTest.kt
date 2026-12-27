package dev.akash.skyplayer.decode

import android.content.Context
import android.graphics.SurfaceTexture
import android.media.MediaCodecInfo.CodecCapabilities
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaFormat
import android.os.Handler
import android.os.Looper
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.DrmInitData
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.Clock
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.RendererConfiguration
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.drm.DrmSessionEventListener
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeSampleStream
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage.AUTO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_ONLY
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PLUS_SW
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_HW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_SW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.SW_PLUS_HW
import dev.akash.skyplayer.pigeon.PassthroughModeMessage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.MediaCodecInfoBuilder.CodecCapabilitiesBuilder
import org.robolectric.shadows.ShadowMediaCodec

@RunWith(RobolectricTestRunner::class)
class SkyRenderersFactoryTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    /** What the renderers told, as the player hears it. */
    private val heard = mutableListOf<String>()

    private fun SkyRenderersFactory.renderers(): List<Renderer> = createRenderers(
        Handler(Looper.getMainLooper()),
        object : VideoRendererEventListener {
            override fun onVideoDecoderInitialized(name: String, atMs: Long, tookMs: Long) {
                heard += name
            }
        },
        object : AudioRendererEventListener {},
        {},
        {},
    ).toList()

    private fun names(mode: DecoderModeMessage, isTv: Boolean = false) =
        SkyRenderersFactory(context, planFor(mode, isTv)).renderers()
            .filter { it.trackType == C.TRACK_TYPE_VIDEO || it.trackType == C.TRACK_TYPE_AUDIO }
            .joinToString(" ") { it.name.removeSuffix("Renderer") }

    @After
    fun forgetCodecs() = ShadowMediaCodec.clearCodecs()

    // Order

    @Test
    fun `the renderers stand in the order of the mode`() {
        val both = "MediaCodecVideo FfmpegVideo FfmpegOldPictures MediaCodecAudio FfmpegAudio FfmpegOldSounds"
        assertEquals(both, names(AUTO))
        assertEquals("MediaCodecVideo FfmpegOldPictures MediaCodecAudio FfmpegAudio FfmpegOldSounds", names(AUTO, isTv = true))
        for (isTv in listOf(false, true)) {
            assertEquals(both, names(HW_PLUS_SW, isTv))
            assertEquals(
                "FfmpegOldPictures FfmpegVideo MediaCodecVideo FfmpegAudio MediaCodecAudio FfmpegOldSounds",
                names(SW_PLUS_HW, isTv),
            )
            assertEquals("MediaCodecVideo MediaCodecAudio", names(HW_ONLY, isTv))
            assertEquals(
                "MediaCodecVideo FfmpegOldPictures FfmpegAudio MediaCodecAudio FfmpegOldSounds",
                names(HW_PREFER_SW_AUDIO, isTv),
            )
            assertEquals(
                "MediaCodecVideo FfmpegOldPictures MediaCodecAudio FfmpegAudio FfmpegOldSounds",
                names(HW_PREFER_HW_AUDIO, isTv),
            )
        }
    }

    @Test
    fun `subtitles stay with Media3's own renderer`() {
        for (mode in DecoderModeMessage.entries) {
            val text = SkyRenderersFactory(context, planFor(mode)).renderers()
                .filter { it.trackType == C.TRACK_TYPE_TEXT }
            assertEquals(listOf("TextRenderer"), text.map { it.name })
        }
    }

    @Test
    fun `without its libraries FFmpeg takes nothing, and nothing breaks`() {
        val picture = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H264).build()
        val old = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_MPEG2).build()
        val sound = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AC3).build()
        val oldSound = Format.Builder().build().withOldSound(OldSoundHeader.of(OldSoundTest.IMA)!!)
        val ffmpeg = SkyRenderersFactory(context, planFor(SW_PLUS_HW)).renderers()
            .filter { it.name.startsWith("Ffmpeg") }
        assertEquals(4, ffmpeg.size)
        for (renderer in ffmpeg) {
            for (format in listOf(picture, old, sound, oldSound)) {
                val answer = RendererCapabilities.getFormatSupport(renderer.capabilities.supportsFormat(format))
                assertTrue("$answer", answer == C.FORMAT_UNSUPPORTED_TYPE || answer == C.FORMAT_UNSUPPORTED_SUBTYPE)
            }
        }
        assertFalse(NextLib.knows(MimeTypes.AUDIO_AC3))
    }

    // The wrapper around FFmpeg's picture renderer

    private fun ffmpegPicture(plan: DecoderPlan) = SkyRenderersFactory(context, plan, FakeFfmpeg).renderers()
        .single { it.name == "FfmpegVideoRenderer" }

    private fun size(width: Int, height: Int) = Format.Builder()
        .setSampleMimeType(MimeTypes.VIDEO_H264).setWidth(width).setHeight(height).build()

    @Test
    fun `only how well it is supported changes in FFmpeg's answer`() {
        val capabilities = ffmpegPicture(planFor()).capabilities
        assertEquals(C.TRACK_TYPE_VIDEO, capabilities.trackType)
        assertEquals("FfmpegVideoRenderer", capabilities.name)
        val support = mapOf(
            size(1920, 1080) to C.FORMAT_HANDLED,
            size(3840, 2160) to C.FORMAT_EXCEEDS_CAPABILITIES,
        )
        for ((format, expected) in support) {
            val answer = capabilities.supportsFormat(format)
            assertEquals(expected, RendererCapabilities.getFormatSupport(answer))
            val sizes = RendererCapabilities.getAdaptiveSupport(answer)
            assertEquals(RendererCapabilities.ADAPTIVE_NOT_SEAMLESS, sizes)
        }
    }

    @Test
    fun `what FFmpeg can't do stays what it says`() {
        val capabilities = ffmpegPicture(planFor()).capabilities
        fun support(format: Format) =
            RendererCapabilities.getFormatSupport(capabilities.supportsFormat(format))
        // In 4K, too: there a picture that it could decode is too much, but not one it can't.
        for (picture in listOf(size(1280, 720), size(3840, 2160))) {
            val encrypted = picture.buildUpon().setCryptoType(C.CRYPTO_TYPE_FRAMEWORK).build()
            assertEquals(C.FORMAT_UNSUPPORTED_DRM, support(encrypted))
            val unknown = picture.buildUpon().setSampleMimeType("video/unheard-of").build()
            assertEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, support(unknown))
        }
        val sound = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AC3).build()
        assertEquals(C.FORMAT_UNSUPPORTED_TYPE, support(sound))
    }

    @Test
    fun `Media3 finds the same capabilities each time, and is told when they change`() {
        // It asks once, sets its listener on them, and compares them later.
        val renderer = ffmpegPicture(planFor())
        assertSame(renderer.capabilities, renderer.capabilities)
        var told: Renderer? = null
        renderer.capabilities.setListener { told = it }
        FakeFfmpeg.lastPicture!!.changeCapabilities()
        assertEquals("FfmpegVideoRenderer", told!!.name)
        told = null
        renderer.capabilities.clearListener()
        FakeFfmpeg.lastPicture!!.changeCapabilities()
        assertNull(told)
    }

    // The device's decoders

    /** A decoder as a device would list it, for one codec with its profile and level. */
    private fun decoder(
        name: String,
        mimeType: String,
        profile: Int,
        level: Int,
        hardware: Boolean = true,
    ) = MediaCodecInfo.newInstance(
        name,
        mimeType,
        mimeType,
        CodecCapabilitiesBuilder.newBuilder()
            .setMediaFormat(MediaFormat().apply { setString(MediaFormat.KEY_MIME, mimeType) })
            .setProfileLevels(
                arrayOf(
                    CodecProfileLevel().apply {
                        this.profile = profile
                        this.level = level
                    },
                ),
            )
            .setColorFormats(intArrayOf(CodecCapabilities.COLOR_FormatYUV420Flexible))
            .build(),
        /* hardwareAccelerated= */ hardware,
        /* softwareOnly= */ !hardware,
        /* vendor= */ hardware,
        /* forceDisableAdaptive= */ false,
        /* forceSecure= */ false,
    )

    /** Decoders by the type they are asked for, the way Media3's own list answers. */
    private class Decoders(vararg decoders: MediaCodecInfo) : MediaCodecSelector {
        private val all = decoders.toList()

        override fun getDecoderInfos(mimeType: String, secure: Boolean, tunneling: Boolean) =
            all.filter { it.mimeType == mimeType }
    }

    private fun devicePicture(vararg decoders: MediaCodecInfo) =
        SkyRenderersFactory(context, planFor(), FakeFfmpeg, Decoders(*decoders)).renderers()
            .single { it.name == "MediaCodecVideoRenderer" }.capabilities

    private fun RendererCapabilities.says(format: Format) =
        RendererCapabilities.getFormatSupport(supportsFormat(format))

    @Test
    fun `a cheap box calls 1080p60 too much, and so it does High 10`() {
        // The made-up answers in WhoDecodesTest, from Media3's own renderer. This decoder declares
        // High profile, level 4.0, which is 1080p at 30 pictures a second.
        val box = devicePicture(
            decoder(
                "OMX.box.avc",
                MimeTypes.VIDEO_H264,
                CodecProfileLevel.AVCProfileHigh,
                CodecProfileLevel.AVCLevel4,
            ),
        )
        val film = size(1920, 1080).buildUpon().setCodecs("avc1.640028").build()
        assertEquals(C.FORMAT_HANDLED, box.says(film.buildUpon().setFrameRate(24f).build()))
        assertEquals("no rate", C.FORMAT_HANDLED, box.says(film))
        assertEquals(C.FORMAT_EXCEEDS_CAPABILITIES, box.says(film.buildUpon().setFrameRate(60f).build()))
        val high10 = film.buildUpon().setCodecs("avc1.6e0028").setFrameRate(24f).build()
        assertEquals(C.FORMAT_EXCEEDS_CAPABILITIES, box.says(high10))
        val av1 = film.buildUpon().setSampleMimeType(MimeTypes.VIDEO_AV1).build()
        assertEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, box.says(av1))
    }

    @Test
    fun `of Dolby Vision an HEVC decoder can show profile 8 only`() {
        val hevc = devicePicture(
            decoder(
                "OMX.box.hevc",
                MimeTypes.VIDEO_H265,
                CodecProfileLevel.HEVCProfileMain10,
                CodecProfileLevel.HEVCMainTierLevel51,
            ),
        )
        fun dolbyVision(codecs: String) = size(1920, 1080).buildUpon()
            .setSampleMimeType(MimeTypes.VIDEO_DOLBY_VISION).setCodecs(codecs).setFrameRate(24f).build()
        assertEquals(C.FORMAT_HANDLED, hevc.says(dolbyVision("dvhe.08.06")))
        assertEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, hevc.says(dolbyVision("dvhe.05.06")))
        assertEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, hevc.says(dolbyVision("dvhe.07.06")))
    }

    @Test
    fun `where the first decoder can't be opened, the device's next one is`() {
        val profile = CodecProfileLevel.AVCProfileHigh
        val level = CodecProfileLevel.AVCLevel4
        val first = decoder("OMX.first.avc", MimeTypes.VIDEO_H264, profile, level)
        val second = decoder("OMX.second.avc", MimeTypes.VIDEO_H264, profile, level)
        ShadowMediaCodec.addDecoder(first.name, codec { throw IllegalArgumentException("taken") })
        ShadowMediaCodec.addDecoder(second.name, codec {})
        val renderer = SkyRenderersFactory(context, planFor(HW_ONLY), FakeFfmpeg, Decoders(first, second))
            .renderers().first()
        val format = size(640, 360).buildUpon().setCodecs("avc1.64001f").build()
        val stream = FakeSampleStream(
            DefaultAllocator(true, 1024),
            null,
            DrmSessionManager.DRM_UNSUPPORTED,
            DrmSessionEventListener.EventDispatcher(),
            format,
            listOf(
                FakeSampleStreamItem.oneByteSample(0, C.BUFFER_FLAG_KEY_FRAME),
                FakeSampleStreamItem.END_OF_STREAM_ITEM,
            ),
        )
        stream.writeData(0)
        renderer.init(0, PlayerId.UNSET, Clock.DEFAULT)
        renderer.handleMessage(Renderer.MSG_SET_VIDEO_OUTPUT, Surface(SurfaceTexture(0)))
        renderer.enable(
            RendererConfiguration.DEFAULT,
            arrayOf(format),
            stream,
            /* positionUs= */ 0,
            /* joining= */ false,
            /* mayRenderStartOfStream= */ true,
            /* startPositionUs= */ 0,
            /* offsetUs= */ 0,
            MediaPeriodId(Any()),
        )
        renderer.render(0, 0)
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("OMX.second.avc"), heard)
    }

    private fun codec(onConfigured: () -> Unit) = ShadowMediaCodec.CodecConfig(
        1024,
        1024,
        object : ShadowMediaCodec.CodecConfig.Codec {
            override fun process(input: java.nio.ByteBuffer, output: java.nio.ByteBuffer) {
                output.put(input)
            }

            override fun onConfigured(
                format: MediaFormat?,
                surface: Surface?,
                crypto: android.media.MediaCrypto?,
                flags: Int,
            ) = onConfigured()
        },
    )

    @Test
    fun `the device is asked for decoders that can take a key, and for those that tunnel`() {
        val asked = mutableSetOf<Pair<Boolean, Boolean>>()
        val avc = decoder(
            "c2.box.avc.decoder",
            MimeTypes.VIDEO_H264,
            CodecProfileLevel.AVCProfileHigh,
            CodecProfileLevel.AVCLevel4,
        )
        val factory = SkyRenderersFactory(
            context,
            planFor(),
            FakeFfmpeg,
            { _, secure, tunneling ->
                asked += secure to tunneling
                listOf(avc)
            },
        )
        val renderer = factory.renderers().first().capabilities
        renderer.supportsFormat(size(1280, 720))
        assertEquals("a stream without a key", setOf(false to false, false to true), asked)
        val key = DrmInitData(DrmInitData.SchemeData(C.WIDEVINE_UUID, MimeTypes.VIDEO_MP4, ByteArray(1)))
        renderer.supportsFormat(size(1280, 720).buildUpon().setDrmInitData(key).build())
        assertTrue("$asked", (true to false) in asked)
    }

    @Test
    fun `FFmpeg's sound goes the same way out as the device's`() {
        val made = mutableListOf<AudioSink>()
        val factory = object : SkyRenderersFactory(context, planFor(), FakeFfmpeg) {
            override fun buildAudioSink(
                context: Context,
                enableFloatOutput: Boolean,
                enableAudioOutputPlaybackParams: Boolean,
            ) =
                super.buildAudioSink(context, enableFloatOutput, enableAudioOutputPlaybackParams).also { made += it }
        }
        factory.renderers()
        assertSame("so volume and compressor reach it too", made.single(), FakeFfmpeg.lastSink)
    }

    // Names

    @Test
    fun `a decoder is hardware when the device says so`() {
        val profile = CodecProfileLevel.AVCProfileHigh
        val level = CodecProfileLevel.AVCLevel4
        val factory = SkyRenderersFactory(
            context,
            planFor(),
            FakeFfmpeg,
            Decoders(
                decoder("c2.box.avc.decoder", MimeTypes.VIDEO_H264, profile, level),
                decoder("c2.android.avc.decoder", MimeTypes.VIDEO_H264, profile, level, hardware = false),
            ),
        )
        assertFalse("nobody has asked for it yet", factory.isHardware("c2.box.avc.decoder"))
        factory.renderers().first().capabilities.supportsFormat(size(1280, 720))
        assertTrue(factory.isHardware("c2.box.avc.decoder"))
        assertFalse(factory.isHardware("c2.android.avc.decoder"))
        assertFalse(factory.isHardware("ffmpeg8.0-h264"))
    }

    // Old formats

    private val xvid = size(640, 352).buildUpon().setSampleMimeType(MimeTypes.VIDEO_MP4V)
        .setContainerMimeType(MimeTypes.VIDEO_AVI).setCodecs("XVID").build()

    private fun mpeg4Device(old: OldFormatsLibrary, plan: DecoderPlan = planFor()) = SkyRenderersFactory(
        context,
        plan,
        FakeFfmpeg,
        Decoders(
            decoder(
                "OMX.box.mpeg4",
                MimeTypes.VIDEO_MP4V,
                CodecProfileLevel.MPEG4ProfileSimple,
                CodecProfileLevel.MPEG4Level5,
            ),
        ),
        old,
    ).renderers().single { it.name == "MediaCodecVideoRenderer" }.capabilities

    @Test
    fun `a device isn't asked for MPEG-4 that it may show as rubbish, unless nobody else is there`() {
        assertEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, mpeg4Device(FakeOldFormats()).says(xvid))
        assertEquals("on a TV too", C.FORMAT_UNSUPPORTED_SUBTYPE, mpeg4Device(FakeOldFormats(), planFor(isTv = true)).says(xvid))
        assertEquals(C.FORMAT_HANDLED, mpeg4Device(FakeOldFormats(isThere = false)).says(xvid))
        assertEquals("the viewer wants it", C.FORMAT_HANDLED, mpeg4Device(FakeOldFormats(), planFor(HW_ONLY)).says(xvid))
    }

    /** The library would refuse it, and nobody asks a device after that. */
    @Test
    fun `but it is asked for one that is too wide for ours`() {
        for ((width, height) in listOf(2048 to 858, 858 to 2048)) {
            val wide = xvid.buildUpon().setWidth(width).setHeight(height).build()
            val byItself = mpeg4Device(FakeOldFormats(isThere = false)).says(wide)
            assertNotEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, byItself)
            assertEquals("$width x $height", byItself, mpeg4Device(FakeOldFormats()).says(wide))
        }
        val widest = xvid.buildUpon().setWidth(1920).setHeight(1088).build()
        assertEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, mpeg4Device(FakeOldFormats()).says(widest))
    }

    // What comes next

    private fun error(renderer: String, format: Format, code: Int) = ExoPlaybackException.createForRenderer(
        IllegalStateException(), renderer, 0, format, C.FORMAT_HANDLED, null, false, code,
    )

    @Test
    fun `an error leads to the next plan, with the FFmpeg that is there`() {
        val sound = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AC3).build()
        val failed = error("MediaCodecAudioRenderer", sound, PlaybackException.ERROR_CODE_DECODING_FAILED)
        val next = SkyRenderersFactory(context, planFor(), FakeFfmpeg).after(failed, 0)!!
        assertEquals(Place.BEFORE, next.plan.sound)
        val without = SkyRenderersFactory(context, planFor()).after(failed, 0)!!
        assertEquals("one that can't be loaded", Place.BEHIND to 500L, without.plan.sound to without.delayMs)
        val dvd = size(720, 576).buildUpon().setSampleMimeType(MimeTypes.VIDEO_MPEG2).build()
        val old = error("MediaCodecVideoRenderer", dvd, PlaybackException.ERROR_CODE_DECODING_FAILED)
        fun afterOld(isThere: Boolean) = SkyRenderersFactory(
            context,
            planFor(isTv = true),
            MissingFfmpeg,
            oldFormats = FakeOldFormats(isThere),
        ).after(old, 0)
        assertEquals("ours needs no other", Place.BEFORE, afterOld(isThere = true)!!.plan.old)
        assertEquals("the device's once more", Place.BEHIND, afterOld(isThere = false)!!.plan.old)
        val network = PlaybackException("", null, PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS)
        assertNull(SkyRenderersFactory(context, planFor(), FakeFfmpeg).after(network, 0))
    }

    @Test
    fun `what comes next knows of tunneling that was switched on while it played`() {
        val noWayOut = error(
            "MediaCodecAudioRenderer",
            Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AAC).build(),
            PlaybackException.ERROR_CODE_AUDIO_TRACK_INIT_FAILED,
        )
        val factory =
            SkyRenderersFactory(context, planFor(passthrough = PassthroughModeMessage.OFF), FakeFfmpeg)
        assertTrue(factory.tunneling(true))
        assertTrue(factory.plan.tunneling)
        assertFalse(factory.after(noWayOut, 0)!!.plan.tunneling)
        val given = SkyRenderersFactory(context, factory.after(noWayOut, 0)!!.plan, FakeFfmpeg)
        assertFalse("not again in this open", given.tunneling(true))
    }

    @Test
    fun `FFmpeg gives up a picture whose colours turn out to be HDR`() {
        val hdr = size(1920, 1080).buildUpon()
            .setColorInfo(ColorInfo.Builder().setColorTransfer(C.COLOR_TRANSFER_ST2084).build()).build()
        val factory = SkyRenderersFactory(context, planFor(), FakeFfmpeg)
        assertEquals(Place.NONE, factory.afterFormat("ffmpeg8.0-hevc", hdr)!!.plan.picture)
        assertNull(factory.afterFormat("ffmpeg8.0-hevc", size(1920, 1080)))
        assertNull("too big is no reason to stop", factory.afterFormat("ffmpeg8.0-hevc", size(3840, 2160)))
        assertNull("the device knows HDR", factory.afterFormat("c2.box.hevc.decoder", hdr))
        val chosen = SkyRenderersFactory(context, planFor(SW_PLUS_HW), FakeFfmpeg)
        assertNull("the viewer chose it", chosen.afterFormat("ffmpeg8.0-hevc", hdr))
    }
}
