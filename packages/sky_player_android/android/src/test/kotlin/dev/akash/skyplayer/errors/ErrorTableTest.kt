package dev.akash.skyplayer.errors

import android.media.MediaCodec
import android.net.Uri
import androidx.media3.common.ParserException
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS
import androidx.media3.common.util.StuckPlayerException
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.FileDataSource
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.ExoTimeoutException
import androidx.media3.exoplayer.source.UnrecognizedInputFormatException
import androidx.media3.exoplayer.upstream.Loader
import dev.akash.skyplayer.extract.LatePicture
import dev.akash.skyplayer.net.AnotherFile
import dev.akash.skyplayer.net.InterceptorGone
import dev.akash.skyplayer.net.NoCommonTls
import dev.akash.skyplayer.net.PackInstead
import dev.akash.skyplayer.net.PageInstead
import dev.akash.skyplayer.net.RefusedByServer
import dev.akash.skyplayer.net.TcpRefused
import dev.akash.skyplayer.net.UnsupportedAddress
import dev.akash.skyplayer.net.WholeFileInstead
import dev.akash.skyplayer.net.brokenConnection
import dev.akash.skyplayer.net.silence
import dev.akash.skyplayer.pigeon.FailureKindMessage.DECODER
import dev.akash.skyplayer.pigeon.FailureKindMessage.DRM
import dev.akash.skyplayer.pigeon.FailureKindMessage.EXPIRED
import dev.akash.skyplayer.pigeon.FailureKindMessage.NETWORK
import dev.akash.skyplayer.pigeon.FailureKindMessage.SOURCE
import dev.akash.skyplayer.pigeon.FailureKindMessage.TLS
import dev.akash.skyplayer.pigeon.FailureKindMessage.UNKNOWN
import dev.akash.skyplayer.pigeon.FailureKindMessage.UNSUPPORTED
import dev.akash.skyplayer.pigeon.FailureKindMessage.WHOLE_FILE_ONLY
import java.io.EOFException
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.SocketTimeoutException
import java.security.cert.CertificateException
import javax.net.ssl.SSLHandshakeException
import javax.net.ssl.SSLPeerUnverifiedException
import org.chromium.net.NetworkException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class ErrorTableTest {
    private fun ofCronet(code: Int) = object : NetworkException("hidden", null) {
        override fun getErrorCode() = code

        override fun getCronetInternalErrorCode() = 0

        override fun immediatelyRetryable() = false
    }

    /** As it comes from Android, in OkHttp's own. */
    private fun connect(why: String) = Errors.source(
        ConnectException("Failed to connect to films.example/192.0.2.7:443").apply {
            initCause(ConnectException("failed to connect to films.example/192.0.2.7 (port 443) after 15000ms: connect failed: $why"))
        },
        2001,
    )

    @Test
    fun `a server that refuses, is asked too much or takes no connection has turned us away`() {
        val away = listOf(403, 429, 503, 509).map(Errors::status) + connect("ECONNREFUSED (Connection refused)") +
            Errors.source(IOException(ofCronet(NetworkException.ERROR_CONNECTION_REFUSED)), 2001)
        for (error in away) assertTrue("$error", isTurnedAway(error))
        val others = listOf(404, 410, 416, 500).map(Errors::status) + Errors.source(SocketTimeoutException(), 2002) +
            connect("ENETUNREACH (Network is unreachable)") +
            Errors.source(IOException(ofCronet(NetworkException.ERROR_CONNECTION_RESET)), 2001)
        for (error in others) assertFalse("$error", isTurnedAway(error))
    }

    private fun kindOf(code: Int, cause: IOException = IOException(Errors.ADDRESS)) =
        failureOf(Errors.source(cause, code)).kind

    @Test
    fun `403 and 410 are expired and carry the status`() {
        for (status in listOf(403, 410)) {
            val failure = failureOf(Errors.source(Errors.status(status), ERROR_CODE_IO_BAD_HTTP_STATUS))
            assertEquals(EXPIRED, failure.kind)
            assertEquals(status, failure.httpStatus)
            assertEquals("a load's own error too", failure, failureOf(Errors.status(status)))
        }
    }

    @Test
    fun `every other status is the network, and carries it, however deep it lies`() {
        for (status in listOf(302, 400, 401, 404, 416, 429, 451, 500, 503)) {
            val deep = IOException(Errors.ADDRESS, IOException(Errors.status(status)))
            val failure = failureOf(Errors.source(deep, PlaybackException.ERROR_CODE_IO_UNSPECIFIED))
            assertEquals(NETWORK, failure.kind)
            assertEquals(status, failure.httpStatus)
        }
    }

    @Test
    fun `a media server's word for no goes like the same number over HTTP`() {
        for (status in listOf(400, 401, 403, 404, 410, 451, 453, 461, 500, 503)) {
            for (refused in listOf(RefusedByServer(status), IOException(RefusedByServer(status)))) {
                val failure = failureOf(refused)
                assertEquals(failureOf(Errors.status(status)).kind to status, failure.kind to failure.httpStatus)
                assertEquals("$status", faultOf(Errors.status(status)), faultOf(refused))
            }
        }
        assertEquals(461, failureOf(TcpRefused()).httpStatus)
    }

    @Test
    fun `each code has its kind`() {
        val kinds = mapOf(
            NETWORK to listOf(1002, 2001, 2002, 2004),
            SOURCE to listOf(2003, 2005, 2006, 2007, 2008, 3001, 3002),
            UNSUPPORTED to listOf(3003, 3004),
            DECODER to (4001..4006).toList(),
            DRM to (6000..6008).toList(),
            UNKNOWN to listOf(1000, 1001, 1003, 1004, 2000, 7000, 7001) + (5001..5004),
        )
        for ((kind, codes) in kinds) {
            for (code in codes) {
                val failure = failureOf(Errors.source(IOException(Errors.ADDRESS), code))
                assertEquals("$code", kind, failure.kind)
                assertNull(failure.httpStatus)
                assertTrue(failure.message, PlaybackException.getErrorCodeName(code) in failure.message)
            }
        }
    }

    @Test
    fun `a licence that is refused is about the keys, and an expired link behind a decoder isn't told`() {
        val refused = Errors.source(Errors.status(403), PlaybackException.ERROR_CODE_DRM_LICENSE_ACQUISITION_FAILED)
        assertEquals(DRM, failureOf(refused).kind)
        assertEquals(403, failureOf(refused).httpStatus)
    }

    @Test
    fun `a key that turns out to be missing at a seek is about the keys, though Media3 has no code for it`() {
        val missing = MediaCodec.CryptoException(MediaCodec.CryptoException.ERROR_NO_KEY, Errors.ADDRESS)
        val failure = failureOf(ExoPlaybackException.createForUnexpected(missing))
        assertEquals(DRM, failure.kind)
        assertFalse(failure.message, Errors.ADDRESS in failure.message)
    }

    @Test
    fun `a container that nobody knows is a broken source, a feature of a known one isn't supported`() {
        val unknown = UnrecognizedInputFormatException(Errors.ADDRESS, Uri.parse(Errors.ADDRESS), emptyList())
        assertEquals(SOURCE, kindOf(PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED, unknown))
        assertEquals(SOURCE, failureOf(unknown).kind)
        assertEquals(UNSUPPORTED, failureOf(ParserException.createForUnsupportedContainerFeature("x")).kind)
        assertEquals(SOURCE, failureOf(ParserException.createForMalformedManifest("x", null)).kind)
    }

    @Test
    fun `our own errors have their kinds, also behind Media3's`() {
        for ((error, kind) in mapOf(
            UnsupportedAddress() to UNSUPPORTED,
            InterceptorGone() to EXPIRED,
            AnotherFile() to EXPIRED,
            PageInstead() to SOURCE,
            PackInstead() to SOURCE,
            WholeFileInstead() to WHOLE_FILE_ONLY,
            NoCommonTls() to TLS,
            LatePicture() to UNSUPPORTED,
            brokenConnection() to NETWORK,
            silence() to NETWORK,
            EOFException(Errors.ADDRESS) to SOURCE,
        )) {
            assertEquals(kind, failureOf(error).kind)
            assertEquals(kind, kindOf(2000, IOException(error)))
            assertNull(failureOf(error).httpStatus)
        }
    }

    @Test
    fun `a player that stands still is told by its cause, whatever the code, and never the network`() {
        fun stuck(type: Int, code: Int) = failureOf(Errors.unexpected(StuckPlayerException(type, 1_000), code)).kind
        // The detector's come with 1003 (`ExoPlayerImpl.onStuckPlayerDetected`).
        val timeout = PlaybackException.ERROR_CODE_TIMEOUT
        assertEquals(DECODER, stuck(StuckPlayerException.STUCK_PLAYING_NO_PROGRESS, timeout))
        assertEquals(SOURCE, stuck(StuckPlayerException.STUCK_BUFFERING_NO_PROGRESS, timeout))
        assertEquals(SOURCE, stuck(StuckPlayerException.STUCK_PLAYING_NOT_ENDING, timeout))
        assertEquals(UNKNOWN, stuck(StuckPlayerException.STUCK_SUPPRESSED, timeout))
        // The playback thread throws this one itself, and takes it for a failed check of its own.
        val check = PlaybackException.ERROR_CODE_FAILED_RUNTIME_CHECK
        assertEquals(SOURCE, stuck(StuckPlayerException.STUCK_BUFFERING_NOT_LOADING, check))
        assertEquals(UNKNOWN, failureOf(Errors.unexpected(IllegalStateException(Errors.ADDRESS), check)).kind)
    }

    @Test
    fun `1003 without one is a slow surface or a slow release`() {
        val slow = ExoTimeoutException(ExoTimeoutException.TIMEOUT_OPERATION_DETACH_SURFACE)
        assertEquals(UNKNOWN, failureOf(Errors.unexpected(slow, PlaybackException.ERROR_CODE_TIMEOUT)).kind)
    }

    @Test
    fun `no address, no header and none of Media3's words get out`() {
        val causes = listOf(
            IOException(Errors.ADDRESS),
            Errors.connection(),
            Errors.status(403, "X-Key" to "hidden"),
            Errors.status(500),
            UnrecognizedInputFormatException(Errors.ADDRESS, Uri.parse(Errors.ADDRESS), emptyList()),
            ParserException.createForMalformedContainer(Errors.ADDRESS, IOException(Errors.ADDRESS)),
        )
        for (cause in causes) {
            for (code in (1000..1004) + (2000..2008) + (3001..3004) + 4001 + 5001 + 6004) {
                val told = failureOf(Errors.source(cause, code)).toString() + failureOf(cause)
                assertFalse(told, listOf("secret", "hidden", "http:", "https:", "token").any { it in told })
            }
        }
    }

    // What a load's error asks for.

    /** What OkHttp says of a server that closes the connection: before its answer, and in a chunked one. */
    private val hungUp = Errors.connection(cause = IOException("unexpected end of stream on x", EOFException("\\n not found")))
    private val hungUpBetweenChunks = Errors.connection(cause = EOFException())

    @Test
    fun `a server that hangs up is a broken connection, not a file's end`() {
        for (error in listOf(hungUp, hungUpBetweenChunks)) {
            assertFalse(isPastTheEnd(error))
            assertFalse(isPastTheEnd(Errors.source(error, 2001)))
            assertEquals(NETWORK, failureOf(error).kind)
        }
    }

    @Test
    fun `where the memory runs out it says so, and what the disk cache has of the file is not to blame`() {
        val full = Loader.UnexpectedLoaderException(OutOfMemoryError())
        val failure = failureOf(Errors.source(full, 2000))
        assertEquals(UNKNOWN, failure.kind)
        assertTrue(failure.message, failure.message.startsWith("There is too little memory"))
        assertFalse(isNoMedia(full))
        // Any other mistake of a reader's stays one that nobody knows. The app opens a channel again then.
        val fell = failureOf(Errors.source(Loader.UnexpectedLoaderException(IndexOutOfBoundsException()), 2000))
        assertEquals(UNKNOWN, fell.kind)
    }

    @Test
    fun `what a load does about an error`() {
        val spec = Errors.connection().dataSpec
        val faults = mapOf(
            LoadFault.CONNECTION to listOf(
                Errors.connection(),
                Errors.connection(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT, SocketTimeoutException()),
                Errors.status(408), Errors.status(425), Errors.status(429), Errors.status(500), Errors.status(503), Errors.status(509),
                brokenConnection(), hungUp, hungUpBetweenChunks,
                Errors.connection(cause = SSLHandshakeException("connection closed")),
                IOException("an interceptor's"),
            ),
            LoadFault.ANSWER to listOf(
                Errors.status(302), Errors.status(400), Errors.status(403), Errors.status(404), Errors.status(416),
                PageInstead(), WholeFileInstead(), AnotherFile(), EOFException(),
                Errors.connection(cause = SSLHandshakeException("x").apply { initCause(CertificateException()) }),
                Errors.connection(cause = SSLPeerUnverifiedException("x")),
                HttpDataSourceException(
                    spec,
                    PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE,
                    HttpDataSourceException.TYPE_OPEN,
                ),
            ),
            LoadFault.FINAL to listOf(
                UnsupportedAddress(), IOException(UnsupportedAddress()), InterceptorGone(), NoCommonTls(),
                LatePicture(),
                ParserException.createForMalformedContainer(null, null),
                ParserException.createForMalformedContainer(null, EOFException()),
                Loader.UnexpectedLoaderException(IllegalStateException()),
                FileDataSource.FileDataSourceException(IOException(), PlaybackException.ERROR_CODE_IO_FILE_NOT_FOUND),
                Errors.connection(PlaybackException.ERROR_CODE_IO_CLEARTEXT_NOT_PERMITTED),
                Errors.connection(PlaybackException.ERROR_CODE_FAILED_RUNTIME_CHECK),
            ),
        )
        for ((fault, errors) in faults) {
            for (error in errors) assertEquals("$error", fault, faultOf(error))
        }
    }

    @Test
    fun `a load that is cancelled is told from one that takes too long`() {
        assertTrue(isCancelled(Errors.connection(1004, InterruptedIOException())))
        assertTrue(isCancelled(InterruptedIOException()))
        assertFalse(isCancelled(Errors.connection(2002, SocketTimeoutException())))
        assertFalse(isCancelled(Errors.connection()))
    }

    @Test
    fun `what lies behind the last byte, and what is no media`() {
        assertTrue(isPastTheEnd(EOFException()))
        assertTrue(isPastTheEnd(Errors.source(EOFException(), 2000)))
        assertTrue(isPastTheEnd(Errors.status(416)))
        assertTrue(isPastTheEnd(RefusedByServer(457)))
        assertTrue(isPastTheEnd(DataSourceException(PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE)))
        assertFalse(isPastTheEnd(Errors.status(404)))
        assertFalse(isPastTheEnd(Errors.connection()))

        assertTrue(isNoMedia(PageInstead()))
        assertTrue(isNoMedia(PackInstead()))
        assertTrue(isNoMedia(ParserException.createForMalformedContainer(null, null)))
        assertTrue(isNoMedia(Loader.UnexpectedLoaderException(IndexOutOfBoundsException())))
        assertFalse(isNoMedia(EOFException()))
        assertFalse(isNoMedia(Errors.status(404)))
    }

    @Test
    fun `Retry-After is a number, a date, or nonsense`() {
        fun wait(value: String?, vararg more: Pair<String, String>) = retryAfterMs(
            Errors.status(503, *listOfNotNull(value?.let { "retry-after" to it }, *more).toTypedArray()),
            nowMs = 1_445_412_480_000, // 21 Oct 2015, 07:28:00
        )
        assertEquals(12_000L, wait("12"))
        assertEquals(12_000L, wait(" 12 "))
        assertEquals(0L, wait("0"))
        assertEquals(20_000L, wait("Wed, 21 Oct 2015 07:28:20 GMT"))
        assertEquals("long ago", 0L, wait("Wed, 21 Oct 2015 07:00:00 GMT"))
        assertEquals(
            "by the server's own clock",
            5_000L,
            wait("Wed, 21 Oct 2020 07:28:05 GMT", "Date" to "Wed, 21 Oct 2020 07:28:00 GMT"),
        )
        for (nonsense in listOf(null, "", "soon", "-3", "1.5", "99999999999999999999")) assertNull(wait(nonsense))
        assertNull(retryAfterMs(Errors.connection(), 0))
    }
}
