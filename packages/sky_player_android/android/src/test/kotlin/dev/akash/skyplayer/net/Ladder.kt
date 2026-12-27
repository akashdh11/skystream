package dev.akash.skyplayer.net

import android.os.SystemClock
import androidx.media3.common.util.Util
import java.io.ByteArrayOutputStream
import java.time.Instant
import java.util.concurrent.CopyOnWriteArrayList
import mockwebserver3.MockResponse
import mockwebserver3.MockResponseBody
import mockwebserver3.SocketEffect
import okio.Buffer
import okio.BufferedSink

/** How long each segment of a [Ladder] is. */
internal const val RUNG_S = 4

private const val PICTURES_A_SECOND = 10

/** From one whole picture to the next: two seconds. */
private const val WHOLE_EVERY = 20

private const val SOUND_BYTES = 64

/** How fast a server sends, by the clock of the test. */
internal class Speed(@Volatile var kilobits: Double) {
    /** Nobody listens any more, and that clock stands still. */
    @Volatile
    var isOver = false

    fun answer(bytes: ByteArray) = MockResponse.Builder().body(object : MockResponseBody {
        override val contentLength = bytes.size.toLong()

        override fun writeTo(sink: BufferedSink) {
            var sent = 0
            var freeAtMs = SystemClock.elapsedRealtime().toDouble()
            while (sent < bytes.size && !isOver) {
                val part = minOf(2_000, bytes.size - sent)
                freeAtMs += part * 8 / kilobits
                while (SystemClock.elapsedRealtime() < freeAtMs && !isOver) Thread.sleep(1)
                sink.write(bytes, sent, part)
                sink.flush()
                sent += part
            }
        }
    }).build()
}

/**
 * An HLS stream in two pictures, `/high` with 600 kbit/s and `/low` with 150, both with the same sound in
 * each segment. The playlists don't say that a segment can be played by itself. [wholeAt] is which picture
 * of a low segment is the first whole one. [isCutApart]: the low segments begin two seconds before the high ones, and
 * each has one whole picture. With [lateMs] the playlists have dates, by which their end was so long ago. The low
 * playlist's window is [lowAhead] segments further than the high one's.
 */
internal class Ladder(
    private val origin: Origin,
    private val speed: Speed,
    private val segments: Int,
    private val isLive: Boolean = false,
    private val wholeAt: Int = 0,
    private val isCutApart: Boolean = false,
    private val lateMs: Long? = null,
    private val lowAhead: Int = 0,
) {
    private val beganAtMs = SystemClock.elapsedRealtime()
    private val beganOnMs = System.currentTimeMillis()

    /** Which segments were asked for, in order: `high 0`. */
    val asked = CopyOnWriteArrayList<String>()

    /** Comes before the answer to each of them, and may give another. */
    var onAsked: (String) -> MockResponse? = { null }

    init {
        origin.on("/master.m3u8") { speed.answer(MASTER.encodeToByteArray()) }
        for (rung in Rung.entries) {
            origin.on("/${rung.path}/index.m3u8") { speed.answer(playlist(rung).encodeToByteArray()) }
            for (number in 0 until segments) {
                origin.on("/${rung.path}/$number.ts") {
                    val name = "${rung.path} $number"
                    asked += name
                    val isGone = number < oldest() - 2
                    onAsked(name) ?: if (isGone) MockResponse(code = 404) else speed.answer(segment(rung, number))
                }
            }
        }
    }

    /** Only the first half of a high segment, and then the connection breaks. */
    fun brokenOff(number: Int): MockResponse {
        val bytes = segment(Rung.HIGH, number)
        return MockResponse.Builder()
            .body(Buffer().write(bytes, 0, bytes.size / 2))
            .setHeader("Content-Length", bytes.size)
            .addHeader("Connection", "close")
            .onResponseEnd(SocketEffect.ShutdownConnection)
            .build()
    }

    /** A live one has six segments at first, and one more every four seconds, for which the oldest goes. */
    private fun oldest() =
        if (isLive) ((SystemClock.elapsedRealtime() - beganAtMs) / (RUNG_S * 1_000)).toInt() else 0

    private fun startS(rung: Rung, number: Int) =
        if (isCutApart && rung == Rung.LOW && number in 1 until segments) number * RUNG_S - 2 else number * RUNG_S

    private fun playlist(rung: Rung) = buildString {
        val oldest = if (rung == Rung.LOW) maxOf(0, oldest() + lowAhead) else oldest()
        val end = if (isLive) minOf(oldest + 6, segments) else segments
        append("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:$RUNG_S\n#EXT-X-MEDIA-SEQUENCE:$oldest\n")
        if (lateMs != null) {
            // It began with six segments.
            val date = Instant.ofEpochMilli(beganOnMs - lateMs + (oldest - 6) * RUNG_S * 1_000)
            append("#EXT-X-PROGRAM-DATE-TIME:$date\n")
        }
        for (number in oldest until end) {
            append("#EXTINF:${startS(rung, number + 1) - startS(rung, number)}.000,\n$number.ts\n")
        }
        if (!isLive) append("#EXT-X-ENDLIST\n")
    }

    private enum class Rung(val path: String, val kilobits: Int, parameters: String) {
        // 128 x 72 and 64 x 36: what each picture's bytes begin with (SPS, PPS), as x264 writes it.
        HIGH("high", 600, "000000016742c00ada082fe5c044000003000400000300503c489a800000000168ce0fc8"),
        LOW("low", 150, "000000016742c00ada11fe7c0440000003004000000503c489a80000000168ce0fc8"),
        ;

        val parameters = parameters.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    }

    private fun segment(rung: Rung, number: Int): ByteArray {
        val out = Muxer()
        val fromS = startS(rung, number)
        val pictures = (startS(rung, number + 1) - fromS) * PICTURES_A_SECOND
        val pictureBytes = rung.kilobits * 1_000 / 8 / PICTURES_A_SECOND
        val soundMs = { frame: Int -> frame * 1_024 * 1_000.0 / 48_000 }
        var frame = 0
        while (soundMs(frame) < fromS * 1_000) frame++
        for (picture in 0 until pictures) {
            val atMs = fromS * 1_000 + picture * 1_000 / PICTURES_A_SECOND
            val isWhole = if (isCutApart && rung == Rung.LOW) picture == 0
            else picture % WHOLE_EVERY == if (rung == Rung.LOW) wholeAt else 0
            val slice = byteArrayOf(0, 0, 0, 1, if (isWhole) 0x65 else 0x41)
            out.picture(atMs.toDouble(), AHEAD + rung.parameters + slice + ByteArray(pictureBytes) { 0x55 })
            val untilMs = atMs + 1_000 / PICTURES_A_SECOND
            while (soundMs(frame) < untilMs) out.sound(soundMs(frame++))
        }
        return out.bytes()
    }

    private companion object {
        /** Where a picture begins. */
        val AHEAD = byteArrayOf(0, 0, 0, 1, 9, 0xF0.toByte())

        const val MASTER = "#EXTM3U\n#EXT-X-VERSION:3\n" +
            "#EXT-X-STREAM-INF:BANDWIDTH=640000,RESOLUTION=128x72,CODECS=\"avc1.42c00a,mp4a.40.2\"\nhigh/index.m3u8\n" +
            "#EXT-X-STREAM-INF:BANDWIDTH=170000,RESOLUTION=64x36,CODECS=\"avc1.42c00a,mp4a.40.2\"\nlow/index.m3u8\n"
    }
}

/** An MPEG transport stream, as far as Media3 reads it: H.264 pictures and AAC sound. */
private class Muxer {
    private val out = ByteArrayOutputStream()
    private val counts = IntArray(0x103)

    init {
        section(0, "00b00d0001c100000001e100")
        section(PROGRAM, "02b0170001c10000e101f0001be101f0000fe102f000")
    }

    fun bytes(): ByteArray = out.toByteArray()

    fun picture(atMs: Double, bytes: ByteArray) = packets(PICTURE, head(0xE0, 0, atMs) + bytes)

    fun sound(atMs: Double) {
        val frame = ByteArray(SOUND_BYTES)
        // One channel at 48 kHz, and how long the frame is.
        for ((place, byte) in intArrayOf(0xFF, 0xF1, 0x4C, 0x40, SOUND_BYTES shr 3, 0x1F, 0xFC).withIndex()) {
            frame[place] = byte.toByte()
        }
        packets(SOUND, head(0xC0, SOUND_BYTES + 8, atMs) + frame)
    }

    private fun section(pid: Int, hex: String) {
        val bytes = hex.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
        val sum = Util.crc32(bytes, 0, bytes.size, -1)
        val whole = byteArrayOf(0) + bytes + ByteArray(4) { (sum ushr 24 - 8 * it).toByte() }
        packets(pid, whole + ByteArray(ROOM - whole.size) { -1 })
    }

    private fun head(stream: Int, length: Int, atMs: Double): ByteArray {
        // Ten seconds on, as a stream doesn't begin at zero.
        val time = ((atMs + 10_000) * 90).toLong()
        return intArrayOf(
            0, 0, 1, stream, length shr 8, length and 0xFF, 0x80, 0x80, 5,
            0x21 or (time shr 29 and 0x0E).toInt(),
            (time shr 22 and 0xFF).toInt(),
            (time shr 14 and 0xFE or 1).toInt(),
            (time shr 7 and 0xFF).toInt(),
            (time shl 1 and 0xFE or 1).toInt(),
        ).map { it.toByte() }.toByteArray()
    }

    private fun packets(pid: Int, bytes: ByteArray) {
        for (from in bytes.indices step ROOM) {
            val length = minOf(ROOM, bytes.size - from)
            val empty = ROOM - length
            out.write(0x47)
            out.write((if (from == 0) 0x40 else 0) or (pid shr 8))
            out.write(pid and 0xFF)
            out.write((if (empty > 0) 0x30 else 0x10) or (counts[pid]++ and 0x0F))
            if (empty > 0) out.write(empty - 1)
            if (empty > 1) out.write(0)
            repeat(empty - 2) { out.write(0xFF) }
            out.write(bytes, from, length)
        }
    }

    private companion object {
        const val ROOM = 184
        const val PROGRAM = 0x100
        const val PICTURE = 0x101
        const val SOUND = 0x102
    }
}
