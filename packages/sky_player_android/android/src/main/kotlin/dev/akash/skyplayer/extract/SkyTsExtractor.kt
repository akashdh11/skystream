package dev.akash.skyplayer.extract

import androidx.media3.common.MimeTypes
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractor
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.extractor.ts.TsPayloadReader
import androidx.media3.extractor.ts.TsPayloadReader.EsInfo

/**
 * Media3's extractor for transport streams, set up as `DefaultExtractorsFactory` does it, with a word about a picture that
 * it doesn't know: see [LostPictureOutput]. The packets of such a stream it passes over by itself.
 */
internal class SkyTsExtractor private constructor(private val streams: TsStreams, media3: TsExtractor) :
    ForwardingExtractor(media3) {
    /** [searchBytes] are read at a place to find out what time it is there. */
    constructor(
        flags: Int,
        subtitleParsers: SubtitleParser.Factory,
        streams: TsStreams = TsStreams(),
        searchBytes: Int = TsExtractor.DEFAULT_TIMESTAMP_SEARCH_BYTES,
    ) : this(
        streams,
        TsExtractor(
            TsExtractor.MODE_SINGLE_PMT,
            flags,
            subtitleParsers,
            TimestampAdjuster(0),
            streams,
            searchBytes,
        ),
    )

    private var isLookedAt = false

    override fun init(output: ExtractorOutput) =
        super.init(LostPictureOutput(output) { streams.lost?.let { lostPicture(it, MimeTypes.VIDEO_MP2T) } })

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int {
        if (!isLookedAt) {
            if (lacksDelimiters(input)) streams.tellPicturesApart()
            isForDisc(input)?.let { streams.isOfDisc = it }
            // Not before: where the connection breaks during the look, this one is asked again.
            isLookedAt = true
        }
        return super.read(input, seekPosition)
    }
}

/**
 * Finds a reader for each stream that a transport stream names, and notes a picture that [media3] has none for.
 * [readsMpeg1] is false for a segment, whose streams get their readers from Media3 alone.
 */
internal class TsStreams(
    private var media3: TsPayloadReader.Factory = DefaultTsPayloadReaderFactory(),
    private val readsMpeg1: Boolean = true,
    /** Whether it was made for a Blu-ray, where some types mean another thing than elsewhere: see [discReader]. */
    var isOfDisc: Boolean = false,
) : TsPayloadReader.Factory {
    /** What the first of them is coded in. */
    var lost: String? = null
        private set
    private var hasPicture = false

    /** From now on, for a stream that [lacksDelimiters]. */
    fun tellPicturesApart() {
        media3 = DefaultTsPayloadReaderFactory(DefaultTsPayloadReaderFactory.FLAG_DETECT_ACCESS_UNITS)
    }

    override fun createInitialPayloadReaders() = media3.createInitialPayloadReaders()

    override fun createPayloadReader(streamType: Int, esInfo: EsInfo): TsPayloadReader? {
        if (isOfDisc) {
            // The first picture that a disc lists is the film. Another one is small, for a corner of it, and may come an
            // hour later, or it is the half of a film in 3D or in Dolby Vision that nothing here can add. Media3 would wait
            // for each before anything plays.
            if (streamType in DISC_PICTURES) if (hasPicture) return null else hasPicture = true
            discReader(streamType, esInfo)?.let { return it }
        }
        // Media3's reader for MPEG-2 reads this too, but nobody asks it.
        val type = if (streamType == MPEG1 && readsMpeg1) TsExtractor.TS_STREAM_TYPE_H262 else streamType
        val reader = media3.createPayloadReader(type, esInfo)
        if (reader == null && lost == null) lost = PICTURES[streamType]
        return reader
    }

    private companion object {
        const val MPEG1 = 0x01

        /** MPEG-1, MPEG-2, H.264, its half for the other eye, H.265 and VC-1. */
        val DISC_PICTURES = setOf(MPEG1, 0x02, 0x1B, 0x20, 0x24, 0xEA)

        /** The pictures in the list of FFmpeg's `mpegts.c` that Media3 has no reader for. */
        val PICTURES = mapOf(
            MPEG1 to "MPEG-1",
            0x20 to "MVC",
            0x21 to "JPEG 2000",
            0x32 to "JPEG XS",
            0x33 to "VVC",
            0x36 to "LCEVC",
            0x42 to "AVS",
            0xD1 to "Dirac",
            0xD2 to "AVS2",
            0xD4 to "AVS3",
            0xDB to "H.264 in SAMPLE-AES",
            0xEA to "VC-1",
        )
    }
}
