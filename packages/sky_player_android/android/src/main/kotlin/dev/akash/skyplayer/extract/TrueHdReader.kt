package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.extractor.Ac3Util
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.ts.ElementaryStreamReader
import androidx.media3.extractor.ts.TsPayloadReader.TrackIdGenerator

/** The most that a unit's length can say: 12 bits, in words of two bytes. */
private const val MOST_BYTES = 0xFFF * 2

/** What the start of a unit is known by, with all that its head says about the sound. */
private const val HEAD_BYTES = 12

/** A unit with a head comes at least so often. */
private const val MOST_WITHOUT_HEAD = 128

/** How many channels each bit of the list of loudspeakers stands for, as in FFmpeg's `mlp_parse.h`. */
private val CHANNELS = intArrayOf(2, 1, 1, 2, 2, 2, 2, 1, 1, 2, 2, 1, 1)

/**
 * Reads the Dolby TrueHD of a Blu-ray. In between there are packets with the same sound in AC-3, for who can't read this
 * one. They are passed over: not every file has them, and Media3 waits for the first sound of a stream before anything
 * plays. It hands on [Ac3Util.TRUEHD_RECHUNK_SAMPLE_COUNT] units at a time, as Media3 does out of Matroska and MP4.
 */
internal class TrueHdReader(private val language: String?, private val roles: Int, private val container: String) : ElementaryStreamReader {
    private val unit = ParsableByteArray(MOST_BYTES)
    private var size = 0

    /** How long the unit is that is being read. 0: that isn't known yet. */
    private var wanted = 0

    /** How many units have come since the last one with a head. Null until there is one: each tells where the next begins. */
    private var sinceHead: Int? = null

    private var isPacketStart = false
    private var isAc3 = false
    private var packetTimeUs = C.TIME_UNSET
    private var timeUs = C.TIME_UNSET

    /** The time in the packet that began in the middle of a unit: that of the next one. */
    private var nextTimeUs = C.TIME_UNSET
    private var unitUs = 0L

    private var units = 0
    private var unitsBytes = 0
    private var unitsTimeUs = 0L

    private var id: String? = null
    private var format: Format? = null
    private lateinit var output: TrackOutput

    override fun createTracks(extractorOutput: ExtractorOutput, idGenerator: TrackIdGenerator) {
        idGenerator.generateNewId()
        id = idGenerator.formatId
        output = extractorOutput.track(idGenerator.trackId, C.TRACK_TYPE_AUDIO)
    }

    override fun seek() {
        loseStep()
        units = 0
        unitsBytes = 0
        timeUs = C.TIME_UNSET
        nextTimeUs = C.TIME_UNSET
    }

    private fun loseStep() {
        size = 0
        wanted = 0
        sinceHead = null
    }

    override fun packetStarted(pesTimeUs: Long, flags: Int) {
        isPacketStart = true
        packetTimeUs = pesTimeUs
    }

    override fun consume(data: ParsableByteArray) {
        if (isPacketStart) {
            isPacketStart = false
            isAc3 = beginsWithAc3(data)
            if (!isAc3 && packetTimeUs != C.TIME_UNSET) {
                if (size == 0 || sinceHead == null) timeUs = packetTimeUs else nextTimeUs = packetTimeUs
            }
        }
        if (isAc3) data.skipBytes(data.bytesLeft())
        while (data.bytesLeft() > 0) {
            if (wanted == 0) {
                unit.data[size++] = data.readUnsignedByte().toByte()
                if (size < if (sinceHead == null) HEAD_BYTES else 2) continue
                if (sinceHead == null && !hasHead()) {
                    unit.data.copyInto(unit.data, 0, 1, size--)
                    continue
                }
                wanted = 2 * (byte(0) and 0xF shl 8 or byte(1))
                if (wanted < size) loseStep()
                continue
            }
            val count = minOf(data.bytesLeft(), wanted - size)
            data.readBytes(unit.data, size, count)
            size += count
            if (size == wanted) finishUnit()
        }
    }

    /** Nothing follows that would fill the group. */
    override fun endOfInputReached() = finishUnits()

    /** AC-3 begins with a mark of two bytes, and four bytes on it says its version, which is 10 at most. */
    private fun beginsWithAc3(data: ParsableByteArray): Boolean {
        val at = data.position
        fun byte(place: Int) = data.data[at + place].toInt() and 0xFF
        return data.bytesLeft() > 5 && byte(0) == 0x0B && byte(1) == 0x77 && byte(5) shr 3 in 1..10
    }

    private fun byte(place: Int) = unit.data[place].toInt() and 0xFF

    private fun hasHead() = Ac3Util.parseTrueHdSyncframeAudioSampleCount(unit.data) != 0 && byte(7) == 0xBA

    private fun finishUnit() {
        val since = if (size >= HEAD_BYTES && hasHead()) 0 else sinceHead!! + 1
        if (since == 0) readHead()
        if (since > MOST_WITHOUT_HEAD || timeUs == C.TIME_UNSET || format == null) return loseStep()
        if (units == 0) unitsTimeUs = timeUs
        unit.position = 0
        output.sampleData(unit, size)
        unitsBytes += size
        if (++units == Ac3Util.TRUEHD_RECHUNK_SAMPLE_COUNT) finishUnits()
        timeUs = if (nextTimeUs != C.TIME_UNSET) nextTimeUs else timeUs + unitUs
        nextTimeUs = C.TIME_UNSET
        sinceHead = since
        size = 0
        wanted = 0
    }

    private fun finishUnits() {
        if (units > 0) output.sampleMetadata(unitsTimeUs, C.BUFFER_FLAG_KEY_FRAME, unitsBytes, 0, null)
        units = 0
        unitsBytes = 0
    }

    private fun readHead() {
        val rate = byte(8) shr 4
        val sampleRate = (if (rate and 8 == 0) 48_000 else 44_100) shl (rate and 7)
        unitUs = Ac3Util.parseTrueHdSyncframeAudioSampleCount(unit.data) * C.MICROS_PER_SECOND / sampleRate
        // For eight channels, and for six where there are no more.
        val most = byte(10) and 0x1F shl 8 or byte(11)
        val six = byte(9) and 0xF shl 1 or (byte(10) shr 7)
        val speakers = if (most != 0) most else six
        val channels = CHANNELS.withIndex().sumOf { (bit, count) -> if (speakers shr bit and 1 == 1) count else 0 }
        val last = format
        if (channels == 0 || last?.channelCount == channels && last.sampleRate == sampleRate) return
        format = Format.Builder()
            .setId(id)
            .setContainerMimeType(container)
            .setSampleMimeType(MimeTypes.AUDIO_TRUEHD)
            .setChannelCount(channels)
            .setSampleRate(sampleRate)
            .setLanguage(language)
            .setRoleFlags(roles)
            .build()
            .also(output::format)
    }
}
