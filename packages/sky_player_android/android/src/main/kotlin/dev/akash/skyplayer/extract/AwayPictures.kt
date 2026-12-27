package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.exoplayer.source.ProgressiveMediaExtractor
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.TrackOutput

/**
 * Has a channel in one endless file play on without its picture where that is away as somebody opens it: its tables name one,
 * and nothing of it comes. Media3 would wait for it without an end, and the sound with it.
 *
 * So the picture is handed on with its first byte, and until then nobody hears that all tracks are known, for [WAITS_US] of
 * the sound at most. When it comes after that it is a [LatePicture], as in HLS ([LostHlsPictures]): the next player shows it.
 * Beside another picture it is thrown away: the channel has one, and would begin again for this one, time after time.
 * One that is there, but that nothing here can decode, is none of that, and ends the channel as ever.
 *
 * Not in a film, where [isLive] says no or a length is known. That would begin at its start again for its picture.
 */
internal class AwayPictures(
    private val inner: ProgressiveMediaExtractor,
    private val isLive: () -> Boolean,
) : ProgressiveMediaExtractor by inner {
    override fun init(
        dataReader: DataReader,
        uri: Uri,
        responseHeaders: Map<String, List<String>>,
        position: Long,
        length: Long,
        output: ExtractorOutput,
    ) {
        val mayBeAway = length == C.LENGTH_UNSET.toLong() && isLive()
        inner.init(dataReader, uri, responseHeaders, position, length, if (mayBeAway) Waiting(output) else output)
    }

    /** Kotlin passes on only what an interface leaves open, and this has a body there. */
    override fun getUnderlyingImplementationName(): String? = inner.underlyingImplementationName

    private class Waiting(private val output: ExtractorOutput) : ForwardingExtractorOutput(output) {
        private val pictures = mutableListOf<Picture>()
        private var areListed = false
        private var isTold = false

        /** When the first sound is heard that has come. */
        private var soundUs = C.TIME_UNSET

        override fun track(id: Int, type: Int): TrackOutput = when (type) {
            C.TRACK_TYPE_VIDEO -> Picture(id).also { if (!isTold) pictures += it }
            C.TRACK_TYPE_AUDIO -> Sound(super.track(id, type))
            else -> super.track(id, type)
        }

        override fun endTracks() {
            areListed = true
            tellOnceAllAreThere()
        }

        private fun tellOnceAllAreThere() {
            if (areListed && pictures.all { it.isThere }) tell()
        }

        private fun tell() {
            if (isTold) return
            isTold = true
            super.endTracks()
        }

        private inner class Sound(track: TrackOutput) : ForwardingTrackOutput(track) {
            override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, crypto: TrackOutput.CryptoData?) {
                super.sampleMetadata(timeUs, flags, size, offset, crypto)
                if (isTold || !areListed) return
                if (soundUs == C.TIME_UNSET) soundUs = timeUs
                if (timeUs - soundUs >= WAITS_US) tell()
            }
        }

        private inner class Picture(private val id: Int) : TrackOutput {
            private var track: TrackOutput? = null
            val isThere get() = track != null

            /** Some files say what the picture will be like before they have any of it. */
            private var format: Format? = null

            /** The track, from the first byte of it on. */
            private fun arrived(): TrackOutput = track ?: run {
                if (isTold) {
                    if (pictures.none { it.isThere }) throw LatePicture()
                    return DiscardingTrackOutput().also { track = it }
                }
                output.track(id, C.TRACK_TYPE_VIDEO).also {
                    track = it
                    format?.let(it::format)
                    tellOnceAllAreThere()
                }
            }

            override fun format(format: Format) {
                this.format = format
                // More than this never comes of one that Media3 has no reader for.
                if (track != null) track?.format(format) else if (format.sampleMimeType == MimeTypes.VIDEO_UNKNOWN) arrived()
            }

            override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean, sampleDataPart: Int) =
                arrived().sampleData(input, length, allowEndOfInput, sampleDataPart)

            override fun sampleData(data: ParsableByteArray, length: Int, sampleDataPart: Int) =
                arrived().sampleData(data, length, sampleDataPart)

            override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) =
                arrived().sampleMetadata(timeUs, flags, size, offset, cryptoData)
        }
    }

    private companion object {
        /** As long as a picture is waited for that stops in the middle of a channel. */
        const val WAITS_US = 5_000_000L
    }
}
