package dev.akash.cs3engine.video

import dev.akash.cs3engine.Json
import okio.ByteString.Companion.decodeBase64
import okio.ByteString.Companion.encodeUtf8
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.test.assertNotNull
import kotlin.test.assertTrue
import kotlin.test.fail

/** This machine, and no other. */
internal val LOOPBACK: InetAddress = InetAddress.getByAddress(byteArrayOf(127, 0, 0, 1))

/**
 * A site on this machine, on a bare socket: it sees a request as it is on the wire, can break off in the middle of an
 * answer, and notices who leaves. Each connection is one [Visit], which [answer] serves on a thread of its own; the
 * connection closes after it.
 */
internal class Site(private val answer: (Visit) -> Unit) : AutoCloseable {
    private val listener = ServerSocket(0, 50, LOOPBACK)
    private val seen = Collections.synchronizedList(mutableListOf<Visit>())

    val port: Int = listener.localPort

    /** Its visits so far, in their order. */
    val visits: List<Visit> get() = synchronized(seen) { seen.toList() }

    init {
        thread(isDaemon = true) {
            while (true) {
                val socket = try {
                    listener.accept()
                } catch (_: IOException) {
                    break
                }
                thread(isDaemon = true) {
                    socket.use {
                        val head = head(it) ?: return@use
                        val visit = Visit(it, head).also(seen::add)
                        // One who left is no failure of the site's.
                        runCatching { answer(visit) }
                    }
                }
            }
        }
    }

    fun url(path: String) = "http://127.0.0.1:$port$path"

    override fun close() = listener.close()

    /** One request, and the connection it came on. */
    class Visit(private val socket: Socket, head: List<String>) {
        val method = head.first().substringBefore(' ')
        val target = head.first().split(' ')[1]

        /** In their order, spelled as they came. */
        val headers = head.drop(1).map { it.substringBefore(':') to it.substringAfter(':').trim() }

        fun header(name: String): String? = headers.firstOrNull { it.first.equals(name, ignoreCase = true) }?.second

        fun send(text: String) = send(text.toByteArray())

        fun send(bytes: ByteArray) = socket.getOutputStream().write(bytes)

        fun chunk(text: String) = chunk(text.toByteArray())

        fun chunk(bytes: ByteArray) = send("${bytes.size.toString(16)}\r\n".toByteArray() + bytes + "\r\n".toByteArray())

        /** An answer's head: [headers] as they are given. */
        fun head(status: Int, vararg headers: Pair<String, String>) =
            send("HTTP/1.1 $status Site\r\n${headers.joinToString("") { (name, value) -> "$name: $value\r\n" }}\r\n")

        /** A whole answer, its length among its headers; to a HEAD without its body. */
        fun answer(status: Int, body: ByteArray, vararg headers: Pair<String, String>) {
            head(status, "Content-Length" to "${body.size}", "Connection" to "close", *headers)
            if (method != "HEAD") send(body)
        }

        fun answer(status: Int, body: String, vararg headers: Pair<String, String>) = answer(status, body.toByteArray(), *headers)

        /** Waits for the one who asked to leave. */
        fun awaitLeft() {
            socket.soTimeout = 10_000
            try {
                socket.getInputStream().readBytes()
            } catch (_: SocketTimeoutException) {
                fail("nobody left within 10 s")
            } catch (_: IOException) {
                // Reset: gone as well.
            }
        }
    }

    companion object {
        /** A head's lines, up to the empty one; null when the connection ends before. */
        fun head(socket: Socket): List<String>? {
            val text = StringBuilder()
            while (!text.endsWith("\r\n\r\n")) {
                val byte = runCatching { socket.getInputStream().read() }.getOrDefault(-1)
                if (byte < 0) return null
                text.append(byte.toChar())
            }
            return text.removeSuffix("\r\n\r\n").split("\r\n")
        }
    }
}

/** Header pairs as `X-Sky-Headers` and an endpoint's `h` carry them. */
internal fun packed(vararg headers: Pair<String, String>): String =
    Json.mapper.writeValueAsString(headers.map { listOf(it.first, it.second) }).encodeUtf8().base64Url()

/** The request an outlet was sent for: what the site would get. */
internal class Errand(visit: Site.Visit) {
    val method = visit.method
    val url = assertNotNull(visit.header("X-Sky-Url"))
    val headers = Json.mapper.readTree(assertNotNull(assertNotNull(visit.header("X-Sky-Headers")).decodeBase64()).utf8())
        .map { it[0].asText() to it[1].asText() }
}

/** As the app's outlet hands a site's answer back: its status and body, the rest packed. */
internal fun Site.Visit.bring(
    status: Int,
    body: ByteArray,
    vararg headers: Pair<String, String>,
    finalUrl: String = Errand(this).url,
) = answer(status, body, "X-Sky-Final-Url" to finalUrl, "X-Sky-Headers" to packed(*headers))

/** Waits for the event a test is about, and fails when it doesn't come. */
internal fun CountDownLatch.awaitIt(what: String) = assertTrue(await(10, TimeUnit.SECONDS), "$what didn't come within 10 s")
