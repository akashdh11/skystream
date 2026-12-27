package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.exoplayer.source.SampleQueue
import androidx.media3.extractor.DefaultExtractorInput
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.text.SubtitleParser
import dev.akash.skyplayer.errors.LeftOut
import java.util.Collections
import java.util.WeakHashMap

/** Hands on to [inner] what Media3 sets: default methods, which a delegate leaves out. */
internal abstract class ForwardingHlsExtractors(private val inner: HlsExtractorFactory) : HlsExtractorFactory {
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

/** A text in which nothing is said. */
private val SILENCE = "WEBVTT\n\n".encodeToByteArray()

/**
 * What reads the segments of an HLS stream: [inner], with something [around] what it hands on. That hears too
 * whether some of it may be there already: the last segment has broken off, and the times go on from its own.
 * They don't at the start and where the playlist says so, nor where they are counted from each segment's start
 * (sound without a container).
 *
 * A segment that the stream goes on without ([LeftOut]) is over at once. [onBegin] is called for each new reader of a
 * picture or a sound, and hears whether that is a sound which doesn't say how its times lie to those of the texts.
 */
internal class HlsExtractors(
    private val inner: HlsExtractorFactory,
    private val onBegin: (lacksClock: Boolean) -> Unit = {},
    private val around: (ExtractorOutput, isPartlyThere: Boolean) -> ExtractorOutput,
) : ForwardingHlsExtractors(inner) {
    /** What takes the samples of one or more tracks, and whether the last segment into it isn't whole. */
    private class Half(@Volatile var isThere: Boolean = false) {
        /** Whether any picture or sound has come. An MP4 begins with a list of its tracks, and that is none. */
        @Volatile
        var hasMedia = false
    }

    /** By the output, which nobody says goodbye to. A channel gets others each time that it is prepared again. */
    private val halves = Collections.synchronizedMap(WeakHashMap<ExtractorOutput, Half>())

    override fun createExtractor(
        uri: Uri,
        format: Format,
        muxedCaptionFormats: List<Format>?,
        timestampAdjuster: TimestampAdjuster,
        responseHeaders: Map<String, List<String>>,
        sniffingExtractorInput: ExtractorInput,
        playerId: PlayerId,
    ): HlsMediaChunkExtractor {
        val goesOn = timestampAdjuster.timestampOffsetUs != C.TIME_UNSET
        val extractor = inner.createExtractor(
            uri,
            format,
            muxedCaptionFormats,
            timestampAdjuster,
            responseHeaders,
            sniffingExtractorInput,
            playerId,
        )
        val isText = MimeTypes.isText(format.sampleMimeType)
        return Segments(extractor, timestampAdjuster, isText, goesOn && !extractor.isPackedAudioExtractor)
    }

    private inner class Segments(
        private val inner: HlsMediaChunkExtractor,
        private val times: TimestampAdjuster,
        private val isText: Boolean,
        private val goesOn: Boolean,
    ) : HlsMediaChunkExtractor by inner {
        private var half = Half()

        /** Whether it is known where the times lie since the last break: by the first picture or sound after it. */
        private val haveBegun get() = times.timestampOffsetUs != C.TIME_UNSET

        override fun init(extractorOutput: ExtractorOutput) {
            // Media3 has looked for the sound's own time just before (`HlsMediaChunk.prepareExtraction`).
            if (!isText) onBegin(isPackedAudioExtractor && !haveBegun)
            half = halves.getOrPut(extractorOutput, ::Half)
            val isPartlyThere = goesOn && half.isThere
            half.isThere = false
            // Around looks at the queues themselves, so this comes in front of it.
            inner.init(noting(around(extractorOutput, isPartlyThere)))
        }

        private fun noting(output: ExtractorOutput) = object : ForwardingExtractorOutput(output) {
            override fun track(id: Int, type: Int): TrackOutput {
                val track = super.track(id, type)
                // Media3 has no place for it, and [LostHlsPictures] has to see that.
                if (track is DiscardingTrackOutput) return track
                return object : ForwardingTrackOutput(track) {
                    override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, data: TrackOutput.CryptoData?) {
                        half.hasMedia = true
                        super.sampleMetadata(timeUs, flags, size, offset, data)
                    }
                }
            }
        }

        /** False at the segment's end. Where it breaks off there is an error instead. */
        override fun read(extractorInput: ExtractorInput): Boolean {
            half.isThere = true
            return try {
                half.isThere = inner.read(extractorInput)
                half.isThere
            } catch (e: LeftOut) {
                half.isThere = false
                if (!mayBeMissing()) throw e
                if (isText && !isReusable) readSilence()
                false
            }
        }

        /**
         * Not the first segment of a picture or a sound: where that is refused, all of it may be. And not the first
         * after a break in the times: whatever else is in the stream waits for those, and until it has come Media3 may
         * not load the next one.
         */
        private fun mayBeMissing() = isText || half.hasMedia && (isPackedAudioExtractor || haveBegun)

        /** WebVTT has a first line in any case (`WebvttExtractor.processSample`). */
        private fun readSilence() {
            val silence = ByteArrayDataSource(SILENCE).apply { open(DataSpec(Uri.EMPTY)) }
            val input = DefaultExtractorInput(silence, 0, SILENCE.size.toLong())
            while (inner.read(input)) Unit
        }

        // Never one with a picture in it.
        override fun recreate(): HlsMediaChunkExtractor = Segments(inner.recreate(), times, isText, goesOn = false)
    }
}

/** Renditions of one film may lie so far apart, and a picture that comes again so soon does no harm. */
private const val APART_US = 500_000L

/** A segment that broke off began no longer ago than this. What lies farther back is counted by another clock. */
private const val SEGMENT_US = 30_000_000L

/**
 * Makes it safe to begin anywhere in an HLS stream with a new extractor. There is one at each change of
 * quality.
 *
 * - No picture is handed on before the first whole one, as Media3's own queue does it at a film's start. A
 *   decoder can do nothing with one that is made from others of another size. Until then the last one stays,
 *   and the sound goes on.
 * - Nothing is handed on twice. When a segment breaks off and then can't be had any more, Media3 loads its time
 *   anew in another quality. If it takes segments for independent, it puts that behind the half that is there
 *   (`HlsMediaChunk.java:259`), and the film would jump back. Not so where a quality counts its times from
 *   elsewhere, against the rules: nothing of it would ever be late enough.
 *
 * Only then. Where the qualities are cut at different places, a new one begins before the last one's end, and
 * Media3 takes it from its first keyframe on, in place of what is there. Without that one the picture would stand.
 *
 * Its queue could put a segment in the place of the half one too (`SampleQueue.splice`). But Media3 notes where
 * in the queue each segment begins, and breaks when that is lower than it says (`discardUpstream`).
 */
internal fun fromWholePicture(output: ExtractorOutput, isPartlyThere: Boolean): ExtractorOutput =
    object : ForwardingExtractorOutput(output) {
        override fun track(id: Int, type: Int): TrackOutput {
            val track = super.track(id, type)
            // Media3 has no place for it, and [LostHlsPictures] has to see that.
            if (track is DiscardingTrackOutput) return track
            // An empty queue's is as low as can be.
            var queuedUs = if (isPartlyThere && track is SampleQueue) track.largestQueuedTimestampUs else Long.MIN_VALUE
            queuedUs = queuedUs.coerceAtLeast(Long.MIN_VALUE + APART_US + SEGMENT_US)
            return when (type) {
                C.TRACK_TYPE_VIDEO -> From(track, queuedUs - APART_US, isPicture = true)
                C.TRACK_TYPE_AUDIO -> From(track, queuedUs, isPicture = false)
                else -> track
            }
        }
    }

/** Hands on what comes after [afterUs], and of a picture's track no half ones at first. */
private class From(track: TrackOutput, private var afterUs: Long, private val isPicture: Boolean) :
    ForwardingTrackOutput(track) {
    private var isFirst = true
    private var hasBegun = false

    override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, crypto: TrackOutput.CryptoData?) {
        if (isFirst && timeUs < afterUs - SEGMENT_US) afterUs = Long.MIN_VALUE
        isFirst = false
        hasBegun = hasBegun || timeUs > afterUs && (!isPicture || flags and C.BUFFER_FLAG_KEY_FRAME != 0)
        // The bytes are in Media3's queue already. It goes by the places that it is told, and leaves them out.
        if (hasBegun) super.sampleMetadata(timeUs, flags, size, offset, crypto)
    }
}
