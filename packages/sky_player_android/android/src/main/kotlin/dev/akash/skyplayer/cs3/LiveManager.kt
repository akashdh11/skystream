package dev.akash.skyplayer.cs3

import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.Timeline

// From CloudStream (GPL-3.0), `ui/player/live/LiveManager.kt` and `LiveHelper.kt`. What differs from
// it, and why, is in FORK.md.

// How many ms should we be behind the real live point?
// Too low, and we cannot pre-buffer
// Too high, and we are no longer live
internal const val PREFERRED_LIVE_OFFSET = 5_000L

// An extra offset from the optimal calculated timestamp
// This is to account for chunk updates not always being the same size
internal const val CHUNK_VARIANCE = 3000L

// A livestream chunk from the player, the time we get it and the duration can be used to calculate
// the expected live timestamp.
internal class LivestreamChunk(durationMs: Long, private val receiveTimeMs: Long) {
    // We want to be PREFERRED_LIVE_OFFSET ms after the latest update, but we cannot be ahead of the middle point.
    // If we are ahead of the middle point we will reach the end before the new chunk is expected to be released.
    val targetPosition = maxOf(
        0,
        minOf(durationMs - PREFERRED_LIVE_OFFSET, durationMs / 2 - CHUNK_VARIANCE),
    )

    fun getTimeAheadOfLive(position: Long, currentTime: Long): Long =
        position - (targetPosition + (currentTime - receiveTimeMs))
}

/**
 * Where the live point of [player] is. On the main thread, for as long as it listens to the player.
 *
 * There are two types of livestreams we need to manage
 * 1. A livestream with no history, a continually sliding window.
 * This livestream has no currentLiveOffset, which means we need to calculate
 * the real live point based on when we receive the latest update and the size of that update.
 * 2. A livestream with history.
 * This livestream has a currentLiveOffset and therefore requires no calculation to get the live point.
 * currentLiveOffset can however be inaccurate, and we need to be able to fall back to manual calculations.
 */
internal class LiveManager(
    private val player: Player,
    private val nowMs: () -> Long = SystemClock::elapsedRealtime,
) : Player.Listener {
    private var lastLivestreamChunk: LivestreamChunk? = null

    override fun onTimelineChanged(timeline: Timeline, reason: Int) {
        if (timeline.isEmpty) return
        val window = timeline.getWindow(player.currentMediaItemIndex, Timeline.Window())
        if (window.isDynamic && window.durationUs != C.TIME_UNSET) {
            lastLivestreamChunk = LivestreamChunk(window.durationMs, nowMs())
        }
    }

    /** Returns how much a position is ahead of the calculated live window. Returns 0 if not ahead of live window */
    fun getTimeAheadOfLive(position: Long): Long {
        if (!player.isCurrentMediaItemDynamic || player.duration == C.TIME_UNSET) return 0

        // If the currentLiveOffset is wrong we fall back to manual calculations
        val ahead = if (hasLiveOffset()) {
            val relativeOffset = player.currentLiveOffset + player.currentPosition - position
            PREFERRED_LIVE_OFFSET - relativeOffset
        } else {
            lastLivestreamChunk?.getTimeAheadOfLive(position, nowMs()) ?: 0
        }

        // Ensure min of 0
        return maxOf(0, ahead)
    }

    private fun hasLiveOffset() =
        player.currentLiveOffset != C.TIME_UNSET && player.currentLiveOffset < player.duration
}
