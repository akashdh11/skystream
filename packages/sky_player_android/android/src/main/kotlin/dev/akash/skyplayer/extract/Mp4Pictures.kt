package dev.akash.skyplayer.extract

import androidx.media3.common.C

/**
 * What an MP4's list of tracks ("moov") says of its pictures. It gets the boxes one by one as Media3 reads them, and keeps
 * no more than two tracks of them. A box may break off, or lie about its size: what isn't there says nothing.
 *
 * [needsSamples] is for a film in one piece, whose list knows every sample. That of a film in fragments has none, so there
 * only the name of a format tells that it may be a cover.
 */
internal class Mp4Pictures(private val needsSamples: Boolean) : BoxReader {
    /** A track of pictures: its format's four letters, if there are any, and its size. */
    class Track {
        var name: String? = null
        var width = 0
        var height = 0
        internal var isOn = false
        internal var isPicture = false
        internal var samples = 0L

        /** For how long the samples are shown, in parts of a second, and how many of them it has. 0 where nobody knows. */
        internal var length = 0L
        internal var parts = 0L
    }

    private var isInList = false
    private var track: Track? = null
    private var first: Track? = null

    /**
     * The first track that shows a film. One that is switched off doesn't, nor one without a size. And a cover, or the
     * pictures to a book's chapters, are none that a listener would miss.
     */
    val shown: Track?
        get() = first ?: track?.takeIf(::isShown)

    private fun isShown(track: Track) = track.isPicture && track.isOn && track.width > 0 && track.height > 0 &&
        if (needsSamples) isFilm(track) else track.name !in COVERS

    /** Whether there are as many pictures as a film has. A length that nobody knows says nothing against it. */
    private fun isFilm(track: Track): Boolean {
        val seconds = if (track.parts == 0L) 0.0 else track.length.toDouble() / track.parts
        return track.samples > 1 && seconds * C.MICROS_PER_SECOND <= FILM_STEP_US.toDouble() * track.samples
    }

    override fun begins(header: ByteArray) {
        when (header.letters(4, HEADER)) {
            "moov" -> isInList = true
            "trak" -> {
                first = shown
                track = if (isInList) Track() else null
            }
        }
    }

    override fun read(box: ByteArray, end: Int) {
        val track = track ?: return
        when (box.letters(4, end)) {
            "tkhd" -> {
                // The times in front take four bytes each, or eight.
                val sizeAt = if (box.number(8, 1, end) == 1) 96 else 84
                track.isOn = (box.number(11, 1, end) ?: 0) and 1 == 1
                // In 16.16. The format's own is the better one, but not everybody writes it.
                if (track.width == 0) track.width = box.number(sizeAt, 2, end) ?: 0
                if (track.height == 0) track.height = box.number(sizeAt + 4, 2, end) ?: 0
            }
            "mdhd" -> {
                // As above: two times come first, and they and the length take four bytes each, or eight.
                val isLong = box.number(8, 1, end) == 1
                track.parts = box.long(if (isLong) 28 else 20, 4, end) ?: 0
                val length = box.long(if (isLong) 32 else 24, if (isLong) 8 else 4, end) ?: 0
                track.length = if (length == if (isLong) -1L else 0xFFFFFFFFL) 0 else length
            }
            // QuickTime has a second one of these in a track, for another thing.
            "hdlr" -> if (box.letters(16, end) == "vide") track.isPicture = true
            "stsd" -> {
                track.name = box.letters(20, end)
                box.number(48, 2, end)?.takeIf { it > 0 }?.let { track.width = it }
                box.number(50, 2, end)?.takeIf { it > 0 }?.let { track.height = it }
            }
            "stsz", "stz2" -> track.samples = box.long(16, 4, end) ?: 0
        }
    }

    /** Media3 begins anew. */
    fun forget() {
        isInList = false
        track = null
        first = null
    }

    companion object {
        /** Of a box: its size and its name. */
        const val HEADER = 8

        private val COVERS = setOf("jpeg", "png ", "mjpa", "mjpb", "mp4v")
    }
}
