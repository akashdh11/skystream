package dev.akash.skyplayer.net

import androidx.media3.exoplayer.rtsp.SkyRtsp
import java.io.IOException
import java.io.InterruptedIOException
import java.util.concurrent.TimeUnit

/** The numbers of a session. A test shortens them. */
internal class RtspTimes(
    /** For the connection, with every address of the server and a second try. */
    val connectMs: Long = 10_000,
    /** For each answer. */
    val answerMs: Long = 8_000,
    /** For the next piece of media. */
    val silentMs: Long = 8_000,
    /** For so long nobody may read what comes over UDP. The system drops it then. */
    val unreadMs: Long = 4_000,
    /** At the very end of a film silence means that it is over. */
    val quietMs: Long = 1_500,
)

/**
 * What is known of one session with a server: Media3 makes a new one with each `prepare()`. The threads that read
 * its media tell it, and the playback thread asks.
 *
 * It also lets them read only as much as Media3's load control allows, for Media3 itself reads on whatever the buffer
 * holds, and a pause would fill the memory. It is Media3's rule for files (`ProgressiveMediaPeriod`): after each
 * [EACH_BYTES] the reading stops, and [ask] is to ask for more.
 */
internal class RtspSession(
    private val times: RtspTimes,
    private val ask: () -> Unit,
    /** So many bytes of media have come in all. */
    private val onMedia: (Long) -> Unit,
) : SkyRtsp.Reader {
    /** The first thing that went wrong. */
    @Volatile
    var failure: IOException? = null
        private set

    /** Whether the server has said that it plays. */
    @Volatile
    var isPlaying = false
        private set

    /** Whether any media has come. */
    val hasMedia get() = bytes > 0

    @Volatile
    private var bytes = 0L

    /** When the last media came, or when it was due. */
    @Volatile
    private var lastAtMs = 0L

    private val lock = Object()

    /** How much of [EACH_BYTES] has come, and since when nobody may read. */
    private var came = 0

    @Volatile
    private var heldSinceMs: Long? = null

    /** For how long nobody might read before that. */
    private var heldMs = 0L

    /** A clock that stands while nobody may read: what the server says then is heard only later. */
    val clockMs get() = synchronized(lock) { (heldSinceMs ?: nowMs()) - heldMs }

    val isHeld get() = heldSinceMs != null

    /** Whether media should have come by now. */
    val isSilent get() = isQuiet(times.silentMs)

    fun isQuiet(ms: Long = times.quietMs) = isPlaying && !isHeld && nowMs() - lastAtMs > ms

    fun fail(error: IOException): IOException = synchronized(lock) {
        if (failure == null) failure = error
        error
    }

    fun plays() {
        lastAtMs = nowMs()
        isPlaying = true
    }

    /** There is room for more. */
    fun letOn() = synchronized(lock) {
        val sinceMs = heldSinceMs ?: return
        lastAtMs = nowMs()
        heldMs += lastAtMs - sinceMs
        heldSinceMs = null
        lock.notifyAll()
    }

    /** For the session's own line. Nothing of it gets lost while nobody reads: the server waits. */
    fun beforeLine() {
        pass()
    }

    override fun beforePacket() {
        if (pass() > times.unreadMs) throw fail(brokenConnection())
    }

    /** Waits until it may go on, and tells for how many milliseconds that was. */
    private fun pass(): Long = synchronized(lock) {
        val fromMs = heldSinceMs ?: return 0
        try {
            while (isHeld) lock.wait()
        } catch (_: InterruptedException) {
            throw InterruptedIOException()
        }
        nowMs() - fromMs
    }

    override fun onNothing() {
        if (Thread.interrupted()) throw InterruptedIOException()
        if (isSilent) throw fail(silence())
    }

    override fun onPacket(bytes: Int) {
        lastAtMs = nowMs()
        val (all, isFull) = synchronized(lock) {
            this.bytes += bytes
            came += bytes
            val isFull = came >= EACH_BYTES && !isHeld
            if (isFull) {
                came = 0
                heldSinceMs = nowMs()
            }
            this.bytes to isFull
        }
        onMedia(all)
        if (isFull) ask()
    }

    private companion object {
        const val EACH_BYTES = 256 * 1024
    }
}

/** Not Android's clock, which a test may stop: the waiting is done by the real one. */
internal fun nowMs() = TimeUnit.NANOSECONDS.toMillis(System.nanoTime())
