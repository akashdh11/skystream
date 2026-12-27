package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.TrackOutput

/**
 * Hands on the tracks of a file, and puts one with it where Media3 has thrown a picture away. Else the film would play as
 * sound without a word. Nobody can decode that track, so the film fails with the name of its format, and the app goes to
 * the next source.
 *
 * [lost] is asked once the tracks are known. A film that has a picture after all plays as ever, whatever else is in it.
 * [covers] are given where the tracks leave open whether images are a cover or a film. Their times tell it later.
 */
internal class LostPictureOutput(
    output: ExtractorOutput,
    private val covers: Covers? = null,
    private val lost: () -> Format?,
) : ForwardingExtractorOutput(output) {
    private val pictures = mutableSetOf<Int>()

    override fun track(id: Int, type: Int): TrackOutput {
        val track = super.track(id, type)
        if (type != C.TRACK_TYPE_VIDEO) return track
        pictures += id
        return object : ForwardingTrackOutput(track) {
            override fun format(format: Format) {
                // Media3 calls Motion JPEG in an MP4 an image, and then nobody shows it, and nobody says so.
                if (MimeTypes.isImage(format.sampleMimeType)) {
                    pictures -= id
                    covers?.expect(id)
                }
                super.format(format)
            }

            override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) {
                if (pictures.isEmpty() && covers?.isFilm(id, timeUs) == true) {
                    throw ParserException.createForUnsupportedContainerFeature("Nothing here can decode the pictures of this film")
                }
                super.sampleMetadata(timeUs, flags, size, offset, cryptoData)
            }
        }
    }

    override fun endTracks() {
        if (pictures.isEmpty()) lost()?.let { track(LOST, C.TRACK_TYPE_VIDEO).format(it) }
        super.endTracks()
    }

    private companion object {
        /** Media3 counts a file's tracks from 0, or gives them the numbers of a TS, which end before this one. */
        const val LOST = 1 shl 24
    }
}

/**
 * Of a picture that nobody knows, under the [name] that the file has for it. It stands there twice: in HLS Media3 puts what
 * the playlist says in the place of the codecs, and that may be nothing.
 */
internal fun lostPicture(name: String?, container: String, width: Int = Format.NO_VALUE, height: Int = Format.NO_VALUE): Format =
    Format.Builder()
        .setContainerMimeType(container)
        .setSampleMimeType(MimeTypes.VIDEO_UNKNOWN)
        .setCodecs(name)
        .setCustomData(name)
        .setWidth(width)
        .setHeight(height)
        .build()
