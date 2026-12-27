package dev.akash.skyplayer.screen

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.source.chunk.ChunkExtractor
import androidx.media3.exoplayer.source.chunk.ChunkExtractor.TrackOutputProvider
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.ForwardingExtractor
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.text.SubtitleParser
import dev.akash.skyplayer.extract.HlsExtractors

/**
 * Measures the frame rate of a stream by the times of its first pictures, as they are read: before a decoder
 * has them, and so before the first is shown. Media3 tells of a picture's time only when it is about to be
 * drawn, and in tunnel mode not at all.
 *
 * It hands on whatever is read as it is. [onDone] is called once, on the thread that reads.
 */
internal class PictureTimes(private val onDone: () -> Unit) {
    /** Those of the stream that has got farthest: a film has one for each quality that was read. */
    private var times = LinkedHashSet<Long>()

    @Volatile
    var isDone = false
        private set

    /** By what was read so far. It means more once it [isDone]. */
    val rate: Double? get() = measuredRate(synchronized(this) { times.toList() })

    /** Nobody wants to know any more. */
    fun stop() {
        isDone = true
    }

    fun over(extractors: ExtractorsFactory): ExtractorsFactory = Extractors(extractors)

    fun over(extractors: HlsExtractorFactory): HlsExtractorFactory = HlsExtractors(extractors) { output, _ -> over(output) }

    /** [listening] gets the tracks that are measured. */
    private fun over(output: ExtractorOutput, listening: MutableList<Listening> = ArrayList()) =
        object : ForwardingExtractorOutput(output) {
            override fun track(id: Int, type: Int): TrackOutput {
                val track = super.track(id, type)
                // Media3 has no place for it, and [LostHlsPictures] has to see that.
                if (type != C.TRACK_TYPE_VIDEO || isDone || track is DiscardingTrackOutput) return track
                return Listening(track).also(listening::add)
            }
        }

    /** For DASH, whose manifest may leave the rate out. */
    fun over(extractors: ChunkExtractor.Factory): ChunkExtractor.Factory = Chunks(extractors)

    private inner class Listening(track: TrackOutput) : ForwardingTrackOutput(track) {
        private var own = LinkedHashSet<Long>()

        /** What comes now is from another place. */
        fun beginAnew() = synchronized(this@PictureTimes) { own = LinkedHashSet() }

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, crypto: TrackOutput.CryptoData?) {
            super.sampleMetadata(timeUs, flags, size, offset, crypto)
            if (!isDone && add(timeUs)) onDone()
        }

        private fun add(timeUs: Long): Boolean = synchronized(this@PictureTimes) {
            own += timeUs
            if (own.size > times.size) times = own
            // Another thread may have been quicker.
            val isLast = !isDone && own.size >= PICTURES_TO_MEASURE
            if (isLast) isDone = true
            isLast
        }
    }

    private inner class Chunks(private val inner: ChunkExtractor.Factory) : ChunkExtractor.Factory {
        override fun createProgressiveMediaExtractor(
            primaryTrackType: Int,
            representationFormat: Format,
            enableEventMessageTrack: Boolean,
            closedCaptionFormats: List<Format>,
            playerEmsgTrackOutput: TrackOutput?,
            playerId: PlayerId,
        ): ChunkExtractor? {
            val made = inner.createProgressiveMediaExtractor(
                primaryTrackType, representationFormat, enableEventMessageTrack, closedCaptionFormats, playerEmsgTrackOutput, playerId,
            ) ?: return null
            return object : ChunkExtractor by made {
                /** With every segment, and then it asks for the tracks anew. */
                override fun init(output: TrackOutputProvider?, startTimeUs: Long, endTimeUs: Long) =
                    made.init(output?.let { over(it) }, startTimeUs, endTimeUs)
            }
        }

        private fun over(output: TrackOutputProvider) = TrackOutputProvider { id, type ->
            val track = output.track(id, type)
            if (type == C.TRACK_TYPE_VIDEO && !isDone) Listening(track) else track
        }

        override fun setSubtitleParserFactory(subtitleParserFactory: SubtitleParser.Factory) = apply {
            inner.setSubtitleParserFactory(subtitleParserFactory)
        }

        override fun experimentalParseSubtitlesDuringExtraction(parseSubtitlesDuringExtraction: Boolean) = apply {
            inner.experimentalParseSubtitlesDuringExtraction(parseSubtitlesDuringExtraction)
        }

        override fun experimentalSetCodecsToParseWithinGopSampleDependencies(codecs: Int) = apply {
            inner.experimentalSetCodecsToParseWithinGopSampleDependencies(codecs)
        }

        override fun getOutputTextFormat(sourceFormat: Format): Format = inner.getOutputTextFormat(sourceFormat)
    }

    // The setters of Media3's own `ForwardingExtractorsFactory` hand out the inner one.
    private inner class Extractors(private val inner: ExtractorsFactory) : ExtractorsFactory {
        override fun createExtractors(): Array<Extractor> = listenTo(inner.createExtractors())

        override fun createExtractors(uri: Uri, responseHeaders: Map<String, List<String>>): Array<Extractor> =
            listenTo(inner.createExtractors(uri, responseHeaders))

        private fun listenTo(extractors: Array<Extractor>) = Array<Extractor>(extractors.size) { place ->
            object : ForwardingExtractor(extractors[place]) {
                private val listening = ArrayList<Listening>()

                override fun init(output: ExtractorOutput) = super.init(over(output, listening))

                /**
                 * To the same tracks. A film that is resumed is read from its first byte until these are known, and
                 * then from where it goes on.
                 */
                override fun seek(position: Long, timeUs: Long) {
                    super.seek(position, timeUs)
                    listening.forEach { it.beginAnew() }
                }
            }
        }

        override fun setSubtitleParserFactory(subtitleParserFactory: SubtitleParser.Factory) = apply {
            inner.setSubtitleParserFactory(subtitleParserFactory)
        }

        @Deprecated("In Media3 too. Its own media sources still call it.")
        override fun experimentalSetTextTrackTranscodingEnabled(textTrackTranscodingEnabled: Boolean) = apply {
            @Suppress("DEPRECATION")
            inner.experimentalSetTextTrackTranscodingEnabled(textTrackTranscodingEnabled)
        }

        override fun setParseHagcMetadata(parseHagcMetadata: Boolean) = apply {
            inner.setParseHagcMetadata(parseHagcMetadata)
        }

        override fun experimentalSetCodecsToParseWithinGopSampleDependencies(codecs: Int) = apply {
            inner.experimentalSetCodecsToParseWithinGopSampleDependencies(codecs)
        }
    }
}
