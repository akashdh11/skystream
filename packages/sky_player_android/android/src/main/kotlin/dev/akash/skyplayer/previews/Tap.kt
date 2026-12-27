package dev.akash.skyplayer.previews

import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.util.ConditionVariable
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.errors.causes
import dev.akash.skyplayer.errors.first
import java.io.IOException
import java.io.InterruptedIOException
import java.net.SocketTimeoutException
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock
import okhttp3.Call
import okhttp3.OkHttpClient

private const val TAG = "SkyPlayer"

/** Whoever reads through a [Tap] that is shut. */
internal class TapShut : IOException("No more is read for the pictures on the seek bar")

/** Whoever asks for more through a [Tap] while nobody waits for a picture. */
private class NobodyWaits : IOException("Nobody waits for a picture on the seek bar")

/**
 * All that is read for the pictures on the seek bar goes through here, and [shut] ends it: for good, and also where a
 * server has fallen silent in the middle of an answer. Media3 alone would wait for that, and hold the connection for
 * up to 15 s.
 *
 * It also shuts by itself, at the first thing that goes wrong: a host that refuses these requests, or can't answer
 * them, is not asked again. Nor is one that only still counts what was broken off for the picture before, and would have
 * room a moment later. It counts the last one just as long when the viewer lets go of the bar, and would refuse the film.
 */
internal class Tap(
    /** Told on the thread that reads, before Media3 hears of the failure. */
    private val whenFailed: () -> Unit = {},
) {
    /** Guards what follows, so that nobody is interrupted behind the reading. */
    private val lock = Any()
    private val readers = mutableSetOf<Thread>()

    /** The last ones, over or not. One that is over isn't harmed by a cancel. */
    private val calls = ArrayDeque<Call>()

    /** Those that Media3 hasn't closed. */
    private val opened = mutableSetOf<Tapped>()

    @Volatile
    private var isShut = false

    /** Open while somebody waits for a picture, and once it is shut. */
    private val mayRead = ConditionVariable().apply { open() }

    /** How often nobody waited any more. */
    @Volatile
    private var rests = 0

    /** Whether the way to the film has failed here. */
    @Volatile
    var hasFailed = false
        private set

    /**
     * A picture is wanted, or nobody waits for one any more. Media3's player keeps its answer open when it has shown its
     * picture, for as long as it stands there: the server sends on until all between the two is full, and counts a
     * connection that the film may need. So each answer is let go of here. Who reads waits, and is asked for the rest only
     * if the next picture needs it.
     */
    fun picture(isWanted: Boolean) {
        val (calls, sources) = synchronized(lock) {
            if (isWanted || isShut) {
                mayRead.open()
                return
            }
            mayRead.close()
            rests++
            calls.toList().also { calls.clear() } to opened.toList()
        }
        calls.forEach(Call::cancel)
        sources.forEach(Tapped::letGo)
    }

    fun shut() {
        val open = synchronized(lock) {
            isShut = true
            mayRead.open()
            // Cronet waits in a way that this ends. OkHttp does so only until the answer begins.
            readers.forEach(Thread::interrupt)
            calls.toList().also { calls.clear() }
        }
        open.forEach(Call::cancel)
    }

    fun over(sources: DataSource.Factory) = DataSource.Factory { Tapped(sources.createDataSource()) }

    /** The same client, but its requests end with this. */
    fun over(client: OkHttpClient): OkHttpClient = client.newBuilder().apply {
        interceptors().add(0) { chain ->
            hold(chain.call())
            chain.proceed(chain.request())
        }
    }.build()

    private fun hold(call: Call) = synchronized(lock) {
        if (isShut) throw TapShut()
        if (!mayRead.isOpen) throw NobodyWaits()
        if (calls.size == MOST_CALLS) calls.removeFirst()
        calls.addLast(call)
    }

    private inline fun <T> reading(read: () -> T): T {
        val reader = Thread.currentThread()
        synchronized(lock) {
            if (isShut) throw TapShut()
            readers += reader
        }
        try {
            return read()
        } finally {
            synchronized(lock) { readers -= reader }
        }
    }

    private inline fun unlessElsewhere(wait: () -> Unit) = try {
        wait()
    } catch (_: InterruptedException) {
        // Media3 goes elsewhere in the film.
        throw InterruptedIOException()
    }

    /**
     * Waits until somebody waits for a picture, and tells whether that took any time. Mostly that one is elsewhere, and
     * Media3 is about to break off who reads here: the seek only comes a moment behind the wish.
     */
    private fun awaitPicture(): Boolean {
        if (mayRead.isOpen) return false
        unlessElsewhere {
            mayRead.block()
            if (!isShut) Thread.sleep(A_MOMENT_MS)
        }
        return true
    }

    private fun failed(e: IOException) {
        val isAskedFor = e.causes().any(::isEndOfWaiting)
        if (isShut || isAskedFor || DataSourceException.isCausedByPositionOutOfRange(e)) return
        hasFailed = true
        isShut = true
        mayRead.open()
        // Without its words: they hold the address.
        val answer = e.first<InvalidResponseCodeException>()?.let { "the host answers ${it.responseCode}" }
        Log.i(TAG, "No more pictures for the seek bar: ${answer ?: (e.cause ?: e).javaClass.name}")
        whenFailed()
    }

    /** Media3 interrupts a load that it no longer needs, as at each seek. */
    private fun isEndOfWaiting(e: Throwable) = e is InterruptedIOException && e !is SocketTimeoutException

    private inner class Tapped(private val source: DataSource) : DataSource by source {
        /** Held by whoever is at work on [source]: Media3's loader, or who lets go of its answer. Guards what follows. */
        private val atWork = ReentrantLock()

        /** What Media3 has asked for, and how much of that it has. */
        private lateinit var wanted: DataSpec
        private var has = 0L

        /** How much there is, or [C.LENGTH_UNSET]. */
        private var all = C.LENGTH_UNSET.toLong()

        /** Whether [source] is, or has tried. */
        private var isOpen = false

        override fun open(dataSpec: DataSpec): Long = working {
            synchronized(lock) { opened += this }
            wanted = dataSpec
            has = 0
            ask(dataSpec).also { all = it }
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int = working {
            if (has == all) return@working C.RESULT_END_OF_INPUT
            if (!isOpen) {
                if (!it) unlessElsewhere { Thread.sleep(A_MOMENT_MS) }
                ask(wanted.subrange(has))
            }
            source.read(buffer, offset, length).also { if (it > 0) has += it }
        }

        private fun ask(spec: DataSpec): Long {
            isOpen = true
            return source.open(spec)
        }

        /**
         * Does [work] while somebody waits for a picture, and anew if that was over in the middle of it. It hears whether
         * it had to wait ([awaitPicture]).
         */
        private inline fun <T> working(work: (Boolean) -> T): T {
            while (true) {
                val before = rests
                val hasWaited = awaitPicture()
                try {
                    return atWork.withLock { reading { work(hasWaited) } }
                } catch (e: IOException) {
                    if (before == rests || isShut || isEndOfWaiting(e)) {
                        failed(e)
                        throw e
                    }
                    atWork.withLock(::end)
                } finally {
                    // Its answer may have been cancelled meanwhile, also where somebody waits again by now.
                    if (before != rests || !mayRead.isOpen) letGo()
                }
            }
        }

        /** Ends the answer. Who is at work does that themselves, as soon as they are done. */
        fun letGo() {
            if (!atWork.tryLock()) return
            try {
                end()
            } finally {
                atWork.unlock()
            }
        }

        private fun end() {
            if (isOpen) DataSourceUtil.closeQuietly(source)
            isOpen = false
        }

        override fun close() {
            synchronized(lock) { opened -= this }
            atWork.withLock(::end)
        }

        /**
         * Nobody hears of these bytes. All players of an app share Media3's one bandwidth meter, and small parts of the
         * film would soon push out all that the film itself has measured, by which it chooses its quality.
         */
        override fun addTransferListener(transferListener: TransferListener) = Unit

        /** Kotlin passes on only what an interface leaves open, and this has a body there. */
        override fun getResponseHeaders(): Map<String, List<String>> = source.responseHeaders
    }

    private companion object {
        /** Never as many run at once: a playlist, and a segment that it names. */
        const val MOST_CALLS = 4

        /** Until a seek has come from the thread that asks for a picture to the one that loads. */
        const val A_MOMENT_MS = 250L
    }
}
