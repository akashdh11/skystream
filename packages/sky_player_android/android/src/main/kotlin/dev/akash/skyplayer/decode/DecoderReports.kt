package dev.akash.skyplayer.decode

import android.media.MediaCodec
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackException.ERROR_CODE_AUDIO_TRACK_INIT_FAILED
import androidx.media3.common.PlaybackException.ERROR_CODE_AUDIO_TRACK_OFFLOAD_INIT_FAILED
import androidx.media3.common.PlaybackException.ERROR_CODE_DECODER_INIT_FAILED
import androidx.media3.common.PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED
import androidx.media3.common.Tracks
import androidx.media3.common.util.StuckPlayerException
import androidx.media3.common.util.StuckPlayerException.STUCK_PLAYING_NO_PROGRESS
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.audio.AudioSink
import dev.akash.skyplayer.errors.Failure
import dev.akash.skyplayer.pigeon.FailureKindMessage

// What Media3 tells about decoders, in the words of DecoderPlan.

internal fun Format.toPicture() = Picture(width, height, frameRate, hdr = isHdr())

/**
 * Whether FFmpeg would show it in the wrong colours. It paints in those of ordinary video: wider
 * ones come out pale, and Dolby Vision's own green and purple.
 */
private fun Format.isHdr(): Boolean {
    if (sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION) return true
    val color = colorInfo ?: return false
    return ColorInfo.isTransferHdr(color) ||
        color.colorSpace == C.COLOR_SPACE_BT2020 ||
        color.hdrStaticInfo != null
}

/** What it is coded in, for a message. */
internal fun Format.codecName() = listOfNotNull(sampleMimeType, codecs ?: customData as? String).joinToString(" ")

/** Whether a decoder or a renderer is FFmpeg's, by its name. */
internal fun isFfmpeg(name: String) = name.startsWith("ffmpeg", ignoreCase = true)

/** What an error of the player says about decoding, or null when it is about something else. */
internal fun troubleIn(error: PlaybackException): Trouble? {
    val cause = error.cause
    if (cause is StuckPlayerException) {
        return if (cause.stuckType == STUCK_PLAYING_NO_PROGRESS) Trouble.Clock else null
    }
    if (error !is ExoPlaybackException) return null
    if (error.type == ExoPlaybackException.TYPE_UNEXPECTED && cause != null && isOfDecoder(cause)) {
        return Trouble.Refusal
    }
    if (error.type != ExoPlaybackException.TYPE_RENDERER) return null
    return when (error.errorCode) {
        in ERROR_CODE_DECODER_INIT_FAILED..ERROR_CODE_DECODING_RESOURCES_RECLAIMED ->
            decoderIn(error)
        in ERROR_CODE_AUDIO_TRACK_INIT_FAILED..ERROR_CODE_AUDIO_TRACK_OFFLOAD_INIT_FAILED ->
            Trouble.Output(decoded = leaving(error.cause)?.sampleMimeType == MimeTypes.AUDIO_RAW)
        else -> null
    }
}

/**
 * Whether one of the device's decoders threw it. Media3 tells them by this, too (`MediaCodecRenderer`,
 * isMediaCodecException), but only around the decoding itself. A key that is missing is none of its faults, and
 * comes out of it at a seek as well.
 */
private fun isOfDecoder(cause: Throwable) = cause !is MediaCodec.CryptoException &&
    (cause is MediaCodec.CodecException || cause.stackTrace.firstOrNull()?.className == "android.media.MediaCodec")

/** The sound that found no way out, as it was to leave. The error itself names what it was in the file. */
private fun leaving(cause: Throwable?): Format? = when (cause) {
    is AudioSink.InitializationException -> cause.format
    is AudioSink.WriteException -> cause.format
    else -> null
}

private fun decoderIn(error: ExoPlaybackException): Trouble.Decoder? {
    val format = error.rendererFormat ?: return null
    val mimeType = format.sampleMimeType ?: return null
    val isPicture = MimeTypes.isVideo(mimeType)
    if (!isPicture && !MimeTypes.isAudio(mimeType)) return null
    return Trouble.Decoder(
        mimeType = mimeType,
        picture = if (isPicture) format.toPicture() else null,
        ffmpeg = isFfmpeg(error.rendererName.orEmpty()),
        unavailable = error.errorCode == ERROR_CODE_DECODER_INIT_FAILED ||
            error.errorCode == ERROR_CODE_DECODING_RESOURCES_RECLAIMED,
        encrypted = format.cryptoType != C.CRYPTO_TYPE_NONE,
        listed = error.rendererFormatSupport == C.FORMAT_HANDLED,
    )
}

/** An error about decoding, in words without an address. Null when it is about something else. */
internal fun decodingFailure(error: PlaybackException): String? {
    val codec = (error as? ExoPlaybackException)?.rendererFormat?.codecName()
    val what = when (val trouble = troubleIn(error) ?: return null) {
        is Trouble.Decoder -> "${if (trouble.ffmpeg) "FFmpeg" else "The device"} can't decode $codec"
        is Trouble.Output -> "The sound ($codec) finds no way out of the device"
        is Trouble.Refusal -> "A decoder has broken off"
        else -> "The clock stands still"
    }
    return "$what (error ${error.errorCode})"
}

/**
 * The same for when nothing is left to try. In an encrypted stream a decoder that breaks off is about the key:
 * it says that one is missing, but it is gone by then, and as a rule Media3 only hears that it is.
 */
internal fun undecoded(error: PlaybackException): Failure? {
    val what = decodingFailure(error) ?: return null
    val trouble = troubleIn(error)
    return when {
        trouble is Trouble.Decoder && trouble.encrypted && !trouble.unavailable ->
            Failure(FailureKindMessage.DRM, WRONG_KEYS)
        // The app would tell the viewer that the device can't play this format, and look for another source.
        trouble is Trouble.Output -> Failure(FailureKindMessage.UNKNOWN, what)
        else -> Failure(FailureKindMessage.DECODER, what)
    }
}

/** For a decoder that has given up on an encrypted stream, or gives nothing back. */
internal const val WRONG_KEYS = "The keys for this source seem to be wrong"

/** How the sound goes out, from the track that Media3 has opened for it. */
internal fun soundOut(track: AudioSink.AudioTrackConfig): SoundOut = when {
    !Util.isEncodingLinearPcm(track.encoding) -> SoundOut.ENCODED
    track.tunneling -> SoundOut.TUNNELED
    else -> SoundOut.PLAIN
}

/** A stream's picture or sound that nobody here can decode, or one [locked] by a missing key. */
internal data class Unplayable(val codecs: String, val locked: Boolean)

/**
 * The pictures of a stream, or else its sound, when there are some and none can be decoded: Media3
 * would play it black or silent. Null when all is well, and while the tracks aren't known.
 */
internal fun unplayable(tracks: Tracks): Unplayable? {
    val type = listOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_AUDIO).firstOrNull {
        tracks.containsType(it) && !tracks.isTypeSupported(it, /* allowExceedsCapabilities= */ true)
    } ?: return null
    val groups = tracks.groups.filter { it.type == type }
    return Unplayable(
        codecs = groups.map { it.getTrackFormat(0).codecName() }
            .distinct()
            .joinToString(),
        locked = groups.all { it.getTrackSupport(0) == C.FORMAT_UNSUPPORTED_DRM },
    )
}
