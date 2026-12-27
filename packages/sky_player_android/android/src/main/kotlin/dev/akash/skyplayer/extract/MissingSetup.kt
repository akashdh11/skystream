package dev.akash.skyplayer.extract

import android.net.Uri
import android.util.SparseArray
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractorInput
import androidx.media3.extractor.ts.ElementaryStreamReader
import androidx.media3.extractor.ts.PesReader
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.extractor.ts.TsPayloadReader
import androidx.media3.extractor.ts.TsPayloadReader.EsInfo
import java.io.ByteArrayOutputStream
import java.io.EOFException

private const val PACKET = TsExtractor.TS_PACKET_SIZE

/** The first four bytes of a packet, before what it holds or a field that says more of it. */
private const val HEAD = 4

/** What a picture in the stream begins with, up to where its own head may go on. */
private const val PICTURE_HEAD = 9

/** So much is looked at of a picture for its first piece. What stands before that is small. */
private const val MOST_BYTES = 1 shl 16

// Units of H.264, by their type.
private const val PIECE = 1
private const val PIECE_OF_KEY = 5
private const val SPS = 7
private const val PPS = 8
private const val DELIMITER = 9

/** The one byte that a delimiter has. */
private const val DELIMITER_BYTES = 1

/**
 * Has [inner] show a film as HLS from any part on whose pictures in H.264 say only once, in the first part, how they are read:
 * its setup, SPS and PPS. Media3's reader hands on nothing before it has one, so whoever goes on in the middle of such a
 * film or jumps there would wait for the picture as long as the film lasts.
 *
 * Each new reader's packets are looked at until there is a setup, which nearly always comes before the first piece of a
 * picture. Where a picture that can be shown by itself comes without, [elsewhere] is asked for one, on the loading thread: its
 * units, as [setupIn] gives them. The picture gets them as if it had brought them along. Where there are none, all goes
 * on as it came, and the next such picture asks again.
 */
internal class MissingSetup(private val inner: HlsExtractorFactory, private val elsewhere: () -> ByteArray?) :
    ForwardingHlsExtractors(inner) {
    override fun createExtractor(
        uri: Uri,
        format: Format,
        muxedCaptionFormats: List<Format>?,
        timestampAdjuster: TimestampAdjuster,
        responseHeaders: Map<String, List<String>>,
        sniffingExtractorInput: ExtractorInput,
        playerId: PlayerId,
    ): HlsMediaChunkExtractor {
        val media3 = inner.createExtractor(
            uri,
            format,
            muxedCaptionFormats,
            timestampAdjuster,
            responseHeaders,
            sniffingExtractorInput,
            playerId,
        )
        // Only a transport stream's and an MP4's can go on with the next segment. No other has pictures.
        return if (media3.isReusable) Watched(media3) else media3
    }

    private inner class Watched(private val media3: HlsMediaChunkExtractor) : HlsMediaChunkExtractor by media3 {
        private val look = Look(elsewhere)

        override fun read(extractorInput: ExtractorInput): Boolean =
            media3.read(if (look.isOver) extractorInput else look.over(extractorInput))
    }
}

/**
 * Looks at the packets of a transport stream before its reader gets them, until that has a setup for the pictures.
 *
 * What was only looked at still counts as unread. So a load that breaks off and is tried again brings it once more, and
 * begins with the same packet.
 */
private class Look(private val elsewhere: () -> ByteArray?) {
    private val units = Units()
    private val packet = ByteArray(PACKET)

    /** Whether there is nothing more to find out. */
    private var isClear = false

    /** So many bytes were looked at, and go on as they are. */
    private var free = 0

    /** What goes on in place of a packet, and how much of that has. */
    private var ours = ByteArray(0)
    private var given = 0

    val isOver get() = isClear && given == ours.size

    fun over(input: ExtractorInput): ExtractorInput = object : ForwardingExtractorInput(input) {
        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            if (!isClear && free == 0) look(input)
            if (given < ours.size) {
                val count = minOf(length, ours.size - given)
                ours.copyInto(buffer, offset, given, given + count)
                given += count
                return count
            }
            if (isClear) return super.read(buffer, offset, length)
            val count = super.read(buffer, offset, minOf(length, free))
            // Behind the end the next segment begins, with a packet of its own.
            free = if (count == C.RESULT_END_OF_INPUT) 0 else free - count
            return count
        }
    }

    private fun look(input: ExtractorInput) {
        input.resetPeekPosition()
        try {
            // At the end, or in half a packet before it. What is left goes on.
            if (!isNextThere(input)) {
                free = PACKET
            } else if (packet[0].toInt() != TsExtractor.TS_SYNC_BYTE) {
                isClear = true
            } else {
                look(input, packet.copyOf())
            }
        } finally {
            input.resetPeekPosition()
        }
    }

    /** At the packet [first], and at those behind it as long as it is open what kind of picture begins there. */
    private fun look(input: ExtractorInput, first: ByteArray) {
        val isPicture = units.beginsPicture(first)
        var found = units.see(first)
        var size = PACKET
        while (isPicture && found == null && size < MOST_BYTES && isNextThere(input) && !units.beginsPicture(packet)) {
            found = units.see(packet)
            size += PACKET
        }
        // Not into one that began in a packet that is gone. Where the asking breaks off, this packet is looked at again.
        val more = if (found == Found.LACK && isPicture) elsewhere()?.let { withSetup(first, it) } else null
        if (more != null) {
            input.resetPeekPosition()
            input.skipFully(PACKET)
            ours = more
        } else {
            free = size
        }
        isClear = more != null || found == Found.SETUP || found == Found.NO_PICTURES
    }

    /** Whether there is a whole packet more to look at. */
    private fun isNextThere(input: ExtractorInput) = try {
        input.peekFully(packet, 0, PACKET, /* allowEndOfInput= */ true)
    } catch (_: EOFException) {
        false
    }
}

private enum class Found {
    /** A setup. Whatever comes behind it can be read. */
    SETUP,

    /** A picture that can be shown by itself, and no setup before it. */
    LACK,

    /** One that hangs on others, so nobody can show it here. */
    HANGS,

    /** The streams were listed, and there is no picture in H.264 among them. */
    NO_PICTURES,
}

/** Finds the units of the picture in the packets of a transport stream, as Media3's readers do it (`H264Reader.java`). */
private class Units {
    private var pid = C.INDEX_UNSET
    private var hasSps = false
    private var hasPps = false
    private var isMarkedAsKey = false
    private var lastFourBytes = -1

    fun beginsPicture(packet: ByteArray) = packet.isStart && packet.pid == pid

    /** What there is in the [packet], if it says anything. */
    fun see(packet: ByteArray): Found? {
        var at = packet.content
        if (at >= PACKET || packet.byte(1) and 0x80 != 0) return null // Nothing in it, or known to be broken.
        if (packet.isStart && listsStreams(packet, at)) return if (pid == C.INDEX_UNSET) Found.NO_PICTURES else null
        if (packet.pid != pid) return null
        if (packet.isStart) {
            lastFourBytes = -1
            isMarkedAsKey = isMarkedAsKey || at > HEAD + 1 && packet.byte(HEAD + 1) and 0x40 != 0
            // No time in what follows looks like the start of a unit.
            at += PICTURE_HEAD
        }
        var found: Found? = null
        while (at < PACKET) {
            lastFourBytes = lastFourBytes shl 8 or packet.byte(at++)
            if (lastFourBytes ushr 8 != 1) continue
            val type = lastFourBytes and 0x1F
            hasSps = hasSps || type == SPS
            hasPps = hasPps || type == PPS
            if (hasSps && hasPps) return Found.SETUP
            if (type == PIECE_OF_KEY || type == PIECE && isMarkedAsKey) {
                isMarkedAsKey = false
                return Found.LACK
            }
            if (type in PIECE..<PIECE_OF_KEY) found = Found.HANGS
        }
        return found
    }

    /** Whether the list of the streams begins at [at]. It says which packets have the picture: the lowest, as for Media3. */
    private fun listsStreams(packet: ByteArray, at: Int): Boolean {
        val list = at + 1 + packet.byte(at)
        if (packet.byte(list) != 0x02) return false
        // Behind the streams there is a sum of four bytes.
        val end = minOf(list + 3 + (packet.short(list + 1) and 0xFFF) - 4, PACKET)
        var stream = list + 12 + (packet.short(list + 10) and 0xFFF)
        val pids = mutableListOf<Int>()
        while (stream + 5 <= end) {
            if (packet.byte(stream) == TsExtractor.TS_STREAM_TYPE_H264) pids += packet.short(stream + 1) and 0x1FFF
            stream += 5 + (packet.short(stream + 3) and 0xFFF)
        }
        // Media3 goes by the first list, too.
        if (pid == C.INDEX_UNSET) pids.minOrNull()?.let { pid = it }
        return true
    }
}

private fun ByteArray.byte(place: Int) = if (place in indices) this[place].toInt() and 0xFF else 0

private fun ByteArray.short(place: Int) = byte(place) shl 8 or byte(place + 1)

private val ByteArray.isStart get() = byte(1) and 0x40 != 0

private val ByteArray.pid get() = short(1) and 0x1FFF

/** Where in the packet its content begins: behind its end if it has none. */
private val ByteArray.content: Int
    get() = if (byte(3) and 0x10 == 0) PACKET else HEAD + if (byte(3) and 0x20 != 0) 1 + byte(HEAD) else 0

/**
 * The [packet] that a picture begins in, with the units of a [setup] in the place that they have in other streams: behind
 * the picture's delimiter, by which Media3 knows where it begins, or before everything where it has none. It takes some packets
 * more. Null where the picture's first bytes aren't in there.
 */
internal fun withSetup(packet: ByteArray, setup: ByteArray): ByteArray? {
    val picture = packet.content
    val units = picture + PICTURE_HEAD + packet.byte(picture + PICTURE_HEAD - 1)
    // There may be a zero more in front.
    val type = (units + 3..units + 4).firstOrNull { it < PACKET && packet.short(it - 3) == 0 && packet.byte(it - 1) == 1 } ?: return null
    val cut = if (packet.byte(type) and 0x1F == DELIMITER) type + 1 + DELIMITER_BYTES else units
    if (cut > PACKET) return null
    val head = packet.copyOfRange(picture, cut)
    // How long it is, if it says so. Two bytes have no room for more.
    val length = head.short(4)
    val longer = if (length == 0 || length + setup.size > 0xFFFF) 0 else length + setup.size
    head[4] = (longer shr 8).toByte()
    head[5] = longer.toByte()

    val out = ByteArrayOutputStream()
    out.packet(packet, packet.copyOfRange(HEAD, picture), head)
    val goesOn = packet.copyOf().also { it[1] = (it.byte(1) and 0x40.inv()).toByte() }
    for (content in (setup + packet.copyOfRange(cut, PACKET)).asList().chunked(PACKET - HEAD)) {
        out.packet(goesOn, ByteArray(0), content.toByteArray())
    }
    return out.toByteArray()
}

/** One packet of the stream that [like] is of. The [field] in front of its [content] gets as much longer as there is room. */
private fun ByteArrayOutputStream.packet(like: ByteArray, field: ByteArray, content: ByteArray) {
    val room = PACKET - HEAD - content.size
    write(like, 0, HEAD - 1)
    write(like.byte(3) and 0xCF or if (room > 0) 0x30 else 0x10)
    if (room > 0) {
        // Its length, what it says, and then nothing.
        write(room - 1)
        for (at in 1 until room) write(if (at < field.size) field.byte(at) else if (at == 1) 0 else 0xFF)
    }
    write(content, 0, content.size)
}

/**
 * The setup of the pictures in H.264 in these [packets] of a transport stream, or null where there is none, or not all of it:
 * its units (SPS and PPS, there may be more of each), each with the bytes in front that a unit begins with.
 */
internal fun setupIn(packets: ByteArray): ByteArray? {
    val search = SetupSearch()
    return try {
        readPackets(packets, search) { search.isDone }
        if (search.isDone) search.setup.toByteArray() else null
    } catch (_: RuntimeException) {
        // Media3 breaks at some lists that are none. A film's own part would fail by this.
        null
    }
}

private class SetupSearch : TsPayloadReader.Factory {
    val setup = ByteArrayOutputStream()

    /** Whether both kinds are there, and something else has come behind them. */
    var isDone = false
        private set

    override fun createInitialPayloadReaders() = SparseArray<TsPayloadReader>()

    override fun createPayloadReader(streamType: Int, esInfo: EsInfo): TsPayloadReader? =
        if (streamType == TsExtractor.TS_STREAM_TYPE_H264) PesReader(Reader()) else null

    private inner class Reader : ElementaryStreamReader {
        private val types = mutableSetOf<Int>()
        private val unit = ByteArrayOutputStream()
        private var lastFourBytes = -1

        override fun seek() = Unit

        override fun createTracks(extractorOutput: ExtractorOutput, idGenerator: TsPayloadReader.TrackIdGenerator) = Unit

        override fun packetStarted(pesTimeUs: Long, flags: Int) = Unit

        override fun consume(data: ParsableByteArray) {
            while (data.bytesLeft() > 0 && !isDone) {
                val next = data.readUnsignedByte()
                lastFourBytes = lastFourBytes shl 8 or next
                if (lastFourBytes ushr 8 == 1) {
                    end()
                    val isOther = next and 0x1F !in SETUP
                    isDone = isOther && types.containsAll(SETUP)
                    if (isOther) continue
                    types += next and 0x1F
                    unit.write(next)
                } else if (unit.size() > 0) {
                    unit.write(next)
                }
            }
            // Media3 gives the same bytes again until all of them are taken, for ever.
            data.skipBytes(data.bytesLeft())
        }

        /** The unit is over. Its last bytes are the start of the next one, and no unit ends with a zero. */
        private fun end() {
            val bytes = unit.toByteArray().dropLast(START.size - 1).dropLastWhile { it.toInt() == 0 }
            unit.reset()
            if (bytes.isEmpty()) return
            setup.write(START)
            setup.write(bytes.toByteArray())
        }
    }

    private companion object {
        val SETUP = setOf(SPS, PPS)
        val START = byteArrayOf(0, 0, 0, 1)
    }
}
