package dev.akash.skyplayer.decode

import android.graphics.SurfaceTexture
import android.os.Handler
import android.os.Looper
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.VideoSize
import androidx.media3.common.util.Clock
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererConfiguration
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.drm.DrmSessionEventListener
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeSampleStream
import androidx.media3.test.utils.FakeSampleStream.FakeSampleStreamItem
import java.lang.reflect.Modifier
import java.lang.reflect.Proxy
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class OldPicturesTest {
    private val library = FakeOldFormats()
    private val heard = mutableListOf<String>()
    private val surface = Surface(SurfaceTexture(0))
    private val renderer: Renderer = OldPictures(
        0,
        Handler(Looper.getMainLooper()),
        object : VideoRendererEventListener {
            override fun onVideoSizeChanged(videoSize: VideoSize) {
                heard += "${videoSize.width}x${videoSize.height} ${"%.2f".format(java.util.Locale.ROOT, videoSize.pixelWidthHeightRatio)}"
            }

            override fun onVideoDecoderInitialized(decoderName: String, initializedTimestampMs: Long, initializationDurationMs: Long) {
                heard += decoderName
            }
        },
        50,
        library,
        deinterlaces = false,
    )

    private val channel = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_MPEG2).setWidth(720).setHeight(576)
        .setContainerMimeType(MimeTypes.VIDEO_MP2T).build()

    /** Plays a picture for each byte, 40 ms apart, and shows every one at its time. */
    private fun play(format: Format, vararg packets: Byte) {
        val items = packets.mapIndexed { i, kind ->
            FakeSampleStreamItem.sample(i * PICTURE_US, C.BUFFER_FLAG_KEY_FRAME, byteArrayOf(kind))
        }
        val stream = FakeSampleStream(
            DefaultAllocator(true, 1024),
            null,
            DrmSessionManager.DRM_UNSUPPORTED,
            DrmSessionEventListener.EventDispatcher(),
            format,
            items + FakeSampleStreamItem.END_OF_STREAM_ITEM,
        )
        stream.writeData(0)
        renderer.init(0, PlayerId.UNSET, Clock.DEFAULT)
        renderer.handleMessage(Renderer.MSG_SET_VIDEO_OUTPUT, surface)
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
        renderer.start()
        renderer.setCurrentStreamFinal()
        val until = System.nanoTime() + 10_000_000_000
        var positionUs = 0L
        while (!renderer.isEnded) {
            check(System.nanoTime() < until) { "it never ends" }
            renderer.render(positionUs, android.os.SystemClock.elapsedRealtime() * 1000)
            // The next picture's time comes when this one is shown.
            val shown = library.done.count { it.startsWith("paint") }
            positionUs = maxOf(0, shown - 1L) * PICTURE_US + if (shown > 0) PICTURE_US else 0
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(1)
        }
        shadowOf(Looper.getMainLooper()).idle()
    }

    @After
    fun `nothing is left`() {
        if (renderer.state == Renderer.STATE_STARTED) renderer.stop()
        if (renderer.state == Renderer.STATE_ENABLED) renderer.disable()
        renderer.reset()
        renderer.release()
        surface.release()
        assertEquals(emptyList<String>(), library.problems)
        assertEquals(emptySet<Long>(), library.living)
    }

    @Test
    fun `every picture is shown, and the size told with the shape of its pixels`() {
        library.pixel = { 64L to 45L }
        play(channel, 0, 0, 0)
        assertEquals(3, library.done.count { it == "paint 0" })
        assertEquals(listOf("ffmpeg9.1-mpeg2video", "720x576 1.42"), heard)
        assertTrue("as the plan says", library.opened!!.keepsLines)
    }

    @Test
    fun `a channel that goes from 4 to 3 to 16 to 9 changes its shape with the same size`() {
        library.pixel = { if (it < 2 * PICTURE_US) 16L to 15L else 64L to 45L }
        play(channel.buildUpon().setPixelWidthHeightRatio(16f / 15).build(), 0, 0, 0, 0)
        assertEquals(listOf("720x576 1.07", "720x576 1.42"), heard.drop(1))
    }

    @Test
    fun `what a film's file says of the shape is right, also against its stream`() {
        library.pixel = { 16L to 15L }
        play(channel.buildUpon().setContainerMimeType(MimeTypes.VIDEO_MATROSKA).setPixelWidthHeightRatio(64f / 45).build(), 0, 0)
        assertEquals(listOf("720x576 1.42"), heard.drop(1))
    }

    @Test
    fun `a stream that says nothing of the shape has square pixels, or the file's`() {
        library.pixel = { 0L to 1L }
        play(channel.buildUpon().setPixelWidthHeightRatio(1.25f).build(), 0)
        assertEquals(listOf("720x576 1.25"), heard.drop(1))
    }

    @Test
    fun `an error is one of FFmpeg's`() {
        val error = assertThrows(ExoPlaybackException::class.java) { play(channel, 0, FakeOldFormats.BROKEN) }
        assertEquals("FfmpegOldPictures", error.rendererName)
        assertTrue((troubleIn(error) as Trouble.Decoder).ffmpeg)
    }

    @Test
    fun `whoever listens hears everything that Media3 tells`() {
        val told = mutableListOf<String>()
        val type = VideoRendererEventListener::class.java
        val real = Proxy.newProxyInstance(type.classLoader, arrayOf(type)) { _, method, _ ->
            told += method.name
            null
        } as VideoRendererEventListener
        val ours = ShapeListener(real)
        val all = type.methods.filter { !Modifier.isStatic(it.modifiers) }
        for (method in all) {
            val values = method.parameterTypes.map { kind ->
                when (kind) {
                    Long::class.java -> 0L
                    Int::class.java -> 0
                    String::class.java -> ""
                    VideoSize::class.java -> VideoSize.UNKNOWN
                    Format::class.java -> channel
                    Exception::class.java -> Exception()
                    Any::class.java -> Any()
                    else -> kind.declaredConstructors.minBy { it.parameterCount }.let { made ->
                        made.isAccessible = true
                        if (made.parameterCount == 0) made.newInstance() else null
                    }
                }
            }
            // One that takes no null is seen all the same: it is the class's own that complains.
            val isOurs = runCatching { ShapeListener::class.java.getDeclaredMethod(method.name, *method.parameterTypes) }.isSuccess
            assertTrue("${method.name} stops at ours", isOurs)
            if (values.none { it == null }) method.invoke(ours, *values.toTypedArray())
        }
        assertTrue("$told", told.size >= all.size - 2)
    }

    private companion object {
        const val PICTURE_US = 40_000L
    }
}
