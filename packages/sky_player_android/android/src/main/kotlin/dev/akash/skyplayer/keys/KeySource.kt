package dev.akash.skyplayer.keys

import androidx.media3.datasource.DataSchemeDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec

/**
 * Where an HLS stream's keys come from: their [server], or the playlist itself, which may hold one as a
 * `data:` address. Only a key may stand there. For everything else such an address is none.
 */
internal class KeySource(private val server: DataSource) : DataSource by server {
    private var opened = server

    override fun open(dataSpec: DataSpec): Long {
        val isHere = dataSpec.uri.scheme.equals(DataSchemeDataSource.SCHEME_DATA, ignoreCase = true)
        opened = if (isHere) DataSchemeDataSource() else server
        return opened.open(dataSpec)
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int) = opened.read(buffer, offset, length)

    override fun getUri() = opened.uri

    override fun getResponseHeaders(): Map<String, List<String>> = opened.responseHeaders

    override fun close() = opened.close()
}
