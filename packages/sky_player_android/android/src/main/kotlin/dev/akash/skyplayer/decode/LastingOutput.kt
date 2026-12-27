package dev.akash.skyplayer.decode

import android.media.AudioTrack
import android.os.SystemClock
import android.util.Log
import androidx.media3.exoplayer.audio.AudioTrackAudioOutput
import androidx.media3.exoplayer.audio.ForwardingAudioOutput

/**
 * An output for sound that starts again when Android has paused it.
 *
 * While Android counts an app as "cached", its audio service pauses what the app plays, and what it starts
 * (`PlaybackActivityMonitor.java`, `checkBanPlayer`). A TV that wakes up shows the app a moment before that has come to
 * an end. The film starts at once, its track is paused behind its back, and nobody is told: Media3 would wait for ten
 * seconds for a clock that stands.
 */
internal class LastingOutput(private val output: AudioTrackAudioOutput) : ForwardingAudioOutput(output) {
    private var isWanted = false
    private var lookedAtMs = 0L

    override fun play() {
        isWanted = true
        super.play()
    }

    override fun pause() {
        isWanted = false
        super.pause()
    }

    override fun stop() {
        isWanted = false
        super.stop()
    }

    /** Media3 asks about a hundred times a second while it plays. */
    override fun getPositionUs(): Long {
        val nowMs = SystemClock.elapsedRealtime()
        if (isWanted && nowMs - lookedAtMs >= EVERY_MS) {
            lookedAtMs = nowMs
            if (output.audioTrack.playState == AudioTrack.PLAYSTATE_PAUSED) {
                Log.i(TAG, "Android has paused the sound, so it starts again")
                super.play()
            }
        }
        return super.getPositionUs()
    }

    private companion object {
        const val TAG = "SkyPlayer"
        const val EVERY_MS = 250L
    }
}
