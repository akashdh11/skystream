package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.PlaybackException
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.exoplayer.ExoPlaybackException
import java.io.IOException
import java.net.ConnectException

/** Errors as Media3 makes them, each with an address and a header that must not get out. */
internal object Errors {
    const val ADDRESS = "https://secret.example/film?token=hidden"
    private val spec = DataSpec(Uri.parse(ADDRESS))

    fun status(code: Int, vararg headers: Pair<String, String>) = InvalidResponseCodeException(
        code,
        "hidden",
        null,
        headers.associate { (name, value) -> name to listOf(value) } + ("Location" to listOf(ADDRESS)),
        spec,
        ByteArray(0),
    )

    fun connection(
        code: Int = PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
        cause: IOException = ConnectException("Failed to connect to $ADDRESS"),
    ) = HttpDataSourceException(cause, spec, code, HttpDataSourceException.TYPE_OPEN)

    /** What the player gets when a load ends with [cause]. */
    fun source(cause: IOException, code: Int): PlaybackException = ExoPlaybackException.createForSource(cause, code)

    fun unexpected(cause: RuntimeException, code: Int): PlaybackException =
        ExoPlaybackException.createForUnexpected(cause, code)
}
