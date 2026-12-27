package dev.akash.skyplayer.tracks

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.TrackGroupArray
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.TrackMessage
import dev.akash.skyplayer.pigeon.TrackPreferencesMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage.AUDIO
import dev.akash.skyplayer.pigeon.TrackTypeMessage.TEXT
import dev.akash.skyplayer.pigeon.TrackTypeMessage.VIDEO

/**
 * The tracks of one open: what there is to choose from, what the viewer has picked, and what Dart
 * was told last. It outlives every player that is built for the open, and so do the ids and the
 * picks. The next open gets a new one.
 *
 * It is the main thread's, except for [choose], which a player's selector asks on its own thread.
 */
internal class OpenTracks(
    private val wishes: TrackPreferencesMessage,
    private val files: List<SubtitleMessage> = emptyList(),
    private val film: String? = null,
    seenCaptions: () -> Set<Int> = { emptySet() },
) {
    /** What is to play. Several sounds are one sound in several qualities. */
    class Choice(val pictures: List<SourceTrack>, val sounds: List<SourceTrack>, val subtitle: SourceTrack?)

    /** What [choose] needs to know of what the main thread does, always in one piece. */
    private data class State(
        /** The files that came after the open. */
        val added: List<SourceTrack> = emptyList(),
        /** The id that the viewer has picked for a type, or [OFF]. Without one it is automatic. */
        val picks: Map<TrackTypeMessage, String> = emptyMap(),
        /** The files that couldn't be had. */
        val lost: Set<String> = emptySet(),
    )

    private val table = TrackTable(film, seenCaptions)

    /** An extension may give a hundred. They are first needed on the playback thread, and read there. */
    private val opened by lazy { files.mapIndexed { number, file -> fileTrack(file, number, film) } }

    @Volatile
    private var state = State()

    /** What was picked for a type before its last pick. Without one it was automatic. */
    private var before: Map<TrackTypeMessage, String> = emptyMap()

    /** How many wishes about subtitles there were: picks, and files to add. And the last one that was followed. */
    private var textWishes = 0
    private var followed = 0

    private var told: List<TrackMessage> = emptyList()

    /** Makes the player of the moment choose again. The newest selector puts itself here. */
    var chooseAgain: () -> Unit = {}

    /**
     * The subtitle file that is to be shown now, or null. It changes only with [news], so whoever
     * shows files looks here after each time.
     */
    var file: String? = null
        private set

    /** What to play of [groups], the source's own; [support] as for [TrackTable.tracksOf]. */
    fun choose(groups: TrackGroupArray, support: (group: Int, index: Int) -> Int): Choice =
        chosenAmong(table.tracksOf(groups, support))

    private fun chosenAmong(tracks: List<SourceTrack>): Choice {
        val now = state
        val (pictures, others) = tracks.partition { it.told.type == VIDEO }
        val (sounds, own) = others.partition { it.told.type == AUDIO }
        val texts = own + opened + now.added

        // Null: the choice is automatic. That is so too while what was picked isn't there.
        fun picked(type: TrackTypeMessage, among: List<SourceTrack>): List<SourceTrack>? = when (val id = now.picks[type]) {
            null -> null
            OFF -> emptyList()
            else -> among.filter { it.id == id }.ifEmpty { null }
        }
        val chosenSounds = picked(AUDIO, sounds)
            // Of one sound in several qualities Media3 may take any, and change between them.
            ?: pickSound(sounds, wishes)?.let { best -> sounds.filter { it.group == best.group } }.orEmpty()
        val subtitle = (picked(TEXT, texts) ?: listOfNotNull(
            pickSubtitle(texts.filter { it.id !in now.lost }, chosenSounds.firstOrNull(), wishes),
        )).firstOrNull()
        return Choice(picked(VIDEO, pictures) ?: underLimit(pictures, wishes.maxVideoHeight), chosenSounds, subtitle)
    }

    /**
     * The port's `selectTrack`: [AUTO], [OFF] or an id. False where there is no such track any
     * more, and then nothing happens.
     */
    fun pick(type: TrackTypeMessage, id: String): Boolean {
        if (id != AUTO && id != OFF && told.none { it.type == type && it.id == id }) return false
        if (type == TEXT) followed = ++textWishes
        setPick(type, id.takeIf { it != AUTO })
        return true
    }

    private fun setPick(type: TrackTypeMessage, id: String?) {
        val now = state
        if (now.picks[type] != id) before = before.having(type, now.picks[type])
        // Whoever picks a file again that couldn't be had wants it tried again.
        change(now.copy(picks = now.picks.having(type, id), lost = if (id == null) now.lost else now.lost - id))
    }

    /** The viewer wants to have a file, which may take long to come. The number of this wish, for [add]. */
    fun willAdd(): Int = ++textWishes

    /**
     * Adds a file that can be shown, and picks it, unless a later wish than [wish] was followed meanwhile: a slow
     * server doesn't take away what the viewer has picked since. Its id.
     */
    fun add(file: SubtitleMessage, wish: Int): String {
        val track = fileTrack(file, files.size + state.added.size, film)
        state = state.copy(added = state.added + track)
        if (wish > followed) {
            followed = wish
            setPick(TEXT, track.id)
        } else {
            chooseAgain()
        }
        return track.id
    }

    /** The file [id] can't be had. Where it was picked, the pick from before counts again. */
    fun lost(id: String) {
        if (before[TEXT] == id) before = before - TEXT
        state = state.copy(lost = state.lost + id)
        if (state.picks[TEXT] != id || !goBack(TEXT)) chooseAgain()
    }

    /**
     * What the viewer has picked for [type] can't be played: the pick from before counts again. False where
     * nothing is picked.
     */
    fun goBack(type: TrackTypeMessage): Boolean {
        val now = state
        if (now.picks[type].let { it == null || it == OFF }) return false
        val earlier = before[type]
        before = before - type
        change(now.copy(picks = now.picks.having(type, earlier)))
        return true
    }

    private fun change(next: State) {
        state = next
        chooseAgain()
    }

    /**
     * What Dart is to be told now, or null where it knows that already. To be asked whenever the
     * tracks or the format of what plays may have changed, and after [pick], [add] and [lost].
     */
    fun news(player: ExoPlayer): List<TrackMessage>? {
        @Suppress("DEPRECATION") // Nothing else has the groups in the order of the source.
        val groups = player.currentTrackGroups
        // Nothing is known yet. Between two players of one open, what was told still holds.
        if (groups.isEmpty) return null
        val playing = List(groups.length) { place ->
            player.currentTracks.groups.firstOrNull { it.mediaTrackGroup === groups[place] }
        }
        val tracks = table.tracksOf(groups) { group, index ->
            playing[group]?.getTrackSupport(index) ?: C.FORMAT_UNSUPPORTED_TYPE
        }
        val file = chosenAmong(tracks).subtitle?.takeIf { it.isFile }?.id
        val selected = tracks.filter { playing[it.group]?.isTrackSelected(it.index) == true }
        fun ofTheMoment(type: TrackTypeMessage, format: Format?): String? {
            val several = selected.filter { it.told.type == type }
            if (several.size < 2) return several.firstOrNull()?.id
            // All rungs of a ladder are selected; what plays is the one whose format the decoder has.
            // Before it has any, after a rebuild, the one from before still counts.
            return several.firstOrNull { format != null && groups[it.group].getFormat(it.index).isPlayedAs(format) }?.id
                ?: several.firstOrNull { track -> told.any { it.selected && it.id == track.id } }?.id
        }
        val plays = setOf(
            ofTheMoment(VIDEO, player.videoFormat),
            ofTheMoment(AUDIO, player.audioFormat),
            file ?: ofTheMoment(TEXT, null),
        )
        val list = toldApart((tracks + opened + state.added).map { it.told.copy(selected = it.id in plays) })
        this.file = file
        if (list == told) return null
        told = list
        return list
    }

    /** Whether [player] plays without a sound though there is one for it, and the viewer hasn't switched it off. */
    fun isWithoutItsSound(player: ExoPlayer): Boolean = state.picks[AUDIO] != OFF && player.currentTracks.run {
        // What a decoder isn't sure of plays, too, where there is nothing else.
        isTypeSupported(C.TRACK_TYPE_AUDIO, /* allowExceedsCapabilities = */ true) &&
            !isTypeSelected(C.TRACK_TYPE_AUDIO)
    }

    companion object {
        /** The port's words for "let the engine choose" and "none". */
        const val AUTO = "auto"
        const val OFF = "off"
    }
}

private fun <K, V> Map<K, V>.having(key: K, value: V?) = if (value == null) this - key else this + (key to value)

/** Whether a decoder that has [playing] plays this one of the source's formats. */
internal fun Format.isPlayedAs(playing: Format): Boolean {
    val own = id
    val other = playing.id
    // A merged source puts its number in front of the ids, but what plays keeps the old one.
    if (own != null && other != null) return own == other || own.endsWith(":$other")
    return bitrate == playing.bitrate && height == playing.height
}
