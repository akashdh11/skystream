package dev.akash.skyplayer.extract

/** Of a film this is the longest time from a picture to the next. A cover has none behind it, and a chapter lasts longer. */
internal const val FILM_STEP_US = 2_000_000L

/**
 * Tells a film in Motion JPEG from music with a cover, where a file has both in the same way: as a track of pictures that
 * nobody here can decode. The music plays without it. The film would too, as sound alone, and has to say so instead.
 *
 * It goes by the times of the pictures as they are read. After a jump they may begin anywhere, and the same ones come again.
 */
internal class Covers {
    private class Track {
        var lastUs: Long? = null
        var inARow = 0
    }

    private val tracks = HashMap<Int, Track>()

    /** The track with this number may be a cover. */
    fun expect(number: Int) {
        tracks.getOrPut(number, ::Track)
    }

    fun expects(number: Int): Boolean = number in tracks

    /** A track has a picture at [timeUs]. Whether it is clear by now that they are a film's. */
    fun isFilm(number: Int, timeUs: Long): Boolean {
        val track = tracks[number] ?: return false
        if (track.inARow >= CLEAR) return true
        val stepUs = track.lastUs?.let { timeUs - it }
        track.lastUs = timeUs
        // The same one again changes nothing: a connection that breaks has it read twice.
        if (stepUs != 0L) track.inARow = if (stepUs != null && stepUs in 1..FILM_STEP_US) track.inARow + 1 else 0
        return track.inARow >= CLEAR
    }

    private companion object {
        /** So many pictures close behind another one no cover has, front and back in one track neither. */
        const val CLEAR = 3
    }
}

/** Whether pictures of this kind may be a cover: [codecs] is Matroska's name for them, or the one that Windows has. */
internal fun mayBeCover(codecs: String?): Boolean = codecs in COVERS

/** What FFmpeg makes of a JPEG and a PNG that it copies from an MP3. */
private val COVERS = setOf("V_MJPEG", "MJPG", "MPNG")
