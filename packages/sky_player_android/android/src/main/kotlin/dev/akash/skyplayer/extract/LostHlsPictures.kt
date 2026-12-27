package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractorInput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import dev.akash.skyplayer.net.namesPicture
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.concurrent.atomic.AtomicInteger

/**
 * A stream that began without a picture has one now. Media3 has counted its tracks and would leave it out: only a new
 * player, from here on, can show it.
 */
internal class LatePicture : IOException("There is a picture only after the start")

/** What a player does about the first picture of an HLS stream. */
internal enum class FirstPicture {
    /** One that isn't there at the start is none, until it comes. */
    AS_IT_COMES,

    /** It is about to come, and may begin just before the place. */
    AWAITED,

    /** It has just stopped, and the sound goes on. What is left of it would have the player wait for more. */
    LEFT_OUT,
}

/**
 * What reads the segments of an HLS stream: [inner], with a word about a picture that Media3 has no reader for, as
 * [SkyTsExtractor] and [SkyMp4Extractor] have it for a file. See [LostPictureOutput].
 *
 * A picture that comes after the tracks were counted is a [LatePicture]. The next player waits for it, as [first] says. That
 * is asked each time the stream is prepared: whoever has seen the first byte of a picture hasn't shown one yet.
 */
internal class LostHlsPictures(
    private val inner: HlsExtractorFactory,
    /** Whether the stream may be live. A channel's picture may be away for a while. */
    private val isLive: () -> Boolean = { false },
    private val first: () -> FirstPicture = { FirstPicture.AS_IT_COMES },
) : ForwardingHlsExtractors(inner) {
    /** What is known of the stream since it was last prepared. Then Media3 counts its tracks anew. */
    private class Known(first: FirstPicture) {
        val waits = first == FirstPicture.AWAITED

        /**
         * How many segments are still to end before what comes of a picture isn't left out any more. The player stands a little
         * before the last picture, and that may be the first one of the next segment.
         */
        private val leftOut = AtomicInteger(if (first == FirstPicture.LEFT_OUT) 2 else 0)
        val leavesOut get() = leftOut.get() > 0

        /** One of them has ended. Behind one without any of the picture the next that comes is a new one. */
        fun leftOut(hadSome: Boolean) {
            if (hadSome) leftOut.decrementAndGet() else leftOut.set(0)
        }

        /** Whether it has a picture. One that can't be read after that is an ad's or another quality's, not the film's. */
        @Volatile
        var hasPicture = false

        /** Whether a segment with sound has ended in which nothing was of the picture that the stream names. */
        @Volatile
        var isWithout = false

        /** Whether anything of a picture has come. One that is named and one that is there are two things. */
        @Volatile
        var hasSome = false

        /** For all that read it. Sounds with segments of their own load beside the picture, two of each. */
        private val segmentsLeft = AtomicInteger(8)

        /** A segment has ended. Whether nobody waits any more after so many, though each may have a reader of its own. */
        fun isEnough() = segmentsLeft.decrementAndGet() <= 0
    }

    /** What still loads for the last time that it was prepared goes on with what was known then. */
    @Volatile
    private var known = Known(first())

    /** To be called each time that the stream is prepared. */
    fun prepared() {
        known = Known(first())
    }

    /** Whether the stream names a picture and has sound, and nothing of that picture has come since it was prepared. */
    val lacksPicture: Boolean get() = known.run { isWithout && !hasSome }

    override fun createExtractor(
        uri: Uri,
        format: Format,
        muxedCaptionFormats: List<Format>?,
        timestampAdjuster: TimestampAdjuster,
        responseHeaders: Map<String, List<String>>,
        sniffingExtractorInput: ExtractorInput,
        playerId: PlayerId,
    ): HlsMediaChunkExtractor {
        val media3 = inner.createExtractor(
            uri,
            format,
            muxedCaptionFormats,
            timestampAdjuster,
            responseHeaders,
            sniffingExtractorInput,
            playerId,
        )
        // Only a transport stream's and an MP4's can go on with the next segment. No other has pictures.
        return if (media3.isReusable) Watched(media3, known, isLive, isPromised = namesPicture(format.codecs)) else media3
    }

    /** Media3 makes these extractors by itself, so this looks over their shoulder until the tracks are known. */
    private class Watched(
        private val media3: HlsMediaChunkExtractor,
        private val known: Known,
        private val isLive: () -> Boolean,
        private val isPromised: Boolean,
    ) : HlsMediaChunkExtractor by media3 {
        private val boxes = Mp4Pictures(needsSamples = false)
        private val packets = ByteArrayOutputStream()
        private var tracks: Arriving? = null

        override fun init(extractorOutput: ExtractorOutput) {
            val tracks = Arriving(extractorOutput, known, isLive, isPromised).also { tracks = it }
            media3.init(LostPictureOutput(tracks) { if (known.hasPicture) null else lost() })
        }

        private fun lost(): Format? {
            val box = boxes.shown ?: return lostStream(packets.toByteArray())?.let { lostPicture(it, MimeTypes.VIDEO_MP2T) }
            return lostPicture(box.name, MimeTypes.VIDEO_MP4, box.width, box.height)
        }

        /** False at the segment's end. */
        override fun read(extractorInput: ExtractorInput): Boolean {
            val isKnown = tracks?.areListed == true
            if (isKnown) packets.reset()
            val goesOn = media3.read(if (isKnown) extractorInput else PacketInput(BoxInput(extractorInput, boxes)))
            if (!goesOn) tracks?.segmentEnds()
            return goesOn
        }

        /** The packets of a transport stream are read in another way than boxes are. */
        private inner class PacketInput(input: ExtractorInput) : ForwardingExtractorInput(input) {
            override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                val count = super.read(buffer, offset, length)
                if (count > 0 && packets.size() < MOST_BYTES) packets.write(buffer, offset, count)
                return count
            }
        }
    }

    /**
     * Hands on a picture that the stream only names when its first byte comes, and until then keeps back that all tracks
     * are known. Media3 would wait for its format as long as it takes, load the whole film meanwhile, and never play:
     * some streams name a picture that never comes. When a segment has ended without it, the rest plays.
     *
     * Not without any where the playlist's codecs have one ([isPromised]): Media3 has told the player of it already, and
     * fails without. In a channel, which may have it again soon, nobody hears of its tracks until then, or until the player
     * has waited long enough ([lacksPicture]). A film fails at once where its segments don't name one either.
     */
    private class Arriving(
        private val output: ExtractorOutput,
        private val known: Known,
        private val isLive: () -> Boolean,
        private val isPromised: Boolean,
    ) : ForwardingExtractorOutput(output) {
        private val pictures = mutableListOf<Picture>()
        private val nowhere = DiscardingTrackOutput()
        private var segmentsLeft = if (known.waits) 2 else 1

        /** Whether anything has come since the last segment. An MP4's list of tracks ends like one, and is none. */
        private var hasSamples = false

        /** Whether some of that was of a picture, and was left out. */
        private var hasLeftOut = false

        /** Whether these are segments that a picture would be in, and not those of subtitles. */
        private var isOfFilm = false
        private var isTold = false
        var areListed = false
            private set

        override fun track(id: Int, type: Int): TrackOutput {
            if (type == C.TRACK_TYPE_VIDEO || type == C.TRACK_TYPE_AUDIO) isOfFilm = true
            return if (type == C.TRACK_TYPE_VIDEO) Picture(id).also { pictures += it } else Other(super.track(id, type))
        }

        override fun endTracks() {
            areListed = true
            if (known.leavesOut) tell() else if (pictures.isNotEmpty() || !known.waits) tellOnceAllAreThere()
        }

        fun segmentEnds() {
            if (!hasSamples) return
            hasSamples = false
            if (isOfFilm) known.leftOut(hasLeftOut)
            hasLeftOut = false
            if (isPromised || pictures.isNotEmpty()) known.isWithout = true
            if (!areListed) return
            segmentsLeft--
            val isEnough = known.isEnough() || segmentsLeft <= 0
            if (isEnough && !isAwaited) tell()
        }

        private val isAwaited get() = isPromised && pictures.none { it.isThere } && (pictures.isNotEmpty() || isLive())

        private fun tellOnceAllAreThere() {
            if (areListed && !isAwaited && pictures.all { it.isThere }) tell()
        }

        private fun tell() {
            if (isTold) return
            isTold = true
            super.endTracks()
        }

        private inner class Other(track: TrackOutput) : ForwardingTrackOutput(track) {
            override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, crypto: TrackOutput.CryptoData?) {
                hasSamples = true
                super.sampleMetadata(timeUs, flags, size, offset, crypto)
            }
        }

        private inner class Picture(private val id: Int) : TrackOutput {
            private var track: TrackOutput? = null
            val isThere get() = track != null

            private fun place(): TrackOutput {
                track?.let { return it }
                if (known.leavesOut) return nowhere
                return output.track(id, C.TRACK_TYPE_VIDEO).also {
                    if (it !is DiscardingTrackOutput) known.hasPicture = true
                    track = it
                    tellOnceAllAreThere()
                }
            }

            /** The same for what has really come of it. */
            private fun arrived(): TrackOutput = place().also {
                known.hasSome = true
                if (it === nowhere) hasLeftOut = true
                else if (it is DiscardingTrackOutput && !known.hasPicture) throw LatePicture()
            }

            /** An MP4 names one at each break in the times, whether any of the picture follows or not. */
            override fun format(format: Format) {
                val isUnreadable = format.sampleMimeType == MimeTypes.VIDEO_UNKNOWN // More than this never comes of it.
                (if (isUnreadable) arrived() else place()).format(format)
            }

            override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean, sampleDataPart: Int) =
                arrived().sampleData(input, length, allowEndOfInput, sampleDataPart)

            override fun sampleData(data: ParsableByteArray, length: Int, sampleDataPart: Int) =
                arrived().sampleData(data, length, sampleDataPart)

            override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) {
                hasSamples = true
                arrived().sampleMetadata(timeUs, flags, size, offset, cryptoData)
            }
        }
    }

    private companion object {
        /** A segment has to begin with the list of its streams. Whoever sends this much without one is let be. */
        const val MOST_BYTES = 1 shl 20

        /** What the first picture is coded in that the list of streams in these [packets] names and Media3 can't read. */
        fun lostStream(packets: ByteArray): String? {
            if (packets.isEmpty()) return null
            // What it says of captions is read for nobody here, and may be broken.
            val media3 = DefaultTsPayloadReaderFactory(DefaultTsPayloadReaderFactory.FLAG_OVERRIDE_CAPTION_DESCRIPTORS)
            val streams = TsStreams(media3, readsMpeg1 = false)
            readPackets(packets, streams) { areListed -> areListed }
            return streams.lost
        }
    }
}
