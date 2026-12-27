package dev.akash.skyplayer.extract

import androidx.media3.common.MimeTypes
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractor
import androidx.media3.extractor.ForwardingExtractorInput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.mp4.Mp4Extractor

/**
 * [media3], one of Media3's two MP4 extractors, with a word about a picture that it doesn't know: see [LostPictureOutput].
 *
 * It looks over its shoulder. Media3 reads the header of each box by itself (`readAtomHeader`), and then what is in a box
 * in one piece behind a copy of that header (`readAtomPayload`). That ends with the list of tracks, before the first sample.
 */
internal class SkyMp4Extractor(media3: Extractor) : ForwardingExtractor(media3) {
    /** The list of a film in one piece knows how many pictures there are, and tells a cover by that. */
    private val isInFragments = media3 !is Mp4Extractor
    private val pictures = Mp4Pictures(needsSamples = !isInFragments)
    private var isKnown = false

    override fun init(output: ExtractorOutput) = super.init(
        LostPictureOutput(output, covers = if (isInFragments) Covers() else null) {
            isKnown = true
            pictures.shown?.let { lostPicture(it.name, MimeTypes.VIDEO_MP4, it.width, it.height) }
        },
    )

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int =
        super.read(if (isKnown) input else BoxInput(input, pictures), seekPosition)

    override fun seek(position: Long, timeUs: Long) {
        if (!isKnown) pictures.forget()
        super.seek(position, timeUs)
    }
}

/** Has the [reader] see each box that Media3 reads, header and all. */
internal class BoxInput(input: ExtractorInput, private val reader: BoxReader) : ForwardingExtractorInput(input) {
    override fun readFully(target: ByteArray, offset: Int, length: Int, allowEndOfInput: Boolean): Boolean {
        val isThere = super.readFully(target, offset, length, allowEndOfInput)
        if (isThere && offset == 0 && length == Mp4Pictures.HEADER) reader.begins(target)
        return isThere
    }

    override fun readFully(target: ByteArray, offset: Int, length: Int) {
        super.readFully(target, offset, length)
        if (offset == Mp4Pictures.HEADER) reader.read(target, offset + length)
    }
}
