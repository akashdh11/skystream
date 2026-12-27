package dev.akash.skyplayer

import android.os.SystemClock
import androidx.media3.common.util.Util
import dev.akash.skyplayer.net.Origin
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.time.Instant
import mockwebserver3.MockResponse

/* Streams that a test serves, small enough to be made here. What is in them is silence or nothing. */

/** The wall clock of the channels when the device's clock was at zero. */
internal const val EPOCH_MS = 1_700_000_000_000L

internal fun timeText(ms: Long) = Instant.ofEpochMilli(ms).toString()

/** 1024 samples of AAC in an ADTS frame, of which nothing but the header means anything. 48 000 a second. */
private val FRAME = byteArrayOf(
    0xFF.toByte(), 0xF1.toByte(), 0x4C, 0x80.toByte(), 0x02, 0x1F, 0xFC.toByte(), *ByteArray(9),
)

internal const val SEGMENT_MS = 1_920L

/** Ninety frames. */
private val SEGMENT = List(90) { FRAME }.reduce(ByteArray::plus)

/**
 * A channel as HLS. A segment goes on air whenever the time of one has passed. In MP4 what each segment begins with is a file
 * of its own, which the server always gives, and which names a [picture]. Its segments are of sound alone, or what [content] is.
 */
internal class HlsChannel(
    private val origin: Origin,
    val path: String = "/live.m3u8",
    private val inMp4: Boolean = false,
    private val picture: String? = null,
    private val content: ((number: Int) -> ByteArray)? = null,
) {
    private val bornAtMs = SystemClock.elapsedRealtime()

    /** Which segments the playlist names when so many have gone on air. */
    @Volatile
    var names: (aired: Int) -> IntRange = { it until it + 8 }

    /** What it says of the time a segment went on air: the true one, another, or null for nothing. */
    @Volatile
    var saysTime: (trueMs: Long) -> Long? = { null }

    /** Whether it has ended when so many have gone on air. */
    @Volatile
    var isOver: (aired: Int) -> Boolean = { false }

    /** With what status it answers for a segment in place of it. */
    @Volatile
    var refuses: (number: Int) -> Int? = { null }

    val aired: Int get() = ((SystemClock.elapsedRealtime() - bornAtMs) / SEGMENT_MS).toInt()

    init {
        origin.on(path) { MockResponse.Builder().body(playlist()).build() }
        if (inMp4) origin.serve("/front.mp4", mp4Front(picture))
    }

    private fun playlist(): String {
        val aired = aired
        val numbers = names(aired)
        val lines = mutableListOf(
            "#EXTM3U",
            "#EXT-X-VERSION:3",
            "#EXT-X-TARGETDURATION:2",
            "#EXT-X-MEDIA-SEQUENCE:${numbers.first}",
        )
        if (inMp4) lines += "#EXT-X-MAP:URI=\"/front.mp4\""
        for (number in numbers) {
            val name = if (inMp4) "$number.m4s" else if (content != null) "$number.ts" else "$number.aac"
            origin.on("/$name") {
                val part = content?.invoke(number)
                    ?: if (inMp4) mp4Fragment(number * SEGMENT_MS, pieces = 48, ms = SEGMENT_MS.toInt()) else SEGMENT
                refuses(number)?.let { code -> MockResponse(code = code) } ?: Origin.part(part, it).build()
            }
            val time = saysTime(EPOCH_MS + bornAtMs + number * SEGMENT_MS)
            if (time != null) lines += "#EXT-X-PROGRAM-DATE-TIME:${timeText(time)}"
            lines += "#EXTINF:${SEGMENT_MS / 1000.0},"
            lines += "/$name"
        }
        if (isOver(aired)) lines += "#EXT-X-ENDLIST"
        return lines.joinToString("\n", postfix = "\n")
    }
}

/**
 * A channel as DASH, in periods of [PERIOD_MS] and segments of two seconds. Viewers can go back [BACK_MS],
 * and a period that lies further back is no longer named.
 */
internal class DashChannel(private val origin: Origin, val path: String = "/live.mpd") {
    private val bornAtMs = SystemClock.elapsedRealtime() - 30_000
    private val served = mutableSetOf<Long>()

    init {
        origin.on(path) { MockResponse.Builder().body(manifest()).build() }
    }

    @Synchronized
    private fun manifest(): String {
        val ageMs = SystemClock.elapsedRealtime() - bornAtMs
        val named = (ageMs - BACK_MS).coerceAtLeast(0) / PERIOD_MS..ageMs / PERIOD_MS
        for (period in named) if (served.add(period)) serve(period)
        val periods = named.joinToString("\n") {
            """
            <Period id="$it" start="PT${it * PERIOD_MS / 1000}S">
              <AdaptationSet contentType="audio" mimeType="audio/mp4" codecs="mp4a.6B" segmentAlignment="true">
                <SegmentTemplate timescale="1000" duration="2000"
                  initialization="/front.mp4" media="/$it-${'$'}Number${'$'}.m4s"/>
                <Representation id="a" bandwidth="64000" audioSamplingRate="48000"/>
              </AdaptationSet>
            </Period>
            """.trimIndent()
        }
        return """
            <MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="dynamic" profiles="urn:mpeg:dash:profile:isoff-live:2011"
              availabilityStartTime="${timeText(EPOCH_MS)}" minimumUpdatePeriod="PT2S" minBufferTime="PT2S"
              timeShiftBufferDepth="PT${BACK_MS / 1000}S" suggestedPresentationDelay="PT6S">
            $periods
              <UTCTiming schemeIdUri="urn:mpeg:dash:utc:direct:2014" value="${timeText(EPOCH_MS + ageMs)}"/>
            </MPD>
        """.trimIndent()
    }

    private fun serve(period: Long) {
        origin.serve("/front.mp4", mp4Front())
        for (number in 1..PERIOD_MS / 2_000) origin.serve("/$period-$number.m4s", mp4Fragment((number - 1) * 2_000))
    }

    companion object {
        const val PERIOD_MS = 20_000L
        const val BACK_MS = 24_000L
    }
}

internal fun box(name: String, vararg content: ByteArray): ByteArray {
    val size = 8 + content.sumOf { it.size }
    val box = ByteBuffer.allocate(size).putInt(size).put(name.toByteArray())
    for (part in content) box.put(part)
    return box.array()
}

internal fun ints(vararg values: Int): ByteArray {
    val bytes = ByteBuffer.allocate(4 * values.size)
    for (value in values) bytes.putInt(value)
    return bytes.array()
}

/**
 * What a fragmented MP4 with one sound begins with, and with a [picture] in the format of that name. Media3 reads "H263" by
 * the name alone; any other needs a box of its own in there, and is one that nobody can read without. A second has a
 * thousand ticks. By its brand it is known. It says that the sound lasts [saysMs], or nothing, where it [hasSound].
 */
internal fun mp4Front(picture: String? = null, saysMs: Int = 0, hasSound: Boolean = true): ByteArray {
    fun media(kind: String, codec: ByteArray) = box(
        "mdia",
        box("mdhd", ints(0, 0, 0, 1000, 0, 0)),
        box("hdlr", ints(0, 0), kind.toByteArray()),
        box("minf", box("stbl", box("stsd", ints(0, 1), codec), box("stsz", ints(0, 0, 0)))),
    )

    val header = box("tkhd", ints(0, 0, 0, 1, 0, saysMs, *IntArray(15)))
    val sound = if (hasSound) box("trak", header, media("soun", box(".mp3", ByteArray(28)))) else byteArrayOf()
    val size = intArrayOf(320 shl 16, 240 shl 16)
    val more = if (picture == null) byteArrayOf()
    else box("trak", box("tkhd", ints(1, 0, 0, 2, *IntArray(15), *size)), media("vide", box(picture, ByteArray(78))))
    return box("ftyp", "isom".toByteArray(), ints(0)) + box(
        "moov",
        box("mvhd", ints(0, 0, 0, 1000)),
        sound,
        more,
        // A sample lasts two seconds and has ten bytes.
        box("mvex", box("trex", ints(0, 1, 1, 2000, 10, 0)), box("trex", ints(0, 2, 1, 2000, 10, 0))),
    )
}

/**
 * Two seconds of a [track] from [startMs] on, or [ms], behind an index of its own. In one of the [pieces] nothing more can
 * be read once it has begun, so a film that is to be heard to its end needs many. Without the ones before it no picture in it
 * can be shown where it isn't [isWhole].
 */
internal fun mp4Fragment(startMs: Long, track: Int = 1, pieces: Int = 1, ms: Int = 2_000, isWhole: Boolean = true): ByteArray {
    val run = box("trun", ints(1, pieces, 84)) // The samples lie 84 bytes behind the moof's start.
    val length = box("tfhd", ints(0x28, track, ms / pieces, if (isWhole) 0 else 0x10000))
    val samples = box("traf", length, box("tfdt", ints(0, startMs.toInt())), run)
    val media = box("moof", samples) + box("mdat", ByteArray(10 * pieces))
    return box("sidx", ints(0, track, 1000, startMs.toInt(), 0, 1, media.size, 2000, 0)) + media
}

/**
 * A whole picture in H.264, black and 16 by 16. It begins with a delimiter: only by the next one does Media3 know that a
 * picture is complete, and hands it on.
 */
internal val BLACK_H264 = (
    "0000000109f0" + "000000016742c00ad91ec044000003000400000300c83c48992000000001" +
        "68cb83cb20000001" + "6588840af2628000a7be"
    ).chunked(2).map { it.toInt(16).toByte() }.toByteArray()

private const val PID_PROGRAMMES = 0
private const val PID_STREAMS = 0x100
private const val PID_SOUND = 0x101

/** So many packets of a transport stream with nothing in them. */
internal fun emptyPackets(count: Int): ByteArray {
    val packet = ByteArray(188) { -1 }
    byteArrayOf(0x47, 0x1F, -1, 0x10).copyInto(packet)
    return ByteArray(count * packet.size) { packet[it % packet.size] }
}

/**
 * [ms] of sound as an MPEG transport stream, whose clock says [fromMs] at its start. Each of [others] is one more stream, by
 * its type and what every packet of it holds. One of nothing is only listed. The sound may be left out.
 */
internal fun transportStream(
    fromMs: Long,
    ms: Long,
    vararg others: Pair<Int, ByteArray>,
    hasSound: Boolean = true,
): ByteArray {
    val out = ByteArrayOutputStream()
    val counters = IntArray(PID_SOUND + 1 + others.size)

    fun packets(pid: Int, content: ByteArray) {
        for (at in content.indices step 184) {
            val count = minOf(184, content.size - at)
            val stuffing = 184 - count
            val packet = ByteBuffer.allocate(188)
            packet.put(0x47)
            packet.putShort(((if (at == 0) 0x4000 else 0) or pid).toShort())
            packet.put(((if (stuffing > 0) 0x30 else 0x10) or (counters[pid]++ and 0xF)).toByte())
            if (stuffing > 0) packet.put((stuffing - 1).toByte())
            if (stuffing > 1) packet.put(0)
            repeat(stuffing - 2) { packet.put(-1) }
            packet.put(content, at, count)
            out.write(packet.array())
        }
    }

    fun table(pid: Int, id: Int, vararg body: Int) {
        val bytes = (intArrayOf(id, 0xB0, body.size + 4) + body).map(Int::toByte).toByteArray()
        packets(pid, byteArrayOf(0) + bytes + ints(Util.crc32(bytes, 0, bytes.size, -1)))
    }

    table(PID_PROGRAMMES, 0, 0, 1, 0xC1, 0, 0, 0, 1, 0xE0 or (PID_STREAMS shr 8), PID_STREAMS and 0xFF)
    val sound = intArrayOf(0xE0 or (PID_SOUND shr 8), PID_SOUND and 0xFF)
    val heard = if (hasSound) intArrayOf(0x0F, *sound, 0xF0, 0) else intArrayOf()
    val more = others.flatMapIndexed { i, (type, _) ->
        val pid = PID_SOUND + 1 + i
        listOf(type, 0xE0 or (pid shr 8), pid and 0xFF, 0xF0, 0)
    }
    table(PID_STREAMS, 2, 0, 1, 0xC1, 0, 0, *sound, 0xF0, 0, *heard, *more.toIntArray())

    // Three frames are 64 ms.
    for (startMs in fromMs until fromMs + ms step 64) {
        val time = startMs * 90
        fun head(stream: Int, size: Int) = intArrayOf(
            0, 0, 1, stream, 8 + size shr 8, 8 + size, 0x80, 0x80, 5,
            0x21 or ((time shr 30).toInt() and 7 shl 1),
            (time shr 22).toInt(),
            (time shr 14).toInt() or 1,
            (time shr 7).toInt(),
            (time shl 1).toInt() or 1,
        ).map(Int::toByte).toByteArray()
        others.forEachIndexed { i, (_, content) ->
            if (content.isNotEmpty()) packets(PID_SOUND + 1 + i, head(0xE0, content.size) + content)
        }
        if (hasSound) packets(PID_SOUND, head(0xC0, 3 * FRAME.size) + FRAME + FRAME + FRAME)
    }
    return out.toByteArray()
}
