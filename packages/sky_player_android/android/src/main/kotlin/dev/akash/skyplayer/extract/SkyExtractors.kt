package dev.akash.skyplayer.extract

import android.content.ContentResolver
import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.util.Util
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.avi.AviExtractor
import androidx.media3.extractor.avif.AvifExtractor
import androidx.media3.extractor.bmp.BmpExtractor
import androidx.media3.extractor.heif.HeifExtractor
import androidx.media3.extractor.jpeg.JpegExtractor
import androidx.media3.extractor.mkv.MatroskaExtractor
import androidx.media3.extractor.mkv.SkyMatroskaExtractor
import androidx.media3.extractor.mp4.FragmentedMp4Extractor
import androidx.media3.extractor.mp4.Mp4Extractor
import androidx.media3.extractor.png.PngExtractor
import androidx.media3.extractor.text.DefaultSubtitleParserFactory
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.ts.PsExtractor
import androidx.media3.extractor.ts.TsExtractor
import androidx.media3.extractor.webp.WebpExtractor

/** What reads a photo. That is no film: it would show nothing, and be over at once. */
private val OF_PHOTOS = setOf(
    AvifExtractor::class.java,
    BmpExtractor::class.java,
    HeifExtractor::class.java,
    JpegExtractor::class.java,
    PngExtractor::class.java,
    WebpExtractor::class.java,
)

/**
 * Whether a source can begin in the middle, by the headers of an answer: a file on the
 * device, which has none, or a server that says so. One that can't sends the whole film again, and
 * Media3 reads through it to the place it wants. For an index that a Matroska film names in front
 * that is done, as in Media3. For any other there is no trip. What the disk cache has kept of a
 * film comes without headers too, and counts as able to, since most servers are.
 */
internal fun beginsAnywhere(headers: Map<String, List<String>>) = headers.isEmpty() || isPart(headers) ||
    headers.any { (name, values) ->
        name.equals("Accept-Ranges", ignoreCase = true) && values.any { it.contains("bytes", ignoreCase = true) }
    }

/** Whether an answer has only a part of the file, by its [headers]. */
internal fun isPart(headers: Map<String, List<String>>) = headers.keys.any { it.equals("Content-Range", ignoreCase = true) }

/**
 * Whether a film lies on the device. One without an address is taken to. A torrent doesn't: its
 * server runs on the device, but the film has yet to come.
 */
private fun isOnDevice(uri: Uri) =
    Util.isLocalFileUri(uri) || uri.scheme == ContentResolver.SCHEME_CONTENT

/**
 * What reads what is sent over UDP. That is a transport stream, whatever comes first. There is no beginning to look
 * at, and no second look either.
 */
internal object TransportStreams : ExtractorsFactory {
    override fun createExtractors(): Array<Extractor> =
        SkyExtractors().createExtractors().filter { it is SkyTsExtractor }.toTypedArray()
}

/**
 * What reads a source that is one file: Media3's extractors in Media3's order, except that those for photos are missing,
 * so that such a file fails at once, that [SkyMatroskaExtractor] stands in for its Matroska one, that ours stand around
 * those for AVI, MP4 and transport streams and tell of a picture that these throw away, that [Mpeg1Extractor] comes behind
 * the one for the MPEG-2 of the same files, that a [LongPacketExtractor] for each longer packet comes behind the one for
 * transport streams, and that a fragmented MP4 isn't searched for its index at any price. Where each fragment has one, and
 * the film's end has none for all, Media3 reads the whole film to gather them.
 * That is done only on the device: an online film would stand still until all of it has come. Where there is none in
 * front, Media3 looks at the film's end. That is done only where the source can begin there.
 *
 * A Matroska film without an index for us is sought in by the [readIndex]. What a fragmented MP4 leaves out in front is found
 * out by the [fragmentIndex]: see [FragmentedFilm].
 */
internal class SkyExtractors(
    private val readIndex: ReadIndex = ReadIndex(),
    private val fragmentIndex: FragmentIndex = FragmentIndex(),
) : ExtractorsFactory {
    private val media3 = DefaultExtractorsFactory()
        .setFragmentedMp4ExtractorFlags(FragmentedMp4Extractor.FLAG_MERGE_FRAGMENTED_SIDX)

    // What Media3's factory knows and doesn't tell, with the values that it begins with.
    private var subtitleParsers: SubtitleParser.Factory = DefaultSubtitleParserFactory()
    private var rawSubtitles = false
    private var hagc = true
    private var codecsToParse = C.VIDEO_CODEC_FLAG_H264 or C.VIDEO_CODEC_FLAG_H265

    /** As in Media3's own factory, no address is an empty one. */
    override fun createExtractors(): Array<Extractor> = createExtractors(Uri.EMPTY, emptyMap())

    @Synchronized
    override fun createExtractors(
        uri: Uri,
        responseHeaders: Map<String, List<String>>,
    ): Array<Extractor> {
        val extractors = media3.createExtractors(uri, responseHeaders)
        for (i in extractors.indices) {
            extractors[i] = when (val its = extractors[i]) {
                is MatroskaExtractor -> ours(responseHeaders)
                is AviExtractor -> SkyAviExtractor(its)
                is Mp4Extractor -> SkyMp4Extractor(its)
                is FragmentedMp4Extractor -> SkyMp4Extractor(inFragments(its, isOnDevice(uri), responseHeaders))
                is TsExtractor -> transportStream()
                else -> its
            }
        }
        return extractors.filter { it.javaClass !in OF_PHOTOS }.flatMap {
            when (it) {
                is PsExtractor -> listOf(it, Mpeg1Extractor())
                is SkyTsExtractor -> listOf(it, bluray(), LongPacketExtractor(transportStream(), size = 204, usualFirst = 0))
                else -> listOf(it)
            }
        }.toTypedArray()
    }

    private fun transportStream(
        streams: TsStreams = TsStreams(),
        searchBytes: Int = TsExtractor.DEFAULT_TIMESTAMP_SEARCH_BYTES,
    ) = SkyTsExtractor(if (rawSubtitles) TsExtractor.FLAG_EMIT_RAW_SUBTITLE_DATA else 0, subtitleParsers, streams, searchBytes)

    private fun bluray() =
        LongPacketExtractor(transportStream(TsStreams(isOfDisc = true), DISC_SEARCH_BYTES), size = 192, usualFirst = 4)

    /** Set up as `DefaultExtractorsFactory` sets up Media3's. */
    private fun ours(responseHeaders: Map<String, List<String>>): Extractor {
        var flags = 0
        if (rawSubtitles) flags = flags or SkyMatroskaExtractor.FLAG_EMIT_RAW_SUBTITLE_DATA
        if (!hagc) flags = flags or SkyMatroskaExtractor.FLAG_DISABLE_HAGC_METADATA
        if (!beginsAnywhere(responseHeaders)) {
            flags = flags or SkyMatroskaExtractor.FLAG_DISABLE_SECOND_SEEK_HEAD
        }
        return SkyMatroskaExtractor(subtitleParsers, flags, readIndex)
    }

    private fun inFragments(its: Extractor, isOnDevice: Boolean, responseHeaders: Map<String, List<String>>) = when {
        isOnDevice -> FragmentedFilm(its, fragmentIndex, readIndex, isOnDevice = true)
        beginsAnywhere(responseHeaders) ->
            FragmentedFilm(onlineMp4(responseHeaders), fragmentIndex, readIndex, isOnDevice = false)
        else -> onlineMp4(responseHeaders)
    }

    /**
     * Media3's own, set up as `DefaultExtractorsFactory` does it, except that the last flag depends
     * on the server. That one always sets it.
     */
    private fun onlineMp4(responseHeaders: Map<String, List<String>>): Extractor {
        var flags =
            FragmentedMp4Extractor.codecsToParseWithinGopSampleDependenciesAsFlags(codecsToParse)
        if (rawSubtitles) flags = flags or FragmentedMp4Extractor.FLAG_EMIT_RAW_SUBTITLE_DATA
        if (!hagc) flags = flags or FragmentedMp4Extractor.FLAG_DISABLE_HAGC_METADATA
        if (beginsAnywhere(responseHeaders)) {
            flags = flags or FragmentedMp4Extractor.FLAG_READ_MFRA_FOR_SEEK_MAP
        }
        return FragmentedMp4Extractor(subtitleParsers, flags)
    }

    @Synchronized
    override fun setSubtitleParserFactory(subtitleParserFactory: SubtitleParser.Factory) = apply {
        media3.setSubtitleParserFactory(subtitleParserFactory)
        subtitleParsers = subtitleParserFactory
    }

    @Deprecated("In Media3 too. Its own media sources still call it.")
    @Synchronized
    override fun experimentalSetTextTrackTranscodingEnabled(textTrackTranscodingEnabled: Boolean) =
        apply {
            @Suppress("DEPRECATION")
            media3.experimentalSetTextTrackTranscodingEnabled(textTrackTranscodingEnabled)
            rawSubtitles = !textTrackTranscodingEnabled
        }

    @Synchronized
    override fun setParseHagcMetadata(parseHagcMetadata: Boolean) = apply {
        media3.setParseHagcMetadata(parseHagcMetadata)
        hagc = parseHagcMetadata
    }

    @Synchronized
    override fun experimentalSetCodecsToParseWithinGopSampleDependencies(
        codecsToParseWithinGopSampleDependencies: Int,
    ) = apply {
        media3.experimentalSetCodecsToParseWithinGopSampleDependencies(
            codecsToParseWithinGopSampleDependencies,
        )
        codecsToParse = codecsToParseWithinGopSampleDependencies
    }
}
