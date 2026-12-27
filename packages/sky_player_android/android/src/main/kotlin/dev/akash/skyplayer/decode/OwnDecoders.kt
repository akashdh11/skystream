package dev.akash.skyplayer.decode

import android.media.MediaCodecInfo.CodecProfileLevel
import android.util.Log
import androidx.annotation.WorkerThread
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

/** The heights that films come in, as wide as a TV. */
private val SIZES = listOf(3840 to 2160, 2560 to 1440, 1920 to 1080, 1280 to 720, 854 to 480)

/** Pictures in a second. Films have fewer, sport has more. */
private const val RATE = 30

/** Those with 10 bits for a colour, with HDR or without. Each format counts its profiles by itself. */
private val AVC_TEN_BITS = setOf(CodecProfileLevel.AVCProfileHigh10)
private val HEVC_TEN_BITS = setOf(
    CodecProfileLevel.HEVCProfileMain10,
    CodecProfileLevel.HEVCProfileMain10HDR10,
    CodecProfileLevel.HEVCProfileMain10HDR10Plus,
)
private val AV1_TEN_BITS = setOf(
    CodecProfileLevel.AV1ProfileMain10,
    CodecProfileLevel.AV1ProfileMain10HDR10,
    CodecProfileLevel.AV1ProfileMain10HDR10Plus,
)
private val DOLBY_PROFILE_5 = setOf(CodecProfileLevel.DolbyVisionProfileDvheStn)

/**
 * What the device itself makes of a picture format. [height] is the most that it decodes in time, or null where
 * Android doesn't say so.
 */
internal data class OwnDecoder(val isHardware: Boolean, val hasTenBits: Boolean, val height: Int?)

/**
 * The device's own decoder for each format in which devices differ, by the names that Dart gives them. A format that
 * isn't in here has none. FFmpeg's decoders, which are on every device, aren't meant.
 */
@WorkerThread
internal fun ownDecoders(): Map<String, OwnDecoder> = buildMap {
    // Films have 8 bits in this one, whatever else its decoder knows.
    bestOf(decodersFor(MimeTypes.VIDEO_H264), AVC_TEN_BITS, isMostlyTen = false)?.let { put("avc", it) }
    bestOf(decodersFor(MimeTypes.VIDEO_H265), HEVC_TEN_BITS)?.let { put("hevc", it) }
    bestOf(decodersFor(MimeTypes.VIDEO_AV1), AV1_TEN_BITS)?.let { put("av1", it) }
    // Profile 5 is the one without a plain picture beneath. The others play as HEVC where there is no such decoder.
    bestOf(decodersFor(MimeTypes.VIDEO_DOLBY_VISION).filter { it.has(DOLBY_PROFILE_5) }, DOLBY_PROFILE_5)
        ?.let { put("dolbyVision", it) }
}

private fun decodersFor(mimeType: String): List<MediaCodecInfo> =
    MediaCodecUtil.getDecoderInfos(mimeType, /* secure= */ false, /* tunneling= */ false)

private fun MediaCodecInfo.has(profiles: Set<Int>) = profileLevels.any { it.profile in profiles }

/** Where most films have 10 bits, the height is the one that they are decoded in. */
private fun bestOf(all: List<MediaCodecInfo>, tenBits: Set<Int>, isMostlyTen: Boolean = true): OwnDecoder? {
    val best = all.filter { it.hardwareAccelerated }.ifEmpty { all }
    if (best.isEmpty()) return null
    val able = best.filter { it.has(tenBits) }
    return OwnDecoder(
        isHardware = best.first().hardwareAccelerated,
        hasTenBits = able.isNotEmpty(),
        height = (if (isMostlyTen) able.ifEmpty { best } else best).mapNotNull(::heightInTime).maxOrNull(),
    )
}

/** For a chip as the player goes by it. One in software takes sizes that it needs far too long for. */
private fun heightInTime(decoder: MediaCodecInfo): Int? = SIZES.firstOrNull { (width, height) ->
    decoder.isVideoSizeAndRateSupportedV21(width, height, RATE.toDouble()) &&
        (decoder.hardwareAccelerated || (decoder.measuredRate(width, height) ?: 0) >= RATE)
}?.second

/** What the maker of the device has measured, if they have. */
private fun MediaCodecInfo.measuredRate(width: Int, height: Int): Int? = try {
    capabilities?.videoCapabilities?.getAchievableFrameRatesFor(width, height)?.upper?.toInt()
} catch (_: IllegalArgumentException) {
    null
}

/**
 * Tells the app which picture formats the device decodes (`SkyPlayerAndroid` in Dart), without a player. It is no part
 * of the port. Flutter calls it on a thread of its own: the first look at the decoders is slow.
 */
internal class OwnDecodersChannel(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler, AutoCloseable {
    private val channel =
        MethodChannel(messenger, NAME, StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue())

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "pictures") return result.notImplemented()
        val answer = try {
            ownDecoders().mapValues { (_, it) ->
                mapOf("isHardware" to it.isHardware, "hasTenBits" to it.hasTenBits, "height" to it.height)
            }
        } catch (e: MediaCodecUtil.DecoderQueryException) {
            // Not the same as having none.
            Log.w("SkyPlayer", "Android doesn't name its decoders", e)
            return result.error("decoders", e.javaClass.name, null)
        }
        result.success(answer)
    }

    override fun close() = channel.setMethodCallHandler(null)

    private companion object {
        const val NAME = "dev.akash.skyplayer/decoders"
    }
}
