package dev.akash.skyplayer.cs3

import android.text.SpannableStringBuilder
import android.util.Log
import androidx.media3.common.MimeTypes
import androidx.media3.common.text.Cue
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.Util
import androidx.media3.extractor.text.Subtitle
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.text.ssa.SsaParser
import androidx.media3.extractor.text.ttml.TtmlParser
import androidx.media3.extractor.text.webvtt.WebvttCueParser
import dev.akash.skyplayer.subtitles.SubtitleTimeline
import dev.akash.skyplayer.subtitles.Timed
import dev.akash.skyplayer.subtitles.UNTIL_NEXT
import java.io.ByteArrayInputStream
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory

/*
 * Reads a subtitle file as CloudStream's `CustomDecoder` does (GPL-3.0, `ui/player/
 * CustomSubtitleDecoderFactory.kt`), but for what FORK.md says. Its settings are parameters here, and
 * the delay isn't a matter of the reader's.
 */

private const val TAG = "SkySubtitles"

/**
 * What a part of a file shows. The cues are made when they are asked for: a file of 5,000 is read for its
 * times only, and the rest is work for the moment a cue is shown. It never throws.
 */
internal fun interface CueText {
    fun cues(): List<Cue>
}

/**
 * What OpenSubtitles writes into the files of others (`CustomSubtitleDecoderFactory.kt:72-90`). They run on
 * the main thread over words that anybody may have written, so none may look for its next word without an
 * end: CloudStream's second one takes minutes for a line full of blanks.
 */
internal val ADVERTISING = listOf(
    """Support\s+us\s+and\s+become\s+VIP\s+member\s+to\s+remove\s+all\s+ads\s+from\s+(www\.|)OpenSubtitles(\.org|)""",
    """Please\s+rate\s+this\s+subtitle\s+at\s[\s\S]{0,200}?\sHelp\s+other\s+users\s+to\s+choose\s+the\s+best\s+subtitles""",
    """Contact\s(www\.|)OpenSubtitles(\.org|)\s+today""",
    """Advertise\s+your\s+product\s+or\s+brand\s+here""",
).map { Regex(it, RegexOption.IGNORE_CASE) }

/**
 * The cues in the file [bytes], or null where there are none: it is empty, a web page, or of a kind that
 * isn't read. The file's own words tell its kind; [mimeType] only counts where they don't, and its [language]
 * where they don't tell their encoding. [advertising] is left out of the text. It never throws. Not for the main thread.
 */
internal fun readSubtitles(
    bytes: ByteArray,
    charset: String?,
    mimeType: String?,
    advertising: List<Regex> = ADVERTISING,
    language: String? = null,
): SubtitleTimeline<CueText>? = orNull {
    val text = tidied(textOf(bytes, charset, language))
    val cues = when (kindOf(text, mimeType)) {
        Kind.VTT -> timedCues(timedBlocks(text, endsAtBlank = true), ::webvttCue)
        Kind.SRT -> timedCues(timedBlocks(text, endsAtBlank = false)) { subripCue(it.text) }
        Kind.ASS -> assCues(text)
        Kind.TTML -> ttmlCues(text)
        null -> emptyList()
    }
    // To make one here loads the classes that do it, which would hold up the main thread at the first cue.
    val first = cues.firstOrNull() ?: return@orNull null
    orNull { first.what.cues() }
    SubtitleTimeline(cues.map { Timed(it.startMs, it.endMs, Careful(it.what, advertising)) })
}

/** Without what a file has in front of its first letter, and with one kind of blank (`:94-99, 233-238`). */
private fun tidied(text: String): String {
    val start = text.indexOfFirst { !it.isWhitespace() && it.category !in INVISIBLE }
    if (start < 0) return ""
    val tidy = CharArray(text.length - start) { i ->
        when (val char = text[start + i]) {
            '\u00A0', in '\u2000'..'\u200A', '\u205F' -> ' '
            else -> char
        }
    }
    return String(tidy)
}

private val INVISIBLE = setOf(CharCategory.CONTROL, CharCategory.FORMAT)

private enum class Kind { VTT, SRT, ASS, TTML }

/** `CustomSubtitleDecoderFactory.kt:230-282`, with more signs to tell the kinds by. */
private fun kindOf(text: String, mimeType: String?): Kind? {
    fun begins(vararg words: String) = words.any { text.startsWith(it, ignoreCase = true) }
    val head = text.take(4096)
    return when {
        head.take(10).contains("WEBVTT", ignoreCase = true) -> Kind.VTT
        begins("<!doctype html", "<html") -> null
        begins("<?xml") || TTML_TAG.containsMatchIn(head) -> Kind.TTML
        begins("[Script Info]", "Title:", "[V4", "[Events]", "Dialogue:") -> Kind.ASS
        // The first cue's number may be missing, and so may a VTT file's first line.
        text.startsWith("1") -> Kind.SRT
        ARROW_WITH_TIMES.containsMatchIn(head) ->
            if (mimeType == MimeTypes.TEXT_VTT) Kind.VTT else Kind.SRT
        else -> when (mimeType?.let(MimeTypes::normalizeMimeType)) {
            MimeTypes.TEXT_VTT -> Kind.VTT
            MimeTypes.TEXT_SSA -> Kind.ASS
            MimeTypes.APPLICATION_TTML -> Kind.TTML
            MimeTypes.APPLICATION_SUBRIP -> Kind.SRT
            else -> Kind.SRT.takeIf { "-->" in text }
        }
    }
}

private val TTML_TAG = Regex("""<(\w{1,20}:)?tt[\s>]""")
private val ARROW_WITH_TIMES = Regex("""[0-9]\s{0,9}-->""")

private fun timedCues(cues: List<RawCue>, cueOf: (RawCue) -> Cue?): List<Timed<CueText>> =
    cues.map { cue -> Timed(cue.startMs, cue.endMs, CueText { listOfNotNull(cueOf(cue)) }) }

/** Media3 reads the words and the place. Its times are known, and are made up here, because it takes no comma in them. */
private fun webvttCue(cue: RawCue): Cue? {
    if (cue.text.isBlank()) return null
    val block = "00:00.000 --> 00:01.000 ${cue.settings}\n${cue.text}\n\n"
    return WebvttCueParser.parseCue(ParsableByteArray(block.toByteArray()), emptyList())?.cue
}

// ASS and SSA. Media3 reads the styles and one line at a time, as it does with those in a Matroska file:
// it would copy all cues of a moment for each one that begins or ends in it.

private const val FORMAT = "Format:"
private const val DIALOGUE = "Dialogue:"

/** The columns of a line, where the file doesn't name them. */
private const val USUAL_FORMAT = "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text"

private val ASS_TIME = Regex("""(?:([0-9]{1,4}):)?([0-9]{1,4}):([0-9]{1,4})(?:[:.,]([0-9]{1,9}))?""")
private val OVERRIDES = Regex("""\{[^\{\}]*\}""")
private val DRAWING = Regex("""\\p([0-9])""")

private fun assCues(file: String): List<Timed<CueText>> {
    val events = Regex("""^\[Events\]""", setOf(RegexOption.IGNORE_CASE, RegexOption.MULTILINE)).find(file)?.range?.first ?: 0
    val lines = file.substring(events).lineSequence()
    val columns = Columns.of(lines.take(100).firstOrNull { it.startsWith(FORMAT) }) ?: Columns.of(USUAL_FORMAT)!!
    val parser by lazy(LazyThreadSafetyMode.NONE) {
        SsaParser(listOf(columns.line.toByteArray(), file.substring(0, events).toByteArray()))
    }
    val cues = ArrayList<Timed<CueText>>()
    for (line in lines) {
        if (cues.size == MOST_CUES) break
        if (!line.startsWith(DIALOGUE)) continue
        val fields = line.substring(DIALOGUE.length).split(",", limit = columns.count)
        if (fields.size < columns.count) continue
        val startMs = assTime(fields[columns.start]) ?: continue
        val endMs = assTime(fields[columns.end]) ?: continue
        val text = withoutDrawings(fields[columns.text]).take(LONGEST_CUE)
        if (endMs <= startMs || text.replace(OVERRIDES, "").isBlank()) continue
        val kept = fields.toMutableList().also {
            it[columns.start] = "0:00:00.00"
            it[columns.end] = "0:00:01.00"
            it[columns.text] = text
        }
        cues += Timed(startMs, endMs, CueText { parser.cuesOf(DIALOGUE + kept.joinToString(",")) })
    }
    return cues
}

private class Columns(val line: String, val start: Int, val end: Int, val text: Int, val count: Int) {
    companion object {
        fun of(line: String?): Columns? {
            val names = line?.removePrefix(FORMAT)?.split(",")?.map { it.trim().lowercase() } ?: return null
            val (start, end, text) = listOf("start", "end", "text").map(names::indexOf)
            return if (minOf(start, end, text) < 0) null else Columns(line, start, end, text, names.size)
        }
    }
}

private fun assTime(field: String): Long? {
    val (hours, minutes, seconds, parts) = ASS_TIME.matchEntire(field.trim())?.destructured ?: return null
    return ((hours.toLongOrNull() ?: 0) * 60 + minutes.toLong()) * 60_000 + seconds.toLong() * 1000 +
        parts.padEnd(3, '0').take(3).toLong()
}

/** What stands behind `{\p1}` draws a shape, `m 0 0 l 100 0`, up to the next `{\p0}`. */
private fun withoutDrawings(text: String): String {
    if ("\\p" !in text) return text
    return buildString {
        var from = 0
        var isDrawing = false
        for (tags in OVERRIDES.findAll(text)) {
            if (!isDrawing) append(text, from, tags.range.first)
            append(tags.value)
            from = tags.range.last + 1
            DRAWING.findAll(tags.value).lastOrNull()?.let { isDrawing = it.groupValues[1] != "0" }
        }
        if (!isDrawing) append(text, from, text.length)
    }
}

private fun SsaParser.cuesOf(line: String): List<Cue> {
    val bytes = line.toByteArray()
    val found = ArrayList<Cue>()
    parse(bytes, 0, bytes.size, SubtitleParser.OutputOptions.allCues()) { found += it.cues }
    return found
}

private const val XML_DECLARATION = "<?xml"

/** With it the parser takes the bytes for UTF-8, whatever else they say (`KXmlParser.setInput`). */
private const val UTF_8_MARK = "\uFEFF"

/** Where a TTML names a picture of its own to show. */
private const val PICTURE_NAME = "backgroundImage"

private fun ttmlCues(file: String): List<Timed<CueText>> {
    // The text is no longer in the encoding that its first line names, so that line goes.
    val text = if (file.startsWith(XML_DECLARATION, ignoreCase = true)) file.substringAfter("?>", "") else file
    // A picture of a few bytes may fill the memory once it is unpacked, and Media3 does that on the main thread.
    // Without this word it finds none, and only text comes of a file. The mark in front has the parser read what
    // was looked through here: without one, a second first line may name an encoding in which the word is there again.
    val bytes = (UTF_8_MARK + text.replace(PICTURE_NAME, "noPicture")).toByteArray()
    if (isTooDeep(bytes)) return emptyList()
    val subtitle: Subtitle = TtmlParser().parseToLegacySubtitle(bytes, 0, bytes.size)
    // Each change is one part of the film. What shows in it is looked up when it does.
    return List(minOf(subtitle.eventTimeCount, MOST_CUES)) { i ->
        val startUs = subtitle.getEventTime(i)
        val endMs = if (i + 1 < subtitle.eventTimeCount) Util.usToMs(subtitle.getEventTime(i + 1)) else UNTIL_NEXT
        Timed(Util.usToMs(startUs), endMs, CueText { subtitle.getCues(startUs) })
    }
}

private const val DEEPEST_TAG = 100

/**
 * Whether there are tags within tags without an end, as in no subtitle. Android's XML parser takes minutes
 * for a hundred thousand of them, and Media3 goes down through them on the main thread. The same parser
 * counts them here as reads them there: a comment full of tags doesn't deceive it.
 */
private fun isTooDeep(xml: ByteArray): Boolean {
    val parser = XmlPullParserFactory.newInstance().newPullParser()
    parser.setInput(ByteArrayInputStream(xml), null)
    while (parser.next() != XmlPullParser.END_DOCUMENT) if (parser.depth > DEEPEST_TAG) return true
    return false
}

/** The cues of [text] without [advertising] and without blank ones, and none where it can't be read. */
private class Careful(private val text: CueText, private val advertising: List<Regex>) : CueText {
    override fun cues(): List<Cue> = orNull { text.cues().mapNotNull(::withoutAdvertising) }.orEmpty()

    private fun withoutAdvertising(cue: Cue): Cue? {
        val said = cue.text ?: return null
        // The readers above cut their cues themselves. Media3's of a TTML file doesn't.
        val all = if (said.length > LONGEST_CUE) said.subSequence(0, LONGEST_CUE) else said
        val found = advertising.flatMap { it.findAll(all).map(MatchResult::range) }.sortedByDescending { it.first }
        val words = if (found.isEmpty()) all else SpannableStringBuilder(all).apply {
            for (part in found) if (part.last < length) delete(part.first, part.last + 1)
        }
        if (words.isBlank()) return null
        return if (words === said) cue else cue.buildUpon().setText(words.trim()).build()
    }
}

/**
 * A file from the internet must not end the app, whatever is in it: Media3's parsers throw where a file is
 * broken, tags within tags within tags use up the stack, and a TV box has little memory.
 */
private inline fun <T> orNull(read: () -> T?): T? = try {
    read()
} catch (e: Exception) {
    couldNot(e)
} catch (e: StackOverflowError) {
    couldNot(e)
} catch (e: OutOfMemoryError) {
    couldNot(e)
}

/** Its message would show what is in the file. */
private fun couldNot(e: Throwable): Nothing? {
    Log.w(TAG, "A subtitle can't be read: ${e.javaClass.simpleName}")
    return null
}
