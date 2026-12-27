package dev.akash.skyplayer.tracks

import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage
import dev.akash.skyplayer.pigeon.TrackFlagMessage.COMMENTARY
import dev.akash.skyplayer.pigeon.TrackFlagMessage.FORCED
import dev.akash.skyplayer.pigeon.TrackFlagMessage.IS_DEFAULT
import dev.akash.skyplayer.pigeon.TrackPreferencesMessage

/**
 * The sound that an open starts with: the first wished language that is there, else the one that
 * the stream marks as its default, else its first.
 *
 * "A commentary track is passed over where there is another", in whatever language that is: who
 * wishes English for a Japanese film doesn't mean two people talking over it. Today's app has the
 * same rule. A sound for the blind is passed over in any case.
 */
internal fun pickSound(sounds: List<SourceTrack>, wishes: TrackPreferencesMessage): SourceTrack? {
    val film = film(sounds, wishes)
    for (wish in wishes.audioLanguages.mapNotNull(::languageTagOf)) {
        film.filter { distance(wish, it.language) != null }
            // Of equals `minWithOrNull` takes the first, and the file's order is the last word.
            .minWithOrNull(compareBy({ distance(wish, it.language) }, { !it.isSure }, { !it.has(IS_DEFAULT) }))
            ?.let { return it }
    }
    val first = film.firstOrNull { it.has(IS_DEFAULT) } ?: film.firstOrNull() ?: return null
    if (first.isSure) return first
    return film.firstOrNull { it.isSure && it.language == first.language } ?: first
}

/**
 * The subtitle that goes with [sound], in the words of the port's `SubtitleSelection`. [texts] are
 * the stream's own and after them the files beside it.
 */
internal fun pickSubtitle(
    texts: List<SourceTrack>,
    sound: SourceTrack?,
    wishes: TrackPreferencesMessage,
): SourceTrack? = when (wishes.subtitles) {
    SubtitleSelectionMessage.OFF -> null
    SubtitleSelectionMessage.FORCED_ONLY -> if (sound == null) null else forcedFor(sound, texts)
    SubtitleSelectionMessage.AUTO -> {
        val film = film(texts, wishes)
        // The foreign parts alone are no help to somebody who doesn't follow the rest either.
        val (forced, full) = film.partition { it.has(FORCED) }
        val languages = wishes.subtitleLanguages.mapNotNull(::languageTagOf)
        inFirst(languages, full) ?: inFirst(languages, forced) ?: film.firstOrNull { it.has(IS_DEFAULT) }
    }
}

/** The nearest of [tracks] in the first of [languages] that there are any in. */
private fun inFirst(languages: List<String>, tracks: List<SourceTrack>) =
    languages.firstNotNullOfOrNull { wish -> nearest(wish, tracks) }

private fun nearest(language: String, tracks: List<SourceTrack>) =
    tracks.filter { distance(language, it.language) != null }.minByOrNull { distance(language, it.language)!! }

private fun forcedFor(sound: SourceTrack, texts: List<SourceTrack>): SourceTrack? {
    val forced = texts.filter { it.has(FORCED) }
    // A file with one sound often names no language at all, neither here nor there.
    val language = sound.language ?: return forced.firstOrNull { it.language == null }
    return nearest(language, forced)
}

private fun film(tracks: List<SourceTrack>, wishes: TrackPreferencesMessage) = tracks
    .filterNot { it.isDescription || (wishes.avoidCommentary && it.has(COMMENTARY)) }
    .ifEmpty { tracks }
