@file:JvmName("DolbyVision")

package dev.akash.skyplayer.extract

import android.media.MediaCodecInfo.CodecProfileLevel
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil

/**
 * Whether a film in this Dolby Vision [profile] has to play as the plain picture at its base. The discs
 * of UHD films have profile 7: an HDR10 picture, and a second one beside it that few devices can use.
 * Media3 gives such a film up where none can, because the profile doesn't promise that base.
 *
 * It asks the device for its decoders, so it isn't for the main thread.
 */
internal fun playsAsItsBase(profile: Int): Boolean {
    if (profile != 7) return false
    val decoders = try {
        MediaCodecUtil.getDecoderInfos(MimeTypes.VIDEO_DOLBY_VISION, /* secure= */ false, /* tunneling= */ false)
    } catch (_: MediaCodecUtil.DecoderQueryException) {
        emptyList()
    }
    return decoders.none { decoder ->
        decoder.profileLevels.any { it.profile == CodecProfileLevel.DolbyVisionProfileDvheDtb }
    }
}
