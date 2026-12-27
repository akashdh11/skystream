package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.extractor.Ac3Util
import androidx.media3.extractor.DtsUtil
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.MpegAudioUtil
import androidx.media3.extractor.TrackOutput
import dev.akash.skyplayer.decode.OldSoundHeader
import java.io.EOFException
import java.nio.ByteBuffer

/** What a decoder of sound takes at once. All of a stream are of one [kind]. */
internal class SoundFrame(val size: Int, val lastsUs: Double, val kind: Int)

/**
 * How the frames of a sound begin: [read] reads the head of one at a place, or finds none there. From [bytes] of a frame
 * one can tell how long it is, and none is longer than [largest]. Where it [mayHaveMore] each piece of the file may hold a
 * frame and something else behind it.
 */
private class FrameHeads(
    val bytes: Int,
    val largest: Int,
    val mayHaveMore: Boolean = false,
    val read: (data: ByteArray, at: Int) -> SoundFrame?,
)

private const val AC3_HEAD = 6

/** Of fourteen bits in every sixteen, too. */
private const val DTS_HEAD = 14

/** Null for a sound without such heads. */
private fun headsOf(mimeType: String?): FrameHeads? = when (mimeType) {
    MimeTypes.AUDIO_MPEG -> FrameHeads(bytes = 4, MpegAudioUtil.MAX_FRAME_SIZE_BYTES, read = ::mpegFrame)
    // Some are E-AC-3 behind the same number.
    MimeTypes.AUDIO_AC3 -> FrameHeads(AC3_HEAD, largest = 4_096, read = ::ac3Frame)
    // Its size has fourteen bits. DTS-HD has another part behind each frame, and some programs fill each up with zeros.
    MimeTypes.AUDIO_DTS -> FrameHeads(DTS_HEAD, largest = 16_384 * 16 / 14, mayHaveMore = true, ::dtsFrame)
    else -> null
}

/** The blocks of an old sound have no heads, and all are of one size. */
private fun blocksOf(old: OldSoundHeader, lastsUs: Double): FrameHeads {
    val block = SoundFrame(old.block, lastsUs, kind = 0)
    return FrameHeads(bytes = 1, largest = old.block) { _, _ -> block }
}

internal fun mpegFrame(data: ByteArray, at: Int): SoundFrame? {
    if (data[at] != 0xFF.toByte()) return null
    val head = ByteBuffer.wrap(data, at, 4).getInt()
    val frame = MpegAudioUtil.Header()
    if (!frame.setForHeaderData(head)) return null
    // Its version, its layer and how many samples it has a second. Its bits and its padding may change.
    return SoundFrame(frame.frameSize, 1e6 * frame.samplesPerFrame / frame.sampleRate, kind = head and 0x001E0C00)
}

internal fun ac3Frame(data: ByteArray, at: Int): SoundFrame? {
    if (data[at] != 0x0B.toByte() || data[at + 1] != 0x77.toByte()) return null
    val head = data.copyOfRange(at, at + AC3_HEAD)
    val rate = AC3_RATES.getOrNull(head[4].toInt() shr 6 and 3) ?: return null
    val size = Ac3Util.parseAc3SyncframeSize(head).takeIf { it >= AC3_HEAD } ?: return null
    val samples = Ac3Util.parseAc3SyncframeAudioSampleCount(ByteBuffer.wrap(head))
    return SoundFrame(size, 1e6 * samples / rate, kind = rate or (head[5].toInt() and 0xF8 shl 16))
}

private val AC3_RATES = listOf(48_000, 44_100, 32_000)

/** What DTS-HD has behind such a frame has another head, and is none here. */
internal fun dtsFrame(data: ByteArray, at: Int): SoundFrame? {
    val word = ByteBuffer.wrap(data, at, 4).getInt()
    if (DtsUtil.getFrameType(word) != DtsUtil.FRAME_TYPE_CORE) return null
    val head = data.copyOfRange(at, at + DTS_HEAD)
    val size = DtsUtil.getDtsFrameSize(head).takeIf { it >= DTS_HEAD } ?: return null
    val rate = try {
        DtsUtil.parseDtsFormat(head, null, null, 0, MimeTypes.VIDEO_AVI, null).sampleRate
    } catch (_: ArrayIndexOutOfBoundsException) {
        // It has sixteen ways in which the channels may lie, and the head room for more. Nobody decodes those.
        return null
    }
    if (rate <= 0) return null
    // How its words lie, and how many samples it has a second.
    return SoundFrame(size, 1e6 * DtsUtil.parseDtsAudioSampleCount(head) / rate, kind = word xor rate)
}

/**
 * [track], which gets the frames of its sound whole and one by one. An AVI file may cut its sound anywhere, and many do:
 * beside each picture lie as many bytes as last as long as it does. Media3 hands these pieces on as they are, and a
 * decoder that gets one from the middle of a frame takes it for broken.
 *
 * A frame counts as one where another begins at its end: in the middle of a sound any bytes may look like a head. Where
 * each piece has one frame and something else behind it the pieces are handed on as they are.
 *
 * The blocks of an old sound are such frames, too. Where one begins only the count of its bytes tells ([BlockCount]).
 */
internal class WholeFrames(track: TrackOutput, private val pieces: SoundPieces?) : ForwardingTrackOutput(track) {
    private var heads: FrameHeads? = null
    private val old = pieces?.old

    /** For a film without an index, or behind its end. An index has counted all of its pieces before. */
    private var blocks: BlockCount? = null

    /**
     * PCM goes on in the pieces of the file, but not at Media3's times. So does DTS that isn't what the file says:
     * DTS-HD has more behind each frame.
     */
    private var isTimedByBytes = false

    /** What has come and isn't handed on yet lies between these two. */
    private var data = ByteArray(8 * 1_024)
    private var from = 0
    private var to = 0

    /** Where the piece that is being read lies. */
    private var place: Long? = null

    /** When what lies at [from] is heard. From the first piece on it is counted: a whole frame says how long it lasts. */
    private var nextUs: Double? = null

    /** Where the first piece ends, for as long as all of it is here. Then nothing lies before [from]. */
    private var firstEnd = 0

    /** Whether the last frame ended where the next has to begin. */
    private var isInStep = false
    private var hasFrames = false

    /** So many bytes are still to come of the block in whose middle a jump has ended. */
    private var ahead = 0

    /** Bytes that belong to no frame, since the last one. */
    private var lost = 0L

    /** So many bytes were neither in a frame nor zero. */
    private var unknown = 0

    /** For good: a sound that was looked through anew behind each jump would be silent for seconds there. */
    private var hasGivenUp = false

    override fun format(format: Format) {
        val heads = (pieces?.old?.let { blocksOf(it, pieces.blockUs) } ?: headsOf(format.sampleMimeType)).also { heads = it }
        isInStep = old != null
        isTimedByBytes = format.sampleMimeType == MimeTypes.AUDIO_RAW || format.sampleMimeType == MimeTypes.AUDIO_DTS
        // The file says how large its largest piece is. A frame may be larger than any of them.
        val isTooSmall = heads != null && format.maxInputSize in 0..<heads.largest
        super.format(if (isTooSmall) format.buildUpon().setMaxInputSize(heads.largest).build() else format)
    }

    /** So many bytes of the sound have come, where no index tells it. Null behind a jump, until one has told. */
    private var come: Long? = 0

    /** So many bytes come before [timeUs] where nothing tells it but that the sound lasts as long as its bytes. */
    fun bytesAt(timeUs: Long): Long? = pieces?.bytesAt(timeUs)

    /** What comes next lies somewhere else, behind the sound's first [bytes]. Null where that isn't known yet. */
    fun jump(bytes: Long?) {
        come = bytes
        from = 0
        to = 0
        place = null
        nextUs = null
        firstEnd = 0
        isInStep = old != null
        ahead = 0
        lost = 0
    }

    override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean): Int {
        // An empty piece ends without another call.
        if (place == null && length > 0) place = (input as? ExtractorInput)?.position
        if (heads == null || hasGivenUp) return super.sampleData(input, length, allowEndOfInput)
        // No piece of a film's sound is as long as that. A broken size must not take all the memory.
        if (to - from > MOST_BYTES) {
            val gone = if (old != null) (to - from) / old.block * old.block else to - from
            lost += gone
            from += gone
            firstEnd = 0
            isInStep = old != null
        }
        makeRoom(minOf(length, READ_BYTES))
        val read = input.read(data, to, minOf(length, READ_BYTES))
        if (read != C.RESULT_END_OF_INPUT) {
            to += read
        } else if (!allowEndOfInput) {
            throw EOFException()
        }
        return read
    }

    private fun makeRoom(length: Int) {
        if (to + length <= data.size) return
        val room = if (to - from + length <= data.size) data else ByteArray(2 * (to - from + length))
        data.copyInto(room, 0, from, to)
        data = room
        to -= from
        from = 0
    }

    override fun sampleMetadata(
        timeUs: Long,
        flags: Int,
        size: Int,
        offset: Int,
        cryptoData: TrackOutput.CryptoData?,
    ) {
        val before = place?.let { pieces?.bytesBefore(it) }
        val known = before ?: come
        val byBytesUs = known?.let { pieces?.timeUsOf(it) }
        come = known?.plus(size)
        // Behind a jump the index tells where the count goes on.
        if (old != null && nextUs == null) blocks = BlockCount(old.block, known ?: 0)
        val counted = blocks?.before(size.toLong())
        // So many bytes of a block are still to come where this piece begins.
        val open = if (old == null) 0 else (-(before ?: counted ?: 0L)).mod(old.block)
        place = null
        val heads = heads
        val atUs = if (isTimedByBytes && byBytesUs != null) byBytesUs else timeUs
        if (heads == null || hasGivenUp) return super.sampleMetadata(atUs, flags, size, offset, cryptoData)
        val next = nextUs
        if (next != null && heads.mayHaveMore && isWhole(heads)) {
            handOn(firstEnd, next.toLong())
            handOn(to - from, atUs)
            hasGivenUp = true
            return
        }
        if (next == null) {
            nextUs = (byBytesUs ?: timeUs).toDouble()
            firstEnd = to
            ahead = open
        } else if (old != null && open == 0 && (ahead > 0 || to - from > size)) {
            // The last block came short.
            lost += if (ahead > 0) ahead else old.block
            ahead = 0
            from = to - size
        } else if (countsPieces && to - from == size) {
            // An empty piece stands for a sound that isn't there. Media3 counts it, and nothing of it comes here.
            nextUs = maxOf(next, timeUs.toDouble())
        }
        cut(heads)
        // Its sound isn't what the file says. The decoder may still know what to do with it.
        if (!hasFrames && unknown > MOST_UNKNOWN) {
            hasGivenUp = true
            from = to
        }
    }

    private val countsPieces get() = pieces?.countsPieces == true

    /** Whether the first two pieces both begin with a frame, and the first has something else behind it. */
    private fun isWhole(heads: FrameHeads): Boolean {
        if (firstEnd == 0 || to - firstEnd < heads.bytes) return false
        val frame = heads.read(data, 0) ?: return false
        return frame.size < firstEnd && heads.read(data, frame.size)?.kind != frame.kind &&
            heads.read(data, firstEnd)?.kind == frame.kind
    }

    private fun cut(heads: FrameHeads) {
        val rest = minOf(ahead, to - from)
        ahead -= rest
        from += rest
        lost += rest
        while (to - from >= heads.bytes) {
            val frame = heads.read(data, from)
            val end = from + (frame?.size ?: 0)
            // Where the pieces are counted each of them is a frame, or several.
            val isSure = isInStep || countsPieces && end == to
            when {
                frame == null -> skip()
                // It may be one. The next piece tells.
                to - end < (if (isSure) 0 else heads.bytes) -> return
                isSure || heads.read(data, end)?.kind == frame.kind -> handOn(frame)
                heads.mayHaveMore && firstEnd == to -> return
                else -> skip()
            }
        }
    }

    private fun skip() {
        isInStep = false
        firstEnd = 0
        if (data[from++] != 0.toByte()) unknown++
        lost++
    }

    private fun handOn(frame: SoundFrame) {
        // What is lost would have lasted, too.
        val atUs = nextUs!! + frame.lastsUs * lost / frame.size
        lost = 0
        handOn(frame.size, atUs.toLong())
        nextUs = atUs + frame.lastsUs
        isInStep = true
        hasFrames = true
    }

    /** The next [size] bytes, as one. */
    private fun handOn(size: Int, atUs: Long) {
        super.sampleData(ParsableByteArray(data, to).also { it.position = from }, size)
        super.sampleMetadata(atUs, C.BUFFER_FLAG_KEY_FRAME, size, 0, null)
        from += size
        firstEnd = 0
    }

    private companion object {
        const val READ_BYTES = 32 * 1_024
        const val MOST_BYTES = 1_024 * 1_024

        /** 4 s of an MP3 of 128 kbit/s. */
        const val MOST_UNKNOWN = 64 * 1_024
    }
}
