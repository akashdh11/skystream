package dev.akash.skyplayer.tracks

import dev.akash.skyplayer.pigeon.TrackMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import java.util.Locale
import kotlin.math.roundToInt

/** A title as a viewer may read it: in one line, without addresses. Null where it says nothing. */
internal fun ownWords(title: String?): String? {
    val words = title?.take(LONGEST_READ).orEmpty()
        .replace(NO_TEXT, " ")
        .replace(ADDRESS, " ")
        .replace(EMPTY_BRACKETS, " ")
        .replace(LONELY_SEPARATORS, "$1")
        .replace(SPACES, " ")
        .trim { it in " -–|:;,•·/_" }
    if (words.isEmpty() || SAYS_NOTHING.matches(words)) return null
    return words.take(LONGEST).trimEnd { it.isHighSurrogate() }
}

private const val LONGEST_READ = 2_000
private const val LONGEST = 200

/** Control characters, and those that turn the writing direction of all that follows. */
private val NO_TEXT = Regex("[\\p{Cc}\\u2028\\u2029\\u202A-\\u202E\\u2066-\\u2069]+")

/** Only what can't be anything else: names have dots too, `S.W.A.T.`, `Made.in.Abyss`. */
private val ADDRESS = Regex(
    "(?<![\\p{L}\\p{N}])(?:[a-z][a-z0-9+.-]*://\\S*|www\\.[^\\s\\])\\}]+|" +
        "(?:[\\p{L}\\p{N}-]+\\.)+(?:com|net|org|info|xyz|site|online|website|club|link|biz)" +
        "(?![\\p{L}\\p{N}-])(?:[/:?][^\\s\\])\\}]*)?)",
    RegexOption.IGNORE_CASE,
)
private val EMPTY_BRACKETS = Regex("\\[\\s*\\]|\\(\\s*\\)|\\{\\s*\\}")
private val LONELY_SEPARATORS = Regex("(\\s[-–|:•·/])(?:\\s+[-–|:•·/])+(?=\\s|$)")
private val SPACES = Regex("\\s+")

/** What programs write where a name should be. */
private val SAYS_NOTHING = Regex(
    "null|undefined|und|unknown|none|nil|n/?a|default|untitled|" +
        "(?:audio|sound|video|subtitles?|subs?|text|spu|stream|track|[ _#-])*\\d*|" +
        "(?:\\S+ )*(?:audio|sound|video|subtitle|text|media)[ _]?handler",
    RegexOption.IGNORE_CASE,
)

/** What a picture is called: `1080p`, or `3.5 Mbit/s` where its size isn't known. */
internal fun pictureLabel(height: Int?, bitrate: Int?): String? =
    height?.let { "${it}p" } ?: bitrate?.let { bitrateLabel(it.toLong()) }

private fun bitrateLabel(bitrate: Long) =
    if (bitrate >= 1_000_000) "%.1f Mbit/s".format(Locale.ROOT, bitrate / 1e6) else "${bitrate / 1_000} kbit/s"

/**
 * [tracks] with a label of its own for each of a type. One without any gets its place in the menu,
 * `Track 3`. Of several with the same one, qualities get what they differ in, `1080p60` or `1080p
 * 5.0 Mbit/s`, and all others are counted, `English`, `English 2`.
 */
internal fun toldApart(tracks: List<TrackMessage>): List<TrackMessage> {
    val counts = HashMap<TrackTypeMessage, Int>()
    val named = tracks.map { track ->
        val place = counts.getOrDefault(track.type, 0) + 1
        counts[track.type] = place
        if (track.label.isEmpty()) track.copy(label = "Track $place") else track
    }
    val alike = named.groupBy { it.type to it.label }
    val labels = HashSet(alike.keys)
    return named.map { track ->
        val same = alike.getValue(track.type to track.label)
        if (same.size == 1) return@map track
        val label = same.takeIf { track.type == TrackTypeMessage.VIDEO }?.let { detailOf(track, it) }
        if (label != null && labels.add(track.type to label)) return@map track.copy(label = label)
        if (track === same[0]) return@map track
        val next = generateSequence(2) { it + 1 }.map { "${track.label} $it" }.first { labels.add(track.type to it) }
        track.copy(label = next)
    }
}

/** The first thing that all of [same] differ in, beside the label they share. */
private fun detailOf(track: TrackMessage, same: List<TrackMessage>): String? = listOf<(TrackMessage) -> String?>(
    { it.frameRate?.let { rate -> "${it.label}${rate.roundToInt()}" } },
    { it.bitrate?.let { bitrate -> "${it.label} ${bitrateLabel(bitrate)}" } },
    { it.codec?.let { codec -> "${it.label} ${codec.uppercase(Locale.ROOT)}" } },
).firstOrNull { detail -> same.mapNotNullTo(HashSet(), detail).size == same.size }?.invoke(track)
