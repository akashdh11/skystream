package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.exoplayer.source.ProgressiveMediaExtractor
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput
import dev.akash.skyplayer.extract.ReadIndex
import dev.akash.skyplayer.net.isWebAddress

/**
 * Notes in [facts] what [extractor] finds out about a file, on the loading thread and while it reads: the
 * player hears of it later, on another thread, and only of a part.
 */
internal class WatchedExtractor(
    private val extractor: ProgressiveMediaExtractor,
    private val facts: SourceFacts,
    /** Whether Media3 isn't to know how long the file says it is: it would start no farther on than that. */
    private val hidesLength: Boolean = false,
    /** Hears how long the file says that it is, as soon as that is read. */
    private val tellsLength: (ms: Long) -> Unit = {},
) : ProgressiveMediaExtractor by extractor {
    override fun init(
        dataReader: DataReader,
        uri: Uri,
        responseHeaders: Map<String, List<String>>,
        position: Long,
        length: Long,
        output: ExtractorOutput,
    ) {
        if (length != C.LENGTH_UNSET.toLong()) facts.sizeBytes = length
        // Of a host its own answers say it: see [SourceEnd.answered].
        if (!isWebAddress(uri.toString())) facts.beginsAnywhere = true
        extractor.init(dataReader, uri, responseHeaders, position, length, WatchedOutput(output))
    }

    override fun seek(position: Long, seekTimeUs: Long) {
        facts.reachedMs = seekTimeUs / 1_000
        extractor.seek(position, seekTimeUs)
    }

    /** Kotlin passes on only what an interface leaves open, and this has a body there. */
    override fun getUnderlyingImplementationName(): String? = extractor.underlyingImplementationName

    private inner class WatchedOutput(private val output: ExtractorOutput) : ExtractorOutput {
        override fun track(id: Int, type: Int): TrackOutput {
            val track = output.track(id, type)
            return if (type == C.TRACK_TYPE_VIDEO || type == C.TRACK_TYPE_AUDIO) WatchedTrack(track) else track
        }

        override fun endTracks() {
            facts.hasTracks = true
            output.endTracks()
        }

        override fun seekMap(seekMap: SeekMap) {
            facts.durationMs = seekMap.durationUs.takeIf { it != C.TIME_UNSET }?.div(1_000)
            facts.durationMs?.let(tellsLength)
            facts.lacksIndex = seekMap is ReadIndex
            // Without a word on the bytes either it would take the file for a channel.
            output.seekMap(if (hidesLength && facts.knowsLength) Endless(seekMap) else seekMap)
        }
    }

    private class Endless(private val map: SeekMap) : SeekMap by map {
        override fun getDurationUs() = C.TIME_UNSET
    }

    private inner class WatchedTrack(private val track: TrackOutput) : TrackOutput by track {
        /** See above. The other two with a body lead to those that Kotlin passes on. */
        override fun durationUs(durationUs: Long) = track.durationUs(durationUs)

        override fun sampleMetadata(
            timeUs: Long,
            flags: Int,
            size: Int,
            offset: Int,
            cryptoData: TrackOutput.CryptoData?,
        ) {
            facts.read(timeUs / 1_000)
            track.sampleMetadata(timeUs, flags, size, offset, cryptoData)
        }
    }
}
