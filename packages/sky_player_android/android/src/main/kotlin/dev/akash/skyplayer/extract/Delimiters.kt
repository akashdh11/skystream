package dev.akash.skyplayer.extract

import android.net.Uri
import android.util.SparseArray
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.ParserException
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.extractor.DefaultExtractorInput
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import androidx.media3.extractor.ts.ElementaryStreamReader
import androidx.media3.extractor.ts.PesReader
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.extractor.ts.TsPayloadReader
import androidx.media3.extractor.ts.TsPayloadReader.EsInfo
import dev.akash.skyplayer.errors.LeftOut

/** So much is looked at first, and twice as much each time after that. */
private const val FIRST_BYTES = 64 * TsExtractor.TS_PACKET_SIZE

/** Who hasn't shown a picture up to about here is read as ever. */
private const val MOST_BYTES = 1 shl 18

/**
 * Whether the transport stream at the start of [input] has a picture in H.264 without a delimiter in front of it. The
 * standard asks for one before each. Media3 hands on a picture when the next delimiter comes, so of a stream without them
 * nobody would ever see one, and the player would wait for it for ever. Its reader can also tell the pictures apart by
 * themselves ([DefaultTsPayloadReaderFactory.FLAG_DETECT_ACCESS_UNITS]), but only where there are no delimiters.
 *
 * All of it is still there to be read afterwards.
 */
internal fun lacksDelimiters(input: ExtractorInput): Boolean {
    var packets = ByteArray(0)
    var size = 0
    input.resetPeekPosition()
    try {
        while (size == packets.size && size < MOST_BYTES) {
            packets = packets.copyOf(maxOf(FIRST_BYTES, 2 * size))
            while (size < packets.size) {
                val count = input.peek(packets, size, packets.size - size)
                if (count == C.RESULT_END_OF_INPUT) break
                size += count
            }
            if (size == 0 || packets[0].toInt() != TsExtractor.TS_SYNC_BYTE) return false
            val search = DelimiterSearch()
            val areListed = readPackets(packets.copyOf(size), search) { search.isKnown(areListed = it) }
            if (search.isKnown(areListed)) return search.hasDelimiter == false
        }
        return false
    } finally {
        input.resetPeekPosition()
    }
}

/**
 * Has Media3 read these [packets] of a transport stream until that [isEnough], and gives whether its streams were listed by
 * then. What it finds goes to [streams] alone. Where they are broken it ends: whoever plays them will hear of that.
 */
internal fun readPackets(
    packets: ByteArray,
    streams: TsPayloadReader.Factory,
    isEnough: (areListed: Boolean) -> Boolean,
): Boolean {
    var areListed = false
    val reader = TsExtractor(
        TsExtractor.MODE_HLS,
        TsExtractor.FLAG_EMIT_RAW_SUBTITLE_DATA,
        SubtitleParser.Factory.UNSUPPORTED,
        TimestampAdjuster(0),
        streams,
        TsExtractor.DEFAULT_TIMESTAMP_SEARCH_BYTES,
    )
    reader.init(
        object : ExtractorOutput {
            override fun track(id: Int, type: Int): TrackOutput = DiscardingTrackOutput()

            override fun endTracks() {
                areListed = true
            }

            override fun seekMap(seekMap: SeekMap) = Unit
        },
    )
    val bytes = ByteArrayDataSource(packets).apply { open(DataSpec(Uri.EMPTY)) }
    val input = DefaultExtractorInput(bytes, 0, packets.size.toLong())
    val place = PositionHolder()
    try {
        while (!isEnough(areListed) && reader.read(input, place) == Extractor.RESULT_CONTINUE) Unit
    } catch (_: ParserException) {
        // Nothing more can be read.
    }
    return areListed
}

/** Finds out whether a delimiter comes before the first picture in H.264. */
private class DelimiterSearch : TsPayloadReader.Factory {
    /** Null until there is a picture. */
    var hasDelimiter: Boolean? = null
        private set
    private var isNamed = false

    /** Whether there is no more to find out, by whether the streams [areListed]. */
    fun isKnown(areListed: Boolean) = hasDelimiter != null || areListed && !isNamed

    override fun createInitialPayloadReaders() = SparseArray<TsPayloadReader>()

    override fun createPayloadReader(streamType: Int, esInfo: EsInfo): TsPayloadReader? {
        if (streamType != TsExtractor.TS_STREAM_TYPE_H264) return null
        isNamed = true
        return PesReader(Units())
    }

    private inner class Units : ElementaryStreamReader {
        private var lastFourBytes = -1

        override fun seek() = Unit

        override fun createTracks(extractorOutput: ExtractorOutput, idGenerator: TsPayloadReader.TrackIdGenerator) = Unit

        override fun packetStarted(pesTimeUs: Long, flags: Int) = Unit

        override fun consume(data: ParsableByteArray) {
            while (data.bytesLeft() > 0) {
                lastFourBytes = lastFourBytes shl 8 or data.readUnsignedByte()
                if (hasDelimiter != null || lastFourBytes ushr 8 != 1) continue
                when (lastFourBytes and 0x1F) {
                    9 -> hasDelimiter = true
                    in 1..5 -> hasDelimiter = false // A part of a picture.
                }
            }
        }
    }
}

/** What reads the segments of an HLS stream: Media3's own readers, told so where the pictures have no delimiters. */
internal class SkyHlsExtractors private constructor(
    private val media3: HlsExtractorFactory,
    private val apart: HlsExtractorFactory,
) : ForwardingHlsExtractors(media3) {
    constructor() : this(
        DefaultHlsExtractorFactory(),
        DefaultHlsExtractorFactory(DefaultTsPayloadReaderFactory.FLAG_DETECT_ACCESS_UNITS, true),
    )

    /** As the last segment showed that was looked at. One that the stream goes on without shows nothing. */
    @Volatile
    private var lacksDelimiters = false

    override fun setSubtitleParserFactory(subtitleParserFactory: SubtitleParser.Factory) = apply {
        super.setSubtitleParserFactory(subtitleParserFactory)
        apart.setSubtitleParserFactory(subtitleParserFactory)
    }

    override fun experimentalParseSubtitlesDuringExtraction(parseSubtitlesDuringExtraction: Boolean) = apply {
        super.experimentalParseSubtitlesDuringExtraction(parseSubtitlesDuringExtraction)
        apart.experimentalParseSubtitlesDuringExtraction(parseSubtitlesDuringExtraction)
    }

    override fun experimentalSetCodecsToParseWithinGopSampleDependencies(codecs: Int) = apply {
        super.experimentalSetCodecsToParseWithinGopSampleDependencies(codecs)
        apart.experimentalSetCodecsToParseWithinGopSampleDependencies(codecs)
    }

    override fun createExtractor(
        uri: Uri,
        format: Format,
        muxedCaptionFormats: List<Format>?,
        timestampAdjuster: TimestampAdjuster,
        responseHeaders: Map<String, List<String>>,
        sniffingExtractorInput: ExtractorInput,
        playerId: PlayerId,
    ): HlsMediaChunkExtractor {
        lacksDelimiters = try {
            lacksDelimiters(sniffingExtractorInput)
        } catch (_: LeftOut) {
            lacksDelimiters
        }
        return (if (lacksDelimiters) apart else media3).createExtractor(
            uri,
            format,
            muxedCaptionFormats,
            timestampAdjuster,
            responseHeaders,
            sniffingExtractorInput,
            playerId,
        )
    }
}
