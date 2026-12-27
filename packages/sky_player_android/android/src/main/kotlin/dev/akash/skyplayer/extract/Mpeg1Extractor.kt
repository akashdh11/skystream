package dev.akash.skyplayer.extract

import android.util.SparseArray
import androidx.media3.common.C
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.Extractor.RESULT_CONTINUE
import androidx.media3.extractor.Extractor.RESULT_END_OF_INPUT
import androidx.media3.extractor.Extractor.RESULT_SEEK
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekMap.SeekPoints
import androidx.media3.extractor.SeekPoint
import androidx.media3.extractor.ts.MpegAudioReader
import androidx.media3.extractor.ts.TsPayloadReader.TrackIdGenerator
import java.io.EOFException

/**
 * Reads an MPEG-1 system stream: a film from a Video CD, and most `.mpg` files of its time. Media3 reads that of MPEG-2 only.
 * This one it took for an MP3, since the sound in it is of the same family, and played the film without its picture.
 */
internal class Mpeg1Extractor : Extractor {
    private lateinit var output: ExtractorOutput
    private val head = ByteArray(PACK_SIZE + 3)
    private val packet = ParsableByteArray(MAX_PACKET)
    private val times = TimestampAdjuster(0)
    private val pictures = SparseArray<Mpeg1Pictures>()
    private val sounds = SparseArray<MpegAudioReader>()
    private var hasAllTracks = false
    private var wasTimed = false

    /** The clock of the stream at its start, once the jump to its end has begun. */
    private var firstUs = C.TIME_UNSET
    private var hasSeekMap = false

    override fun sniff(input: ExtractorInput): Boolean {
        input.peekFully(head, 0, head.size)
        return code(head) == PACK && isMpeg1Pack(head, 0) && head[PACK_SIZE].toInt() == 0 &&
            head[PACK_SIZE + 1].toInt() == 0 && head[PACK_SIZE + 2].toInt() == 1
    }

    override fun init(output: ExtractorOutput) {
        this.output = output
    }

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int {
        if (!hasSeekMap) findLength(input, seekPosition)?.let { return it }
        try {
            if (readNext(input)) return RESULT_CONTINUE
        } catch (_: EOFException) {
            // The film breaks off. What there is of it plays.
        }
        for (i in 0 until pictures.size()) pictures.valueAt(i).end()
        endTracks()
        return RESULT_END_OF_INPUT
    }

    /** Looks at the clock at both ends of the file. These films have one bit rate throughout, so the rest is division. */
    private fun findLength(input: ExtractorInput, seekPosition: PositionHolder): Int? {
        val length = input.length
        if (firstUs == C.TIME_UNSET) {
            if (length != C.LENGTH_UNSET.toLong() && input.peekFully(head, 0, PACK_SIZE, true) && code(head) == PACK) {
                firstUs = TimestampAdjuster.ptsToUs(timeAt(head, 4))
                seekPosition.position = maxOf(0, length - AT_THE_END)
                return RESULT_SEEK
            }
            tellLength(C.TIME_UNSET, length)
            return null
        }
        // A server that can't begin in the middle has begun at the start.
        if (input.position < length - AT_THE_END) {
            tellLength(C.TIME_UNSET, length)
            seekPosition.position = 0
            return RESULT_SEEK
        }
        val end = ByteArray(AT_THE_END)
        var size = 0
        while (size < end.size) {
            val read = input.read(end, size, end.size - size)
            if (read == C.RESULT_END_OF_INPUT) break
            size += read
        }
        val last = (size - PACK_SIZE downTo 0).firstOrNull { code(end, it) == PACK && isMpeg1Pack(end, it) }
        val lengthUs = if (last == null) 0 else TimestampAdjuster.ptsToUs(timeAt(end, last + 4)) - firstUs
        tellLength(if (lengthUs > 0) lengthUs else C.TIME_UNSET, length)
        seekPosition.position = 0
        return RESULT_SEEK
    }

    private fun tellLength(lengthUs: Long, length: Long) {
        hasSeekMap = true
        output.seekMap(if (lengthUs == C.TIME_UNSET) SeekMap.Unseekable(lengthUs) else OneBitRate(lengthUs, length))
    }

    /** Reads a part of the stream, or passes over a byte that begins none. False at the end. */
    private fun readNext(input: ExtractorInput): Boolean {
        input.resetPeekPosition()
        if (!input.peekFully(head, 0, 4, true)) return false
        val code = code(head)
        when {
            code ushr 8 != 1 || code < END -> input.skipFully(1)
            code == END -> input.skipFully(4)
            code == PACK -> input.skipFully(PACK_SIZE)
            else -> {
                input.skipFully(4)
                input.readFully(head, 0, 2)
                val size = (head[0].toInt() and 0xff shl 8) or (head[1].toInt() and 0xff)
                val stream = code and 0xff
                if (!isWanted(stream, input.position)) {
                    input.skipFully(size)
                } else {
                    packet.reset(size)
                    input.readFully(packet.data, 0, size)
                    read(stream)
                }
            }
        }
        return true
    }

    /** Whether a stream has a track. All of them begin close together at the start. */
    private fun isWanted(stream: Int, position: Long): Boolean {
        if (!hasAllTracks) {
            if (stream in SOUND && sounds[stream] == null) {
                sounds.put(stream, MpegAudioReader(MimeTypes.VIDEO_PS).apply { createTracks(output, TrackIdGenerator(stream, 256)) })
            }
            if (stream in PICTURE && pictures[stream] == null) {
                pictures.put(stream, Mpeg1Pictures(output.track(stream, C.TRACK_TYPE_VIDEO), "$stream"))
            }
            val hasBoth = sounds.size() > 0 && pictures.size() > 0
            if (position > if (hasBoth) SEARCH_ON else SEARCH) endTracks()
        }
        return sounds[stream] != null || pictures[stream] != null
    }

    private fun endTracks() {
        if (!hasAllTracks) output.endTracks()
        hasAllTracks = true
    }

    /** [packet] begins with its header: some filling, the size of a buffer that nobody needs, and the times. */
    private fun read(stream: Int) {
        while (packet.bytesLeft() > 0 && packet.peekUnsignedByte() == 0xff) packet.skipBytes(1)
        if (packet.bytesLeft() > 2 && packet.peekUnsignedByte() shr 6 == 1) packet.skipBytes(2)
        if (packet.bytesLeft() == 0) return
        val at = packet.position
        val said = packet.peekUnsignedByte() shr 4
        val size = if (said == 3) 10 else if (said == 2) 5 else 1
        if (packet.bytesLeft() < size) return
        var timeUs = C.TIME_UNSET
        if (said == 2 || said == 3) {
            // A picture may be shown before the first one in the file. The time that it is decoded at is before all others.
            if (!wasTimed && said == 3) times.adjustTsTimestamp(timeAt(packet.data, at + 5))
            wasTimed = true
            timeUs = times.adjustTsTimestamp(timeAt(packet.data, at))
        }
        packet.skipBytes(size)
        pictures[stream]?.read(packet, timeUs)
        sounds[stream]?.run {
            // Without a new time it counts on by itself.
            if (timeUs != C.TIME_UNSET) packetStarted(timeUs, 0)
            consume(packet)
            packetFinished()
        }
    }

    override fun seek(position: Long, timeUs: Long) {
        // A film that begins somewhere else has no time to count from yet.
        if (times.timestampOffsetUs == C.TIME_UNSET) times.reset(timeUs)
        for (i in 0 until pictures.size()) pictures.valueAt(i).forget()
        for (i in 0 until sounds.size()) sounds.valueAt(i).seek()
    }

    override fun release() = Unit

    private class OneBitRate(private val lengthUs: Long, private val length: Long) : SeekMap {
        override fun isSeekable() = true
        override fun getDurationUs() = lengthUs

        /** A little before the place, so that there is a whole picture to begin with. */
        override fun getSeekPoints(timeUs: Long): SeekPoints {
            val fromUs = (timeUs - EARLIER_US).coerceIn(0, lengthUs)
            return SeekPoints(SeekPoint(fromUs, (fromUs.toDouble() / lengthUs * length).toLong()))
        }
    }

    private companion object {
        const val PACK = 0x1BA
        const val END = 0x1B9
        const val PACK_SIZE = 12
        const val MAX_PACKET = 1 shl 16
        val SOUND = 0xC0..0xDF
        val PICTURE = 0xE0..0xEF

        /** How far to look for tracks: until there is one of each kind and a little further, or until there is no hope. */
        const val SEARCH_ON = 64 * 1024L
        const val SEARCH = 1024 * 1024L

        /** What is read of the end to find the last clock in it. */
        const val AT_THE_END = 64 * 1024

        /** Longer than most groups of pictures are. */
        const val EARLIER_US = 1_000_000L

        fun code(bytes: ByteArray, at: Int = 0): Int = (0..3).fold(0) { code, i -> code shl 8 or (bytes[at + i].toInt() and 0xff) }

        /** In MPEG-2 the first two bits behind the code are 01. */
        fun isMpeg1Pack(bytes: ByteArray, at: Int) =
            bytes[at + 4].toInt() and 0xf1 == 0x21 && bytes[at + 6].toInt() and 1 == 1 && bytes[at + 8].toInt() and 1 == 1

        /** A time of 33 bits, in ninetieths of a millisecond, with marks between its parts. */
        fun timeAt(bytes: ByteArray, at: Int): Long {
            fun byte(i: Int) = bytes[at + i].toLong() and 0xff
            return (byte(0) shr 1 and 7 shl 30) or (byte(1) shl 22) or (byte(2) shr 1 shl 15) or (byte(3) shl 7) or (byte(4) shr 1)
        }
    }
}
