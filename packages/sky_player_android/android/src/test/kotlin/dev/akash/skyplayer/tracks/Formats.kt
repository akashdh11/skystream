package dev.akash.skyplayer.tracks

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.TrackGroup
import androidx.media3.exoplayer.source.TrackGroupArray

/** Tracks as a source declares them, each from what a test is about. */
internal fun picture(
    height: Int,
    bitrate: Int = Format.NO_VALUE,
    mime: String = MimeTypes.VIDEO_H264,
    frameRate: Float = Format.NO_VALUE.toFloat(),
    roles: Int = 0,
    id: String? = null,
): Format = Format.Builder()
    .setId(id)
    .setSampleMimeType(mime)
    .setWidth(if (height == Format.NO_VALUE) height else height * 16 / 9)
    .setHeight(height)
    .setPeakBitrate(bitrate)
    .setFrameRate(frameRate)
    .setRoleFlags(roles)
    .build()

internal fun sound(
    language: String?,
    label: String? = null,
    mime: String = MimeTypes.AUDIO_AAC,
    isDefault: Boolean = false,
    roles: Int = 0,
    id: String? = null,
): Format = Format.Builder()
    .setId(id)
    .setSampleMimeType(mime)
    .setChannelCount(2)
    .setSampleRate(48_000)
    .setLanguage(language)
    .setLabel(label)
    .setSelectionFlags(if (isDefault) C.SELECTION_FLAG_DEFAULT else 0)
    .setRoleFlags(roles)
    .build()

internal fun text(
    language: String?,
    label: String? = null,
    mime: String = MimeTypes.APPLICATION_SUBRIP,
    isDefault: Boolean = false,
    isForced: Boolean = false,
    roles: Int = 0,
): Format = Format.Builder()
    // As Media3 hands subtitles on that it has read while loading.
    .setSampleMimeType(MimeTypes.APPLICATION_MEDIA3_CUES)
    .setCodecs(mime)
    .setLanguage(language)
    .setLabel(label)
    .setSelectionFlags(
        (if (isDefault) C.SELECTION_FLAG_DEFAULT else 0) or (if (isForced) C.SELECTION_FLAG_FORCED else 0),
    )
    .setRoleFlags(roles)
    .build()

/** The groups of a source, in its order. A list is one group with several tracks in it. */
internal fun source(vararg groups: Any): TrackGroupArray = TrackGroupArray(
    *groups.mapIndexed { place, group ->
        @Suppress("UNCHECKED_CAST")
        val formats = group as? List<Format> ?: listOf(group as Format)
        TrackGroup("group $place", *formats.toTypedArray())
    }.toTypedArray(),
)
