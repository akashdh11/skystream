package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractor
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekPoint
import androidx.media3.extractor.ts.TsExtractor
import java.io.EOFException

/** What a packet of a transport stream has, and all that Media3 reads. */
private const val PLAIN = TsExtractor.TS_PACKET_SIZE

/** So many packets in a row are no accident. Media3 wants as many of the plain ones. */
private const val PACKETS_NEEDED = 5

/**
 * Reads a transport stream whose packets are longer than the usual 188 bytes: 192 on a Blu-ray and in cameras (`.m2ts`,
 * `.mts`), with four bytes of time in front of each, and 204 where a check sum follows each. [plain] gets the stream as
 * if those bytes weren't there. So it counts in places of its own, and every place that goes in or out is turned round here.
 *
 * An input can begin at any byte of the file, inside those four too: at the start, where [plain] asks to go on (its
 * search for a time guesses places), and where a connection broke off. In the last case nobody calls [seek]: Media3
 * opens the file again where the last input stood, and reads on. So nothing is kept between two reads, and a place in
 * the file alone says where in a packet it is.
 */
internal class LongPacketExtractor(
    plain: Extractor,
    private val size: Int,
    /** Where the first packet is looked for first. The time in front of it can have the byte that a packet begins with. */
    private val usualFirst: Int,
) : ForwardingExtractor(plain) {
    /** Kept, since Media3 calls [read] for each packet, 26,000 times for a second of a Blu-ray. */
    private var stream: PlainStream? = null
    private var places = Places(size, usualFirst)

    override fun sniff(input: ExtractorInput): Boolean {
        val head = ByteArray(PACKETS_NEEDED * size)
        input.peekFully(head, 0, head.size)
        val first = (sequenceOf(usualFirst) + (0..<size)).firstOrNull { first ->
            (0..<PACKETS_NEEDED).all { head[first + it * size].toInt() == TsExtractor.TS_SYNC_BYTE }
        } ?: return false
        places = Places(size, first)
        return true
    }

    override fun init(output: ExtractorOutput) = super.init(
        object : ForwardingExtractorOutput(output) {
            override fun seekMap(seekMap: SeekMap) = super.seekMap(MapOfFile(seekMap, places))
        },
    )

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int {
        val stream = stream?.takeIf { it.file === input } ?: PlainStream(input, places).also { stream = it }
        val result = super.read(stream, seekPosition)
        if (result == Extractor.RESULT_SEEK) seekPosition.position = places.inFile(seekPosition.position)
        return result
    }

    override fun seek(position: Long, timeUs: Long) = super.seek(places.inStream(position), timeUs)
}

/**
 * Turns a place in a file with packets of [size] bytes, the first of which begins at [first], into one of the stream that
 * has only 188 bytes of each, and back. A place between two packets is the start of the next one.
 */
private class Places(private val size: Int, private val first: Int) {
    fun inStream(inFile: Long): Long {
        if (inFile <= first) return 0
        val behindFirst = inFile - first
        return behindFirst / size * PLAIN + minOf(behindFirst % size, PLAIN.toLong())
    }

    /** The start is the file's, whatever stands there: a server that knows no other place can give that one. */
    fun inFile(inStream: Long): Long =
        if (inStream == 0L) 0 else first + inStream / PLAIN * size + inStream % PLAIN

    /**
     * Closes the gaps between the packets in the [count] bytes from [offset] on, which came from the place [from] of the
     * file, and gives how many are left. Each packet is moved once, inside [bytes], so there is no second buffer.
     */
    fun closeGaps(bytes: ByteArray, offset: Int, count: Int, from: Long): Int {
        val end = offset + count
        var next = offset
        var kept = offset
        // Where in a packet the next byte is. Below 0 it is in front of the first.
        var at = if (from < first) (from - first).toInt() else ((from - first) % size).toInt()
        while (next < end) {
            if (at in 0..<PLAIN) {
                val part = minOf(PLAIN - at, end - next)
                if (kept != next) System.arraycopy(bytes, next, bytes, kept, part)
                kept += part
                next += part
                at += part
            } else {
                next += if (at < 0) -at else size - at
                at = 0
            }
        }
        return kept - offset
    }
}

/** What [file] is without the gaps between its packets. All places here are places in that stream. */
private class PlainStream(val file: ExtractorInput, private val places: Places) : ExtractorInput {
    override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
        some(buffer, offset, length, { file.position }) { file.read(buffer, offset, length) }

    override fun peek(target: ByteArray, offset: Int, length: Int): Int =
        some(target, offset, length, { file.peekPosition }) { file.peek(target, offset, length) }

    override fun skip(length: Int): Int {
        val from = position
        while (position == from && length > 0) {
            val skipped = file.skip((places.inFile(from + length) - file.position).toInt())
            if (skipped == C.RESULT_END_OF_INPUT) return skipped
        }
        return (position - from).toInt()
    }

    override fun readFully(target: ByteArray, offset: Int, length: Int, allowEndOfInput: Boolean): Boolean =
        all(length, allowEndOfInput) { done -> read(target, offset + done, length - done) }

    override fun readFully(target: ByteArray, offset: Int, length: Int) {
        readFully(target, offset, length, false)
    }

    override fun peekFully(target: ByteArray, offset: Int, length: Int, allowEndOfInput: Boolean): Boolean =
        all(length, allowEndOfInput) { done -> peek(target, offset + done, length - done) }

    override fun peekFully(target: ByteArray, offset: Int, length: Int) {
        peekFully(target, offset, length, false)
    }

    override fun skipFully(length: Int, allowEndOfInput: Boolean): Boolean =
        all(length, allowEndOfInput) { done -> skip(length - done) }

    override fun skipFully(length: Int) {
        skipFully(length, false)
    }

    /** Nobody who reads a transport stream asks for this, so it may cost a buffer. */
    override fun advancePeekPosition(length: Int, allowEndOfInput: Boolean): Boolean =
        peekFully(ByteArray(length), 0, length, allowEndOfInput)

    override fun advancePeekPosition(length: Int) {
        advancePeekPosition(length, false)
    }

    override fun resetPeekPosition() = file.resetPeekPosition()

    override fun getPeekPosition(): Long = places.inStream(file.peekPosition)

    override fun getPosition(): Long = places.inStream(file.position)

    override fun getLength(): Long = file.length.let { if (it == C.LENGTH_UNSET.toLong()) it else places.inStream(it) }

    override fun <E : Throwable> setRetryPosition(position: Long, e: E) = file.setRetryPosition(places.inFile(position), e)

    /** At least one byte, as whoever asks expects it: what [take] brings may lie between two packets. */
    private inline fun some(bytes: ByteArray, offset: Int, length: Int, place: () -> Long, take: () -> Int): Int {
        while (length > 0) {
            val from = place()
            val count = take()
            if (count == C.RESULT_END_OF_INPUT) return count
            val kept = places.closeGaps(bytes, offset, count, from)
            if (kept > 0) return kept
        }
        return 0
    }

    private inline fun all(length: Int, allowEndOfInput: Boolean, some: (done: Int) -> Int): Boolean {
        var done = 0
        while (done < length) {
            val count = some(done)
            if (count == C.RESULT_END_OF_INPUT) {
                if (done == 0 && allowEndOfInput) return false
                throw EOFException()
            }
            done += count
        }
        return true
    }
}

/** What [stream] says about its places, in places of the file. */
private class MapOfFile(private val stream: SeekMap, private val places: Places) : SeekMap {
    override fun isSeekable(): Boolean = stream.isSeekable

    override fun getDurationUs(): Long = stream.durationUs

    override fun getSeekPoints(timeUs: Long): SeekMap.SeekPoints = stream.getSeekPoints(timeUs).let {
        SeekMap.SeekPoints(inFile(it.first), inFile(it.second))
    }

    private fun inFile(point: SeekPoint) = SeekPoint(point.timeUs, places.inFile(point.position))
}
