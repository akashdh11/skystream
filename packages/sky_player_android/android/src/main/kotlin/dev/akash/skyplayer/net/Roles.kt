package dev.akash.skyplayer.net

import androidx.media3.common.C

/** What a request brings. Only media may go to the disk cache. */
internal enum class Role { PLAYLIST, MEDIA, KEY, LICENCE }

/** The role behind one of Media3's `C.DATA_TYPE_…`, by which it asks for the parts of an HLS stream. */
internal fun hlsRole(dataType: Int): Role = when (dataType) {
    C.DATA_TYPE_MEDIA, C.DATA_TYPE_MEDIA_INITIALIZATION -> Role.MEDIA
    C.DATA_TYPE_DRM -> Role.KEY
    else -> Role.PLAYLIST
}

/**
 * Whether a stream may be live, as far as is known, and so has to stay off the disk. [timelineIsLive]
 * is null until there is a timeline: until then a playlist counts as live.
 */
internal fun mayBeLive(kind: StreamKind, hint: Boolean?, timelineIsLive: Boolean?): Boolean =
    hint == true || (timelineIsLive ?: (kind != StreamKind.FILE))
