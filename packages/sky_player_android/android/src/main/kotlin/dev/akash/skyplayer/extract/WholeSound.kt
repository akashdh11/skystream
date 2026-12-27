package dev.akash.skyplayer.extract

import androidx.media3.common.util.ParsableByteArray
import androidx.media3.extractor.Ac3Util
import androidx.media3.extractor.ts.ElementaryStreamReader

/** Tells how long a frame in AC-3 or E-AC-3 is, and whether it hangs on another one. */
private const val HEAD_BYTES = 6

/** The mark that each begins with. */
private const val MARK_1 = 0x0B
private const val MARK_2 = 0x77

/**
 * The Dolby Digital Plus of a disc: a whole sound in AC-3 for five loudspeakers, and behind each frame of it one in E-AC-3
 * that only has what two more would add. Media3's [reader] takes each frame for a sound of its own, with another format
 * and a time of its own, so the decoder would be made anew sixty times a second. It gets the whole sound alone.
 */
internal class WholeSound(private val reader: ElementaryStreamReader) : ElementaryStreamReader by reader {
    private val head = ParsableByteArray(HEAD_BYTES)
    private var headSize = 0

    /** How much is still to come of a frame whose head was read, and whether the [reader] gets it. */
    private var left = 0
    private var isWhole = false

    override fun seek() {
        headSize = 0
        left = 0
        reader.seek()
    }

    override fun consume(data: ParsableByteArray) {
        while (data.bytesLeft() > 0) if (left > 0) pass(data) else look(data)
    }

    private fun pass(data: ParsableByteArray) {
        val count = minOf(left, data.bytesLeft())
        left -= count
        if (!isWhole) return data.skipBytes(count)
        val limit = data.limit()
        data.setLimit(data.position + count)
        reader.consume(data)
        data.setLimit(limit)
    }

    private fun look(data: ParsableByteArray) {
        val next = data.readUnsignedByte()
        if (headSize == 1 && next != MARK_2) headSize = 0
        if (headSize == 0 && next != MARK_1) return
        head.data[headSize++] = next.toByte()
        if (headSize < HEAD_BYTES) return
        headSize = 0
        left = Ac3Util.parseAc3SyncframeSize(head.data) - HEAD_BYTES
        // Then these bytes only looked like a head.
        if (left <= 0) return
        isWhole = !hangsOnAnother()
        if (!isWhole) return
        head.position = 0
        reader.consume(head)
    }

    /** `strmtyp` 1 of E-AC-3, which has a version above 10. */
    private fun hangsOnAnother() = head.data[5].toInt() and 0xFF shr 3 > 10 && head.data[2].toInt() and 0xFF shr 6 == 1

    /** Kotlin passes on only what an interface leaves open, and these two have a body there. */
    override fun packetFinished() = reader.packetFinished()

    override fun endOfInputReached() = reader.endOfInputReached()
}
