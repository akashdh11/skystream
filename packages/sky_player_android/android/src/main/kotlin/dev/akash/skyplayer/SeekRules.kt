package dev.akash.skyplayer

import dev.akash.skyplayer.net.StreamKind

/** A start is exact, but for a frame. What is further off was cut. */
private const val START_TOLERANCE_MS = 1_000L

/**
 * Whether a seek to [targetMs] is for Media3. If not, the player stays where it is, and says so.
 *
 * [canSeek] is null as long as nothing is known of the source, and [lengthMs] where it has none.
 */
internal fun isForMedia3(targetMs: Long, positionMs: Long, lengthMs: Long?, canSeek: Boolean?): Boolean = when {
    // Media3 keeps the place until there is something to seek in.
    canSeek == null -> true
    // It would go to the very start, even inside what is loaded (`ProgressiveMediaPeriod.seekToUs`).
    !canSeek -> false
    // It cuts a seek at the length it was told (`Timeline.java:1308`). Where a film has run on past a
    // wrong one, a skip forward would jump back to it.
    else -> lengthMs == null || positionMs <= lengthMs || targetMs < lengthMs
}

/**
 * What Media3 is told for a start at [placeMs], by its own count. It takes the very beginning of a playlist for no place
 * at all, and begins one without its last line near its end then (`MaskingMediaSource`). That is right only for a channel
 * whose window [hasLeft] the place where it was.
 */
internal fun startIn(kind: StreamKind?, hasLeft: Boolean, placeMs: Long): Long =
    if (kind == StreamKind.HLS && !hasLeft && placeMs == 0L) 1 else placeMs

/**
 * Whether the start at [startMs] has to be sought once more, now that the source is ready at
 * [positionMs]. A large fragmented download tells its length bit by bit, and Media3 cuts the start at
 * what is known first (CloudStream, `CS3IPlayer.kt:1478-1493`). Not online: without the whole index
 * Media3 would read all the way there.
 */
internal fun startsAgain(startMs: Long?, positionMs: Long, isLocal: Boolean): Boolean =
    startMs != null && isLocal && positionMs < startMs - START_TOLERANCE_MS
