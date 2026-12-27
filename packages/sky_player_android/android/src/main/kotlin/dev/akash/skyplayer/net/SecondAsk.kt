package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.errors.TURNED_AWAY
import dev.akash.skyplayer.errors.first
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.errors.isCancelled
import java.io.IOException
import java.io.InterruptedIOException
import java.net.SocketTimeoutException
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.ScheduledThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** A third of the time after which a silent connection is given up ([TIMEOUT_MS]). */
private const val PATIENCE_MS = 5_000L
private const val PIECE_BYTES = 16 shl 10

/** Within so long a server that still counted a connection of ours lets the next one in. One that has had enough doesn't. */
private const val LETS_IN_MS = 5_000L

/** So much shows that a new connection has helped. */
private const val MUCH_BYTES = 8L shl 20

/**
 * A way to a server for one request at a time, and how another thread ends that for the one that waits there. Without a
 * [hangUp] that is by an interrupt, as what waits in Cronet needs it. [onCut] follows when it is ended as silent.
 */
internal class Asker(val source: HttpDataSource, private val hangUp: (() -> Unit)? = null, val onCut: () -> Unit = {}) {
    fun hangUp(waiter: Thread) = hangUp?.invoke() ?: waiter.interrupt()

    /** The thread that waited goes on, and may still have the sign that it was to stop. */
    fun forgetsTheSign() {
        if (hangUp == null) Thread.interrupted()
    }
}

/** What a film's server has needed so far. One for all that is asked of it in an open. */
internal class Pauses(
    val leastMs: Long = PATIENCE_MS,
    private val nowMs: () -> Long = { System.nanoTime() / 1_000_000 },
) {
    private var answerMs = 0L
    private var pauseMs = 0L

    /** Whether a second request does nothing there but harm: it was refused. */
    @Volatile
    var takesOne = false

    /** What it said then, if that was a number. */
    @Volatile
    var refusal: Int? = null

    /** Whether it has refused a second request with a number that says nothing of OkHttp, which that goes over. A 403 may. */
    @Volatile
    var takesOkHttp = false

    /** How often it has sent something of the film. */
    @Volatile
    private var answers = 0

    /**
     * Whether it takes one connection. Other numbers are about the second request itself, and the first one is the only one
     * that can still go on then. A 403 is that too, from a link that is good for one request, until there was a second answer.
     */
    val refusesTwo get() = refusal.let { it in TURNED_AWAY && (it != 403 || answers > 1) }

    /** The number with which it refused a request right after another one of ours was over, and when. */
    private var suspicion: Pair<Int, Long>? = null

    /**
     * The server has said [status] to a request right after another one of ours was over, and may still have counted that.
     * If it lets the next one in soon ([answered]), it takes one connection, and a second request isn't needed to find that
     * out. It may also have had enough of us, or of everybody. A 403 may be about the request.
     */
    @Synchronized
    fun wasRefusedAfterOne(status: Int) {
        if (status != 403 && status in TURNED_AWAY) suspicion = status to nowMs()
    }

    /** How often a silent connection was ended for the next one since that helped last, and what has come by it since. */
    private var cuts = 0
    private var cameBytes = 0L

    /** How often in all. A server that needs it again rests now and then, and gets twice the time for good. */
    private var allCuts = 0

    /** How often it is looked at. */
    val lookMs get() = leastMs / 10

    /** For so long it may be silent. Whoever needs seven seconds for an answer needs them for the second one, too. */
    @Synchronized
    fun patienceMs(hasAnswered: Boolean) = maxOf(leastMs, 2 * if (hasAnswered) pauseMs else answerMs)

    /**
     * After so long a silent connection ends for the next one, where the server [refusesTwo]. Each further time it is twice
     * as long, for it may only be slow, and until its answer it is that more often than not.
     */
    @Synchronized
    fun cutMs(hasAnswered: Boolean) = patienceMs(hasAnswered) shl if (hasAnswered) cuts else cuts + 1

    @Synchronized
    fun answered() {
        answers++
        val (status, atMs) = suspicion ?: return
        suspicion = null
        if (nowMs() - atMs > LETS_IN_MS) return
        refusal = status
        takesOne = true
    }

    @Synchronized
    fun cut() {
        cuts++
        allCuts++
        cameBytes = 0
    }

    @Synchronized
    fun came(bytes: Int) {
        cameBytes += bytes
        if (cameBytes >= MUCH_BYTES) cuts = minOf(cuts, if (allCuts > 1) 1 else 0)
    }

    /** It was silent for [ms], and went on by itself. */
    @Synchronized
    fun ended(ms: Long, hasAnswered: Boolean) {
        if (hasAnswered) pauseMs = maxOf(pauseMs, ms) else answerMs = maxOf(answerMs, ms)
    }
}

/**
 * Notices sooner that a server has fallen silent. A connection can die without a sign of it, and a server can forget a
 * request: that costs [TIMEOUT_MS] each time, which is more of a film than most devices hold. But a server that says
 * nothing may also be slow, or send in bursts. So the same is asked for on a connection beside the one that waits, and
 * the one that gives it first is read on. That is desktop's rule (`mpv-silence.patch`). It is never a connection that
 * both share, as they would with HTTP/2: that one may be what is dead.
 *
 * Many servers take one connection, and refuse the second one. There the silent one ends first ([Pauses.cutMs]), as if its
 * own time were over, and whoever reads the film asks for the rest of it.
 *
 * Nobody hears of a second request that comes to nothing. It is for a film: what has no length can't go on from its
 * middle. Whoever doesn't read, for there is enough, has nobody to wait for. What the film can do without ([Spare]) is given
 * up instead.
 */
internal class SecondAsk(
    private val pauses: Pauses,
    /** Whether the server may be asked twice at all. */
    private val mayAsk: () -> Boolean,
    /** Whether the server may still count a connection of ours that is over. */
    private val mayStillCount: (Uri) -> Boolean,
    private val asker: () -> Asker,
    /** The same way over a connection of its own. */
    private val beside: () -> Asker,
) : HttpDataSource {
    private val lock = Object()
    private val listeners = CopyOnWriteArrayList<TransferListener>()

    // For whoever reads.
    private var now = asker()
    private var piece = NOTHING
    private var pieceAt = 0
    private var pieceTo = 0
    private var looks: ScheduledFuture<*>? = null

    // Guarded by the lock.
    private var spec: DataSpec? = null
    private var hasAnswered = false

    /** What is still to come of the answer, if it says so, and how much of it has come. */
    private var leftBytes = C.LENGTH_UNSET.toLong()
    private var gotBytes = 0L

    private var waiter: Thread? = null
    private var waitsSinceMs = 0L

    /** Whether the one that waits is ended as silent. */
    private var isCut = false

    /** When a second request came to nothing. */
    private var lostAtMs = 0L
    private var second: Second? = null

    override fun open(dataSpec: DataSpec): Long {
        piece = NOTHING
        pieceAt = 0
        pieceTo = 0
        synchronized(lock) {
            spec = dataSpec
            isCut = false
            hasAnswered = false
            leftBytes = C.LENGTH_UNSET.toLong()
            gotBytes = 0
        }
        looks?.cancel(false)
        looks = LOOKS.scheduleWithFixedDelay(::look, pauses.lookMs, pauses.lookMs, TimeUnit.MILLISECONDS)
        val isAfterOne = mayStillCount(dataSpec.uri)
        val length = try {
            waitsFor({ now.source.open(dataSpec) }, { it.length })
        } catch (e: InvalidResponseCodeException) {
            if (isAfterOne) pauses.wasRefusedAfterOne(e.responseCode)
            throw e
        }
        synchronized(lock) {
            hasAnswered = true
            leftBytes = length
        }
        pauses.answered()
        return length
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        val count = if (pieceAt < pieceTo) give(buffer, offset, length)
        else waitsFor({ now.source.read(buffer, offset, length) }, { give(buffer, offset, length) })
        if (count != C.RESULT_END_OF_INPUT) synchronized(lock) {
            gotBytes += count
            if (leftBytes != C.LENGTH_UNSET.toLong()) leftBytes -= count
            if (pauses.refusesTwo) pauses.came(count)
        }
        return count
    }

    private fun give(buffer: ByteArray, offset: Int, length: Int): Int {
        val count = minOf(length, pieceTo - pieceAt)
        piece.copyInto(buffer, offset, pieceAt, pieceAt + count)
        pieceAt += count
        return count
    }

    /** What [first] gives, or, where a second request has it sooner, [other]. */
    private inline fun <T> waitsFor(first: () -> T, other: (Second) -> T): T {
        synchronized(lock) {
            waiter = Thread.currentThread()
            waitsSinceMs = nowMs()
        }
        val got = try {
            first()
        } catch (e: IOException) {
            return other(insteadOf(e))
        }
        // It may have come in the very moment in which the second one had it.
        return hasIt()?.let(other) ?: got
    }

    /** The first one goes on. Null, unless the second has just ended it. */
    private fun hasIt(): Second? {
        val second = synchronized(lock) {
            waiter = null
            // It has come in that very moment. If its connection is over all the same, the next read hears of it.
            wasCut()
            val ms = nowMs() - waitsSinceMs
            if (ms >= pauses.lookMs && second?.hasWon != true) pauses.ended(ms, hasAnswered)
            second ?: return null
        }
        if (second.hasWon) return takes(second)
        letGo()
        return null
    }

    /** The first one has failed with [error], because the second one has it, or by itself. */
    private fun insteadOf(error: IOException): Second {
        val second = synchronized(lock) {
            if (wasCut()) {
                waiter = null
                startAfresh()
                val type = if (hasAnswered) HttpDataSourceException.TYPE_READ else HttpDataSourceException.TYPE_OPEN
                throw HttpDataSourceException.createForIOException(SocketTimeoutException(), checkNotNull(spec), type)
            }
            val second = second
            // Whoever goes elsewhere has ended both. And one that was silent for all of its time isn't waited for any longer.
            if (second == null || !second.hasWon && (isCancelled(error) || error.has<SocketTimeoutException>())) null
            else second.also { await(it, error) }
        }
        if (second?.hasWon == true) return takes(second)
        synchronized(lock) { waiter = null }
        letGo()
        throw error
    }

    /** Whether the one that waited was [cut]. That is over with this, and so is the sign for it. */
    private fun wasCut(): Boolean = isCut.also {
        isCut = false
        if (it) now.forgetsTheSign()
    }

    /** What was silent may be the connection, so the next request gets another. */
    private fun startAfresh() {
        now.onCut()
        DataSourceUtil.closeQuietly(now.source)
        now = asker().also { listeners.forEach(it.source::addTransferListener) }
    }

    /** There are servers that end the first connection for the second one. That one has as long as the first had. */
    private fun await(second: Second, error: IOException) {
        // Nobody has to be called back from the first one any more.
        waiter = null
        try {
            while (!second.isOver) {
                val leftMs = second.sinceMs + pauses.patienceMs(hasAnswered) - nowMs()
                if (leftMs <= 0) return
                lock.wait(leftMs)
            }
        } catch (_: InterruptedException) {
            this.second = null
            second.end()
            throw InterruptedIOException().apply { initCause(error) }
        }
    }

    private fun takes(second: Second): Second {
        synchronized(lock) {
            waiter = null
            this.second = null
            // It may be the sign that the first one was to end by.
            now.forgetsTheSign()
        }
        DataSourceUtil.closeQuietly(now.source)
        now = second.asker
        piece = second.piece
        pieceAt = 0
        pieceTo = second.count
        return second
    }

    private fun letGo() {
        val old = synchronized(lock) { second.also { second = null } }
        old?.end()
    }

    /** On a thread of its own, now and then. */
    private fun look() {
        synchronized(lock) {
            val spec = spec
            if (waiter == null || second != null || spec == null || isCut) return
            // It sends the film from its start, and Media3 reads through that up to the place, all of it inside `open`.
            if (!hasAnswered && now.source.responseCode > 0) waitsSinceMs = nowMs()
            if (spec.customData == Spare) {
                if (nowMs() - waitsSinceMs >= pauses.leastMs) endsFirst()
                return
            }
            // A channel, or a server that doesn't say how much there is.
            if (hasAnswered && leftBytes <= 0) return
            if (pauses.takesOne) {
                if (pauses.refusesTwo && nowMs() - waitsSinceMs >= pauses.cutMs(hasAnswered)) cut()
                return
            }
            if (!mayAsk()) return
            // After one that came to nothing the first has as long again.
            if (nowMs() - maxOf(waitsSinceMs, lostAtMs) < pauses.patienceMs(hasAnswered)) return
            second = Second(if (hasAnswered) spec.subrange(gotBytes, leftBytes) else spec, allBytes()).also(Second::begin)
        }
    }

    private fun cut() {
        pauses.cut()
        endsFirst()
    }

    private fun endsFirst() {
        isCut = true
        waiter?.let(now::hangUp)
    }

    private fun allBytes(): Long? = if (hasAnswered) now.source.saysBytes() else null

    private fun HttpDataSource.says(name: String) = responseHeaders[name]?.firstOrNull()

    /** How large the file is, as far as the answer says it. */
    private fun HttpDataSource.saysBytes(): Long? {
        says("Content-Range")?.let { return it.substringAfterLast('/').toLongOrNull() }
        return if (responseCode == 200) says("Content-Length")?.toLongOrNull() else null
    }

    /** Whether it is the part from [place] on, of a file of [allBytes]. What it doesn't say is taken for right. */
    private fun HttpDataSource.isOf(place: Long, allBytes: Long?): Boolean {
        val from = says("Content-Range")?.substringAfter(' ')?.substringBefore('-')?.toLongOrNull()
        val bytes = saysBytes()
        return (from == null || from == place) && (allBytes == null || bytes == null || bytes == allBytes)
    }

    private inner class Second(private val spec: DataSpec, private val allBytes: Long?) {
        val asker = beside().also { listeners.forEach(it.source::addTransferListener) }
        val piece = ByteArray(PIECE_BYTES)
        var count = 0
        var length = 0L

        /** Whether it has the first bytes of what is missing, or never will. */
        @Volatile
        var isOver = false

        @Volatile
        var hasWon = false
        val sinceMs = nowMs()
        private var isUnwanted = false
        private lateinit var worker: Thread

        fun begin() {
            worker = thread(name = "SkyPlayer second", isDaemon = true, block = ::work)
        }

        private fun work() {
            val hasIt = try {
                length = asker.source.open(spec)
                val isSame = asker.source.isOf(spec.position, allBytes)
                if (isSame) count = asker.source.read(piece, 0, piece.size)
                isSame && count > 0
            } catch (e: IOException) {
                val refusal = e.first<InvalidResponseCodeException>()?.responseCode
                if (refusal != null) {
                    pauses.refusal = refusal
                    if (refusal != 403) pauses.takesOkHttp = true
                }
                if (refusal != null || e.has<WholeFileInstead>()) pauses.takesOne = true
                false
            } catch (_: RuntimeException) {
                false
            } catch (_: OutOfMemoryError) {
                false
            }
            synchronized(lock) {
                hasWon = hasIt && !isUnwanted
                isOver = true
                if (hasWon) {
                    waiter?.let(now::hangUp)
                } else if (second === this) {
                    second = null
                    lostAtMs = nowMs()
                }
                lock.notifyAll()
            }
            if (!hasWon) DataSourceUtil.closeQuietly(asker.source)
        }

        fun end() {
            val isUsed = synchronized(lock) {
                isUnwanted = true
                hasWon
            }
            // One that nobody takes any more is closed here.
            if (isUsed) DataSourceUtil.closeQuietly(asker.source) else asker.hangUp(worker)
        }
    }

    override fun close() {
        looks?.cancel(false)
        looks = null
        letGo()
        now.source.close()
    }

    override fun addTransferListener(transferListener: TransferListener) {
        if (transferListener !in listeners) listeners += transferListener
        now.source.addTransferListener(transferListener)
    }

    override fun getUri(): Uri? = now.source.uri

    override fun getResponseCode() = now.source.responseCode

    override fun getResponseHeaders(): Map<String, List<String>> = now.source.responseHeaders

    // Whoever makes a source gives it all of its headers.
    override fun setRequestProperty(name: String, value: String) = throw UnsupportedOperationException()

    override fun clearRequestProperty(name: String) = throw UnsupportedOperationException()

    override fun clearAllRequestProperties() = throw UnsupportedOperationException()

    private companion object {
        val NOTHING = ByteArray(0)

        fun nowMs() = System.nanoTime() / 1_000_000

        /** Its thread ends when nobody reads a film any more. */
        val LOOKS = ScheduledThreadPoolExecutor(1) { Thread(it, "Second look").apply { isDaemon = true } }.apply {
            removeOnCancelPolicy = true
            setKeepAliveTime(1, TimeUnit.SECONDS)
            allowCoreThreadTimeOut(true)
        }
    }
}
