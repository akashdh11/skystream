package dev.akash.skyplayer.store

import android.net.Uri
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.errors.value
import dev.akash.skyplayer.net.Fresh
import dev.akash.skyplayer.net.reads
import java.io.InterruptedIOException

/**
 * What Media3's loader reads a film from that is one file. The first request is its own, so all that is done before
 * something comes stays as it is without a store. When the answer names a length, [film] takes over its connection. All
 * later ones are asked of the store. So is the first where the last open has left one of the same film. Where that film was
 * closed since, its server shows first that it still has it.
 */
internal class StoreSource(private val film: StoredFilm, private val way: Way) : DataSource {
    /** What it reads from as long as there is no store. */
    private var server: DataSource? = null

    private var store: FilmStore? = null

    /** What the store knows this reader by. */
    private var number = 0
    private var leftBytes = 0L

    override fun addTransferListener(transferListener: TransferListener) = way.tells(transferListener)

    override fun open(dataSpec: DataSpec): Long {
        if (film.doubtsLast(dataSpec.uri, way)) look(dataSpec)
        val store = film.store ?: film.ofLast(dataSpec.uri, way)
        return store?.let { goOn(it, dataSpec) } ?: ask(dataSpec)
    }

    /** For the first bytes alone: whoever asks for all of it has a good part on its way before they have looked at those. */
    private fun look(dataSpec: DataSpec) {
        val source = way.source()
        server = source
        source.open(dataSpec.buildUpon().setPosition(0).setLength(film.size.tellingBytes.toLong()).setCustomData(Fresh).build())
        val first = source.reads(film.size.tellingBytes)
        val headers = source.responseHeaders
        val bytes = (headers.value("Content-Range")?.substringAfterLast('/') ?: headers.value("Content-Length"))?.toLongOrNull()
        val isSame = bytes != null && film.mayBeLast(bytes) && !film.hasLastChanged(headers) && film.ofLast(first) != null
        close()
        if (isSame) return
        film.forgetLast()
        way.forgets(dataSpec.uri)
    }

    /** Null: the [store] has gone meanwhile, for nobody was there or memory was short. */
    private fun goOn(store: FilmStore, dataSpec: DataSpec): Long? {
        val bytes = store.filmBytes - dataSpec.position
        if (bytes < 0) throw DataSourceException(PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE)
        number = store.open(dataSpec, way) ?: return null
        this.store = store
        // As a server's answer: Media3 takes a place for reached once it is open. Our Matroska reader does without an index
        // whose place can't be opened, and would look for it there again if that came to light in the first read.
        store.awaitFirst(number)
        return counts(dataSpec, bytes)
    }

    private fun counts(dataSpec: DataSpec, bytes: Long): Long {
        leftBytes = if (dataSpec.length == C.LENGTH_UNSET.toLong()) bytes else minOf(dataSpec.length, bytes)
        return leftBytes
    }

    private fun ask(dataSpec: DataSpec): Long {
        val source = way.source()
        server = source
        val sinceMs = SystemClock.elapsedRealtime()
        val bytes = source.open(dataSpec)
        val tookMs = SystemClock.elapsedRealtime() - sinceMs
        if (dataSpec.position > 0 || dataSpec.length != C.LENGTH_UNSET.toLong()) return bytes
        if (bytes < film.size.leastFilmBytes) {
            film.forgetLast()
            return bytes
        }
        val first = if (film.mayBeLast(bytes)) source.reads(film.size.tellingBytes) else ByteArray(0)
        val known = if (first.isEmpty()) null else film.ofLast(first)
        if (known != null) {
            val headers = source.responseHeaders
            close()
            // Only the end of all that closes this one.
            return goOn(known, dataSpec)?.also { known.isKnownBy(headers) } ?: throw InterruptedIOException()
        }
        val store = film.make()
        if (store == null) {
            if (first.isEmpty()) return bytes
            source.close()
            return source.open(dataSpec)
        }
        number = store.begin(source, dataSpec, bytes, tookMs, way, first)
        this.store = store
        server = null
        return counts(dataSpec, bytes)
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        server?.let { return it.read(buffer, offset, length) }
        if (length == 0) return 0
        if (leftBytes == 0L) return C.RESULT_END_OF_INPUT
        val count = store!!.read(number, buffer, offset, minOf(length.toLong(), leftBytes).toInt())
        if (count > 0) leftBytes -= count
        return count
    }

    override fun getUri(): Uri? = server?.uri ?: store?.uri

    override fun getResponseHeaders(): Map<String, List<String>> = server?.responseHeaders ?: store?.headers.orEmpty()

    /** The store goes on without it. */
    override fun close() {
        store = null
        server?.close()
        server = null
    }
}
