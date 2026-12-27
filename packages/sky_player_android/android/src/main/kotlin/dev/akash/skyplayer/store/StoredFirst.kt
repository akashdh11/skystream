package dev.akash.skyplayer.store

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec

/** Reads what is in the store of the [film], and the rest from the [server], which isn't asked before that. */
internal class StoredFirst(private val film: StoredFilm, private val server: DataSource) : DataSource by server {
    /** What is read from as long as it has the next byte. */
    private var store: FilmStore? = null
    private lateinit var spec: DataSpec
    private var got = 0L
    private var bytes = 0L

    override fun open(dataSpec: DataSpec): Long {
        spec = dataSpec
        got = 0
        store = film.store?.takeIf { it.peek(dataSpec.position, ByteArray(1), 0, 1) > 0 }
        val store = store ?: return server.open(dataSpec)
        val left = store.filmBytes - dataSpec.position
        bytes = if (dataSpec.length == C.LENGTH_UNSET.toLong()) left else minOf(dataSpec.length, left)
        return bytes
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        val store = store ?: return server.read(buffer, offset, length)
        if (length == 0) return 0
        if (got == bytes) return C.RESULT_END_OF_INPUT
        val count = store.peek(spec.position + got, buffer, offset, minOf(length.toLong(), bytes - got).toInt())
        if (count > 0) {
            got += count
            return count
        }
        this.store = null
        server.open(spec.subrange(got))
        return server.read(buffer, offset, length)
    }

    override fun getUri(): Uri? = store?.uri ?: server.uri

    override fun getResponseHeaders(): Map<String, List<String>> = store?.headers ?: server.responseHeaders

    override fun close() {
        store = null
        server.close()
    }
}
