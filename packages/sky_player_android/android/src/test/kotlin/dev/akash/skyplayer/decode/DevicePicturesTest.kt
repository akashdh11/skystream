package dev.akash.skyplayer.decode

import android.content.Context
import android.content.pm.PackageManager
import android.graphics.SurfaceTexture
import android.media.MediaCodecInfo.CodecCapabilities
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaFormat
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.Clock
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererConfiguration
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.drm.DrmSessionEventListener
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.SynchronousMediaCodecAdapter
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeSampleStream
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem
import androidx.media3.test.utils.FakeTimeline
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.net.waitUntil
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.MediaCodecInfoBuilder.CodecCapabilitiesBuilder
import org.robolectric.shadows.ShadowMediaCodec
import java.util.concurrent.ConcurrentHashMap

/** Media3's own renderer, as our factory makes it, with a decoder that notes what it is told. */
@RunWith(RobolectricTestRunner::class)
class DevicePicturesTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    /** Each rate the decoder was told, and "picture" for each that was shown, in order. */
    private val told = mutableListOf<Any>()

    /** What the decoder does when it is told a rate. */
    private var onRate: () -> Unit = {}

    /** What it does when it is given a picture. */
    private var onPicture: () -> Unit = {}

    /** The same, by the picture's place in the film. */
    private var onPictureOf: (Long) -> Unit = {}

    /** What it does when all that is in it is to be thrown away. */
    private var onEmptied: () -> Unit = {}

    /** How many there are, and how many were made. */
    private var open = 0
    private var made = 0

    /** As the app's own, which can't be asked for a null. */
    private val brokeOff: MutableSet<String> = ConcurrentHashMap.newKeySet()

    private val codecs = MediaCodecAdapter.Factory { configuration ->
        told += configuration.mediaFormat.getFloat(MediaFormat.KEY_OPERATING_RATE)
        val codec = SynchronousMediaCodecAdapter.Factory().createAdapter(configuration)
        open++
        made++
        object : MediaCodecAdapter by codec {
            override fun release() {
                open--
                codec.release()
            }

            override fun setParameters(params: Bundle) {
                // In tunnel mode Media3 tells it something else, too.
                if (!params.containsKey(MediaFormat.KEY_OPERATING_RATE)) return codec.setParameters(params)
                told += params.getFloat(MediaFormat.KEY_OPERATING_RATE)
                onRate()
            }

            override fun queueInputBuffer(index: Int, offset: Int, size: Int, timeUs: Long, flags: Int) {
                onPicture()
                onPictureOf(timeUs)
                codec.queueInputBuffer(index, offset, size, timeUs, flags)
            }

            override fun flush() {
                onEmptied()
                codec.flush()
            }

            override fun releaseOutputBuffer(index: Int, renderTimeStampNs: Long) {
                told += "picture"
                codec.releaseOutputBuffer(index, renderTimeStampNs)
            }
        }
    }

    private fun decoder(isHardware: Boolean = true) = MediaCodecInfo.newInstance(
        CHIP,
        MimeTypes.VIDEO_H264,
        MimeTypes.VIDEO_H264,
        CodecCapabilitiesBuilder.newBuilder()
            .setMediaFormat(MediaFormat().apply { setString(MediaFormat.KEY_MIME, MimeTypes.VIDEO_H264) })
            .setProfileLevels(
                arrayOf(
                    CodecProfileLevel().apply {
                        profile = CodecProfileLevel.AVCProfileHigh
                        level = CodecProfileLevel.AVCLevel51
                    },
                ),
            )
            .setColorFormats(intArrayOf(CodecCapabilities.COLOR_FormatYUV420Flexible))
            .build(),
        /* hardwareAccelerated= */ isHardware,
        /* softwareOnly= */ false,
        /* vendor= */ true,
        /* forceDisableAdaptive= */ false,
        /* forceSecure= */ false,
    )

    private val format = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H264).setCodecs("avc1.640028")
        .setWidth(1920).setHeight(1080).setFrameRate(25f).build()

    /** Pictures 40 ms apart, all of them needed by the next. */
    private val film = FakeSampleStream(
        DefaultAllocator(true, 1024),
        null,
        DrmSessionManager.DRM_UNSUPPORTED,
        DrmSessionEventListener.EventDispatcher(),
        format,
        List(50) {
            FakeSampleStreamItem.oneByteSample(it * 40_000L, if (it % 25 == 0) C.BUFFER_FLAG_KEY_FRAME else 0)
        } + FakeSampleStreamItem.END_OF_STREAM_ITEM,
    )

    @After
    fun forgetCodecs() = ShadowMediaCodec.clearCodecs()

    /** An hour of film, of which two seconds are there. */
    private var timeline = filmOf(minutes = 60)

    private fun filmOf(minutes: Long) = FakeTimeline(
        FakeTimeline.TimelineWindowDefinition.Builder()
            .setDurationUs(minutes * 60_000_000)
            .setWindowPositionInFirstPeriodUs(0) // Otherwise there are two minutes before it.
            .build(),
    )

    @Before
    fun beAPhone() = has(PackageManager.FEATURE_TOUCHSCREEN)

    private fun has(feature: String, isSo: Boolean = true) =
        shadowOf(context.packageManager).setSystemFeature(feature, isSo)

    private fun factory(decoder: MediaCodecInfo = decoder()) = object : SkyRenderersFactory(
        context,
        planFor(DecoderModeMessage.HW_PLUS_SW),
        FakeFfmpeg,
        { _, _, _ -> listOf(decoder) },
        brokeOff = brokeOff,
    ) {
        override fun getCodecAdapterFactory() = codecs
    }

    private fun SkyRenderersFactory.renderer(): Renderer = createRenderers(
        Handler(Looper.getMainLooper()),
        object : VideoRendererEventListener {},
        object : AudioRendererEventListener {},
        {},
        {},
    ).first()

    /** Starts at [startMs], as a film that goes on where it was left. */
    private fun Renderer.start(startMs: Long, speed: Float = 1f, tunneling: Boolean = false) {
        film.seekToUs(0, /* allowTimeBeyondBuffer= */ false)
        film.writeData(0)
        init(0, PlayerId.UNSET, Clock.DEFAULT)
        setTimeline(timeline)
        setPlaybackSpeed(speed, speed)
        handleMessage(Renderer.MSG_SET_VIDEO_OUTPUT, Surface(SurfaceTexture(0)))
        if (tunneling) handleMessage(Renderer.MSG_SET_AUDIO_SESSION_ID, 1)
        enable(
            RendererConfiguration(tunneling),
            arrayOf(format),
            film,
            startMs * 1_000,
            /* joining= */ false,
            /* mayRenderStartOfStream= */ true,
            startMs * 1_000,
            /* offsetUs= */ 0,
            MediaPeriodId(timeline.getUidOfPeriod(0)),
        )
        work(startMs)
    }

    private fun Renderer.jump(toMs: Long) {
        film.seekToUs(toMs * 1_000, /* allowTimeBeyondBuffer= */ false)
        resetPosition(toMs * 1_000, /* sampleStreamIsResetToKeyFrame= */ true)
        work(toMs)
    }

    private fun Renderer.work(atMs: Long) = repeat(60) {
        render(atMs * 1_000, 0)
        shadowOf(Looper.getMainLooper()).idle()
    }

    /** As Android's decoders do it. */
    private fun breakOff(): Nothing = throw IllegalStateException().apply {
        stackTrace = arrayOf(StackTraceElement("android.media.MediaCodec", "native_queueInputBuffer", null, -1))
    }

    private fun Renderer.fails(what: Renderer.() -> Unit): ExoPlaybackException =
        assertThrows(ExoPlaybackException::class.java) { what() }

    @Test
    fun `the decoder hurries on the way to a place, and then has the film's pace again`() {
        val renderer = factory().renderer()
        renderer.start(200)
        assertEquals(listOf(25f, 240f, "picture", 25f), told)
        told.clear()
        renderer.jump(1_400)
        assertEquals(listOf(240f, "picture", 25f), told)
    }

    /** The sound may go on for minutes. */
    @Test
    fun `nor does it hurry on behind the last picture`() {
        val renderer = factory().renderer()
        renderer.start(200)
        told.clear()
        film.seekToUs(1_000_000, /* allowTimeBeyondBuffer= */ false)
        renderer.resetPosition(3_000_000, /* sampleStreamIsResetToKeyFrame= */ true)
        renderer.setCurrentStreamFinal() // As the player does. Without it nobody tells the decoder of the end.
        // This decoder doesn't say that it is through. Media3 takes it for so when nothing has come for 100 ms.
        waitUntil("it is through: $told") {
            renderer.work(3_000)
            renderer.isEnded
        }
        assertEquals(listOf(240f, 25f), told.filterIsInstance<Float>())
    }

    @Test
    fun `it doesn't at another speed, nor in software, nor in tunnel mode`() {
        factory().renderer().start(200, speed = 2f)
        assertEquals(listOf(50f, "picture"), told)
        told.clear()
        factory(decoder(isHardware = false)).renderer().start(200)
        assertEquals(listOf(25f, "picture"), told)
        told.clear()
        factory().renderer().start(200, tunneling = true)
        assertEquals(listOf(25f), told.filterIsInstance<Float>())
    }

    @Test
    fun `it doesn't on a TV, nor on a box that only lacks the touch screen`() {
        has(PackageManager.FEATURE_LEANBACK)
        factory().renderer().start(200)
        assertEquals(listOf(25f, "picture"), told)
        told.clear()
        has(PackageManager.FEATURE_LEANBACK, false)
        has(PackageManager.FEATURE_TOUCHSCREEN, false)
        factory().renderer().start(200)
        assertEquals(listOf(25f, "picture"), told)
    }

    @Test
    fun `a decoder that refuses isn't asked again, and the film goes on`() {
        for (refusal in listOf(IllegalStateException(), IllegalArgumentException())) {
            onRate = { throw refusal }
            val renderer = factory().renderer()
            renderer.start(200)
            renderer.jump(1_400)
            assertEquals("$refusal", listOf(25f, 240f, "picture", "picture"), told)
            told.clear()
            brokeOff.clear()
        }
    }

    @Test
    fun `a key frame nearer to the place is where the decoder goes on, without the pictures before it`() {
        val given = mutableListOf<Long>()
        onPictureOf = { given += it / 40_000 }
        val renderer = factory().renderer()
        renderer.start(1_600)
        assertEquals("the way there", (25L..40L).toList(), given.filter { it in 25..40 })
        assertEquals("what was with it already, and no more", 0L, given.first())
        assertEquals(given.toString(), true, given.count { it < 25 } < 20)
        assertEquals("the place's own picture comes", 1, told.count { it == "picture" })
        val skipped = given.size
        given.clear()
        renderer.jump(1_400)
        assertEquals("$skipped before", true, given.size < 25 && 35L in given)
    }

    @Test
    fun `a picture that rests has no decoder, and the next one hurries to where the sound is`() {
        val rest = PictureRest()
        val renderer = WatchedPicture(factory().renderer(), rest)
        renderer.start(200)
        renderer.start()
        assertEquals(1, open)
        rest.handleMessage(PictureRest.ON, null)
        // Media3 shows nothing at the place where it looks first.
        for (atMs in 400..1_200 step 200) renderer.work(atMs.toLong())
        assertEquals("it is let go of", 0, open)
        assertEquals(true, renderer.isReady)
        renderer.handleMessage(Renderer.MSG_SET_VIDEO_OUTPUT, null)
        renderer.work(1_400)
        renderer.handleMessage(Renderer.MSG_SET_VIDEO_OUTPUT, Surface(SurfaceTexture(0)))
        renderer.work(1_400)
        assertEquals("a surface alone brings none", 1, made)
        told.clear()
        val given = mutableListOf<Long>()
        onPictureOf = { given += it / 40_000 }
        rest.handleMessage(PictureRest.OFF, null)
        renderer.work(1_400)
        assertEquals(listOf(25f, 240f, "picture", 25f), told)
        assertEquals("from the key frame before", 25L, given.first())
        assertEquals(1, open)
    }

    @Test
    fun `in a film's last minutes every picture is decoded`() {
        timeline = filmOf(minutes = 1)
        val given = mutableListOf<Long>()
        onPictureOf = { given += it / 40_000 }
        factory().renderer().start(1_600)
        assertEquals((0L..40L).toList(), given.take(41))
    }

    @Test
    fun `a decoder that fails while it is emptied has failed as a decoder`() {
        onEmptied = { breakOff() }
        val factory = factory()
        val failed = factory.renderer().fails { start(1_600) }
        assertEquals(PlaybackException.ERROR_CODE_DECODING_FAILED, failed.errorCode)
    }

    @Test
    fun `one that breaks off in a hurry is made again without it, and FFmpeg waits`() {
        // Since Android 12 a refusal comes with the next picture.
        onRate = { onPicture = { breakOff() } }
        val factory = factory()
        val failed = factory.renderer().fails { start(200) }
        onRate = {}
        onPicture = {}
        told.clear()
        assertEquals(Retry(factory.plan), factory.after(failed, playedMs = 0))
        factory().renderer().start(200)
        assertEquals(listOf(25f, "picture"), told)
        assertEquals("the next time it is the film", Place.BEFORE, factory.after(failed, playedMs = 0)!!.plan.picture)
    }

    @Test
    fun `one that breaks off while it plays leads to FFmpeg, as ever`() {
        val factory = factory()
        factory.renderer().start(200)
        assertEquals("the first picture is there", listOf(25f, 240f, "picture", 25f), told)
        val failed = ExoPlaybackException.createForRenderer(
            IllegalStateException(), "MediaCodecVideoRenderer", 0, format, C.FORMAT_HANDLED, null, false,
            PlaybackException.ERROR_CODE_DECODING_FAILED,
        )
        assertEquals(Place.BEFORE, factory.after(failed, playedMs = 0)!!.plan.picture)
        assertEquals(emptySet<String>(), brokeOff)
    }

    private companion object {
        const val CHIP = "c2.chip.avc.decoder"
    }
}
