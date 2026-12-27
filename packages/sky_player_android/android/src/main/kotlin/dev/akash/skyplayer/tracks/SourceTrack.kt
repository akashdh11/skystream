package dev.akash.skyplayer.tracks

import dev.akash.skyplayer.pigeon.TrackFlagMessage
import dev.akash.skyplayer.pigeon.TrackMessage

/** A track that the viewer can choose: one of the source's own, or a subtitle file beside it. */
internal data class SourceTrack(
    /**
     * As Dart is told of it, but for whether it plays. The label is empty where neither the source
     * nor the language gives one; [toldApart] then counts.
     */
    val told: TrackMessage,
    /** The place of its group in the source, and its own in that group. A file has neither. */
    val group: Int = NONE,
    val index: Int = NONE,
    /**
     * Whether a decoder says that it takes it. Where one only takes the kind and not the size, it
     * may still work: cheap devices declare less than they can do.
     */
    val isSure: Boolean = true,
    /** Whether it tells the blind what there is to see. */
    val isDescription: Boolean = false,
) {
    val id get() = told.id
    val language get() = told.language
    val isFile get() = group == NONE

    fun has(flag: TrackFlagMessage) = flag in told.flags

    companion object {
        const val NONE = -1
    }
}
