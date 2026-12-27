package dev.akash.skyplayer

import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector

/**
 * Has Media3 make a run of seeks fast, or no longer: without the sound, and with the newest of the seeks
 * that came while it was still at one.
 *
 * It takes a seek for done when a picture is about to be drawn, and with tunneling nobody tells it of that:
 * the second seek of a run would wait until the run is over (`MediaCodecVideoRenderer.onProcessedTunneledBuffer`).
 * There each seek is made as it comes.
 */
internal fun ExoPlayer.scrub(on: Boolean) {
    val isTunneled = (trackSelectionParameters as? DefaultTrackSelector.Parameters)?.tunnelingEnabled == true
    isScrubbingModeEnabled = on && !isTunneled
}
