package dev.akash.skyplayer.errors

import android.media.MediaCodec
import androidx.media3.common.C
import androidx.media3.common.ParserException
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.StuckPlayerException
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.exoplayer.source.BehindLiveWindowException
import androidx.media3.exoplayer.source.UnrecognizedInputFormatException
import androidx.media3.exoplayer.upstream.Loader.UnexpectedLoaderException
import dev.akash.skyplayer.extract.LatePicture
import dev.akash.skyplayer.net.AnotherFile
import dev.akash.skyplayer.net.InterceptorGone
import dev.akash.skyplayer.net.NoCommonTls
import dev.akash.skyplayer.net.PackInstead
import dev.akash.skyplayer.net.PageInstead
import dev.akash.skyplayer.net.RefusedByServer
import dev.akash.skyplayer.net.UnsupportedAddress
import dev.akash.skyplayer.net.WholeFileInstead
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.EOFException
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.security.cert.CertificateException
import javax.net.ssl.SSLPeerUnverifiedException
import okhttp3.Headers.Companion.headersOf
import org.chromium.net.NetworkException

// What Media3's errors mean, in our own words. Its messages hold addresses, and so may those of their causes.

/** What Dart hears of an error. No address, no header and nothing that Media3 says gets in here. */
internal data class Failure(val kind: FailureKindMessage, val message: String, val httpStatus: Int? = null) {
    /** The link has run out, or the server has been asked too much and lets it in again later. */
    val isRefusal get() = httpStatus == 403

    /** Whether it is the way to the source that has failed, and not what came of it. */
    val isOfTheWay get() = httpStatus != null || kind in OF_THE_WAY
}

private val OF_THE_WAY = setOf(
    FailureKindMessage.NETWORK,
    FailureKindMessage.EXPIRED,
    FailureKindMessage.TLS,
    FailureKindMessage.WHOLE_FILE_ONLY,
)

/** The status codes by which a server says that a link is no longer good. */
private val EXPIRED = setOf(403, 410)

/** Those by which it says that it has no time now. */
private fun isBusy(status: Int) = status == 408 || status == 425 || status == 429 || status in 500..599

/** Whether an [error] of a load says that the server doesn't want us, or not so much of us. */
internal fun isTurnedAway(error: Throwable): Boolean =
    takesNoConnection(error) || failureOf(error).httpStatus in TURNED_AWAY

internal val TURNED_AWAY = setOf(403, 429, 503, 509)

/** Android has the same exception where it finds no way to the server, and only the words tell them apart. */
private fun takesNoConnection(error: Throwable) =
    error.causes().any { it is ConnectException && it.message.orEmpty().contains("connection refused", ignoreCase = true) } ||
        error.first<NetworkException>()?.errorCode == NetworkException.ERROR_CONNECTION_REFUSED

/** For an error of the player, or for one of a load, which the player hasn't put a code on yet. */
internal fun failureOf(error: Throwable): Failure {
    val said = (error as? PlaybackException)?.errorCode ?: codeOf(error)
    // Media3 only looks at the outermost error of a load.
    val cause = error.first<DataSourceException>().takeIf { said == PlaybackException.ERROR_CODE_IO_UNSPECIFIED }
    val code = cause?.reason ?: said
    val status = error.status()
    val (kind, sentence) = verdict(error, code, status)
    val details = listOfNotNull(status?.let { "HTTP $it" }, PlaybackException.getErrorCodeName(code))
    return Failure(kind, "$sentence (${details.joinToString()})", status)
}

private fun verdict(error: Throwable, code: Int, status: Int?): Pair<FailureKindMessage, String> = when {
    // Before any code: the playback thread finds one of these itself, and calls it a failed check (1004).
    error.has<StuckPlayerException>() -> byStuckType(error.first<StuckPlayerException>()?.stuckType)
    // Media3 has a code for it while it decodes, and none when it comes out at a seek.
    code in 6000..6999 || error.has<MediaCodec.CryptoException>() ->
        FailureKindMessage.DRM to "The keys for this source are missing or wrong"
    code in 4000..4999 -> FailureKindMessage.DECODER to "This device can't decode this source"
    // The source is fine, and another one would sound no better.
    code in 5000..5999 -> FailureKindMessage.UNKNOWN to "The sound output failed"
    error.has<InterceptorGone>() -> FailureKindMessage.EXPIRED to "The extension behind this source is gone"
    error.has<UnsupportedAddress>() ->
        FailureKindMessage.UNSUPPORTED to "The engine doesn't play from an address like this"
    error.has<NoCommonTls>() -> FailureKindMessage.TLS to "This device and the server have no TLS in common"
    error.has<WholeFileInstead>() ->
        FailureKindMessage.WHOLE_FILE_ONLY to "The server only sends the file from its start"
    error.has<LatePicture>() ->
        FailureKindMessage.UNSUPPORTED to "This stream has its picture only after its start"
    status in EXPIRED -> FailureKindMessage.EXPIRED to "The server says that this link is no longer good"
    status != null -> FailureKindMessage.NETWORK to "The server answered with an error"
    error.has<AnotherFile>() -> FailureKindMessage.EXPIRED to "This link leads to another file by now"
    error.has<PageInstead>() -> FailureKindMessage.SOURCE to "The server sent a web page instead of media"
    error.has<PackInstead>() -> FailureKindMessage.SOURCE to "There is no film in the file"
    // Media3 counts it as a feature that it lacks.
    error.has<UnrecognizedInputFormatException>() ->
        FailureKindMessage.SOURCE to "This is no media that the engine knows"
    breaksOff(error) -> FailureKindMessage.SOURCE to "The file breaks off in the middle"
    // Media3 catches it in a load.
    error.has<OutOfMemoryError>() -> FailureKindMessage.UNKNOWN to "There is too little memory for this source"
    else -> byCode(code)
}

private fun byCode(code: Int): Pair<FailureKindMessage, String> = when (code) {
    PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
    PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT,
    PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS,
    -> FailureKindMessage.NETWORK to "The connection to the server failed"
    PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW ->
        FailureKindMessage.NETWORK to "The live stream has moved on"
    in PlaybackException.ERROR_CODE_IO_INVALID_HTTP_CONTENT_TYPE..
        PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE,
    -> FailureKindMessage.SOURCE to "This source can't be read"
    PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED,
    PlaybackException.ERROR_CODE_PARSING_MANIFEST_MALFORMED,
    -> FailureKindMessage.SOURCE to "This source is broken"
    PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED,
    PlaybackException.ERROR_CODE_PARSING_MANIFEST_UNSUPPORTED,
    -> FailureKindMessage.UNSUPPORTED to "The engine can't play this kind of source"
    // A surface or a release. A player that stands still has a cause that says so.
    PlaybackException.ERROR_CODE_TIMEOUT -> TOOK_TOO_LONG
    else -> FailureKindMessage.UNKNOWN to "This source doesn't play"
}

private val TOOK_TOO_LONG = FailureKindMessage.UNKNOWN to "A part of the player took too long"

private fun byStuckType(type: Int?): Pair<FailureKindMessage, String> = when (type) {
    StuckPlayerException.STUCK_PLAYING_NO_PROGRESS -> FailureKindMessage.DECODER to "The clock stands still"
    // Media3 has nothing left to load, and nothing to show: the sound's times lie far from the picture's.
    StuckPlayerException.STUCK_BUFFERING_NOT_LOADING,
    StuckPlayerException.STUCK_BUFFERING_NO_PROGRESS,
    StuckPlayerException.STUCK_PLAYING_NOT_ENDING,
    -> FailureKindMessage.SOURCE to "This source is broken: it doesn't go on"
    else -> TOOK_TOO_LONG
}

/** The code that Media3 will put on the error of a load (`ExoPlayerImplInternal.java:965-995`). */
private fun codeOf(error: Throwable): Int = when (error) {
    is ParserException -> when {
        error.dataType == C.DATA_TYPE_MEDIA && error.contentIsMalformed ->
            PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED
        error.dataType == C.DATA_TYPE_MEDIA ->
            PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED
        error.dataType == C.DATA_TYPE_MANIFEST && error.contentIsMalformed ->
            PlaybackException.ERROR_CODE_PARSING_MANIFEST_MALFORMED
        error.dataType == C.DATA_TYPE_MANIFEST ->
            PlaybackException.ERROR_CODE_PARSING_MANIFEST_UNSUPPORTED
        else -> PlaybackException.ERROR_CODE_UNSPECIFIED
    }
    is DataSourceException -> error.reason
    is BehindLiveWindowException -> PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW
    is IOException -> PlaybackException.ERROR_CODE_IO_UNSPECIFIED
    else -> PlaybackException.ERROR_CODE_UNSPECIFIED
}

/** What a load does about its [error]. */
internal fun faultOf(error: IOException): LoadFault {
    val status = error.status()
    val source = error.first<DataSourceException>()
    return when {
        error.has<UnsupportedAddress>() || error.has<InterceptorGone>() || error.has<NoCommonTls>() ||
            error.has<LatePicture>() || error.has<PackInstead>() -> LoadFault.FINAL
        status != null -> if (isBusy(status)) LoadFault.CONNECTION else LoadFault.ANSWER
        error.has<PageInstead>() || error.has<WholeFileInstead>() || error.has<AnotherFile>() -> LoadFault.ANSWER
        // Another try makes no better one of it. Or somebody else answers, as a hotel's network does until its page is seen.
        error.has<CertificateException>() || error.has<SSLPeerUnverifiedException>() -> LoadFault.ANSWER
        error.has<ParserException>() || error.has<UnexpectedLoaderException>() -> LoadFault.FINAL
        // The server is there and has no more: a connection that breaks says so.
        isPastTheEnd(error) -> LoadFault.ANSWER
        source == null -> LoadFault.CONNECTION
        source.reason == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED ||
            source.reason == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT -> LoadFault.CONNECTION
        // A file on the device has no such reason.
        source is HttpDataSourceException && source.reason == PlaybackException.ERROR_CODE_IO_UNSPECIFIED ->
            LoadFault.CONNECTION
        else -> LoadFault.FINAL
    }
}

/** Whether it only says that Media3 has let go of the load. A time-out is a class below that one. */
internal fun isCancelled(error: Throwable) = error.causes().any { it.javaClass == InterruptedIOException::class.java }

/** Whether the data ended where more of it was asked for. RTSP has a number of its own for that (457). */
internal fun isPastTheEnd(error: Throwable) = breaksOff(error) || error.status() == 416 || error.status() == 457 ||
    error.first<DataSourceException>()?.reason == PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE

/**
 * Whether a reader wanted more than there is. OkHttp has the same error for a server that hangs up, before
 * its answer or between two chunks of it. That one is a connection's: Media3 packs it into an error of HTTP.
 */
private fun breaksOff(error: Throwable) = error.has<EOFException>() && !error.has<HttpDataSourceException>()

/** Whether the bytes that came are none that a reader can make sense of. Media3 packs a lack of memory in the same way. */
internal fun isNoMedia(error: Throwable) =
    error.has<PageInstead>() || error.has<PackInstead>() || error.has<ParserException>() ||
    error.has<UnexpectedLoaderException>() && !error.has<OutOfMemoryError>()

/**
 * How long the server wants to be left alone: a number of seconds, or a date, which goes by the
 * server's own clock where that is known. Null when it doesn't say, or says nonsense.
 */
internal fun retryAfterMs(error: IOException, nowMs: Long): Long? {
    val headers = error.first<InvalidResponseCodeException>()?.headerFields ?: return null
    fun header(name: String) =
        headers.entries.firstOrNull { it.key.equals(name, ignoreCase = true) }?.value?.firstOrNull()?.trim()
    val said = header("Retry-After") ?: return null
    if (said.isNotEmpty() && said.all { it in '0'..'9' }) return said.toLongOrNull()?.takeIf { it < 1e9 }?.times(1_000)
    val untilMs = dateMs(said) ?: return null
    return (untilMs - (header("Date")?.let(::dateMs) ?: nowMs)).coerceAtLeast(0)
}

/** OkHttp knows the three ways to write a date in a header. */
internal fun dateMs(said: String): Long? =
    runCatching { headersOf("Date", said).getDate("Date")?.time }.getOrNull()

private fun Throwable.status(): Int? =
    first<InvalidResponseCodeException>()?.responseCode ?: first<RefusedByServer>()?.status

/** The error and what led to it. A chain may be a ring. */
internal fun Throwable.causes(): Sequence<Throwable> = generateSequence(this) { it.cause }.take(20)

internal inline fun <reified T : Throwable> Throwable.first(): T? = causes().firstNotNullOfOrNull { it as? T }

internal inline fun <reified T : Throwable> Throwable.has(): Boolean = first<T>() != null
