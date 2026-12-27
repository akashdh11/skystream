package dev.akash.skyplayer

import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.util.Log
import java.io.File
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * What the players of the app know of each other's threads. An ExoPlayer that lets go holds up the next one,
 * whoever that belongs to: a TV box has one decoder. And one that is behind with its work may still ask for the
 * audio focus, and take it from a film that somebody has opened meanwhile.
 */
internal class PlaybackThreads {
    /** Those that an open needs. */
    val wanted = mutableSetOf<PlaybackThread>()

    /** Those with an ExoPlayer that hasn't let go yet. */
    val leaving = mutableSetOf<PlaybackThread>()

    /** How far the thread with this id has got, or null where nobody knows. A test says it by itself. */
    var stepsOf: (threadId: Int) -> Long? = { stepsIn(File("/proc/self/task/$it/status")) }
}

/**
 * The thread that the ExoPlayers of one player work on, one after the other. The next one gets it once
 * the one before has let go: two can't draw on one surface. It also waits for those of other players that
 * let go just then, see [PlaybackThreads]; one that plays on holds up nobody.
 *
 * Nobody waits for that on the main thread, where Dart runs too: [onFree] tells of it. (A surface that
 * goes is the exception, see [settle].) A decoder that hangs keeps its thread and its surface. Then
 * [onGivenUp] tells that both are lost, and another thread takes over.
 *
 * All of this is for the main thread.
 */
internal class PlaybackThread(
    private val all: PlaybackThreads,
    private val onFree: () -> Unit,
    private val onGivenUp: () -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private var thread: HandlerThread? = null

    /** Whether an open needs it. Without one it ends as soon as its ExoPlayer has let go. */
    private val isWanted get() = this in all.wanted

    /** Stands for the ExoPlayer that hasn't let go yet. */
    private var leaving: Any? = null
        set(value) {
            field = value
            if (value == null) all.leaving -= this else all.leaving += this
        }

    /** What the last [settle] waited for in vain. */
    private var missed: CountDownLatch? = null

    /** What [watch] calls, as long as somebody watches. */
    private var onHang: (() -> Unit)? = null

    /** Counted down as soon as the thread gets to it. */
    private var sign = CountDownLatch(0)
    private var askedAtMs = 0L

    /** How far it had got when it was last looked at without a sign from it, and since when it stands there. */
    private var steps: Long? = null
    private var standsSinceMs = 0L

    /** Whether it has hung already before anybody let go. */
    private var hasHung = false

    /** Those that were given up. One that gets free after all ends by itself. */
    private val lost = mutableListOf<Thread>()

    /** Whether a decoder hangs still. Its player keeps all that it has buffered. */
    val hasLost: Boolean get() = lost.any(Thread::isAlive)

    /** Whether an ExoPlayer can be built on it. */
    val isFree: Boolean get() = all.leaving.isEmpty()

    /** For the ExoPlayer that is built on it next. */
    val looper: Looper get() = checkNotNull(thread) { "There is no playback thread" }.looper

    fun start() {
        all.wanted += this
        if (thread == null) {
            // The priority is that of Media3's own.
            thread = HandlerThread("SkyPlayer playback", Process.THREAD_PRIORITY_AUDIO).apply { start() }
        }
    }

    /**
     * Has [onHang] called, once, when the thread gives no sign and gets no further for [HANGS_MS]: a decoder
     * that hangs takes the whole ExoPlayer with it. Media3 notices that by the clock, but only while the film
     * plays. While it loads, Media3 waits for ten minutes. It ends with [letGo].
     */
    fun watch(onHang: () -> Unit) {
        this.onHang = onHang
        main.removeCallbacks(look)
        ask()
        main.postDelayed(look, LOOK_MS)
    }

    private fun ask() {
        sign = CountDownLatch(1).also { Handler(looper).post(it::countDown) }
        askedAtMs = SystemClock.uptimeMillis()
        standsSinceMs = askedAtMs
        steps = null
    }

    private val look = object : Runnable {
        override fun run() {
            if (sign.count == 0L) ask() else if (standsFor(HANGS_MS) && isSilentFor(HANGS_MS)) {
                hasHung = true
                onHang?.invoke()
                return
            }
            main.postDelayed(this, LOOK_MS)
        }
    }

    /**
     * Whether the thread gives no sign, for somebody who sees that the film stands still. One that is only slow has
     * its time to let go all the same.
     */
    fun isSilent(): Boolean {
        val stands = standsFor(PATIENCE_MS)
        if (!isSilentFor(PATIENCE_MS)) return false
        if (stands) hasHung = true
        return true
    }

    private fun isSilentFor(limitMs: Long): Boolean {
        if (sign.count == 0L || SystemClock.uptimeMillis() - askedAtMs < limitMs) return false
        // Android may have held up the whole app, and the thread only gets to its work now.
        return !settle(LAST_LOOK_MS)
    }

    /**
     * Whether it has got no further for [limitMs]. On a device with too much to do one new decoder may take longer than
     * that, step by step. The next ExoPlayer would take as long, and then the film would have failed over a decoder that
     * works.
     */
    private fun standsFor(limitMs: Long): Boolean {
        val nowMs = SystemClock.uptimeMillis()
        val steps = thread?.let { all.stepsOf(it.threadId) }
        if (steps != this.steps) {
            // The first time that only says where it is.
            if (this.steps != null) standsSinceMs = nowMs
            this.steps = steps
        }
        return nowMs - standsSinceMs >= limitMs || nowMs - askedAtMs >= AT_MOST_MS
    }

    /**
     * Has the ExoPlayer let go of everything. [release] doesn't wait for that. Until it is done, the
     * thread isn't free.
     */
    fun letGo(release: () -> Unit) {
        onHang = null
        main.removeCallbacks(look)
        val playback = Handler(looper)
        release()
        val old = Any()
        leaving = old
        // It runs behind all that the release has put on the thread.
        playback.post { main.post { if (leaving === old) hasLetGo() } }
        main.postAtTime(::giveUp, old, SystemClock.uptimeMillis() + if (hasHung) 0 else PATIENCE_MS)
    }

    private fun hasLetGo() {
        main.removeCallbacksAndMessages(leaving)
        leaving = null
        if (!isWanted) quit()
        tellFree()
    }

    /** Several may have waited. */
    private fun tellFree() {
        for (each in all.wanted.toList()) if (isFree && each.isWanted) each.onFree()
    }

    private fun giveUp() {
        Log.w(TAG, "A decoder hangs. Its thread is left to itself")
        leaving = null
        thread?.let(lost::add)
        quit()
        onGivenUp()
        if (isWanted) start()
        tellFree()
    }

    /**
     * Waits until the thread has done what it was given so far, for at most [limitMs]. That holds up the
     * whole app, and is only for a surface that goes: a decoder that still draws on it then is a crash.
     * A thread that hangs costs that time once, however many surfaces go.
     *
     * @return whether it was done in that time
     */
    fun settle(limitMs: Long): Boolean {
        if (missed?.count == 1L) return false
        missed = null
        val playback = Handler(thread?.looper ?: return true)
        val done = CountDownLatch(1)
        if (!playback.post(done::countDown) || done.await(limitMs, TimeUnit.MILLISECONDS)) return true
        missed = done
        return false
    }

    /** Ends the thread, once the last ExoPlayer has let go. */
    fun end() {
        all.wanted -= this
        if (leaving == null) quit()
    }

    /** What the thread still has to do, it does. */
    private fun quit() {
        thread?.quitSafely()
        thread = null
        missed = null
        hasHung = false
    }

    private companion object {
        const val TAG = "SkyPlayer"

        /** A decoder that takes longer hangs. */
        const val PATIENCE_MS = 5_000L

        /** While it plays it has longer: a weak device may take some seconds to make a decoder. */
        const val HANGS_MS = 10_000L

        /** Without a sign for this long it hangs, even if it does something: it may go round in a circle. */
        const val AT_MOST_MS = 30_000L
        const val LOOK_MS = 2_500L
        const val LAST_LOOK_MS = 100L
    }
}

/**
 * How often a thread has been switched off and on, by what Linux says of it in [status]. Null when it says nothing. In a
 * call that never comes back that stays as it is. The thread's stack would say as much, but to read it Android has to stop
 * the thread, and on a busy device the main thread would wait for that.
 */
internal fun stepsIn(status: File): Long? = try {
    status.useLines { lines ->
        lines.filter { "ctxt_switches:" in it }.mapNotNull { it.substringAfter(':').trim().toLongOrNull() }
            .toList().takeIf { it.isNotEmpty() }?.sum()
    }
} catch (_: IOException) {
    null
}
