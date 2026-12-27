package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.ts.ElementaryStreamReader
import androidx.media3.extractor.ts.TsPayloadReader.TrackIdGenerator

/** What a piece says about itself: its type, and in two bytes how long it is. */
private const val HEAD_BYTES = 3

private const val BEGINS = 0x16
private const val ENDS = 0x80

/** A disc's own player has room for half as many. What goes on for longer has lost its end. */
private const val MOST_BYTES = 2 shl 20

/**
 * Reads the subtitles of a Blu-ray, which are pictures (PGS). The disc has one piece of a picture in each packet: where it
 * stands, its colours, itself. Media3's parser wants all of them at once, as Matroska has them, up to the piece that says
 * that it was the last. The time is that of the first piece; the others have to be there earlier.
 */
internal class PgsReader(private val language: String?, private val container: String) : ElementaryStreamReader {
    private var bytes = ByteArray(1 shl 16)
    private var size = 0
    private var packetAt = 0
    private var packetTimeUs = C.TIME_UNSET

    /** Of the picture that has begun, or unset. */
    private var timeUs = C.TIME_UNSET
    private lateinit var output: TrackOutput

    /** Nothing may come for minutes, and Media3 waits for every format before it plays. So it says at once what it is. */
    override fun createTracks(extractorOutput: ExtractorOutput, idGenerator: TrackIdGenerator) {
        idGenerator.generateNewId()
        output = extractorOutput.track(idGenerator.trackId, C.TRACK_TYPE_TEXT)
        output.format(
            Format.Builder()
                .setId(idGenerator.formatId)
                .setContainerMimeType(container)
                .setSampleMimeType(MimeTypes.APPLICATION_PGS)
                .setLanguage(language)
                .build(),
        )
    }

    override fun seek() = drop()

    private fun drop() {
        size = 0
        packetAt = 0
        timeUs = C.TIME_UNSET
    }

    override fun packetStarted(pesTimeUs: Long, flags: Int) {
        // What a broken packet has left goes.
        size = packetAt
        packetTimeUs = pesTimeUs
    }

    override fun consume(data: ParsableByteArray) {
        val count = data.bytesLeft()
        if (size + count > MOST_BYTES) {
            drop()
            return data.skipBytes(count)
        }
        if (size + count > bytes.size) bytes = bytes.copyOf(maxOf(size + count, 2 * bytes.size))
        data.readBytes(bytes, size, count)
        size += count
    }

    override fun packetFinished() {
        if (size - packetAt < HEAD_BYTES) return
        if (byte(packetAt) == BEGINS) {
            bytes.copyInto(bytes, 0, packetAt, size)
            size -= packetAt
            packetAt = 0
            timeUs = packetTimeUs
        }
        if (timeUs == C.TIME_UNSET) return drop()
        val isWhole = hasEnd()
        packetAt = size
        if (!isWhole) return
        output.sampleData(ParsableByteArray(bytes, size), size)
        output.sampleMetadata(timeUs, C.BUFFER_FLAG_KEY_FRAME, size, 0, null)
        drop()
    }

    /** Whether the last piece is in this packet. Not every programme that writes such files makes a packet for each. */
    private fun hasEnd(): Boolean {
        var at = packetAt
        while (at + HEAD_BYTES <= size) {
            if (byte(at) == ENDS) return true
            at += HEAD_BYTES + (byte(at + 1) shl 8 or byte(at + 2))
        }
        return false
    }

    private fun byte(place: Int) = bytes[place].toInt() and 0xFF
}
