package dev.akash.skyplayer.extract

import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaFormat
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.mkv.SkyMatroskaExtractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.MediaCodecInfoBuilder
import org.robolectric.shadows.ShadowMediaCodecList

/** Films of UHD discs: Dolby Vision 7, which is a plain HDR10 picture with a second one beside it. */
@RunWith(RobolectricTestRunner::class)
class DolbyVisionTest {
    @Before
    @After
    fun forgetDecoders() {
        ShadowMediaCodecList.reset()
        MediaCodecUtil.clearDecoderInfoCache()
    }

    /** Gives the device a Dolby Vision decoder for this profile. */
    private fun addDecoder(profile: Int) {
        val format = MediaFormat().apply { setString(MediaFormat.KEY_MIME, MimeTypes.VIDEO_DOLBY_VISION) }
        val level = CodecProfileLevel().apply {
            this.profile = profile
            this.level = CodecProfileLevel.DolbyVisionLevelUhd60
        }
        val capabilities = MediaCodecInfoBuilder.CodecCapabilitiesBuilder.newBuilder()
            .setMediaFormat(format).setProfileLevels(arrayOf(level)).setColorFormats(intArrayOf(1)).build()
        ShadowMediaCodecList.addCodec(
            MediaCodecInfoBuilder.newBuilder().setName("c2.box.dolby.decoder").setCapabilities(capabilities).build(),
        )
        MediaCodecUtil.clearDecoderInfoCache()
    }

    /** The picture of a film in this profile, as the player gets it. */
    private fun pictureOf(profile: Int): Format {
        // The head of the configuration, as every file has it: version, profile, level 6, two layers.
        val config = byteArrayOf(1, 0, (profile shl 1).toByte(), 0x37, 0x10) + ByteArray(19)
        val picture = element(
            0xAE,
            element(0xD7, byteArrayOf(1)),
            element(0x83, byteArrayOf(1)),
            element(0x86, "V_MPEGH/ISO/HEVC".toByteArray()),
            element(0x63A2, Util.getBytesFromHexString(HDR10_CONFIG)),
            element(0xE0, element(0xB0, byteArrayOf(0x07, 0x80.toByte())), element(0xBA, byteArrayOf(0x04, 0x38))),
            element(0x41E4, element(0x41E7, "dvcC".toByteArray()), element(0x41ED, config)),
        )
        val file = MatroskaFile(info(), Part("tracks") { element(TRACKS, picture) }, cluster(0))
        val output = FakeExtractorOutput()
        val extractor = SkyMatroskaExtractor(
            SubtitleParser.Factory.UNSUPPORTED,
            SkyMatroskaExtractor.FLAG_DISABLE_SEEK_FOR_CUES,
        )
        extractor.init(output)
        val input = FakeExtractorInput.Builder().setData(file.bytes).build()
        while (output.numberOfTracks == 0 || output.trackOutputs.valueAt(0).lastFormat == null) {
            check(extractor.read(input, PositionHolder()) == Extractor.RESULT_CONTINUE) { "it has no picture" }
        }
        return output.trackOutputs.valueAt(0).lastFormat!!
    }

    @Test
    fun `where no decoder takes profile 7, its HDR10 picture plays`() {
        for (other in listOf(null, CodecProfileLevel.DolbyVisionProfileDvheSt)) {
            other?.let(::addDecoder)
            val picture = pictureOf(profile = 7)
            assertEquals(MimeTypes.VIDEO_H265, picture.sampleMimeType)
            assertEquals("Main 10 of the base layer", "hvc1.2.4.L123.B0", picture.codecs)
            assertEquals("and it is still HDR", C.COLOR_TRANSFER_ST2084, picture.colorInfo?.colorTransfer)
        }
    }

    @Test
    fun `where one takes it, it gets it`() {
        addDecoder(CodecProfileLevel.DolbyVisionProfileDvheDtb)
        val picture = pictureOf(profile = 7)
        assertEquals(MimeTypes.VIDEO_DOLBY_VISION to "dvhe.07.06", picture.sampleMimeType to picture.codecs)
    }

    @Test
    fun `every other profile stays with Media3`() {
        for (profile in listOf(5, 8)) {
            val picture = pictureOf(profile)
            assertEquals(MimeTypes.VIDEO_DOLBY_VISION to "dvhe.0$profile.06", picture.sampleMimeType to picture.codecs)
        }
    }

    private companion object {
        /** The parameter sets of a 1080p picture in HDR10. */
        const val HDR10_CONFIG = "010220000000b000000000007bf000fcfdfafa00000f03a00001001840010c01ffff022000000300b000000300000300" +
            "7b15c090a100010025420101022000000300b0000003000003007ba003c0801107cad8815ee4595602d424402402a200" +
            "0100084401c02cb8d45364"
    }
}
