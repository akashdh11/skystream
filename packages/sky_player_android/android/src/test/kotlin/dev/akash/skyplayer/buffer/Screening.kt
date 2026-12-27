package dev.akash.skyplayer.buffer

import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.test.utils.FakeClock
import androidx.media3.test.utils.FakeRenderer
import androidx.media3.test.utils.TestExoPlayerBuilder
import androidx.test.core.app.ApplicationProvider
import java.util.concurrent.CountDownLatch
import java.util.concurrent.locks.LockSupport
import org.robolectric.Shadows.shadowOf

/**
 * Media3's own player on a made-up clock that runs as fast as it can: five minutes of film take a
 * part of a second. Only what is drawn and heard is missing.
 */
internal class Screening(loadControl: LoadControl) : AutoCloseable {
    val clock = FakeClock(true)
    val player: ExoPlayer = TestExoPlayerBuilder(ApplicationProvider.getApplicationContext())
        .setClock(clock)
        .setLoadControl(loadControl)
        .setRenderers(Patient(C.TRACK_TYPE_VIDEO), Patient(C.TRACK_TYPE_AUDIO))
        .build()

    /** How often the picture stood still for want of data. */
    var stalls = 0
        private set

    init {
        player.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_BUFFERING && player.playWhenReady) stalls++
            }
        })
    }

    /** Loads until the loader rests. */
    fun fill(source: MediaSource) {
        player.setMediaSource(source)
        player.prepare()
        until("the first fill") { player.playbackState == Player.STATE_READY && !player.isLoading }
    }

    /**
     * Plays to the end, and takes each of [steps] at its second of the film. The player stands
     * still for them, or it would be seconds further by the time that this thread gets to act.
     */
    fun playToTheEnd(vararg steps: Pair<Int, () -> Unit>) {
        var goesOn = CountDownLatch(1)
        try {
            for ((second, step) in steps) {
                val isThere = CountDownLatch(1)
                val isDone = CountDownLatch(1)
                player.createMessage { _, _ ->
                    isThere.countDown()
                    isDone.await()
                }.setPosition(second * 1000L).send()
                player.play()
                goesOn.countDown()
                goesOn = isDone
                until("second $second") { isThere.count == 0L }
                step()
            }
            player.play()
            goesOn.countDown()
            until("the end") { player.playbackState == Player.STATE_ENDED }
        } finally {
            // A step that fails must not leave the player waiting for it, or nobody can release it.
            goesOn.countDown()
        }
    }

    private fun until(what: String, condition: () -> Boolean) {
        val end = System.nanoTime() + 60_000_000_000
        while (!condition()) {
            player.playerError?.let { throw it }
            check(System.nanoTime() < end) { "Waited a minute for $what" }
            shadowOf(Looper.getMainLooper()).idle()
            LockSupport.parkNanos(20_000)
        }
    }

    override fun close() = player.release()

    /**
     * The clock doesn't wait for Media3's loader, which has a thread of its own. While there is
     * nothing to show, each round takes some real time, or minutes pass before a busy Mac gets to it.
     */
    private class Patient(type: Int) : FakeRenderer(type) {
        override fun isReady() = super.isReady().also { if (!it) LockSupport.parkNanos(100_000) }
    }
}
