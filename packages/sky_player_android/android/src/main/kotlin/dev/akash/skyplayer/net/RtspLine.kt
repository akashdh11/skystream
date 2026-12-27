package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.ParserException
import androidx.media3.datasource.DataSourceException
import androidx.media3.exoplayer.rtsp.SkyRtsp
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.InterruptedIOException
import java.io.OutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.concurrent.ConcurrentHashMap

/*
 * What lies between Media3's RTSP and the network. Media3's own way there has gaps that a player can't have:
 *
 * - It resolves the name and connects on the playback thread, without a limit. That holds up everything.
 * - It doesn't notice when the line breaks, nor when a server never answers.
 * - It takes a server that falls silent for the end of the film.
 * - An answer that isn't as it should be ends the app (see [SkyRtsp]). A server that is much used sends one without a
 *   number when it refuses something. Some questions of a server's own do the same.
 */

/** A server's own word for no, by the numbers of HTTP and a few more (RFC 2326, 7.1.1). */
internal open class RefusedByServer(val status: Int) : IOException("The server says $status")

/** The server has no way to send media over the session's own line. It may over UDP. */
internal class TcpRefused : RefusedByServer(UNSUPPORTED_TRANSPORT)

private const val UNSUPPORTED_TRANSPORT = 461

/** Where the app's link leads. Who signs in there is in [link] only. */
internal class RtspPlace(link: String) {
    private val given = Uri.parse(link.trim())
    private val server = given.encodedAuthority.orEmpty().substringAfterLast('@')
    private val user = given.userInfo?.let { if (':' in it) it else "$it:" }

    val host: String = given.host.orEmpty()
    val port: Int = if (given.port > 0) given.port else DEFAULT_PORT
    val canSignIn = user != null

    /** As Media3 names it to the server. */
    val uri: Uri = given.buildUpon().scheme("rtsp").encodedAuthority(server).build()

    /** For Media3, which cuts the address at the first `@`: a password may have one, too. */
    val link: Uri =
        if (user == null) uri else uri.buildUpon().encodedAuthority("${Uri.encode(user, ":")}@$server").build()

    private companion object {
        const val DEFAULT_PORT = 554
    }
}

/**
 * One line to the server at [place]: for Media3 a socket that is connected at once. In truth its reader connects
 * it, and what is said meanwhile waits. What goes wrong is in the [session], and what the server says gets to
 * Media3 only if that can read it.
 *
 * It never leads anywhere else. A server that sends one on to another address is refused, as any such address is
 * that the app hasn't named (see [Transport]).
 */
internal class RtspLine(
    private val place: RtspPlace,
    private val session: RtspSession,
    private val isOverUdp: Boolean,
    private val times: RtspTimes,
    private val lookup: (host: String) -> List<InetAddress>,
) : Socket() {
    /** A request of Media3's that waits for an answer. */
    private class Asked(val method: String, val range: String?, val channel: Int?)

    private val asked = ConcurrentHashMap<Int, Asked>()

    /** The addresses of the tracks that Media3 has asked for. */
    private val tracks = LinkedHashSet<String>()

    /** Since when an answer is due, by the session's clock ([RtspSession.clockMs]). */
    @Volatile
    private var askedAtMs: Long? = null

    /** Guards the writing. */
    private val lock = Any()

    /** What was said before there was a connection. Null once there is one. */
    private var waiting: ByteArrayOutputStream? = ByteArrayOutputStream()

    @Volatile
    private var socket: Socket? = null

    @Volatile
    private var isOver = false

    // The rest is for the reader only.

    private var hasSignedIn = false

    /** Whether what plays has an end, so that one can seek in it. */
    private var hasEnd = false

    /** What the server calls the channels of its media, and what Media3 has asked it to. Its reports have others. */
    private val channels = HashMap<Int, Int>()

    private val input = Answers()

    private val output = object : OutputStream() {
        override fun write(byte: Int) = write(byteArrayOf(byte.toByte()))

        override fun write(bytes: ByteArray, offset: Int, length: Int) = say(String(bytes, offset, length))
    }

    override fun getOutputStream(): OutputStream = output

    override fun getInputStream(): InputStream = input

    override fun close() {
        isOver = true
        socket?.close()
        super.close()
    }

    /** One whole message at a time. */
    private fun say(message: String) {
        val lines = message.lines()
        val (method, address) = lines[0].split(' ', limit = 3)
        val number = valueOf("CSeq", lines)?.toIntOrNull()
        if (number != null) {
            val channel = valueOf("Transport", lines)?.let(CHANNEL::find)?.groupValues?.get(1)?.toInt()
            asked[number] = Asked(method, valueOf("Range", lines), channel)
            if (method == "SETUP") synchronized(tracks) { tracks += address }
        }
        // Media3 ends a name and password with a line of their own, which would be the end of the message.
        val bytes = message.replace(LONE_BREAK, "").toByteArray()
        synchronized(lock) {
            waiting?.let { return it.write(bytes) }
            // While it plays Media3 asks only to say that it is still there. Not every server answers that.
            if (askedAtMs == null && !(method == "OPTIONS" && session.isPlaying)) askedAtMs = session.clockMs
            checkNotNull(socket).getOutputStream().write(bytes)
        }
    }

    private fun connected(): InputStream {
        val connected = connection()
        synchronized(lock) {
            waiting?.writeTo(connected.getOutputStream())
            waiting = null
            askedAtMs = session.clockMs
        }
        return BufferedInputStream(connected.getInputStream(), 16 * 1024)
    }

    /** Tries each address of the server, and all of them once more. */
    private fun connection(): Socket {
        val untilMs = nowMs() + times.connectMs
        repeat(2) { turn ->
            if (turn > 0) sleep(AGAIN_MS)
            for (address in addresses()) {
                val leftMs = untilMs - nowMs()
                if (leftMs <= 0) throw brokenConnection()
                val tried = Socket().also { socket = it }
                // Whoever has closed this meanwhile has closed the one before.
                if (isOver) tried.close()
                try {
                    tried.connect(InetSocketAddress(address, place.port), minOf(leftMs, times.connectMs / 2).toInt())
                    tried.tcpNoDelay = true
                    tried.soTimeout = LOOK_MS
                    return tried
                } catch (_: IOException) {
                    tried.close()
                }
            }
        }
        throw brokenConnection()
    }

    /** An error of this names the host. */
    private fun addresses() = try {
        lookup(place.host)
    } catch (_: IOException) {
        emptyList()
    }

    private fun sleep(ms: Long) = try {
        Thread.sleep(ms)
    } catch (_: InterruptedException) {
        throw InterruptedIOException()
    }

    /** What the server sends, as far as Media3 may see it: one message or one piece of media after the other. */
    private inner class Answers : InputStream() {
        private var server: InputStream? = null
        private var piece = ByteArray(4 * 1024)
        private var size = 0
        private var given = 0

        override fun read(): Int {
            getNext()
            return piece[given++].toInt() and 0xff
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            if (length == 0) return 0
            getNext()
            val count = minOf(length, size - given)
            piece.copyInto(buffer, offset, given, given + count)
            given += count
            return count
        }

        private fun getNext() {
            try {
                while (given == size) {
                    session.beforeLine()
                    val server = server ?: connected().also { server = it }
                    given = 0
                    size = 0
                    when (val first = server.next()) {
                        MEDIA -> server.media()
                        '\r'.code, '\n'.code -> Unit
                        else -> server.message(first)?.let {
                            piece = it
                            size = it.size
                        }
                    }
                }
            } catch (e: InterruptedIOException) {
                throw e
            } catch (e: IOException) {
                // Over UDP a server may do without this line once it plays, but not without an answer.
                val isLineOnly = isOverUdp && session.isPlaying && e is DataSourceException && !isSilence(e)
                if (!isOver && !isLineOnly) session.fail(e)
                throw e
            } catch (_: RuntimeException) {
                throw session.fail(malformed())
            }
        }

        private fun InputStream.next(): Int {
            while (true) read(::read)?.let { return it }
        }

        private fun InputStream.fill(from: Int, until: Int) {
            var at = from
            while (at < until) read { read(piece, at, until - at) }?.let { at += it }
        }

        /** Null when nothing has come for a moment. The words of an error may hold an address. */
        private inline fun read(what: () -> Int): Int? = try {
            what().also { if (it < 0) throw brokenConnection() }
        } catch (_: SocketTimeoutException) {
            if (Thread.interrupted()) throw InterruptedIOException()
            checkAnswer()
            checkMedia()
            null
        } catch (e: DataSourceException) {
            throw e
        } catch (_: IOException) {
            throw brokenConnection()
        }

        /** An answer may stay away while the media goes on. */
        private fun checkAnswer() {
            val sinceMs = askedAtMs ?: return
            if (session.clockMs - sinceMs > times.answerMs) throw silence()
        }

        /** Over UDP the reader of the packets looks after that. */
        private fun checkMedia() {
            if (!isOverUdp && session.isSilent) throw silence()
        }

        /** A packet in its frame: the channel, and two bytes for the length (RFC 2326, 10.12). */
        private fun InputStream.media() {
            fill(1, FRAME)
            val channel = channels[piece[1].toInt() and 0xff]
            val length = (piece[2].toInt() and 0xff shl 8) or (piece[3].toInt() and 0xff)
            if (piece.size < FRAME + length) piece = piece.copyOf(FRAME + length)
            fill(FRAME, FRAME + length)
            checkAnswer()
            // A server's reports may go on where its media doesn't. Media3 has no use for them.
            if (channel == null) return checkMedia()
            piece[0] = MEDIA.toByte()
            piece[1] = channel.toByte()
            size = FRAME + length
            session.onPacket(length)
        }

        /** Null: there is nothing in it for Media3. */
        private fun InputStream.message(first: Int): ByteArray? {
            val lines = ArrayList<String>()
            var left = MOST_BYTES
            var line = line(first, left)
            while (line.isNotEmpty()) {
                lines += line
                left -= line.length + 2
                line = line(next(), left)
            }
            val length = valueOf("Content-Length", lines)?.toIntOrNull() ?: 0
            if (length !in 0..MOST_BYTES) throw malformed()
            if (piece.size < length) piece = ByteArray(length)
            fill(0, length)
            val status = STATUS.matchAt(lines[0], 0)?.groupValues?.get(1)?.toInt()
            return when {
                status != null -> answer(status, lines.drop(1).filter(HEADER::matches), String(piece, 0, length))
                !REQUEST.matches(lines[0]) -> throw malformed()
                else -> null.also { valueOf("CSeq", lines)?.toIntOrNull()?.let(::decline) }
            }
        }

        private fun InputStream.line(first: Int, most: Int): String {
            val bytes = ByteArrayOutputStream()
            var byte = first
            while (byte != '\n'.code) {
                // Whoever says that much doesn't speak RTSP.
                if (bytes.size() >= most) throw malformed()
                bytes.write(byte)
                byte = next()
            }
            return bytes.toString("UTF-8").removeSuffix("\r")
        }
    }

    /** Answers a question of the server's own as Media3 and VLC do. It only wants to hear that somebody is there. */
    private fun decline(number: Int) = try {
        val answer = written(listOf("RTSP/1.0 405 Method Not Allowed", "CSeq: $number"))
        synchronized(lock) { checkNotNull(socket).getOutputStream().write(answer) }
    } catch (_: IOException) {
        throw brokenConnection()
    }

    /** What Media3 gets of an answer. Null: nothing. */
    private fun answer(status: Int, headers: List<String>, body: String): ByteArray? {
        if (status < 200) return null
        askedAtMs = null
        // Without a number it is the answer to what was asked first: Media3 seldom asks for two things at once.
        val number = valueOf("CSeq", headers)?.toIntOrNull() ?: asked.keys.minOrNull() ?: return null
        val asked = asked.remove(number) ?: return null
        val question = headers.takeIf { status == 401 && place.canSignIn && !hasSignedIn }?.let(::whoAreYou)
        if (question != null) {
            hasSignedIn = true
            return written(listOf("RTSP/1.0 401 Unauthorized", "CSeq: $number", question))
        }
        if (status >= 300) {
            // Media3 asks for it now and then, only to say that it is still there.
            if (asked.method == "OPTIONS" && session.isPlaying) return null
            throw refusal(status, asked)
        }
        val passed = listOf("RTSP/1.0 200 OK", "CSeq: $number") + headers.filter(::isPassed)
        return when (asked.method) {
            "DESCRIBE" -> written(passed, readable(passed.drop(1), body))
            "SETUP" -> {
                val channel = valueOf("Transport", headers)?.let(CHANNEL::find)?.groupValues?.get(1)?.toInt()
                if (asked.channel != null) channels[channel ?: asked.channel] = asked.channel
                written(passed + listOfNotNull(valueOf("Session", headers)?.let(::withPatience)))
            }
            "PLAY" -> written(passed + starts(asked, headers)).also { session.plays() }
            else -> written(passed)
        }
    }

    private fun refusal(status: Int, asked: Asked): IOException = when {
        status < 400 -> UnsupportedAddress()
        // It has forgotten us, or it can't seek like this. A new session begins at the right place.
        status == 454 || status == 455 || session.isPlaying && asked.method != "OPTIONS" -> brokenConnection()
        status == UNSUPPORTED_TRANSPORT && !isOverUdp -> TcpRefused()
        else -> RefusedByServer(status)
    }

    /** The server's question who we are, as Media3 reads it. Null where that has no answer. */
    private fun whoAreYou(headers: List<String>): String? {
        val ways = headers.filter { nameOf(it) == "www-authenticate" }.map(::valueOf)
        fun String.part(name: String) =
            Regex("""\b$name\s*=\s*(?:"([^"]*)"|([^\s,]+))""", RegexOption.IGNORE_CASE).find(this)
                ?.run { groupValues[1] + groupValues[2] }
        for (way in ways.filter { it.startsWith("Digest ", ignoreCase = true) }) {
            if (way.part("algorithm")?.equals("MD5", ignoreCase = true) == false) continue
            val opaque = way.part("opaque")?.let { """, opaque="$it"""" }.orEmpty()
            return """WWW-Authenticate: Digest realm="${way.part("realm")}", nonce="${way.part("nonce")}"$opaque"""
        }
        // What a realm is called doesn't matter here, but Media3 wants one.
        return """WWW-Authenticate: Basic realm="media"""".takeIf { ways.any { it.startsWith("Basic", ignoreCase = true) } }
    }

    /**
     * The [description] without what Media3 can't read: it would refuse all of it for one bad line or track, or end
     * the app. Nor has it more tracks than a film may have: each takes a thread.
     */
    private fun readable(headers: List<String>, description: String): String {
        val lines = description.lines().map(String::trim).filter(DESCRIBED::matches)
        val starts = lines.indices.filter { lines[it].startsWith("m=") }
        val tracks = starts.mapIndexed { i, from -> lines.subList(from, starts.getOrElse(i + 1) { lines.size }) }
            .take(MOST_TRACKS)
        val all = lines.subList(0, starts.firstOrNull() ?: lines.size)
        // Some servers say it of each track. Without an end it is a channel.
        val length = (all + tracks.flatten()).filter { it.startsWith(LENGTH) }
            .firstOrNull { SkyRtsp.hasEnd(it.removePrefix(LENGTH)) == true }
        hasEnd = length != null
        val front = all.filterNot { it.startsWith(LENGTH) } + listOfNotNull(length) +
            MANDATORY.filter { must -> all.none { it.startsWith(must.take(2)) } }
        fun text(lines: List<String>) = lines.joinToString("\r\n", postfix = "\r\n")
        return text(front + tracks.filter { SkyRtsp.canRead(headers, text(front + it), place.uri) }.flatten())
    }

    /** Media3 says twice in this time that it is still there. With a time of zero it would do nothing else. */
    private fun withPatience(session: String): String {
        val seconds = PATIENCE.find(session)?.groupValues?.get(1)?.toIntOrNull()
        val patience = seconds?.let { ";timeout=${it.coerceIn(10, 3_600)}" }.orEmpty()
        return "Session: ${session.substringBefore(';').trim()}$patience"
    }

    /**
     * Where in the film and in the tracks' own time it starts to play. After a seek Media3 throws away all that comes
     * until it knows both. So where the server doesn't say so, a new session has to do. And in a film that one can
     * only begin at the start: Media3 would count from zero wherever that is, and so never get to the end.
     */
    private fun starts(asked: Asked, headers: List<String>): List<String> {
        val times = valueOf("RTP-Info", headers)?.let(::timesOf)
        if (times == null && session.isPlaying) throw brokenConnection()
        if (times == null && hasEnd && asked.range != FROM_THE_START) {
            throw ParserException.createForUnsupportedContainerFeature(null)
        }
        // A channel's own clock is nothing to Media3, which begins at zero.
        val range = valueOf("Range", headers)?.takeIf { hasEnd && SkyRtsp.hasEnd(it) != null } ?: asked.range
        return listOfNotNull(times?.let { "RTP-Info: $it" }, range?.let { "Range: $it" })
    }

    /** With the tracks' names that Media3 knows: a server may call itself something else. Null unless it says all. */
    private fun timesOf(info: String): String? {
        val said = TRACK.findAll(info).map { it.groupValues[1] to it.groupValues[2] }.toList()
        val tracks = synchronized(tracks) { tracks.toList() }
        val each = tracks.mapIndexed { i, track ->
            val (_, times) = said.firstOrNull { (url) -> Uri.parse(url).path == Uri.parse(track).path }
                ?: said.getOrNull(i) ?: return null
            // Some say zero whatever it is. The picture of a channel would then lie hours ahead.
            val time = TIME.find(times)?.groupValues?.get(1)?.takeIf { hasEnd || it.toLong() > 0 } ?: return null
            val number = NUMBER.find(times)?.groupValues?.get(1)
            "url=$track;" + number?.let { "seq=$it;" }.orEmpty() + "rtptime=$time"
        }
        return each.joinToString(",").takeIf { SkyRtsp.canReadTimes(it, place.uri) }
    }

    private fun written(lines: List<String>, body: String = ""): ByteArray {
        // Media3 takes these words for the length wherever they stand, and would wait for all of that.
        if (lines.any { "content-length" in it.lowercase() }) throw malformed()
        val length = if (body.isEmpty()) emptyList() else listOf("Content-Length: ${body.toByteArray().size}")
        return (lines + length).joinToString("\r\n", postfix = "\r\n\r\n$body").toByteArray()
    }

    private fun isPassed(header: String) = nameOf(header) in PASSED

    private companion object {
        const val MEDIA = '$'.code

        /** The mark, the channel and the length. */
        const val FRAME = 4
        const val LOOK_MS = 200
        const val AGAIN_MS = 1_000L

        /** No server has that much to say. */
        const val MOST_BYTES = 256 * 1024
        const val MOST_TRACKS = 16
        val STATUS = Regex("""RTSP/\d\.\d\s+(\d{3})\b""")
        val REQUEST = Regex("""[A-Z_]+ \S+ RTSP/1\.0""")
        val HEADER = Regex("""[^\s:]+:.*""")

        /** The only headers that Media3 needs as they are. Without a list of what a server can do, it just asks. */
        val PASSED = setOf("content-base", "content-location", "transport")

        /** As Media3 asks for it. */
        const val FROM_THE_START = "npt=0.000-"
        val LONE_BREAK = Regex("""(?<!\r)\n""")
        val CHANNEL = Regex("""interleaved=(\d{1,3})""", RegexOption.IGNORE_CASE)
        val PATIENCE = Regex("""timeout\s*=\s*(\d+)""", RegexOption.IGNORE_CASE)
        val DESCRIBED = Regex("""[a-z]=.+""")
        const val LENGTH = "a=range:"
        val MANDATORY = listOf("o=- 0 0 IN IP4 0.0.0.0", "s=-", "t=0 0")
        val TRACK = Regex("""url="?([^;",\s]+)"?([^,]*)""", RegexOption.IGNORE_CASE)
        val TIME = Regex("""rtptime=(\d{1,10})""", RegexOption.IGNORE_CASE)
        val NUMBER = Regex("""seq=(\d{1,5})""", RegexOption.IGNORE_CASE)
    }
}

/** What came is nothing that can be read. Media3's own errors name the address, or hold what the server has sent. */
internal fun malformed(): ParserException = ParserException.createForMalformedManifest(null, null)

private fun nameOf(header: String) = header.substringBefore(':').lowercase()

private fun valueOf(header: String) = header.substringAfter(':').trim()

private fun valueOf(name: String, lines: List<String>): String? =
    lines.firstOrNull { nameOf(it) == name.lowercase() }?.let(::valueOf)
