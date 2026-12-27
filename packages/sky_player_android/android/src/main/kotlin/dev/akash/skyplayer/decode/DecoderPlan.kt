package dev.akash.skyplayer.decode

import dev.akash.skyplayer.pigeon.CompressorMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage.AUTO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_ONLY
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PLUS_SW
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_HW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_SW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.SW_PLUS_HW
import dev.akash.skyplayer.pigeon.DeinterlaceModeMessage
import dev.akash.skyplayer.pigeon.OptionsMessage
import dev.akash.skyplayer.pigeon.PassthroughModeMessage

/** Where FFmpeg's decoder stands beside the device's. Of two that do the same, the first wins. */
internal enum class Place { NONE, BEHIND, BEFORE }

/** What FFmpeg says to a picture. [TOO_MUCH] is what Media3 calls "exceeds capabilities". */
internal enum class Takes { YES, TOO_MUCH, NO }

/** A picture before it is decoded. A size or a rate that nobody has named is zero or less. */
internal data class Picture(val width: Int, val height: Int, val rate: Float, val hdr: Boolean) {
    val pixels: Long get() = if (width > 0 && height > 0) width.toLong() * height else 0
    val pixelsPerSecond: Float get() = pixels * if (rate > 0) rate else 30f
}

/** How the sound leaves the device. */
internal enum class SoundOut {
    /** Decoded, and the app sets its speed and its volume. */
    PLAIN,

    /** Decoded, but kept in time with the picture by the device, which knows one speed only. */
    TUNNELED,

    /** As it is in the file. A TV or an amplifier decodes it. */
    ENCODED,
    ;

    /** The volume that is there when the viewer wants [volume]. */
    fun heard(volume: Double): Double = minOf(volume, if (this == ENCODED) 1.0 else 2.0)
}

/** What stopped the player, as far as decoding goes. */
internal sealed interface Trouble {
    data class Decoder(
        val mimeType: String,
        /** What it was to decode, or null for sound. */
        val picture: Picture?,
        /** Whether it was FFmpeg's and not one of the device's. */
        val ffmpeg: Boolean,
        /** Whether it wasn't to be had: another app, or our last player, may hold the only one. */
        val unavailable: Boolean = false,
        /** Whether the stream has a key, to which FFmpeg has no way. */
        val encrypted: Boolean = false,
        /**
         * Whether the device says that it can decode this, also in this size and at this rate. Then the same decoder may
         * have another start.
         */
        val listed: Boolean = false,
    ) : Trouble

    /**
     * The device's hardware decoder wasn't to be had, and a slow one of its own has stepped in. That is no
     * error, and where nothing is left to try the film goes on with what it has.
     */
    data object StandIn : Trouble

    /** The sound found no way out of the device, [decoded] by then or as it is in the file. */
    data class Output(val decoded: Boolean) : Trouble

    /** The clock stands still while it should play. */
    data object Clock : Trouble

    /** A decoder has taken a call and never answers. Nobody knows which. */
    data object Hang : Trouble

    /** The device's decoder has stopped giving pictures back in mid-film, and answers all calls. */
    data object Freeze : Trouble

    /**
     * A decoder has refused what isn't about decoding: a new surface, for one, when the viewer comes back
     * to the app. The next one is made for that surface.
     */
    data object Refusal : Trouble

    /** FFmpeg was given an HDR picture that nobody had called one. */
    data object Colours : Trouble

    /** Whether the device's decoder for the picture may be behind it, once it was there. */
    val mayBeOfDevicePictures: Boolean
        get() = when (this) {
            is Decoder -> picture != null && !ffmpeg && !unavailable
            Hang, Freeze, Refusal -> true
            else -> false
        }
}

/** What to build next, at the same position, once [delayMs] have passed. */
internal data class Retry(val plan: DecoderPlan, val delayMs: Long = 0)

/**
 * Who decodes what in one build of the player, and what this open has tried already. An open begins
 * with [decoderPlanOf], and each plan leads to the next.
 */
internal data class DecoderPlan(
    val mode: DecoderModeMessage,
    val isTv: Boolean,
    /** Where FFmpeg's picture decoder stands, and where its sound decoder does. */
    val picture: Place,
    val sound: Place,
    /** Where our own decoders for [OldFormat] stand. Next to the device's they are for any device: these films are small. */
    val old: Place,
    /** Whether sound may go out as it is in the file, where a TV or an amplifier can decode it. */
    val encodedSound: Boolean,
    /** Whether the device may keep picture and sound in time by itself. */
    val tunneling: Boolean,
    val compressor: CompressorMessage?,
    /** Whether our own decoders make whole pictures of interlaced ones. The device's do as they like. */
    val deinterlaces: Boolean,
    private val askedAgain: Boolean = false,
    /** Whether a decoder that had failed was given another start. */
    private val startedAnew: Boolean = false,
    private val retried: Boolean = false,
    private val clockRestarted: Boolean = false,
    private val hung: Boolean = false,
    private val froze: Boolean = false,
    /** Whether sound has to be [SoundOut.PLAIN] for the rest of the open. */
    private val plainForGood: Boolean = false,
) {
    /** What FFmpeg says when Media3 asks around: no HDR, and nothing that would be a slide show. */
    fun ffmpegTakes(picture: Picture): Takes = when {
        // The viewer chose it.
        mode == SW_PLUS_HW -> Takes.YES
        picture.hdr -> Takes.NO
        picture.pixels > FULL_HD -> Takes.TOO_MUCH
        isTv && picture.pixelsPerSecond > FULL_HD * TV_RATE -> Takes.TOO_MUCH
        else -> Takes.YES
    }

    /**
     * What to build next, or null when nothing is left to try. The build before has played for
     * [playedMs]. [ffmpegKnows] tells whether FFmpeg is there and can decode a type. It is asked last,
     * since it may have to load FFmpeg first.
     */
    fun after(trouble: Trouble, playedMs: Long, ffmpegKnows: (mimeType: String) -> Boolean): Retry? {
        // Two apps could take a decoder from each other for ever.
        val mayAskAgain = !askedAgain || playedMs >= PLAYED_WELL_MS
        val next = when (trouble) {
            is Trouble.Decoder -> when {
                trouble.ffmpeg -> null
                trouble.unavailable && mayAskAgain ->
                    return Retry(copy(askedAgain = true), WAIT_MS)
                trouble.encrypted -> null
                else -> withFfmpegFirst(trouble)?.takeIf { ffmpegKnows(trouble.mimeType) }
                    // A decoder may fail for a moment only. Whoever is told that the device can't play this film
                    // looks for another one.
                    ?: return if (trouble.listed && (!startedAnew || playedMs >= PLAYED_WELL_MS)) {
                        Retry(copy(startedAnew = true), WAIT_MS)
                    } else {
                        null
                    }
            }
            Trouble.StandIn ->
                return if (mayAskAgain) Retry(copy(askedAgain = true), WAIT_MS) else null
            is Trouble.Output -> when {
                retried -> null
                // It goes the plainest way already, but outputs come and go with HDMI and Bluetooth.
                isPlain || trouble.decoded && !tunneling ->
                    return Retry(copy(retried = true), WAIT_MS)
                else -> plain().copy(retried = true)
            }
            Trouble.Clock -> if (clockRestarted && playedMs < PLAYED_WELL_MS) null else plain().copy(clockRestarted = true)
            // Often it was the one before, which the device had not quite put away.
            Trouble.Hang -> if (hung) null else copy(hung = true)
            Trouble.Freeze -> if (froze && playedMs < PLAYED_WELL_MS) null else copy(froze = true)
            // It may happen at each return to the app.
            Trouble.Refusal -> return if (mayAskAgain) Retry(copy(askedAgain = true)) else null
            Trouble.Colours -> if (picture == Place.NONE) null else copy(picture = Place.NONE)
        }
        return next?.let { Retry(it) }
    }

    /** The one retry of an open, for a picture or for sound. */
    private fun withFfmpegFirst(trouble: Trouble.Decoder): DecoderPlan? {
        if (retried || mode == HW_ONLY) return null
        val next = copy(retried = true)
        val failed = trouble.picture
        return when {
            failed == null -> if (sound == Place.BEFORE) null else next.copy(sound = Place.BEFORE)
            oldFormatFor(trouble.mimeType) != null -> {
                val takes = fitsOldFormats(failed.width, failed.height) && ffmpegTakes(failed) == Takes.YES
                if (old == Place.BEFORE || !takes) null else next.copy(old = Place.BEFORE)
            }
            isTv || picture == Place.BEFORE || ffmpegTakes(failed) != Takes.YES -> null
            else -> next.copy(picture = Place.BEFORE)
        }
    }

    /**
     * What to build for a speed, or null when [sound] takes it as it goes out now. Otherwise Media3
     * would set the speed back.
     */
    fun forRate(rate: Double, sound: SoundOut): DecoderPlan? =
        if (rate == 1.0 || sound == SoundOut.PLAIN || isPlain) null else plain()

    /** For a wish while it plays. What a failure or a speed has turned off stays off. */
    fun withTunneling(wanted: Boolean): DecoderPlan =
        if (plainForGood) this else copy(tunneling = wanted)

    private val isPlain get() = !encodedSound && !tunneling

    private fun plain() = copy(encodedSound = false, tunneling = false, plainForGood = true)
}

/**
 * What an open begins with, also before Dart has configured anything. Auto on a TV has FFmpeg for sound
 * only: a box is too weak for more.
 */
internal fun decoderPlanOf(options: OptionsMessage?, isTv: Boolean): DecoderPlan {
    val mode = when (val wanted = options?.decoderMode ?: AUTO) {
        AUTO -> if (isTv) HW_PREFER_HW_AUDIO else HW_PLUS_SW
        else -> wanted
    }
    return DecoderPlan(
        mode = mode,
        isTv = isTv,
        picture = when (mode) {
            HW_PLUS_SW -> Place.BEHIND
            SW_PLUS_HW -> Place.BEFORE
            else -> Place.NONE
        },
        sound = when (mode) {
            HW_PLUS_SW, HW_PREFER_HW_AUDIO -> Place.BEHIND
            SW_PLUS_HW, HW_PREFER_SW_AUDIO -> Place.BEFORE
            else -> Place.NONE
        },
        old = when (mode) {
            HW_ONLY -> Place.NONE
            SW_PLUS_HW -> Place.BEFORE
            else -> Place.BEHIND
        },
        // The compressor needs decoded sound.
        encodedSound = options?.passthrough != PassthroughModeMessage.OFF &&
            options?.compressor == null,
        tunneling = options?.tunneling ?: false,
        compressor = options?.compressor,
        deinterlaces = options?.deinterlace != DeinterlaceModeMessage.OFF,
    )
}

/** How long somebody else gets to let go of what this open needs. */
private const val WAIT_MS = 500L

/** From here on, what goes wrong has nothing to do with how the build began. */
private const val PLAYED_WELL_MS = 60_000L

/** 1080p, with the lines that fill it up to whole blocks. */
internal const val FULL_HD = 1920L * 1088

/** 30 pictures a second, and what rounded times make of them. */
private const val TV_RATE = 31
