package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.okhttp.OkHttpDataSource
import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.faultOf
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.IOException
import java.io.InterruptedIOException
import java.net.InetAddress
import java.net.ServerSocket
import java.net.SocketTimeoutException
import javax.net.ssl.SSLException
import javax.net.ssl.SSLHandshakeException
import kotlin.concurrent.thread
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import okhttp3.ConnectionSpec
import okhttp3.Dns
import okhttp3.OkHttpClient
import okhttp3.TlsVersion
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Addresses that the engine can't play, and servers that can't begin in the middle, over both HTTP stacks. */
@RunWith(RobolectricTestRunner::class)
internal class WebSourceTest {
    @get:Rule
    val bench = NetworkBench()
    private val origin get() = bench.origin
    private val foreign = listOf("rtmp", "rtsp", "mms", "udp", "rtp", "smb", "ftp", "sftp", "nfs")

    /** Runs [test] over OkHttp and over Cronet. */
    private fun overBoth(test: (SourceNetwork) -> Unit) {
        for (cronet in listOf(null, FakeCronet())) {
            bench.cronet = { cronet }
            val network = HttpStacks(bench.context, { cronet }, { Origin.names.lookup(it) }, { bench.appClient }) { _, _ -> }
                .open(sourceOf(origin.at("/film")), doh = null, diskCacheBytes = 0)
            assertEquals(if (cronet == null) NetworkStack.OKHTTP else NetworkStack.CRONET, network.stack)
            test(network)
        }
    }

    private fun assertUnsupported(sources: DataSource.Factory, address: String) {
        val error = assertThrows(address, IOException::class.java) { sources.read(address) }
        assertEquals(address, LoadFault.FINAL, faultOf(error))
        assertEquals(address, FailureKindMessage.UNSUPPORTED, failureOf(error).kind)
        assertFalse(address, "films.example" in failureOf(error).message)
    }

    @Test
    fun `an address of another kind isn't supported, and nothing is asked over the network`() = overBoth { network ->
        for (scheme in foreign + foreign.map(String::uppercase) + foreign.map { it.replaceFirstChar(Char::uppercase) }) {
            val address = origin.at("/film").replaceFirst("http", scheme)
            assertUnsupported(network.file(), address)
            for (role in listOf(Role.PLAYLIST, Role.MEDIA, Role.KEY)) assertUnsupported(network.source(role), address)
        }
        assertEquals(0, origin.asked.size)
    }

    @Test
    fun `nor is a redirect to one`() = overBoth { network ->
        for (scheme in foreign + "RTMP") {
            origin.redirect("/film", "$scheme://films.example/live")
            assertUnsupported(network.file(), origin.at("/film"))
            assertUnsupported(network.source(Role.PLAYLIST), origin.at("/film"))
        }
    }

    @Test
    fun `web addresses pass, whatever the case, and redirects within the web`() = overBoth { network ->
        origin.serve("/film", "0123".encodeToByteArray())
        origin.redirect("/old", "/film")
        assertEquals("0123", network.file().read(origin.at("/film").replaceFirst("http", "HTTP")))
        assertEquals("0123", network.file().read(origin.at("/old")))
        assertTrue(isWebAddress(" https://films.example/a"))
        assertFalse(isWebAddress("films.example/https:"))
    }

    @Test
    fun `a request that nobody wants any more isn't waited for, and one that has failed is`() {
        for ((error, speed) in listOf(InterruptedIOException() to null, SocketTimeoutException() to 0L)) {
            var nowMs = 1_000L
            val line = LineSpeed { nowMs }.apply { loads(true) }
            val http = object : HttpDataSource by DefaultHttpDataSource.Factory().createDataSource() {
                override fun open(dataSpec: DataSpec): Long =
                    throw HttpDataSourceException(error, dataSpec, 2000, HttpDataSourceException.TYPE_OPEN)
            }
            val source = WebSource(http, line = line)
            assertThrows(IOException::class.java) { source.open(DataSpec(Uri.parse(origin.at("/film")))) }
            DataSourceUtil.closeQuietly(source)
            nowMs += 2_000
            assertEquals("$error", speed, line.bytesPerSecond)
        }
    }

    @Test
    fun `the end of a connection is known to all, but not of one that the server refuses`() = overBoth { network ->
        origin.on("/film") { MockResponse(code = 403) }
        val address = Uri.parse(origin.at("/film"))
        assertThrows(IOException::class.java) { network.file().read(origin.at("/film")) }
        assertNull(network.lastEnds.agoMs(address))
        origin.serve("/film", ByteArray(100_000))
        val source = network.file().createDataSource()
        source.open(DataSpec(address))
        assertNull("it still runs", network.lastEnds.agoMs(address))
        DataSourceUtil.closeQuietly(source)
        assertTrue(checkNotNull(network.lastEnds.agoMs(address)) < 5_000)
        // And of one that is ended before its server has answered: that may count it all the same.
        val silent = Uri.parse(origin.at("/silent", "silent.example"))
        origin.on("/silent") { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        val loader = thread {
            val waits = network.file().createDataSource()
            runCatching { waits.open(DataSpec(silent)) }
            DataSourceUtil.closeQuietly(waits)
        }
        waitUntil("it is asked") { origin.askedFor("/silent").isNotEmpty() }
        loader.interrupt()
        loader.join(5_000)
        assertNotNull(network.lastEnds.agoMs(silent))
        // As one of which too much would have to be read through.
        val far = DataSpec.Builder().setUri(Uri.parse(origin.at("/whole"))).setPosition(5_000).build()
        origin.on("/whole") { MockResponse.Builder().body(Buffer().write(ByteArray(6_000))).build() }
        Thread.sleep(300)
        assertThrows(IOException::class.java) { network.file({ 0 }).createDataSource().run { try { open(far) } finally { DataSourceUtil.closeQuietly(this) } } }
        assertTrue(checkNotNull(network.lastEnds.agoMs(address)) < 300)
    }

    // The whole file in place of a part.

    @Test
    fun `the whole file isn't read through to a place further into it than is allowed`() = overBoth { network ->
        val bytes = ByteArray(6_000_000).also { it[5_000_000] = 'x'.code.toByte() }
        origin.on("/film") { MockResponse.Builder().body(Buffer().write(bytes)).build() }
        var allowed = 4_000_000L
        val source = network.file({ allowed }).createDataSource()
        val far = DataSpec.Builder().setUri(Uri.parse(origin.at("/film"))).setPosition(5_000_000).build()
        val error = assertThrows(IOException::class.java) { source.open(far) }
        DataSourceUtil.closeQuietly(source)
        assertTrue("$error", error is WholeFileInstead)

        // The same source can be used on, and a place nearby is worth the way.
        assertEquals(5_999_900, source.open(far.buildUpon().setPosition(100).build()).toInt())
        DataSourceUtil.closeQuietly(source)
        allowed = 5_000_000
        assertEquals(1_000_000, source.open(far).toInt())
        assertEquals('x'.code, ByteArray(1).also { source.read(it, 0, 1) }[0].toInt())
        DataSourceUtil.closeQuietly(source)
    }

    @Test
    fun `a server that sends the part is never refused`() = overBoth { network ->
        origin.serve("/film", ByteArray(6_000_000))
        val source = network.file({ 0 }).createDataSource()
        val far = DataSpec.Builder().setUri(Uri.parse(origin.at("/film"))).setPosition(5_000_000).build()
        assertEquals(1_000_000, source.open(far).toInt())
        DataSourceUtil.closeQuietly(source)
    }

    // A server that takes only a newer TLS.

    private fun failsToOpen(address: String, client: OkHttpClient, level: Int): IOException {
        val source = WebSource(OkHttpDataSource.Factory(client).createDataSource(), level = level)
        return assertThrows(IOException::class.java) { source.read(address) }
    }

    /** As Android before version 10: it knows nothing newer than TLS 1.2. */
    private val old: OkHttpClient
        get() = bench.appClient.newBuilder().connectionSpecs(
            listOf(ConnectionSpec.Builder(ConnectionSpec.MODERN_TLS).tlsVersions(TlsVersion.TLS_1_2).build()),
        ).build()

    @Test
    fun `a server that takes no TLS of this Android's is told as that, and never tried again`() {
        Origin(isSecure = true, onlyTls = TlsVersion.TLS_1_3).use { server ->
            server.serve("/film", "0123".encodeToByteArray())
            val error = failsToOpen(server.at("/film"), old, level = 28)
            assertTrue("$error ${error.cause}", error is NoCommonTls)
            assertEquals(FailureKindMessage.TLS to LoadFault.FINAL, failureOf(error).kind to faultOf(error))
            assertFalse("films.example" in failureOf(error).message)
            // From Android 10 on it isn't for want of a TLS.
            assertEquals(FailureKindMessage.NETWORK, failureOf(failsToOpen(server.at("/film"), old, level = 29)).kind)
            assertEquals("0123", OkHttpDataSource.Factory(bench.appClient).read(server.at("/film")))
        }
    }

    @Test
    fun `it is told also where the server's first address leads nowhere`() {
        Origin(isSecure = true, onlyTls = TlsVersion.TLS_1_3).use { server ->
            // As with DNS over HTTPS in a home without IPv6. Nobody listens on the first.
            val both = Dns { listOf(InetAddress.getByName("::1"), InetAddress.getByName("127.0.0.1")) }
            val error = failsToOpen(server.at("/film"), old.newBuilder().dns(both).build(), level = 28)
            assertTrue("$error ${error.cause}", error is NoCommonTls)
        }
    }

    @Test
    fun `a certificate that nobody knows, and a line that breaks in the handshake, are the network's`() {
        Origin(isSecure = true).use { server ->
            val stranger = OkHttpClient.Builder().dns(Origin.names).build()
            val error = failsToOpen(server.at("/film"), stranger, level = 28)
            assertTrue("$error", error.has<SSLException>())
            // The server is there. A hotel's network answers for everybody until its page is seen, so there are more tries.
            assertEquals(FailureKindMessage.NETWORK to LoadFault.ANSWER, failureOf(error).kind to faultOf(error))
        }
        ServerSocket(0, 5, InetAddress.getByName("127.0.0.1")).use { server ->
            val answering = thread {
                try {
                    while (true) server.accept().use { it.getInputStream().read() }
                } catch (_: IOException) {
                    // It is closed.
                }
            }
            val error = failsToOpen("https://films.example:${server.localPort}/film", old, level = 28)
            assertEquals(FailureKindMessage.NETWORK to LoadFault.CONNECTION, failureOf(error).kind to faultOf(error))
            server.close()
            answering.join()
        }
    }

    @Test
    fun `each Android says it in its own words`() {
        val said = mapOf(
            // Android 7, and from 8 on.
            "SSL handshake aborted: ssl=0x7: Failure in SSL library, usually a protocol error\n" +
                "error:1000042e:SSL routines:OPENSSL_internal:TLSV1_ALERT_PROTOCOL_VERSION (tls_record.cc:587)" to true,
            "error:1407742E:SSL routines:SSL23_GET_SERVER_HELLO:tlsv1 alert protocol version (s23_clnt.c:741)" to true,
            "error:10000410:SSL routines:OPENSSL_internal:SSLV3_ALERT_HANDSHAKE_FAILURE (tls_record.cc:592)" to true,
            "error:100000f0:SSL routines:OPENSSL_internal:UNSUPPORTED_PROTOCOL (handshake_client.cc:576)" to true,
            "SSL handshake aborted: ssl=0x7: I/O error during system call, Connection reset by peer" to false,
            "error:10000438:SSL routines:OPENSSL_internal:TLSV1_ALERT_INTERNAL_ERROR (handshake.cc:592)" to false,
            "Connection closed by peer" to false,
            "java.security.cert.CertPathValidatorException: Trust anchor for certification path not found." to false,
        )
        for ((message, isTls) in said) {
            val handshake = SSLHandshakeException(message)
            val client = OkHttpClient.Builder().addInterceptor { throw handshake }.build()
            val error = failsToOpen("https://films.example/film", client, level = 24)
            assertEquals(message, isTls, error is NoCommonTls)
        }
    }
}
