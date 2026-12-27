package dev.akash.skyplayer.session

import androidx.media3.common.Player
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage

/** How far a remote's or a headset's skip goes. On Apple's devices it is the same. */
internal const val SKIP_MS = 10_000L

/** What the system may ask for. What a [SystemView] leaves out has no button anywhere, and does nothing. */
internal enum class Button { PLAY_PAUSE, REPLAY, SEEK, NEXT, PREVIOUS, STOP }

/**
 * What the system hears of a player: the lock screen, a headset, a watch, the car, a TV's remote. It is what
 * Dart hears of it, in the system's words, and without an address: from here none can get out.
 */
internal data class SystemView(
    val openId: Long,
    /** One of Media3's. */
    val state: Int,
    val plays: Boolean,
    val title: String?,
    /** The second line. */
    val line: String?,
    /** Null where there is none or nobody knows it. Then the system draws no bar. */
    val lengthMs: Long?,
    val isLive: Boolean,
    val rate: Float,
    val buttons: Set<Button>,
)

/**
 * | The port's state | The system reads |
 * |---|---|
 * | opening, buffering | buffering, or paused where it is |
 * | ready | playing or paused |
 * | ended | stopped, at the end |
 * | failed, idle | nothing |
 */
internal fun systemViewOf(now: SnapshotMessage, metadata: MediaMetadataMessage?) = SystemView(
    openId = now.openId,
    state = when (now.state) {
        PlaybackStateMessage.IDLE, PlaybackStateMessage.FAILED -> Player.STATE_IDLE
        PlaybackStateMessage.OPENING, PlaybackStateMessage.BUFFERING -> Player.STATE_BUFFERING
        PlaybackStateMessage.READY -> Player.STATE_READY
        PlaybackStateMessage.ENDED -> Player.STATE_ENDED
    },
    // After a failure the next press of Play/Pause is Play: Media3 turns this around.
    plays = !now.paused && now.state != PlaybackStateMessage.FAILED,
    title = metadata?.title,
    line = metadata?.subtitle,
    lengthMs = lengthOf(now, metadata),
    isLive = now.isLive,
    rate = now.rate.toFloat(),
    buttons = buttonsOf(now, metadata),
)

/** As the engine knows it, or else as the app says. One that the position has passed is wrong. */
private fun lengthOf(now: SnapshotMessage, metadata: MediaMetadataMessage?): Long? {
    if (now.isLive) return null
    val lengthMs = if (now.durationMs > 0) now.durationMs else metadata?.durationMs ?: 0
    return lengthMs.takeIf { it > 0 && it >= now.positionMs }
}

private fun buttonsOf(now: SnapshotMessage, metadata: MediaMetadataMessage?): Set<Button> = buildSet {
    if (now.state == PlaybackStateMessage.IDLE) return@buildSet
    // Also after a failure: it is how the notification goes away.
    add(Button.STOP)
    if (metadata?.hasNext == true) add(Button.NEXT)
    if (metadata?.hasPrevious == true) add(Button.PREVIOUS)
    if (now.state == PlaybackStateMessage.FAILED) {
        // The app has another source, or opens this one again.
        add(Button.PLAY_PAUSE)
        return@buildSet
    }
    if (now.isSeekable && metadata?.canSeek != false) add(Button.SEEK)
    if (now.state != PlaybackStateMessage.ENDED) {
        add(Button.PLAY_PAUSE)
    } else if (now.isSeekable) {
        // Play at the end begins again. Where that can't be, it would do nothing.
        add(Button.PLAY_PAUSE)
        add(Button.REPLAY)
    }
}
