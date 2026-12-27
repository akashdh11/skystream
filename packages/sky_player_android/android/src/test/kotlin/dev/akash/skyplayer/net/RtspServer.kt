package dev.akash.skyplayer.net

import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.IOException
import java.io.InputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.Base64
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.concurrent.thread

/** Read off a real encoder. */
private const val SPS_AND_PPS = "Z2QAH6zZQPARabIAAAMACAAAAwGcHjBjLA==,aOvjyyLA"
private const val PICTURE_MS = 100L
private const val PICTURE_TRACK = 0
private const val SOUND_TRACK = 1

/**
 * A media server for the tests, on this device: a picture that is all keyframes, and sound. It is a channel, or a
 * recording of [lengthMs]. It sends in time, half a second ahead, and remembers what it was asked.
 */
internal class RtspServer(private val lengthMs: Long? = null) : Closeable {
    /** One request, by its method, its address and its headers. */
    class Request(lines: List<String>) {
        val method = lines[0].substringBefore(' ')
        val address = lines[0].split(' ')[1]
        private val headers = lines.drop(1).associate { it.substringBefore(':').lowercase() to it.substringAfter(':').trim() }
        operator fun get(name: String) = headers[name.lowercase()]
    }

    private val here = InetAddress.getByName("127.0.0.1")
    private val socket = ServerSocket(0, 20, here)
    val port: Int get() = socket.localPort
    private val lines = CopyOnWriteArrayList<Line>()
    val asked = CopyOnWriteArrayList<Request>()

    /** A whole answer in place of the usual one, without its number. An empty one: there is none. */
    @Volatile
    var answer: (Request) -> String? = { null }

    /** Changes what it says otherwise. */
    @Volatile
    var edit: (Request, String) -> String = { _, answer -> answer }

    /** Up to where it has media, whatever it promises. */
    @Volatile
    var lastMs = lengthMs ?: Long.MAX_VALUE

    /** What it does when there is no more: most say nothing. */
    @Volatile
    var hangsUp = false

    @Volatile
    var isMute = false

    /** Whether it reports on its media, as most do, whatever comes of that itself. */
    @Volatile
    var reports = false

    /** How large a picture is. */
    @Volatile
    var pictureBytes = 200

    /** Refuses whoever comes. */
    @Volatile
    var isDown = false

    /** So many bytes of media have been sent. */
    @Volatile
    var sentBytes = 0L
        private set

    /** Who may come, and whether it asks by a digest. */
    @Volatile
    var viewer: String? = null

    @Volatile
    var asksByDigest = true

    /** How many lines there have been, and how many there are. */
    val accepted get() = lines.size
    val open get() = lines.count { !it.isClosed }

    private val acceptor = thread(name = "server") {
        try {
            while (true) {
                val client = socket.accept()
                if (isDown) client.close() else lines += Line(client)
            }
        } catch (_: IOException) {
            // It is closed.
        }
    }

    fun at(path: String = "/live", user: String? = null) =
        "rtsp://${user?.let { "$it@" }.orEmpty()}camera.example:$port$path"

    /** A question of its own. What is said to it is in [asked]. */
    fun ask(method: String) = lines.forEach { it.ask(method) }

    /** All lines break. */
    fun hangUp() = lines.forEach(Line::close)

    override fun close() {
        socket.close()
        acceptor.join()
        hangUp()
    }

    private inner class Line(private val client: Socket) : Closeable {
        @Volatile
        var isClosed = false
            private set
        private val input: InputStream = client.getInputStream()

        /** Where each track goes to: a channel of this line, or a port. */
        private val channels = HashMap<Int, Int>()
        private val ports = HashMap<Int, Int>()

        @Volatile
        private var sender: Sender? = null

        init {
            thread(name = "server line") {
                try {
                    while (true) reply(Request(readMessage()))
                } catch (_: IOException) {
                    // Somebody has hung up.
                } finally {
                    close()
                }
            }
        }

        fun ask(method: String) = write("$method rtsp://camera.example/live RTSP/1.0\r\nCSeq: 9\r\n\r\n".toByteArray())

        override fun close() {
            isClosed = true
            sender?.isOver = true
            client.close()
        }

        private fun readMessage(): List<String> {
            val lines = mutableListOf<String>()
            while (true) {
                val line = ByteArrayOutputStream()
                while (true) {
                    val byte = input.read()
                    if (byte < 0) throw IOException()
                    if (byte == '\n'.code) break
                    line.write(byte)
                }
                val text = line.toString().removeSuffix("\r")
                if (text.isEmpty() && lines.isNotEmpty()) return lines
                if (text.isNotEmpty()) lines += text
            }
        }

        private fun reply(request: Request) {
            asked += request
            if (request.method.startsWith("RTSP/")) return
            val own = answer(request)
            val said = own ?: edit(request, usual(request))
            if (said.isNotEmpty()) {
                val (head, body) = if ("\r\n\r\n" in said) said.split("\r\n\r\n", limit = 2) else listOf(said, "")
                val number = if (own == null || "CSeq" !in said) "\r\nCSeq: ${request["CSeq"]}" else ""
                val length = if (body.isEmpty()) "" else "\r\nContent-Length: ${body.length}"
                write("$head$number$length\r\n\r\n$body".replace("CSeq: none\r\n", "").toByteArray())
            }
            if (request.method == "SETUP" && "interleaved=" in said) {
                channels[request.address.last().digitToInt()] = said.substringAfter("interleaved=").substringBefore('-').toInt()
            }
            if (request.method == "PLAY" && said.startsWith("RTSP/1.0 200")) play(request)
        }

        @Synchronized
        private fun write(bytes: ByteArray) = client.getOutputStream().write(bytes)

        private fun usual(request: Request): String {
            if (!isKnown(request)) {
                val way = if (asksByDigest) """Digest realm="films", nonce="$NONCE", algorithm=MD5""" else """Basic realm="films""""
                return "RTSP/1.0 401 Unauthorized\r\nWWW-Authenticate: $way"
            }
            return when (request.method) {
                "DESCRIBE" -> "RTSP/1.0 200 OK\r\nContent-Type: application/sdp\r\n\r\n${description()}"
                "SETUP" -> "RTSP/1.0 200 OK\r\nSession: 12345678;timeout=60\r\nTransport: ${transport(request)}"
                "PLAY" -> {
                    sender?.isOver = true
                    val from = fromMs(request)
                    val tracks = (channels.keys + ports.keys).joinToString(",") {
                        "url=rtsp://camera.example:$port/live/track$it;seq=${numbers[it]};rtptime=${time(it, from)}"
                    }
                    val range = if (lengthMs == null) "npt=0.000-" else "npt=${from / 1000.0}-${lengthMs / 1000.0}"
                    "RTSP/1.0 200 OK\r\nSession: 12345678\r\nRange: $range\r\nRTP-Info: $tracks"
                }
                "PAUSE", "TEARDOWN" -> "RTSP/1.0 200 OK\r\nSession: 12345678".also { sender?.isOver = true }
                else -> "RTSP/1.0 200 OK\r\nPublic: OPTIONS, DESCRIBE, SETUP, PLAY, PAUSE, TEARDOWN"
            }
        }

        private fun fromMs(request: Request): Long {
            if (lengthMs == null) return 0
            val ms = (request["Range"]!!.substringAfter("npt=").substringBefore('-').toDouble() * 1_000).toLong()
            return ms - ms % PICTURE_MS
        }

        private fun transport(request: Request): String {
            val track = request.address.last().digitToInt()
            val asked = request["Transport"]!!
            val number = asked.substringAfterLast('=').substringBefore('-').toInt()
            if ("TCP" !in asked) ports[track] = number
            return if ("TCP" in asked) asked else "$asked;server_port=9000-9001"
        }

        private fun play(request: Request) {
            sender = Sender(fromMs(request)).also { it.start() }
        }

        private val numbers = IntArray(2) { 1_000 }

        /** Each track has a clock of its own, which begins anywhere. */
        private fun time(track: Int, ms: Long) = if (track == PICTURE_TRACK) 700_000 + ms * 90 else 5_000 + ms * 48

        private inner class Sender(private val fromMs: Long) : Thread("server media") {
            @Volatile
            var isOver = false
            private val udp = if (ports.isEmpty()) null else DatagramSocket(0, here)

            override fun run() {
                val began = System.nanoTime()
                var pictureMs = fromMs
                var sounds = (fromMs * 48 + 1_023) / 1_024
                try {
                    while (!isOver) {
                        val dueMs = minOf(fromMs + 500 + (System.nanoTime() - began) / 1_000_000, lastMs - 1)
                        while (!isOver && pictureMs <= dueMs) {
                            send(PICTURE_TRACK, 96, time(PICTURE_TRACK, pictureMs), picture())
                            pictureMs += PICTURE_MS
                        }
                        while (!isOver && sounds * 1_024 / 48 <= dueMs) {
                            // The length of all headers in bits, and one header: the size of a frame.
                            val frame = ByteArray(20)
                            val head = ByteBuffer.allocate(4).putShort(16).putShort((frame.size shl 3).toShort())
                            send(SOUND_TRACK, 97, 5_000 + sounds * 1_024, head.array() + frame)
                            sounds++
                        }
                        if (reports) for (channel in channels.values) write(framed(channel + 1, ByteArray(28)))
                        if (hangsUp && pictureMs >= lastMs) close()
                        sleep(5)
                    }
                } catch (_: IOException) {
                    // Nobody listens any more.
                } finally {
                    udp?.close()
                }
            }

            /** A keyframe in one piece. */
            private fun picture() = ByteArray(pictureBytes).also { it[0] = 0x65 }

            private fun send(track: Int, type: Int, time: Long, content: ByteArray) {
                if (isMute || track !in channels && track !in ports) return
                val packet = ByteBuffer.allocate(12 + content.size)
                    .put(0x80.toByte()).put((0x80 or type).toByte()).putShort((numbers[track]++).toShort())
                    .putInt(time.toInt()).putInt(track + 1).put(content).array()
                sentBytes += packet.size
                ports[track]?.let { return udp!!.send(DatagramPacket(packet, packet.size, here, it)) }
                write(framed(channels[track]!!, packet))
            }

            private fun framed(channel: Int, packet: ByteArray) = ByteBuffer.allocate(4 + packet.size)
                .put('$'.code.toByte()).put(channel.toByte()).putShort(packet.size.toShort()).put(packet).array()
        }
    }

    private fun isKnown(request: Request): Boolean {
        val viewer = viewer ?: return true
        val said = request["Authorization"] ?: return false
        if (!asksByDigest) return said == "Basic " + Base64.getEncoder().encodeToString(viewer.toByteArray())
        val (name, password) = viewer.split(':', limit = 2)
        val expected = md5("${md5("$name:films:$password")}:$NONCE:${md5("${request.method}:${request.address}")}")
        return """username="$name"""" in said && """response="$expected"""" in said
    }

    private fun md5(text: String) =
        MessageDigest.getInstance("MD5").digest(text.toByteArray()).joinToString("") { "%02x".format(it) }

    fun description() = listOfNotNull(
        "v=0", "o=- 1 1 IN IP4 127.0.0.1", "s=Films", "t=0 0",
        lengthMs?.let { "a=range:npt=0-${it / 1000.0}" } ?: "a=range:npt=now-",
        "m=video 0 RTP/AVP 96", "a=rtpmap:96 H264/90000",
        "a=fmtp:96 packetization-mode=1;profile-level-id=64001F;sprop-parameter-sets=$SPS_AND_PPS",
        "a=control:track$PICTURE_TRACK",
        "m=audio 0 RTP/AVP 97", "a=rtpmap:97 mpeg4-generic/48000/2",
        "a=fmtp:97 streamtype=5;profile-level-id=1;mode=AAC-hbr;config=1190;sizelength=13;indexlength=3;indexdeltalength=3",
        "a=control:track$SOUND_TRACK",
    ).joinToString("\r\n", postfix = "\r\n")

    private companion object {
        const val NONCE = "0a1b2c"
    }
}
