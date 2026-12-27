package dev.akash.skyplayer.decode

import android.media.MediaCodecInfo
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaFormat
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.MediaCodecInfoBuilder
import org.robolectric.shadows.ShadowMediaCodecList

@RunWith(RobolectricTestRunner::class)
class OwnDecodersTest {
    @Before
    @After
    fun forgetDecoders() {
        ShadowMediaCodecList.reset()
        MediaCodecUtil.clearDecoderInfoCache()
    }

    private class Own(val mimeType: String, val profile: Int, val level: Int, val isHardware: Boolean = true)

    /** Android reads the list of decoders once, so a device has all of its own from the start. */
    private fun decodersOf(vararg all: Own): Map<String, OwnDecoder> {
        forgetDecoders()
        for (one in all) ShadowMediaCodecList.addCodec(infoOf(one))
        return ownDecoders()
    }

    private fun infoOf(one: Own): MediaCodecInfo {
        val format = MediaFormat().apply { setString(MediaFormat.KEY_MIME, one.mimeType) }
        val able = CodecProfileLevel().apply {
            profile = one.profile
            level = one.level
        }
        val capabilities = MediaCodecInfoBuilder.CodecCapabilitiesBuilder.newBuilder()
            .setMediaFormat(format).setProfileLevels(arrayOf(able)).setColorFormats(intArrayOf(1)).build()
        return MediaCodecInfoBuilder.newBuilder()
            .setName("c2.box.${one.mimeType.substringAfter('/')}.${one.level}")
            .setIsHardwareAccelerated(one.isHardware)
            .setIsSoftwareOnly(!one.isHardware)
            .setCapabilities(capabilities)
            .build()
    }

    @Test
    fun `a device without decoders of its own has none for anything`() {
        assertEquals(emptyMap<String, OwnDecoder>(), decodersOf())
    }

    @Test
    fun `the best decoder in hardware counts, with the largest picture that it decodes in time`() {
        fun hevc(level: Int, isHardware: Boolean = true) =
            Own(MimeTypes.VIDEO_H265, CodecProfileLevel.HEVCProfileMain, level, isHardware)

        val small = hevc(CodecProfileLevel.HEVCMainTierLevel41)
        val told = OwnDecoder(isHardware = true, hasTenBits = false, height = 1080)
        assertEquals(mapOf("hevc" to told), decodersOf(small))
        // One in software may take more, and is too slow for it.
        val slow = hevc(CodecProfileLevel.HEVCMainTierLevel51, isHardware = false)
        assertEquals(mapOf("hevc" to told), decodersOf(slow, small))
        val large = hevc(CodecProfileLevel.HEVCMainTierLevel51)
        assertEquals(mapOf("hevc" to told.copy(height = 2160)), decodersOf(small, large))
    }

    @Test
    fun `so does that of H264, which every device decodes, but not in every size`() {
        fun avc(profile: Int, level: Int) = Own(MimeTypes.VIDEO_H264, profile, level)

        val high = avc(CodecProfileLevel.AVCProfileHigh, CodecProfileLevel.AVCLevel41)
        val told = OwnDecoder(isHardware = true, hasTenBits = false, height = 1080)
        assertEquals(mapOf("avc" to told), decodersOf(high))
        // Main has the number that 10 bits have in HEVC.
        val main = avc(CodecProfileLevel.AVCProfileMain, CodecProfileLevel.AVCLevel51)
        assertEquals(mapOf("avc" to told.copy(height = 2160)), decodersOf(main))
        // No film is refused its size because of a decoder for something rare.
        val ten = avc(CodecProfileLevel.AVCProfileHigh10, CodecProfileLevel.AVCLevel41)
        assertEquals(mapOf("avc" to told.copy(hasTenBits = true, height = 2160)), decodersOf(ten, main))
    }

    @Test
    fun `a decoder with 10 bits is told as one, with the height that it has them for`() {
        val eight = Own(MimeTypes.VIDEO_H265, CodecProfileLevel.HEVCProfileMain, CodecProfileLevel.HEVCMainTierLevel51)
        val ten = Own(MimeTypes.VIDEO_H265, CodecProfileLevel.HEVCProfileMain10, CodecProfileLevel.HEVCMainTierLevel41)
        val told = OwnDecoder(isHardware = true, hasTenBits = true, height = 1080)
        assertEquals(mapOf("hevc" to told), decodersOf(eight, ten))
        val slow = Own(ten.mimeType, ten.profile, ten.level, isHardware = false)
        assertEquals(false, decodersOf(eight, slow).getValue("hevc").hasTenBits)
    }

    @Test
    fun `of a decoder in software Android doesn't say how much it does in time`() {
        val slow = Own(
            MimeTypes.VIDEO_AV1, CodecProfileLevel.AV1ProfileMain8, CodecProfileLevel.AV1Level51, isHardware = false,
        )
        val told = OwnDecoder(isHardware = false, hasTenBits = false, height = null)
        assertEquals(mapOf("av1" to told), decodersOf(slow))
    }

    @Test
    fun `for Dolby Vision only a decoder counts that takes a film without a plain picture`() {
        fun dolby(profile: Int) =
            Own(MimeTypes.VIDEO_DOLBY_VISION, profile, CodecProfileLevel.DolbyVisionLevelUhd30)

        val ofDiscs = dolby(CodecProfileLevel.DolbyVisionProfileDvheDtb)
        assertEquals(emptyMap<String, OwnDecoder>(), decodersOf(ofDiscs))
        val ofStreams = decodersOf(ofDiscs, dolby(CodecProfileLevel.DolbyVisionProfileDvheStn))
        assertEquals(setOf("dolbyVision"), ofStreams.keys)
        assertEquals(true to true, ofStreams.getValue("dolbyVision").run { isHardware to hasTenBits })
    }
}
