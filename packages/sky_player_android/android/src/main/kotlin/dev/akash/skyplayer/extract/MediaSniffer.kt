package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener

/** Enough for five packets of a transport stream, wherever in one it begins. */
private const val KEPT_BYTES = 1024

/**
 * Keeps the first kilobyte of a source while it is read, to say what the source is when it turns
 * out not to be what it was declared to be. One of these belongs to one source. It reads nothing by
 * itself, passes everything on as it is, and after that kilobyte it only passes it on.
 */
internal class MediaSniffer {
    private val head = ByteArray(KEPT_BYTES)
    private var size = 0

    /** The source's own address, the first that is opened. A playlist leads to many others. */
    private var address: Uri? = null

    /** What the source is, by what has come from its start so far. Any thread may ask. */
    val kind: MediaKind
        get() = synchronized(head) { mediaKindOf(head, size) }

    /** Whether it is a film in any case ([isFilmFile]). */
    val isFilm: Boolean get() = synchronized(head) { isFilmFile(head, size) }

    /** The same data sources, with this one looking on. */
    fun over(sources: DataSource.Factory) =
        DataSource.Factory { WatchedSource(sources.createDataSource()) }

    /** Each method by hand: a Kotlin delegate would leave out [getResponseHeaders]. */
    private inner class WatchedSource(private val source: DataSource) : DataSource {
        /** How much of the kilobyte has come over this connection. */
        private var kept = KEPT_BYTES

        override fun open(dataSpec: DataSpec): Long {
            val isOwnStart = synchronized(head) {
                if (address == null) address = dataSpec.uri
                address == dataSpec.uri && dataSpec.position == 0L
            }
            kept = if (isOwnStart) 0 else KEPT_BYTES
            return source.open(dataSpec)
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            val count = source.read(buffer, offset, length)
            if (kept < KEPT_BYTES && count > 0) keep(buffer, offset, count)
            return count
        }

        private fun keep(buffer: ByteArray, offset: Int, count: Int) = synchronized(head) {
            val end = minOf(kept + count, KEPT_BYTES)
            buffer.copyInto(head, kept, offset, offset + end - kept)
            kept = end
            size = end
        }

        override fun addTransferListener(transferListener: TransferListener) =
            source.addTransferListener(transferListener)

        override fun getUri(): Uri? = source.uri

        override fun getResponseHeaders(): Map<String, List<String>> = source.responseHeaders

        override fun close() = source.close()
    }
}
