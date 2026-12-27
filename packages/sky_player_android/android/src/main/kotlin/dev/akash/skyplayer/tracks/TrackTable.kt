package dev.akash.skyplayer.tracks

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.source.TrackGroupArray
import dev.akash.skyplayer.decode.oldSoundFor
import dev.akash.skyplayer.extract.hiddenChannel
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.TrackFlagMessage
import dev.akash.skyplayer.pigeon.TrackMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import kotlin.math.roundToInt

/**
 * From the tracks that Media3 knows to those that Dart is told of, for one open.
 *
 * An id is `<v|a|t>:<group>:<index>`, by the group's place in the source. Not by its place in
 * Media3's `Tracks`: those are sorted by what plays them (`TrackSelectionUtil.buildTracks`), so a
 * rebuild with other renderers moves them. And not by `Format.id`, which merged sources rewrite.
 *
 * A source can move its tracks too, in the next period of a DASH manifest or when a live channel is
 * prepared again. So the table remembers what the track of each id looked like: one that looks the
 * same is the same, or else one that nearly does. No id is ever given to another track.
 */
internal class TrackTable(private val film: String?, private val seenCaptions: () -> Set<Int> = { emptySet() }) {
    private data class Question(val groups: TrackGroupArray, val support: List<Int>, val seen: Set<Int>)

    private val answers = object : LinkedHashMap<Question, List<SourceTrack>>(16, 0.75f, /* accessOrder = */ true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Question, List<SourceTrack>>) = size > ANSWERS
    }

    /** By the id of a track, what it has looked like so far. */
    private val looks = LinkedHashMap<String, MutableSet<Look>>()

    /**
     * What there is to choose from in [groups], which are the source's own, in its order. [support]
     * tells what the player can do with one, in Media3's `C.FormatSupport`.
     *
     * The main thread asks this whenever something may have changed, and the playback thread before
     * it chooses. What was asked before is answered at once.
     */
    @Synchronized
    fun tracksOf(groups: TrackGroupArray, support: (group: Int, index: Int) -> Int): List<SourceTrack> {
        val places = (0 until groups.length).flatMap { group -> List(groups[group].length) { group to it } }
        val question = Question(groups, places.map { (group, index) -> support(group, index) }, seenCaptions())
        return answers.getOrPut(question) {
            val found = places.mapIndexedNotNull { n, (group, index) ->
                val type = TYPES[groups[group].type] ?: return@mapIndexedNotNull null
                Found(type, group, index, groups[group].getFormat(index), question.support[n])
            }
            // Before anything is left out, so that an id doesn't hang on what a player can do.
            val ids = idsOf(found, groups.length)
            choicesAmong(found, question.seen).groupBy { it.type }.values.flatMap { listOfType(it, ids) }
                .sortedWith(compareBy({ it.group }, { it.index }))
        }
    }

    private class Found(val type: TrackTypeMessage, val group: Int, val index: Int, val format: Format, val support: Int) {
        val look = Look(
            near = listOf(
                type,
                format.language,
                format.label,
                format.roleFlags,
                format.selectionFlags and C.SELECTION_FLAG_FORCED,
                format.height,
            ),
            rest = listOf(
                format.sampleMimeType,
                format.codecs,
                format.selectionFlags,
                format.bitrate,
                format.width,
                format.frameRate,
                format.channelCount,
                format.sampleRate,
            ),
        )

        fun hasRole(roles: Int) = format.roleFlags and roles != 0
    }

    /** What tells a track from others. [near] stays when a stream is prepared again. */
    private data class Look(val near: List<Any?>, val rest: List<Any?>)

    private fun idsOf(found: List<Found>, groups: Int): Map<Found, String> {
        val ids = HashMap<Found, String>()
        val free = LinkedHashSet(looks.keys)
        fun seat(isSame: (Look, Look) -> Boolean) {
            for (track in found) {
                if (track in ids) continue
                // In order, so that several that look alike stay in theirs.
                val id = free.firstOrNull { id -> looks.getValue(id).any { isSame(it, track.look) } } ?: continue
                ids[track] = id
                free -= id
            }
        }
        seat { before, now -> before == now }
        seat { before, now -> before.near == now.near }
        for (track in found) {
            val id = ids.getOrPut(track) {
                val letter = track.type.name.first().lowercase()
                (sequenceOf(track.group) + generateSequence(groups) { it + 1 })
                    .map { "$letter:$it:${track.index}" }
                    .first { it !in looks }
            }
            looks.getOrPut(id) { HashSet() } += track.look
        }
        return ids
    }

    /** Without what isn't for a viewer to choose; `cs3/FORK.md` has the list with the reasons. */
    private fun choicesAmong(found: List<Found>, seen: Set<Int>): List<Found> {
        val choices = found.filter {
            it.support >= C.FORMAT_EXCEEDS_CAPABILITIES &&
                !it.hasRole(C.ROLE_FLAG_TRICK_PLAY or C.ROLE_FLAG_AUXILIARY) &&
                !isInvented(it.format) &&
                (it.format.hiddenChannel?.let(seen::contains) ?: true)
        }
        val (stills, others) = choices.partition { it.format.sampleMimeType == MimeTypes.VIDEO_MJPEG }
        return if (others.any { it.type == TrackTypeMessage.VIDEO }) others else others + stills
    }

    /**
     * Media3 adds a track for captions to every HLS channel whose playlist says nothing about any
     * (`exposeCea608WhenMissingDeclarations`), and most have none. Declared ones have a language, a
     * name or a channel. While a film plays, `HiddenCaptions` finds out which there are.
     */
    private fun isInvented(format: Format) = format.sampleMimeType == MimeTypes.APPLICATION_CEA608 &&
        format.containerMimeType == MimeTypes.VIDEO_MP2T &&
        format.language == null &&
        format.label == null &&
        format.accessibilityChannel == Format.NO_VALUE

    /** All tracks of one type, because what one says counts only beside what the others say. */
    private fun listOfType(found: List<Found>, ids: Map<Found, String>): List<SourceTrack> {
        val marksCommentary = found.any { it.hasRole(C.ROLE_FLAG_COMMENTARY) }
        val marksDescription = found.any { it.hasRole(C.ROLE_FLAG_DESCRIBES_VIDEO) }
        // A Matroska file that says nothing says "default" of each of its tracks.
        // Captions that nobody has named say nothing either.
        val named = found.filter { it.format.hiddenChannel == null }
        val marksDefault = named.size == 1 || named.any { !it.isDefault }
        return found.map { track ->
            val format = track.format
            val isPicture = track.type == TrackTypeMessage.VIDEO
            val isText = track.type == TrackTypeMessage.TEXT
            val words = TitleWords(format.label.takeIf { !isPicture }, film)
            val language = if (isPicture) null else languageOf(format.language, format.label)
            val isCommentary = if (marksCommentary) track.hasRole(C.ROLE_FLAG_COMMENTARY) else words.isCommentary
            val isForced = isText && (format.selectionFlags and C.SELECTION_FLAG_FORCED != 0 || words.isForced)
            val isForHearingImpaired = track.hasRole(CLEARER) || isText && (words.isForHearingImpaired || format.isCaptions)
            SourceTrack(
                told = TrackMessage(
                    type = track.type,
                    id = ids.getValue(track),
                    label = if (isPicture) {
                        pictureLabel(format.height.known, format.bitrate.known).orEmpty()
                    } else {
                        ownWords(format.label) ?: language?.let(::languageName).orEmpty()
                    },
                    flags = listOfNotNull(
                        TrackFlagMessage.IS_DEFAULT.takeIf { marksDefault && track.isDefault },
                        TrackFlagMessage.FORCED.takeIf { isForced },
                        TrackFlagMessage.COMMENTARY.takeIf { isCommentary },
                        TrackFlagMessage.HEARING_IMPAIRED.takeIf { isForHearingImpaired },
                    ),
                    selected = false,
                    language = language,
                    codec = codecOf(format),
                    width = format.width.known?.toLong(),
                    height = format.height.known?.toLong(),
                    frameRate = format.frameRate.takeIf { it > 0 }?.let { (it * 1000).roundToInt() / 1000.0 },
                    bitrate = format.bitrate.known?.toLong(),
                    channels = format.channelCount.known?.toLong(),
                    hdr = hdrOf(format),
                ),
                group = track.group,
                index = track.index,
                isSure = track.support == C.FORMAT_HANDLED,
                isDescription = if (marksDescription) track.hasRole(C.ROLE_FLAG_DESCRIBES_VIDEO) else words.isDescription,
            )
        }
    }

    private val Found.isDefault get() = format.selectionFlags and C.SELECTION_FLAG_DEFAULT != 0
    private val Format.isCaptions get() = codecOf(this) in setOf("eia_608", "cea_708")
    private val Int.known get() = takeIf { it != Format.NO_VALUE }

    private companion object {
        /** A film has one source, a few periods in sight, and seldom more than two sets of renderers. */
        const val ANSWERS = 8

        /** Made for those who don't hear well: captions, noises in words, clearer speech. */
        const val CLEARER = C.ROLE_FLAG_CAPTION or
            C.ROLE_FLAG_DESCRIBES_MUSIC_AND_SOUND or
            C.ROLE_FLAG_ENHANCED_DIALOG_INTELLIGIBILITY

        val TYPES = mapOf(
            C.TRACK_TYPE_VIDEO to TrackTypeMessage.VIDEO,
            C.TRACK_TYPE_AUDIO to TrackTypeMessage.AUDIO,
            C.TRACK_TYPE_TEXT to TrackTypeMessage.TEXT,
        )
    }
}

/** A subtitle file beside the stream, the [number]th of the open. */
internal fun fileTrack(file: SubtitleMessage, number: Int, film: String?): SourceTrack {
    // Extensions have one word for both, `English` or `Português (Brasil)`.
    val title = file.label ?: file.language?.takeIf { !isLanguageCode(it) }
    val words = TitleWords(title, film)
    val language = languageOf(file.language, file.label)
    return SourceTrack(
        told = TrackMessage(
            type = TrackTypeMessage.TEXT,
            id = "x:$number",
            label = ownWords(title) ?: language?.let(::languageName).orEmpty(),
            flags = listOfNotNull(
                TrackFlagMessage.EXTERNAL,
                TrackFlagMessage.FORCED.takeIf { words.isForced },
                TrackFlagMessage.COMMENTARY.takeIf { words.isCommentary },
                TrackFlagMessage.HEARING_IMPAIRED.takeIf { words.isForHearingImpaired },
            ),
            selected = false,
            language = language,
            codec = file.mimeType?.let { codecOf(Format.Builder().setSampleMimeType(it).build()) },
        ),
        isDescription = words.isDescription,
    )
}

/** As FFmpeg names it, and with it the other engines. */
private fun codecOf(format: Format): String? {
    // Subtitles that Media3 has read while loading have their own type there, and after it their codec.
    val isRead = format.sampleMimeType == MimeTypes.APPLICATION_MEDIA3_CUES
    val mime = (if (isRead) format.codecs?.substringBefore(' ') else format.sampleMimeType) ?: return null
    return CODECS[mime] ?: oldSoundFor(mime)?.codec ?: mime.substringAfter('/').substringBefore(';')
}

private val CODECS = mapOf(
    MimeTypes.VIDEO_H264 to "h264",
    MimeTypes.VIDEO_H265 to "hevc",
    MimeTypes.VIDEO_H266 to "vvc",
    MimeTypes.VIDEO_DOLBY_VISION to "hevc",
    MimeTypes.VIDEO_AV1 to "av1",
    MimeTypes.VIDEO_VP8 to "vp8",
    MimeTypes.VIDEO_VP9 to "vp9",
    MimeTypes.VIDEO_H263 to "h263",
    MimeTypes.VIDEO_MP4V to "mpeg4",
    MimeTypes.VIDEO_MPEG to "mpeg1video",
    MimeTypes.VIDEO_MPEG2 to "mpeg2video",
    MimeTypes.VIDEO_VC1 to "vc1",
    MimeTypes.AUDIO_AAC to "aac",
    MimeTypes.AUDIO_MPEG to "mp3",
    MimeTypes.AUDIO_MPEG_L1 to "mp1",
    MimeTypes.AUDIO_MPEG_L2 to "mp2",
    MimeTypes.AUDIO_E_AC3_JOC to "eac3",
    MimeTypes.AUDIO_TRUEHD to "truehd",
    MimeTypes.AUDIO_DTS to "dts",
    MimeTypes.AUDIO_DTS_HD to "dts",
    MimeTypes.AUDIO_DTS_EXPRESS to "dts",
    MimeTypes.AUDIO_DTS_UHD_P2 to "dts",
    MimeTypes.AUDIO_RAW to "pcm",
    MimeTypes.APPLICATION_SUBRIP to "subrip",
    MimeTypes.TEXT_VTT to "webvtt",
    MimeTypes.APPLICATION_MP4VTT to "webvtt",
    MimeTypes.TEXT_SSA to "ass",
    MimeTypes.APPLICATION_TTML to "ttml",
    MimeTypes.APPLICATION_TX3G to "mov_text",
    MimeTypes.APPLICATION_PGS to "hdmv_pgs_subtitle",
    MimeTypes.APPLICATION_VOBSUB to "dvd_subtitle",
    MimeTypes.APPLICATION_DVBSUBS to "dvb_subtitle",
    MimeTypes.APPLICATION_CEA608 to "eia_608",
    MimeTypes.APPLICATION_MP4CEA608 to "eia_608",
    MimeTypes.APPLICATION_CEA708 to "cea_708",
)

private fun hdrOf(format: Format): String? = when {
    format.sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION -> "dv"
    // Media3 gives the colours of an HLS stream's first piece to all of its rungs
    // (`HlsSampleStreamWrapper.deriveFormat`). H.264 has no such pictures here, so that isn't one.
    format.sampleMimeType == MimeTypes.VIDEO_H264 -> null
    format.colorInfo?.colorTransfer == C.COLOR_TRANSFER_ST2084 -> "hdr10"
    format.colorInfo?.colorTransfer == C.COLOR_TRANSFER_HLG -> "hlg"
    else -> null
}
