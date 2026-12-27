package dev.akash.skyplayer.net

import java.io.Closeable
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import javax.net.ServerSocketFactory
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okhttp3.Dns
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.TlsVersion
import okhttp3.tls.HandshakeCertificates
import okhttp3.tls.HeldCertificate
import okio.Buffer

/**
 * A real server for the tests. It answers by path, whatever name it is called by, and remembers what
 * it was asked. The names are made up: [names] leads all of them here. When it [isSecure], it speaks
 * https, to clients that [trust] it, and [onlyTls] where that is given.
 */
internal class Origin(
    private val isSecure: Boolean = false,
    protocols: List<Protocol>? = null,
    onlyTls: TlsVersion? = null,
    address: String = "127.0.0.1",
    port: Int = 0,
) : Closeable {
    private val server = MockWebServer()
    private val answers = ConcurrentHashMap<String, (RecordedRequest) -> MockResponse>()

    val asked = CopyOnWriteArrayList<RecordedRequest>()

    /** The connections that were made to it, in order. */
    val sockets = CopyOnWriteArrayList<Socket>()

    init {
        server.serverSocketFactory = Listens()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                asked += request
                return answers[request.url.encodedPath]?.invoke(request) ?: MockResponse(code = 404)
            }
        }
        if (isSecure) server.useHttps(shown.sslSocketFactory().let { if (onlyTls == null) it else OnlyTls(onlyTls, it) })
        if (protocols != null) server.protocols = protocols
        server.start(InetAddress.getByName(address), port)
    }

    val port: Int get() = server.port

    fun at(path: String, host: String = "films.example") =
        "${if (isSecure) "https" else "http"}://$host:$port$path"

    fun on(path: String, answer: (RecordedRequest) -> MockResponse) {
        answers[path] = answer
    }

    /** Serves [bytes] as a good server does: with their length, and the part that is asked for. */
    fun serve(path: String, bytes: ByteArray, vararg headers: Pair<String, String>) =
        on(path) { part(bytes, it).with(headers).build() }

    fun redirect(path: String, target: String, vararg headers: Pair<String, String>, code: Int = 302) =
        on(path) { MockResponse.Builder().code(code).addHeader("Location", target).with(headers).build() }

    /** What was asked for [path], in order. */
    fun askedFor(path: String): List<RecordedRequest> = asked.filter { it.url.encodedPath == path }

    override fun close() = server.close()

    private inner class Listens : ServerSocketFactory() {
        override fun createServerSocket(): ServerSocket = object : ServerSocket() {
            override fun accept(): Socket = super.accept().also { sockets += it }
        }

        override fun createServerSocket(port: Int) = throw UnsupportedOperationException()
        override fun createServerSocket(port: Int, backlog: Int) = throw UnsupportedOperationException()
        override fun createServerSocket(port: Int, backlog: Int, at: InetAddress) = throw UnsupportedOperationException()
    }

    companion object {
        /** Leads every made-up name to this device. */
        val names = Dns { listOf(InetAddress.getByName("127.0.0.1")) }

        private val certificate = HeldCertificate.Builder().addSubjectAlternativeName("*.example").build()
        private val shown = HandshakeCertificates.Builder().heldCertificate(certificate).build()
        private val trusted =
            HandshakeCertificates.Builder().addTrustedCertificate(certificate.certificate).build()

        /** A client that believes the secure ones of these servers. */
        fun trust(client: OkHttpClient.Builder) =
            client.sslSocketFactory(trusted.sslSocketFactory(), trusted.trustManager)

        fun part(bytes: ByteArray, request: RecordedRequest): MockResponse.Builder {
            val from = request.from()
            return when {
                from == null -> MockResponse.Builder().body(Buffer().write(bytes))
                from >= bytes.size ->
                    MockResponse.Builder().code(416).addHeader("Content-Range", "bytes */${bytes.size}")
                        // Most send a page with it.
                        .body("<html>Range Not Satisfiable</html>")
                else -> range(bytes, from, minOf(request.to() ?: bytes.lastIndex, bytes.lastIndex))
            }
        }

        /** As a host that caps its ranges: at most [most] bytes at once, also when nobody asked for a range. */
        fun capped(bytes: ByteArray, request: RecordedRequest, most: Int): MockResponse.Builder {
            val from = request.from() ?: 0
            if (from >= bytes.size) return part(bytes, request)
            return range(bytes, from, minOf(from + most - 1, request.to() ?: bytes.lastIndex, bytes.lastIndex))
        }

        /** The bytes [from] one place [to] another, that one included. */
        fun range(bytes: ByteArray, from: Int, to: Int): MockResponse.Builder = MockResponse.Builder()
            .code(206)
            .addHeader("Content-Range", "bytes $from-$to/${bytes.size}")
            .body(Buffer().write(bytes, from, to - from + 1))

        /** [bytes] from where the request asks on, without a length: the end is where the connection closes. */
        fun withoutLength(bytes: ByteArray, request: RecordedRequest): MockResponse {
            val from = request.from() ?: 0
            return MockResponse.Builder()
                .code(if (request.from() == null) 200 else 206)
                .body(Buffer().write(bytes, from, bytes.size - from))
                .removeHeader("Content-Length")
                .addHeader("Connection", "close")
                .onResponseEnd(SocketEffect.ShutdownConnection)
                .build()
        }

        private fun MockResponse.Builder.with(headers: Array<out Pair<String, String>>) = apply {
            for ((name, value) in headers) addHeader(name, value)
        }
    }
}

/** Makes a server's sockets that speak one version of TLS alone. */
private class OnlyTls(private val version: TlsVersion, private val all: SSLSocketFactory) : SSLSocketFactory() {
    override fun createSocket(socket: Socket, host: String, port: Int, autoClose: Boolean): Socket =
        (all.createSocket(socket, host, port, autoClose) as SSLSocket).apply {
            enabledProtocols = arrayOf(version.javaName)
        }

    override fun getDefaultCipherSuites(): Array<String> = all.defaultCipherSuites
    override fun getSupportedCipherSuites(): Array<String> = all.supportedCipherSuites
    override fun createSocket(host: String, port: Int) = throw UnsupportedOperationException()
    override fun createSocket(host: String, port: Int, from: InetAddress, fromPort: Int) =
        throw UnsupportedOperationException()
    override fun createSocket(host: InetAddress, port: Int) = throw UnsupportedOperationException()
    override fun createSocket(host: InetAddress, port: Int, from: InetAddress, fromPort: Int) =
        throw UnsupportedOperationException()
}

/** Where the request's range begins, or null without one. */
internal fun RecordedRequest.from(): Int? = headers["Range"]?.removePrefix("bytes=")?.substringBefore('-')?.toInt()

/** Where the request's range ends, that byte included, or null without an end. */
internal fun RecordedRequest.to(): Int? = headers["Range"]?.substringAfter('-')?.toIntOrNull()

/** The one value of a header. Fails when it came twice. */
internal fun RecordedRequest.one(name: String): String? {
    val values = headers.values(name)
    check(values.size < 2) { "$name came ${values.size} times: $values" }
    return values.firstOrNull()
}
