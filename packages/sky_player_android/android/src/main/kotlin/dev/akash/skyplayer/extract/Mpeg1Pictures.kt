package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.extractor.TrackOutput

/**
 * Cuts a stream of MPEG-1 pictures into one sample for each, with what stands in front of it. A picture whose packet names no
 * time gets it from its number, which counts from the start of its group in the order in which they are shown.
 */
internal class Mpeg1Pictures(private val output: TrackOutput, private val id: String) {
    /** The picture that is being read, from its first header on. */
    private var bytes = ByteArray(FIRST_SIZE)
    private var size = 0

    /** Up to here [bytes] have been looked through. */
    private var looked = 0

    // What has been found in it. -1 is nothing.
    private var sequenceAt = -1
    private var sequenceEnd = -1
    private var pictureAt = -1
    private var beginsGroup = false

    /** The packets that [bytes] has come in. The time that one names is that of the first picture to begin in it. */
    private val packets = ArrayDeque<Packet>()
    private var namedUs = C.TIME_UNSET

    private class Packet(var at: Int, var timeUs: Long)

    /** When the first picture of this group is shown, and the last one so far of all. */
    private var groupUs = C.TIME_UNSET
    private var lastUs = C.TIME_UNSET
    private var pictureUs = 0L
    private var hasFormat = false

    fun read(data: ParsableByteArray, timeUs: Long) {
        val more = data.bytesLeft()
        if (more == 0) return
        packets += Packet(size, timeUs)
        if (size + more > bytes.size) bytes = bytes.copyOf(maxOf(size + more, bytes.size * 2))
        data.readBytes(bytes, size, more)
        size += more
        // The headers that say something here have four bytes behind their code.
        while (looked + 8 <= size) {
            if (bytes[looked + 2].toInt() !in 0..1) {
                looked += 3
            } else if (bytes[looked].toInt() == 0 && bytes[looked + 1].toInt() == 0 && bytes[looked + 2].toInt() == 1) {
                found(bytes[looked + 3].toInt() and 0xff)
                looked += 4
            } else {
                looked++
            }
        }
        // Without a picture for so long, this is no such stream.
        if (size > MOST || packets.size > MOST_PACKETS) forget()
    }

    private fun found(code: Int) {
        if (sequenceAt >= 0 && sequenceEnd < 0) sequenceEnd = looked
        if (code != PICTURE && code != SEQUENCE && code != GROUP) return
        val isNext = pictureAt >= 0
        if (isNext) give()
        // The rest of a picture whose beginning is behind us belongs to none.
        if (isNext || sequenceAt < 0 && !beginsGroup) dropFront()
        when (code) {
            SEQUENCE -> sequenceAt = looked
            GROUP -> beginsGroup = true
            PICTURE -> {
                pictureAt = looked
                // What stands in front of it may have come with a packet that names no time.
                if (namedUs == C.TIME_UNSET) namedUs = takeTime()
            }
        }
    }

    /** Lets a new sample begin at [looked]. */
    private fun dropFront() {
        namedUs = takeTime()
        for (packet in packets) packet.at -= looked
        bytes.copyInto(bytes, 0, looked, size)
        size -= looked
        looked = 0
        sequenceAt = -1
        sequenceEnd = -1
        pictureAt = -1
        beginsGroup = false
    }

    /** What the packet names in which [looked] lies, for the first one who asks. */
    private fun takeTime(): Long {
        while (packets.size > 1 && packets[1].at <= looked) packets.removeFirst()
        val packet = packets.firstOrNull() ?: return C.TIME_UNSET
        return packet.timeUs.also { packet.timeUs = C.TIME_UNSET }
    }

    /** Gives away the picture that ends at [looked]. */
    private fun give() {
        if (!hasFormat && sequenceAt >= 0) tellFormat()
        val number = (byteAt(pictureAt + 4) shl 2) or (byteAt(pictureAt + 5) shr 6)
        val isWhole = byteAt(pictureAt + 5) shr 3 and 7 == 1
        if (namedUs != C.TIME_UNSET) {
            groupUs = namedUs - number * pictureUs
        } else if (beginsGroup && lastUs != C.TIME_UNSET) {
            groupUs = lastUs + pictureUs
        }
        if (!hasFormat || groupUs == C.TIME_UNSET) return
        val timeUs = groupUs + number * pictureUs
        lastUs = if (lastUs == C.TIME_UNSET) timeUs else maxOf(lastUs, timeUs)
        output.sampleData(ParsableByteArray(bytes, looked), looked)
        output.sampleMetadata(timeUs, if (isWhole) C.BUFFER_FLAG_KEY_FRAME else 0, looked, 0, null)
    }

    private fun tellFormat() {
        val sizes = (byteAt(sequenceAt + 4) shl 16) or (byteAt(sequenceAt + 5) shl 8) or byteAt(sequenceAt + 6)
        val rate = RATES.getOrElse((byteAt(sequenceAt + 7) and 0xf) - 1) { 25.0 }
        pictureUs = (C.MICROS_PER_SECOND / rate).toLong()
        hasFormat = true
        output.format(
            Format.Builder()
                .setId(id)
                .setContainerMimeType(MimeTypes.VIDEO_PS)
                .setSampleMimeType(MimeTypes.VIDEO_MPEG)
                .setWidth(sizes shr 12)
                .setHeight(sizes and 0xfff)
                .setFrameRate(rate.toFloat())
                .setInitializationData(listOf(bytes.copyOfRange(sequenceAt, sequenceEnd)))
                .build(),
        )
    }

    private fun byteAt(at: Int) = bytes[at].toInt() and 0xff

    /** The film is over: what there is of the last picture is all of it. */
    fun end() {
        looked = size
        if (pictureAt >= 0) give()
        forget()
    }

    /** After a jump. */
    fun forget() {
        looked = size
        dropFront()
        packets.clear()
        namedUs = C.TIME_UNSET
        groupUs = C.TIME_UNSET
        lastUs = C.TIME_UNSET
    }

    private companion object {
        const val PICTURE = 0x00
        const val SEQUENCE = 0xB3
        const val GROUP = 0xB8
        const val FIRST_SIZE = 64 * 1024
        const val MOST = 4 * 1024 * 1024

        /** As a rule a packet holds two kilobytes, so this is far more than the largest picture comes in. */
        const val MOST_PACKETS = 16 * 1024

        /** By their number in the stream, from 1 on. The last five aren't MPEG's, but FFmpeg knows them from old encoders. */
        val RATES = listOf(24_000 / 1001.0, 24.0, 25.0, 30_000 / 1001.0, 30.0, 50.0, 60_000 / 1001.0, 60.0, 15.0, 5.0, 10.0, 12.0, 15.0)
    }
}
