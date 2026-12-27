package dev.akash.skyplayer.previews

import android.content.Context
import android.media.MediaCodecInfo.CodecCapabilities
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaFormat
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.Size
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.subtitles.FakeAlarms
import java.util.concurrent.Executor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.MediaCodecInfoBuilder.CodecCapabilitiesBuilder

/** What Media3's own maker of pictures is kept from. That it makes any a device test shows. */
@RunWith(RobolectricTestRunner::class)
internal class FrameTakerTest {
    private fun decoders(mimeType: String, profile: Int) = MediaCodecSelector { asked, _, _ ->
        val capabilities = CodecCapabilitiesBuilder.newBuilder()
            .setMediaFormat(MediaFormat().apply { setString(MediaFormat.KEY_MIME, mimeType) })
            .setProfileLevels(arrayOf(CodecProfileLevel().apply { this.profile = profile }))
            .setColorFormats(intArrayOf(CodecCapabilities.COLOR_FormatYUV420Flexible))
            .build()
        val decoder = MediaCodecInfo.newInstance(
            "c2.android.decoder", mimeType, mimeType, capabilities, /* hardwareAccelerated= */ false,
            /* softwareOnly= */ true, /* vendor= */ false, /* forceDisableAdaptive= */ false, /* forceSecure= */ false,
        )
        if (asked == mimeType) listOf(decoder) else emptyList()
    }

    private fun isShown(mimeType: String, codecs: String?, decoders: MediaCodecSelector): Boolean = canDecode(
        ApplicationProvider.getApplicationContext<Context>(),
        Format.Builder().setSampleMimeType(mimeType).setCodecs(codecs).setWidth(1280).setHeight(720).build(),
        decoders,
    )

    @Test
    fun `a decoder is asked for the format, and not for its type alone`() {
        val avc = decoders(MimeTypes.VIDEO_H264, CodecProfileLevel.AVCProfileHigh)
        assertTrue(isShown(MimeTypes.VIDEO_H264, "avc1.640028", avc))
        assertTrue("nobody says more", isShown(MimeTypes.VIDEO_H264, null, avc))
        assertFalse("10 bits", isShown(MimeTypes.VIDEO_H264, "avc1.6E0028", avc))
        assertFalse("another type", isShown(MimeTypes.VIDEO_H265, "hvc1.1.6.L120", avc))
    }

    @Test
    fun `a playlist that says rubbish has no pictures, and ends nothing`() {
        val av1 = decoders(MimeTypes.VIDEO_AV1, CodecProfileLevel.AV1ProfileMain8)
        assertTrue(isShown(MimeTypes.VIDEO_AV1, "av01.0.05M.08", av1))
        assertFalse(isShown(MimeTypes.VIDEO_AV1, "av01.0.5.08", av1))
    }

    @Test
    fun `a request that doesn't end five seconds after its end was asked for blocks the line until it does`() {
        val alarms = FakeAlarms()
        val line = RequestLine(alarms)
        var isOver = false
        line.ends { isOver }
        alarms.pass(4_900)
        isOver = true
        alarms.pass(60_000)
        assertFalse("it was slow", line.isBlocked)
        isOver = false
        line.ends { isOver }
        alarms.pass(4_999)
        assertFalse(line.isBlocked)
        alarms.pass(1)
        assertTrue(line.isBlocked)
        alarms.pass(60_000)
        assertTrue("it hangs", line.isBlocked)
        isOver = true
        assertFalse("Android had frozen the app, and it was only late", line.isBlocked)
    }

    @Test
    fun `a picture keeps its shape to the nearest pixel`() {
        assertEquals(Size(320, 180), atMost(320, 854, 480))
        assertEquals(Size(320, 240), atMost(320, 1440, 1080))
        assertEquals(Size(320, 569), atMost(320, 1080, 1920))
        assertEquals(Size(320, 1), atMost(320, 7680, 2))
        assertEquals(Size(256, 144), atMost(320, 256, 144))
    }

    @Test
    fun `where Android has no thread to give nothing is done, and the app goes on`() {
        val told = mutableListOf<String>()
        Executor { throw OutOfMemoryError("pthread_create failed") }.executeOr({ told += "none" }) { told += "done" }
        Executor(Runnable::run).executeOr({ told += "none" }) { told += "done" }
        assertEquals(listOf("none", "done"), told)
    }
}
