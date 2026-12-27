package dev.akash.cs3engine.video

import dev.akash.cs3engine.Json
import dev.akash.cs3engine.host.HostHooks
import okhttp3.Call
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okio.Buffer
import okio.BufferedSource
import okio.buffer
import okio.source
import java.io.EOFException
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ProtocolException
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.FutureTask
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.Semaphore
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * A small HTTP server inside the engine, for the app's proxy alone. It fetches a video's address with the client
 * [VideoInterceptors.clientFor] makes, CloudStream's shared one behind the interceptor the video's extension gave, so the
 * extension sees each request as it does in CloudStream. iOS and the desktops play through it; Android's player takes the
 * client itself.
 *
 *     GET or HEAD /v1/fetch?handle=...&url=...&h=...     h: the request's headers ([pack]); none without it
 *         X-Sky-Token: [token]
 *         X-Sky-Outlet: <port> <token>                   where it leaves ([OutletInterceptor]); kept until another is named
 *         X-Sky-Session: <id>                            the app's, handed to the outlet with each request of this call
 *     GET or HEAD /v1/ping                               200; 503 when it has no thread left to fetch with
 *
 * The site's answer keeps its status and its headers, and says in `X-Sky-Final-Url` where it came from after the redirects.
 * The endpoint's own never have that header: 403 without the token, before anything else is looked at; 404 and 405 for
 * another path or method; 400 when it can't tell what to fetch; 410 for a handle nobody knows; 502 when the site can't be
 * reached, the extension's code fails, or the body came through a page that broke it; 503 with [REQUESTS] requests on
 * their way, and without a thread to fetch with.
 *
 * A body goes on as it comes, in pieces. One that isn't whole ends with the connection, before its promised length or
 * without its last chunk. After a whole one the connection waits for its reader to leave, who may have paused with some of
 * it unread. A reader who leaves ends the site's request at once, and one who stops reading holds it up.
 *
 * It listens on 127.0.0.1 only, and starts when it's first asked for ([running]). Whoever has only the port can't stop it:
 * a head has at most [HEAD_LINES] lines and 64 KiB, and only [HEADLESS] connections at a time may be without their whole
 * head. One more closes the one that came first; the app's proxy sends its head as it connects.
 *
 * Its log lines hold a status and an error's type: no address, header, handle or token.
 */
class VideoEndpoint internal constructor(
    requests: Int = REQUESTS,
    private val headMs: Long = HEAD_MS,
    private val patienceMs: Long = PATIENCE_MS,
    idleMs: Long = IDLE_MS,
    private val listen: (port: Int) -> ServerSocket = ::listen,
) {
    @Volatile
    private var listener = listen(0)

    @Volatile
    private var closed = false

    /** Where the app's proxy lets requests out: the newest it named. */
    @Volatile
    private var outlet: Outlet? = null

    /** Where it listens, for as long as it runs: a listener that is lost comes back here. */
    val port: Int = listener.localPort

    /** What a request has to bring in `X-Sky-Token`. */
    val token: String = ByteArray(32).also(SecureRandom()::nextBytes).joinToString("") { "%02x".format(it) }

    private val places = Semaphore(requests)
    private val connections: MutableSet<Socket> = Collections.newSetFromMap(ConcurrentHashMap())

    /** The connections whose whole head hasn't come yet, in the order they came. Guarded by itself. */
    private val headless = LinkedHashSet<Socket>()

    /**
     * Two for each request: one fetches, the other hears its reader leave. There are more than its places need, for a
     * connection without its head has one too, and an interceptor may hang on for good after its reader left. When they too
     * are used up a ping says so, and [running] starts another endpoint.
     */
    private val threads = ThreadPoolExecutor(0, 4 * requests, idleMs, TimeUnit.MILLISECONDS, SynchronousQueue()) { work ->
        Thread(work, "video endpoint request").apply { isDaemon = true }
    }

    private val loop = thread(isDaemon = true, name = "video endpoint") { listenOn() }

    /** Ends it: its port, and every request on its way. */
    fun close() {
        synchronized(this) {
            closed = true
            quietly(listener::close)
        }
        loop.interrupt()
        connections.forEach { quietly(it::close) }
        threads.shutdown()
    }

    /**
     * Whether it answers at its own address. A listener can die without a word: when it doesn't answer, the loop is made to
     * open another, and this waits for it, some three seconds in all.
     */
    internal fun answers(): Boolean {
        if (ping(1_000)) return true
        dropListener()
        val end = System.nanoTime() + 2_000_000_000
        while (!closed && System.nanoTime() < end) {
            if (ping(500)) return true
            Thread.sleep(50)
        }
        return false
    }

    /** Closes the listener under the loop, which opens another. */
    internal fun dropListener() = quietly(listener::close)

    private fun ping(withinMs: Int): Boolean = try {
        Socket().use { socket ->
            socket.connect(InetSocketAddress(LOOPBACK, port), withinMs)
            socket.soTimeout = withinMs
            socket.getOutputStream().write("GET /v1/ping HTTP/1.1\r\nX-Sky-Token: $token\r\n\r\n".toByteArray())
            socket.source().buffer().readUtf8Line().orEmpty().startsWith("HTTP/1.1 200")
        }
    } catch (_: IOException) {
        false
    }

    /**
     * Takes connections until [close]. A listener that fails is lost, as iOS takes a suspended app's, and another is opened
     * on the same port, so a stream that plays goes on. It isn't asked again: on a socket the system took, Java's `accept`
     * fails once, and the next one never returns.
     */
    private fun listenOn() {
        var pause = 0L
        while (true) {
            try {
                while (true) {
                    val socket = listener.accept()
                    pause = 0
                    take(socket)
                }
            } catch (_: Throwable) {
                quietly(listener::close)
            }
            do {
                // [close] interrupts it.
                quietly { Thread.sleep(pause) }
                if (closed) return
                pause = longer(pause)
            } while (!reopen())
        }
    }

    private fun reopen(): Boolean = synchronized(this) {
        if (closed) return true
        try {
            listener = listen(port)
            true
        } catch (_: Throwable) {
            // Someone else has the port for now.
            false
        }
    }

    private fun take(socket: Socket) {
        val first = synchronized(headless) {
            headless += socket
            if (headless.size > HEADLESS) headless.first().also(headless::remove) else null
        }
        if (first != null) quietly(first::close)
        try {
            threads.execute { serve(socket) }
        } catch (_: Throwable) {
            // No thread to be had: closed, or none left.
            quietly(socket::close)
            noLongerHeadless(socket)
        }
    }

    /** [socket]'s head has come, or never will. */
    private fun noLongerHeadless(socket: Socket) {
        synchronized(headless) { headless -= socket }
    }

    /** Answers the one request of a connection, and closes it. */
    private fun serve(socket: Socket) {
        connections += socket
        try {
            // Closed meanwhile, it may not have seen this one.
            if (closed) return
            socket.tcpNoDelay = true
            val input = socket.source().buffer()
            input.timeout().deadline(headMs, TimeUnit.MILLISECONDS)
            val head = readHead(input)
            noLongerHeadless(socket)
            input.timeout().clearDeadline()
            answerTo(head, socket, input)?.let { status -> answer(socket, status) }
        } catch (_: IOException) {
            // It left, or never said what it wants.
        } catch (t: Throwable) {
            report("failed", t)
        } finally {
            quietly(socket::close)
            noLongerHeadless(socket)
            connections -= socket
        }
    }

    /** The endpoint's own answer: a status, and nothing else. */
    private fun answer(socket: Socket, status: Int) =
        socket.getOutputStream().write("HTTP/1.1 $status \r\nContent-Length: 0\r\nConnection: close\r\n\r\n".toByteArray())

    /** A request's line and its headers, up to [HEAD_LINES] and 64 KiB of them. */
    private fun readHead(input: BufferedSource): List<String> {
        val lines = mutableListOf<String>()
        var left = HEAD_BYTES
        while (true) {
            val line = input.readUtf8LineStrict(left)
            if (line.isEmpty()) return lines
            // Short ones cost far more than their letters.
            if (lines.size == HEAD_LINES) throw ProtocolException("too many lines")
            lines += line
            left -= line.length
        }
    }

    /** Does what [head] asks for. The status it gets when that isn't a site's answer; null once it had one. */
    private fun answerTo(head: List<String>, socket: Socket, input: BufferedSource): Int? {
        fun headers(name: String) = head.drop(1).filter { it.substringBefore(':').equals(name, ignoreCase = true) }
            .map { it.substringAfter(':').trim() }

        val sent = headers("X-Sky-Token").singleOrNull() ?: return 403
        if (!MessageDigest.isEqual(sent.toByteArray(), token.toByteArray())) return 403
        val (method, target) = head[0].split(' ').takeIf { it.size == 3 } ?: return 400
        val asked = "http://127.0.0.1$target".toHttpUrlOrNull() ?: return 400
        if (asked.encodedPath != "/v1/ping" && asked.encodedPath != "/v1/fetch") return 404
        if (method != "GET" && method != "HEAD") return 405
        // This has the first of a request's two threads.
        if (asked.encodedPath == "/v1/ping") return if (threads.activeCount < threads.maximumPoolSize) 200 else 503

        val handle = asked.queryParameterValues("handle").singleOrNull() ?: return 400
        val request = requestFor(asked, method) ?: return 400
        val named = headers("X-Sky-Outlet")
        if (named.isNotEmpty()) outlet = named.singleOrNull()?.let(::readOutlet) ?: return 400
        val session = headers("X-Sky-Session")
        if (session.size > 1 || session.any { !SESSION.matches(it) }) return 400
        val client = clientFor(handle) ?: return 410
        if (!places.tryAcquire()) return 503
        try {
            val call = client.newCall(request)
            session.firstOrNull()?.let { id -> call.tag(OutletSession::class.java) { OutletSession(id) } }
            val fetch = Fetch(call, socket)
            try {
                threads.execute(fetch.work)
            } catch (_: RejectedExecutionException) {
                return 503
            }
            try {
                // Its reader has nothing more to say. This ends when it leaves, or with the connection when its answer fails.
                val ignored = Buffer()
                while (input.read(ignored, 8192) >= 0) ignored.clear()
            } finally {
                fetch.end()
            }
        } finally {
            places.release()
        }
        return null
    }

    /** The request [asked] is for, as the video's player would make it; null when it can't be made out. */
    private fun requestFor(asked: HttpUrl, method: String): Request? {
        val address = asked.queryParameterValues("url").singleOrNull()?.toHttpUrlOrNull() ?: return null
        val packed = asked.queryParameterValues("h")
        val headers = if (packed.isEmpty()) emptyList() else packed.singleOrNull()?.let(::unpack) ?: return null
        return try {
            Request.Builder().url(address).method(method, null).apply { headers.forEach { (name, value) -> addHeader(name, value) } }.build()
        } catch (_: IllegalArgumentException) {
            // A header OkHttp refuses.
            null
        }
    }

    private fun readOutlet(named: String): Outlet? {
        val (port, token) = OUTLET.matchEntire(named)?.destructured ?: return null
        return Outlet(port.toInt().takeIf { it in 1..65_535 } ?: return null, token)
    }

    /** The client for one request of [handle]'s video; null when nobody knows the handle (any more). */
    private fun clientFor(handle: String): OkHttpClient? = VideoInterceptors.builderFor(handle)
        // One wait has the outlet's own in it, up to the site's first byte: that one gives up first.
        ?.readTimeout(patienceMs, TimeUnit.MILLISECONDS)
        // Last. All requests to it have one address: a cache would give one segment for another, and this client has none.
        ?.addInterceptor(OutletInterceptor { outlet })
        ?.build()

    /** One answer on its way: [call]'s, to the reader at [socket]. */
    private inner class Fetch(private val call: Call, private val socket: Socket) {
        val work = FutureTask(::run, null)

        /** Its reader left, or has all of it. */
        @Volatile
        private var over = false

        /** Whether the site's answer has begun to go out: it can't be another one then. */
        private var begun = false

        /** Ends the site's request wherever it is, and an extension's code that hangs. */
        fun end() {
            over = true
            call.cancel()
            work.cancel(true)
        }

        private fun run() {
            var answer: Response? = null
            var whole = false
            try {
                answer = call.execute()
                pass(answer)
                whole = true
            } catch (t: Throwable) {
                if (over || t is ReaderLeft) return
                report(if (begun) "cut" else "502", t)
                if (!begun) quietly { answer(socket, 502) }
            } finally {
                // Cancelled before it's closed: that would wait for more of an answer that isn't read to its end. And an
                // interceptor that failed may have left one open.
                call.cancel()
                // What a paused reader hasn't read yet waits in the system, which drops it after a minute or two when nobody
                // holds the connection. So after a whole answer this only says that it was all, and [answerTo] waits.
                quietly(if (whole) socket::shutdownOutput else socket::close)
                // Last: it can be the extension's own, and fail or hang.
                quietly { answer?.close() }
            }
        }

        private fun pass(answer: Response) {
            if (answer.code !in 200..599) throw ProtocolException("no status of an answer")
            // Its reader's method, not the site's: the extension may have asked in another way.
            val headOnly = call.request().method == "HEAD"
            val head = headOf(answer, headOnly)
            val length = answer.body.contentLength()
            val source = answer.body.source()
            begun = true
            write(head)
            if (headOnly || hasNoBody(answer)) return
            val piece = ByteArray(CHUNK_ROOM + PIECE + 2)
            if (length >= 0) {
                var left = length
                while (left > 0) {
                    val read = source.read(piece, 0, minOf(left, PIECE.toLong()).toInt())
                    if (read < 0) throw EOFException()
                    write(piece, 0, read)
                    left -= read
                }
                return
            }
            while (true) {
                val read = source.read(piece, CHUNK_ROOM, PIECE)
                if (read < 0) break
                // One of no length would be the last.
                if (read == 0) continue
                // Its length goes right in front of it, so that a chunk is one write.
                val size = "${read.toString(16)}\r\n".toByteArray()
                size.copyInto(piece, CHUNK_ROOM - size.size)
                piece[CHUNK_ROOM + read] = '\r'.code.toByte()
                piece[CHUNK_ROOM + read + 1] = '\n'.code.toByte()
                write(piece, CHUNK_ROOM - size.size, size.size + read + 2)
            }
            write("0\r\n\r\n".toByteArray())
        }

        private fun write(bytes: ByteArray, from: Int = 0, count: Int = bytes.size) = try {
            socket.getOutputStream().write(bytes, from, count)
        } catch (e: IOException) {
            throw ReaderLeft(e)
        }
    }

    private class ReaderLeft(cause: IOException) : IOException(cause)

    /** Whether HTTP gives an answer of this status no body, to any request. */
    private fun hasNoBody(answer: Response): Boolean = answer.code == 204 || answer.code == 304

    /**
     * What goes out in front of [answer]'s body: the site's headers, without those of its connection. The length and the
     * type are the body's own, as ExoPlayer takes them: an extension may have changed it, and left the headers.
     */
    private fun headOf(answer: Response, headOnly: Boolean): ByteArray {
        val dropped = NOT_PASSED + answer.headers("Connection").flatMap { it.split(',') }.map { it.trim().lowercase() }
        val headers = answer.headers.filterTo(mutableListOf()) { (name) ->
            name.lowercase().let { it !in dropped && !it.startsWith("x-sky-") }
        }
        (answer.body.contentType()?.toString() ?: answer.header("Content-Type"))?.let { headers += "Content-Type" to it }
        lengthOf(answer, headOnly)?.let { headers += it }
        headers += "X-Sky-Final-Url" to "${answer.request.url}".substringBefore('#')
        headers += "Connection" to "close"
        val text = StringBuilder("HTTP/1.1 ${answer.code} \r\n")
        for ((name, value) in headers) {
            // One that would break the head is left out.
            if (NAME.matches(name) && value.none { it < ' ' && it != '\t' || it == '\u007f' }) text.append("$name: $value\r\n")
        }
        return text.append("\r\n").toString().toByteArray()
    }

    /** The header that tells how long [answer]'s body is; null when nothing is known of one that doesn't come. */
    private fun lengthOf(answer: Response, headOnly: Boolean): Pair<String, String>? {
        if (hasNoBody(answer)) return null
        val length = answer.body.contentLength()
        if (!headOnly) return if (length >= 0) "Content-Length" to "$length" else "Transfer-Encoding" to "chunked"
        // OkHttp gives the answer to a HEAD an empty body: how long a GET's is, only the site says.
        val told = if (length > 0) length else answer.header("Content-Length")?.toLongOrNull()?.takeIf { it >= 0 }
        return told?.let { "Content-Length" to "$it" }
    }

    /** Tells the log what became of a request, and the app when it ran out of memory. */
    private fun report(what: String, error: Throwable) = try {
        if (Json.outOfMemory(error)) HostHooks.pluginFailed(error, false)
        HostHooks.log("video endpoint: $what ${Json.rootCause(error).javaClass.name}")
    } catch (_: Throwable) {
        // Out of memory again, say: the answer matters more.
    }

    /** For what may fail, and changes nothing when it does. */
    private fun quietly(act: () -> Unit) {
        try {
            act()
        } catch (_: Throwable) {
        }
    }

    companion object {
        /** How many requests it has places for. */
        internal const val REQUESTS = 32

        /** How long a request may take to say what it wants, in 64 KiB at most. */
        internal const val HEAD_MS = 10_000L
        private const val HEAD_BYTES = 64 * 1024L

        /** The most lines of a head: the app's proxy sends a handful. */
        private const val HEAD_LINES = 100

        /** How many connections may be without their whole head at a time. */
        internal const val HEADLESS = 16

        /** How long it waits for a byte: longer than the outlet, which gives up on a site after 30 s. */
        internal const val PATIENCE_MS = 45_000L

        /** How long a thread with nothing to do stays. */
        internal const val IDLE_MS = 10_000L

        /** What OkHttp hands out at most in one go. */
        private const val PIECE = 8 * 1024

        /** For a chunk's length in front of it, in hex: "2000\r\n". */
        private const val CHUNK_ROOM = 6

        private val LOOPBACK = InetAddress.getByAddress(byteArrayOf(127, 0, 0, 1))
        private val OUTLET = Regex("""(\d{1,5}) ([\x21-\x7e]+)""")
        private val SESSION = Regex("""[\w-]{1,64}""")
        private val NAME = Regex("""[!#$%&'*+.^_`|~0-9A-Za-z-]+""")

        /** Headers of the site's own connection, and the two an answer gets anew. */
        private val NOT_PASSED = setOf(
            "connection", "keep-alive", "proxy-authenticate", "proxy-authorization", "proxy-connection", "te", "trailer",
            "transfer-encoding", "upgrade", "content-length", "content-type",
        )

        internal var current: VideoEndpoint? = null
            private set

        /**
         * The endpoint, started when there is none. One that runs is asked first whether it still answers at its own
         * address: when it doesn't, and doesn't come back, another takes its place, with a port and a token of its own. That
         * takes three to four seconds, so this isn't for a thread that draws.
         */
        @Synchronized
        fun running(): VideoEndpoint {
            current?.let { if (it.answers()) return it else it.close() }
            return VideoEndpoint().also { current = it }
        }

        internal fun listen(port: Int): ServerSocket = ServerSocket(port, 128, LOOPBACK)

        /** The pause before the next try for a listener: none at first, then from 100 ms up to 2 s. */
        internal fun longer(pause: Long): Long = (2 * pause).coerceIn(100, 2_000)
    }
}
