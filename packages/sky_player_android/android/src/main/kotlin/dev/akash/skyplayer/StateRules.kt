package dev.akash.skyplayer

import androidx.media3.common.Player
import dev.akash.skyplayer.pigeon.PlaybackStateMessage

/** So long after Media3 is ready nobody asks for the picture any more. */
internal const val PICTURE_LIMIT_MS = 2_000L

/**
 * Whether Media3 could play, and the picture of this place has yet to come. It is waited for where there can
 * be one and somebody can see it, and for a while only: news that never comes may not hold the app up.
 * [waitedMs] counts from when Media3 was ready.
 */
internal fun waitsForPicture(
    isDrawn: Boolean,
    hasPictureTrack: Boolean,
    hasView: Boolean,
    isInBackground: Boolean,
    waitedMs: Long,
): Boolean = !isDrawn && hasPictureTrack && hasView && !isInBackground && waitedMs < PICTURE_LIMIT_MS

/**
 * The port's state for what is open. The first line that fits counts:
 *
 * | What is known | State |
 * |---|---|
 * | it was given up | failed |
 * | this is the end, by who knows better than Media3 | ended |
 * | Media3 is through, and nobody says that it is no end | ended |
 * | Media3 is ready, and no picture is waited for | ready |
 * | anything else, before the first time that it was ready | opening |
 * | anything else after that | buffering |
 *
 * [media3] is null while there is no ExoPlayer. [isEnd] is null while nobody knows better.
 */
internal fun stateOf(
    hasFailed: Boolean,
    isEnd: Boolean?,
    media3: Int?,
    waitsForPicture: Boolean,
    hasBeenReady: Boolean,
): PlaybackStateMessage = when {
    hasFailed -> PlaybackStateMessage.FAILED
    isEnd == true -> PlaybackStateMessage.ENDED
    media3 == Player.STATE_ENDED && isEnd == null -> PlaybackStateMessage.ENDED
    media3 == Player.STATE_READY && !waitsForPicture -> PlaybackStateMessage.READY
    hasBeenReady -> PlaybackStateMessage.BUFFERING
    else -> PlaybackStateMessage.OPENING
}

/** A call and a missing sound output hold it back like a pause does. A drag along the bar is none. */
internal fun isPaused(isWanted: Boolean, suppression: Int): Boolean = !isWanted ||
    suppression != Player.PLAYBACK_SUPPRESSION_REASON_NONE &&
    suppression != Player.PLAYBACK_SUPPRESSION_REASON_SCRUBBING

/**
 * Whether the position moves. Media3 says that it plays before the sound has started, and until then its
 * clock stands. Dart's would run ahead of it, and be set back.
 */
internal fun isPlaying(state: PlaybackStateMessage, media3Plays: Boolean, hasMoved: Boolean): Boolean =
    state == PlaybackStateMessage.READY && media3Plays && hasMoved

/** How long what is open is, or 0 where nobody knows. */
internal class Length(private val isOnline: Boolean) {
    private var firstMs: Long? = null
    private var isNone = false

    /** Whether only so much of it is known as has come. Another ExoPlayer would know its first seconds alone. */
    var grows = false
        private set

    /**
     * For the length that Media3 says. One is none, and stays so, when the position has passed it: the
     * file's header is wrong. So it is when it grows while an online file plays: an MP4 with an index per
     * fragment only tells of what has come, and would always look nearly over.
     */
    fun of(saidMs: Long?, positionMs: Long): Long {
        if (saidMs == null) {
            // A playlist that stood still has gone on. What it says when it stands again is another length.
            firstMs = null
            return 0
        }
        val first = firstMs ?: saidMs.also { firstMs = it }
        if (isOnline && saidMs > first + CORRECTED_MS) grows = true
        if (grows || positionMs > saidMs + BEYOND_MS) isNone = true
        return if (isNone) 0 else saidMs
    }

    private companion object {
        /** The sound may go on for a little when the picture is through. */
        const val BEYOND_MS = 5_000L

        /** A length that is read more exactly. */
        const val CORRECTED_MS = 1_000L
    }
}
