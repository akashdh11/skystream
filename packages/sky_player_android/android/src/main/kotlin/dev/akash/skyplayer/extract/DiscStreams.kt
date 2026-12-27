package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.ts.Ac3Reader
import androidx.media3.extractor.ts.DtsReader
import androidx.media3.extractor.ts.ElementaryStreamReader
import androidx.media3.extractor.ts.PesReader
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.extractor.ts.TsPayloadReader
import androidx.media3.extractor.ts.TsPayloadReader.EsInfo
import androidx.media3.extractor.ts.TsPayloadReader.TrackIdGenerator

/**
 * So many bytes of a Blu-ray have a time in them. It gives one at least every 100 ms, and has up to 48 Mbit in a second.
 * Media3 looks through a fifth of that, which is enough for a TV channel. Where it finds no time at the end, the film has
 * no length and nobody can jump in it.
 */
internal const val DISC_SEARCH_BYTES = 3200 * TsExtractor.TS_PACKET_SIZE

/** The longest head of a frame in DTS-HD, as Media3 has it for the reader that it makes itself. */
private const val DTS_HEAD_BYTES = 4096

/** The start of a stream, as far as its list of what is in it is looked for. */
private const val LISTED_WITHIN = 64 * TsExtractor.TS_PACKET_SIZE

/**
 * Who reads a stream of a Blu-ray whose [type] is a disc's own, or null: the type means the same there as elsewhere. In
 * other streams 0x80 is a picture, 0x82 subtitles, and 0x86 says where an advertisement begins.
 */
internal fun discReader(type: Int, info: EsInfo): TsPayloadReader? {
    val roles = info.getRoleFlags()
    fun ac3(roles: Int) = Ac3Reader(info.language, roles, MimeTypes.VIDEO_MP2T)
    fun dts(roles: Int) = DtsReader(info.language, roles, DTS_HEAD_BYTES, MimeTypes.VIDEO_MP2T)
    val reader = when (type) {
        0x80 -> LpcmReader(info.language, roles, MimeTypes.VIDEO_MP2T)
        0x82, 0x85, 0x86 -> dts(roles) // DTS, DTS-HD High Resolution, DTS-HD Master Audio.
        0x83 -> TrueHdReader(info.language, roles, MimeTypes.VIDEO_MP2T)
        0x84 -> WholeSound(ac3(roles)) // E-AC-3.
        0x90 -> PgsReader(info.language, MimeTypes.VIDEO_MP2T)
        0xA1 -> SecondSound(ac3(C.ROLE_FLAG_COMMENTARY), MimeTypes.AUDIO_E_AC3, info.language)
        0xA2 -> SecondSound(dts(C.ROLE_FLAG_COMMENTARY), MimeTypes.AUDIO_DTS_EXPRESS, info.language)
        else -> return null
    }
    return PesReader(reader)
}

/**
 * The sound of the small picture in the picture, where somebody speaks about the film. The disc lists it from the start,
 * and it may come only with that picture, an hour later. Media3 waits for the format of every stream before anything
 * plays, so this one says at once what the disc's rules have for it. What it really is follows with its first sound.
 */
private class SecondSound(
    private val reader: ElementaryStreamReader,
    private val type: String,
    private val language: String?,
) : ElementaryStreamReader by reader {
    override fun createTracks(extractorOutput: ExtractorOutput, idGenerator: TrackIdGenerator) {
        var track: TrackOutput? = null
        reader.createTracks(
            object : ExtractorOutput by extractorOutput {
                override fun track(id: Int, type: Int) = extractorOutput.track(id, type).also { track = it }
            },
            idGenerator,
        )
        track?.format(
            Format.Builder()
                .setId(idGenerator.formatId)
                .setContainerMimeType(MimeTypes.VIDEO_MP2T)
                .setSampleMimeType(type)
                .setChannelCount(2)
                .setSampleRate(48_000)
                .setLanguage(language)
                .setRoleFlags(C.ROLE_FLAG_COMMENTARY)
                .build(),
        )
    }

    /** Kotlin passes on only what an interface leaves open, and these two have a body there. */
    override fun packetFinished() = reader.packetFinished()

    override fun endOfInputReached() = reader.endOfInputReached()
}

/**
 * Whether the transport stream at the start of [input] was made for a Blu-ray, or null where it doesn't say what it was
 * made for. All of it can still be read.
 */
internal fun isForDisc(input: ExtractorInput): Boolean? {
    val packets = ByteArray(LISTED_WITHIN)
    var size = 0
    input.resetPeekPosition()
    try {
        while (size < packets.size) {
            val count = input.peek(packets, size, packets.size - size)
            if (count == C.RESULT_END_OF_INPUT) break
            size += count
        }
    } finally {
        input.resetPeekPosition()
    }
    return (0..size - TsExtractor.TS_PACKET_SIZE step TsExtractor.TS_PACKET_SIZE).firstNotNullOfOrNull { isForDisc(packets, it) }
}

/**
 * Whether the packet at [start], if it is the first of a programme's list, has `HDMV` for the programme, which discs and
 * those who write for them put there. Null where no name stands there. Media3 passes over what is said of the programme.
 */
private fun isForDisc(packets: ByteArray, start: Int): Boolean? {
    val end = start + TsExtractor.TS_PACKET_SIZE
    fun byte(place: Int) = if (place < end) packets[place].toInt() and 0xFF else 0
    fun short(place: Int) = byte(place) shl 8 or byte(place + 1)
    if (byte(start) != TsExtractor.TS_SYNC_BYTE || byte(start + 1) and 0x40 == 0) return null
    val content = start + 4 + if (byte(start + 3) and 0x20 != 0) 1 + byte(start + 4) else 0
    val list = content + 1 + byte(content)
    if (byte(list) != 0x02) return null
    var said = list + 12
    val saidUntil = said + (short(list + 10) and 0xFFF)
    var isForDisc: Boolean? = null
    while (said + 6 <= minOf(saidUntil, end)) {
        if (byte(said) == 0x05) isForDisc = isForDisc == true || short(said + 2) == 0x4844 && short(said + 4) == 0x4D56
        said += 2 + byte(said + 1)
    }
    return isForDisc
}
