package dev.akash.skyplayer.buffer

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekPoint
import androidx.media3.extractor.TrackOutput
import java.util.concurrent.CopyOnWriteArrayList

/**
 * A [Film] as a file with an index, for Media3's own `ProgressiveMediaSource`: with its loader, on
 * a thread of its own, and with real requests. [onRead] comes on that thread, before each read.
 */
internal class FilmFile(private val film: Film, private val onRead: () -> Unit) {
    /** Where in the file each connection began. */
    val requests = CopyOnWriteArrayList<Long>()

    private val address = Uri.parse("https://example.com/film")
    private val length = film.bytesBefore(film.pictures)

    fun source(): MediaSource =
        ProgressiveMediaSource.Factory(
            DataSource.Factory { Connection() },
            ExtractorsFactory { arrayOf<Extractor>(Reader()) },
        ).createMediaSource(MediaItem.fromUri(address))

    private inner class Connection : BaseDataSource(true) {
        private var left = 0L

        override fun open(dataSpec: DataSpec): Long {
            requests += dataSpec.position
            left = length - dataSpec.position
            return left
        }

        /** The bytes themselves don't matter. */
        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            onRead()
            if (left == 0L) return C.RESULT_END_OF_INPUT
            return minOf(left, length.toLong()).toInt().also { left -= it }
        }

        override fun getUri() = address

        override fun close() = Unit
    }

    private inner class Reader : Extractor, SeekMap {
        private lateinit var picture: TrackOutput
        private lateinit var sound: TrackOutput
        private var next = 0

        override fun sniff(input: ExtractorInput) = true

        override fun init(output: ExtractorOutput) {
            picture = output.track(0, C.TRACK_TYPE_VIDEO).apply { format(FilmPeriod.PICTURE) }
            sound = output.track(1, C.TRACK_TYPE_AUDIO).apply { format(FilmPeriod.SOUND) }
            output.endTracks()
            output.seekMap(this)
        }

        override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int {
            if (next == film.pictures) return Extractor.RESULT_END_OF_INPUT
            val flags = if (film.isKeyframe(next)) C.BUFFER_FLAG_KEY_FRAME else 0
            picture.add(input, film.size(next), flags)
            sound.add(input, Film.SOUND, C.BUFFER_FLAG_KEY_FRAME)
            next++
            return Extractor.RESULT_CONTINUE
        }

        private fun TrackOutput.add(input: ExtractorInput, size: Int, flags: Int) {
            var left = size
            while (left > 0) left -= sampleData(input, left, false)
            sampleMetadata(next * Film.PICTURE_US, flags, size, 0, null)
        }

        override fun seek(position: Long, timeUs: Long) {
            next = film.pictureAt(position)
        }

        override fun release() = Unit

        override fun isSeekable() = true

        override fun getDurationUs() = film.durationUs

        override fun getSeekPoints(timeUs: Long): SeekMap.SeekPoints {
            val picture = film.keyframeBefore((timeUs / Film.PICTURE_US).toInt())
            return SeekMap.SeekPoints(
                SeekPoint(picture * Film.PICTURE_US, film.bytesBefore(picture)),
            )
        }
    }
}
