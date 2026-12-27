package dev.akash.skyplayer.previews

import dev.akash.skyplayer.net.DrmKind
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.Transport
import dev.akash.skyplayer.net.isLoopback
import dev.akash.skyplayer.net.transport

// Which films have pictures on the seek bar. In doubt none: a film without them is a film all the same.

/** The widest that a picture is made, in pixels. */
internal const val PREVIEW_WIDTH = 320

/** In less than this nobody needs a picture to find a place. */
private const val SHORTEST_MS = 60_000L

/**
 * Whether [source] may have some, as far as the app itself says what it is. What lies on this device's own servers is
 * a torrent, or goes through the app's proxy: neither is made for somebody who reads here and there.
 */
internal fun mayHavePreviews(source: SkySource, isTorrent: Boolean): Boolean =
    !isTorrent && source.kind != StreamKind.DASH && source.transport == Transport.WEB && !isLoopback(source.uri) &&
        source.interceptorHandle == null && source.drm == DrmKind.NONE && source.clearKeys.isEmpty() &&
        source.isLiveHint != true

/** The largest that a picture of the film may be, its long side and its short one: 1080p, as its decoder has it. */
private const val MOST_LONG = 1920
private const val MOST_SHORT = 1088

/** What is known of a film once it plays. */
internal data class Playing(
    /** As what it is read, which may be something else than what the app has said. */
    val kind: StreamKind,
    /** Null for what has no end. */
    val lengthMs: Long?,
    val canSeek: Boolean,
    val isEncrypted: Boolean,
    /** Of what the pictures are made of: the film, or a playlist's smallest quality. Null where there is no picture. */
    val mimeType: String?,
    val codecs: String?,
    /** Of the same. Zero or less is unknown. */
    val width: Int,
    val height: Int,
    /** Whether the film or its smallest quality is PQ, HLG or Dolby Vision. */
    val isHdr: Boolean,
    /** Whether the device's hardware decodes the film. Null while nobody knows. */
    val isInHardware: Boolean?,
    /** Whether the host sends a part of a file from any place. A playlist's parts are files of their own. */
    val beginsAnywhere: Boolean,
)

internal fun hasPreviews(film: Playing): Boolean =
    film.kind != StreamKind.DASH && film.lengthMs != null && film.lengthMs >= SHORTEST_MS && film.canSeek &&
        // From its start there is one picture, and for that a second connection may cost the film its own.
        (film.kind != StreamKind.FILE || film.beginsAnywhere) &&
        !film.isEncrypted && film.mimeType != null && showsTrueColours(film.mimeType, film.codecs) &&
        // No picture larger than 1920 x 1088: a decoder in software holds several of them at full size.
        isSmallEnough(film.width, film.height) &&
        // None for HDR (PQ and HLG) until a device has shown them right.
        !film.isHdr &&
        // No pictures while the film itself is decoded in software: the processor has enough to do.
        film.isInHardware == true

/** In doubt it isn't. An upright film may be as large as any other. */
private fun isSmallEnough(width: Int, height: Int) =
    minOf(width, height) in 1..MOST_SHORT && maxOf(width, height) <= MOST_LONG

private val DOLBY_VISION = Regex("""\b(?:dvhe|dvh1|dvav|dva1|dav1)\.(\d+)""")

/** Those whose base is a picture of its own: HDR10, HLG or ordinary video. */
private val WITH_BASE = setOf<Int?>(4, 8, 9)

/** Whether a software decoder shows it as it is meant. A cover isn't video. */
internal fun showsTrueColours(mimeType: String, codecs: String?): Boolean = mimeType.startsWith("video/") &&
    !lacksBase(codecs) && (mimeType != "video/dolby-vision" || DOLBY_VISION.containsMatchIn(codecs.orEmpty()))

/**
 * Whether it is Dolby Vision without a picture at its base. That (profile 5) comes out green and purple, and profile 7
 * and 10 don't promise one (`MediaCodecUtil.getAlternativeCodecMimeType`). Nor does one whose number nobody can read:
 * a playlist may say anything.
 */
internal fun lacksBase(codecs: String?): Boolean =
    DOLBY_VISION.find(codecs.orEmpty())?.let { it.groupValues[1].toIntOrNull() !in WITH_BASE } ?: false
