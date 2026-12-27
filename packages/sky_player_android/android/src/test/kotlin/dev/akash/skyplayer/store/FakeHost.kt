package dev.akash.skyplayer.store

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.errors.Outage
import java.io.File
import java.io.IOException
import java.util.concurrent.ConcurrentLinkedDeque
import java.util.concurrent.CopyOnWriteArrayList
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue

/** A film that lies on a server, and all that the server may do. No two of its places nearby look alike. */
internal open class FakeHost(val filmBytes: Long) : DataSource.Factory {
    /** How large it says that the film is. */
    open val says get() = filmBytes

    private val lock = Object()

    /** The film's byte at [place]. */
    open fun at(place: Long): Byte = byteAt(place)

    /** By what it says that a file is still the same. */
    @Volatile
    var mark = "\"1a2b\""

    @Volatile
    var changed: String? = null

    /** What time it is there. */
    @Volatile
    var date: String? = null

    /** How many bytes it was asked for, where somebody has said so. */
    val askedBytes = CopyOnWriteArrayList<Long>()

    /** From where on it was asked, in this order. */
    val asked = CopyOnWriteArrayList<Long>()

    /** All that was asked for only if the film is still the same. */
    val conditions = CopyOnWriteArrayList<String>()

    /** What happens while a connection is closed. */
    @Volatile
    var whenClosed: () -> Unit = {}

    /** What it says to the next requests in place of the film. */
    val refusals = ConcurrentLinkedDeque<IOException>()

    /** The same, once a connection has broken. */
    val refusalsThen = ConcurrentLinkedDeque<IOException>()

    /** Where the connection breaks, once at each. */
    val breaksAt = ConcurrentLinkedDeque<Long>()

    /** What whoever reads there hears. */
    @Volatile
    var breaksWith: () -> IOException = { IOException("Connection reset") }

    /** Where it falls silent, and only somebody who hangs up gets out of it. */
    @Volatile
    var silentAt = Long.MAX_VALUE

    /** Where it says that there is no more. */
    @Volatile
    var endsAt = Long.MAX_VALUE

    /** So long it takes to answer, and to send 64 KiB. */
    @Volatile
    var answersAfterMs = 0L

    @Volatile
    var pieceMs = 0L

    /** Up to where in the film it gives anything as yet. */
    @Volatile
    var gives = Long.MAX_VALUE
        set(value) {
            field = value
            synchronized(lock) { lock.notifyAll() }
        }

    /** The same for whoever asks for the film from its start. */
    @Volatile
    var startGives = Long.MAX_VALUE

    /** How many connections were open at the same time, at most. */
    @Volatile
    var mostOpen = 0
    private val connections = mutableListOf<Connection>()

    /** One that is opened again without a close counts twice, and for good. */
    val openNow get() = synchronized(lock) { connections.sumOf { it.opens } }

    /** Up to where the last connection has been read. */
    @Volatile
    var sentTo = 0L

    /** As OkHttp's `Call.cancel`: whoever reads gets an error, wherever they are. */
    fun hangUp() = synchronized(lock) {
        connections.forEach { it.isCancelled = true }
        lock.notifyAll()
    }

    override fun createDataSource(): DataSource = Connection().also { synchronized(lock) { connections += it } }

    private inner class Connection : DataSource {
        private var begunAt = 0L
        private var at = 0L
        private var untilAt = Long.MAX_VALUE
        var isCancelled = false
        var opens = 0
        private val givesHere get() = if (begunAt == 0L) minOf(gives, startGives) else gives

        override fun open(dataSpec: DataSpec): Long {
            asked += dataSpec.position
            askedBytes += dataSpec.length
            dataSpec.httpRequestHeaders["If-Range"]?.let(conditions::add)
            synchronized(lock) {
                opens++
                isCancelled = false
                mostOpen = maxOf(mostOpen, openNow)
            }
            if (answersAfterMs > 0) Thread.sleep(answersAfterMs)
            refusals.poll()?.let { throw it }
            at = dataSpec.position
            begunAt = at
            val isWhole = dataSpec.length == C.LENGTH_UNSET.toLong()
            untilAt = if (isWhole) Long.MAX_VALUE else at + dataSpec.length
            return if (!isWhole) dataSpec.length else if (says == C.LENGTH_UNSET.toLong()) says else says - at
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            synchronized(lock) {
                // OkHttp doesn't notice an interrupt while a server is silent.
                while (!isCancelled && (at >= silentAt || at >= givesHere)) {
                    try {
                        lock.wait()
                    } catch (_: InterruptedException) {
                        if (at < silentAt) throw java.io.InterruptedIOException()
                    }
                }
                if (isCancelled) throw IOException("Canceled")
            }
            if (breaksAt.remove(at)) {
                while (true) refusals += refusalsThen.poll() ?: break
                throw breaksWith()
            }
            if (at >= minOf(filmBytes, endsAt, untilAt)) return C.RESULT_END_OF_INPUT
            if (pieceMs > 0) Thread.sleep(pieceMs)
            val stops = breaksAt.filter { it > at } + listOf(givesHere, silentAt, endsAt, untilAt, filmBytes).filter { it > at }
            val count = minOf(length.toLong(), stops.min() - at, 64L shl 10).toInt()
            for (index in 0..<count) buffer[offset + index] = this@FakeHost.at(at + index)
            at += count
            sentTo = at
            return count
        }

        override fun close() {
            whenClosed()
            synchronized(lock) { opens = maxOf(0, opens - 1) }
        }

        override fun getUri(): Uri = FILM

        override fun getResponseHeaders() = buildMap {
            put("Content-Type", listOf("video/mp4"))
            put("ETag", listOf(mark))
            changed?.let { put("last-modified", listOf(it)) }
            date?.let { put("Date", listOf(it)) }
            if (begunAt > 0 || untilAt < Long.MAX_VALUE) put("Content-Range", listOf("bytes $begunAt-${says - 1}/$says"))
        }

        override fun addTransferListener(transferListener: TransferListener) = Unit
    }

    companion object {
        val FILM: Uri = Uri.parse("https://films.example/film.mp4")

        fun byteAt(place: Long): Byte = (place * 7 + (place shr 8) * 13 + (place shr 16) * 29 + (place shr 24)).toByte()

        fun assertIsFilm(from: Long, bytes: ByteArray, count: Int = bytes.size) {
            for (index in 0..<count) {
                if (bytes[index] != byteAt(from + index)) assertEquals("at ${from + index}", byteAt(from + index), bytes[index])
            }
        }
    }
}

/** Waits for what another thread does. */
internal fun await(what: String, seconds: Int = 10, isSo: () -> Boolean) {
    val endNs = System.nanoTime() + seconds * 1_000_000_000L
    while (!isSo()) {
        assertTrue("$what: not within $seconds s", System.nanoTime() < endNs)
        Thread.sleep(2)
    }
}

/** A film that lies in [folder] unless it [isMemory], and of which a little was played. */
internal fun playedFilm(folder: File, isMemory: Boolean = false): StoredFilm {
    val size = StoreSize(
        isMemory,
        roomBytes = 1L shl 20,
        slotBytes = 64 shl 10,
        headBytes = 64 shl 10,
        tailBytes = 64 shl 10,
        aheadMs = 60_000,
        media3Bytes = 0,
        leastFilmBytes = 0,
    )
    val host = FakeHost(1L shl 20)
    val outage = Outage(isTorrent = false, { 0 }).apply { pictures(areThere = true) }
    return StoredFilm(size, folder).also {
        StoreSource(it, Way(host, outage, host::hangUp)).run {
            open(DataSpec(Uri.parse("https://films.example/film.mp4"), 0, C.LENGTH_UNSET.toLong()))
            read(ByteArray(1_000), 0, 1_000)
            close()
        }
    }
}

/** Whether nothing of its film is here any more. */
internal val FilmStore.isGone get() = peek(0, ByteArray(1), 0, 1) == 0
