package dev.akash.skyplayer.cs3

import dev.akash.skyplayer.subtitles.UNTIL_NEXT

/** Letters of a cue that are read, its tags included. A screen holds a tenth of that. */
internal const val LONGEST_CUE = 4_000

/** Cues that are read of a file. A film has two thousand, one with animated signs some ten thousand. */
internal const val MOST_CUES = 100_000

/** A cue as it stands in its file. [settings] is what follows its times on their line. */
internal class RawCue(val startMs: Long, val endMs: Long, val settings: String, val text: String)

/**
 * A time as CloudStream reads it (`CustomSubripParser.kt:241`): without hours, with a comma, a point or
 * nothing before the parts of a second, and here with blanks around those too. Android's `\d` is any script's
 * digit, also ones that Java can't make a number of.
 */
private const val TIME = """(?:([0-9]{1,4})\s*:\s*)?([0-9]{1,4})\s*:\s*([0-9]{1,4})(?:\s*[,.]\s*([0-9]{1,9}))?"""
private val START = Regex("""(?:^|\s)$TIME\s*$""")
private val END = Regex("""^\s*$TIME(?=\s|$)""")
private const val ARROW = "-->"

/** All that a file cut off there has of its last cue. */
private val HALF_A_CUE = Regex("""[0-9:,.\s]+-{0,2}""")

/** A time with its blanks is never longer. */
private const val LONGEST_TIME = 48
private const val LONGEST_SETTINGS = 200

/**
 * The cues of an SRT or VTT file, in its order. Only a line with times in it counts: numbers may be missing,
 * and blank lines too. What stands between two such lines belongs to the first, up to a blank line
 * where that [endsAtBlank]: in VTT, notes and styles may follow it.
 */
internal fun timedBlocks(file: String, endsAtBlank: Boolean): List<RawCue> {
    val cues = ArrayList<RawCue>()
    val text = CueLines()
    var times: Times? = null
    // Whether the file numbers its cues, as far as the first one tells.
    var isNumbered = false
    var before = ""

    fun close(isNext: Boolean) {
        val open = times ?: return
        // The number of the next cue stands in front of its times.
        if (isNext) text.dropNumber { it == cues.size + 2 || isNumbered && !text.endsBlank }
        cues += RawCue(open.startMs, open.endMs, open.settings, text.take())
        times = null
    }

    forEachLine(file) { line ->
        val next = timesIn(line)
        when {
            next != null -> {
                if (cues.isEmpty() && times == null) isNumbered = numberIn(before) != null
                close(isNext = true)
                if (cues.size == MOST_CUES) return cues
                times = next
            }
            times == null -> if (cues.isEmpty() && line.isNotBlank()) before = line.take(LONGEST_TIME)
            endsAtBlank && line.isBlank() -> close(isNext = false)
            else -> text.add(line)
        }
    }
    text.dropHalfACue(number = cues.size + 2)
    close(isNext = false)
    return cues
}

/** The lines of one cue, without the blank ones. */
private class CueLines {
    private val lines = ArrayList<String>()
    private var length = 0

    /** Whether a blank line came last. */
    var endsBlank = false
        private set

    fun add(line: String) {
        endsBlank = line.isBlank()
        val room = LONGEST_CUE - length
        if (endsBlank || room <= 0) return
        val kept = if (line.length < room) line else line.take(room - 1).trimEnd(Char::isHighSurrogate)
        lines += kept
        length += kept.length + 1
    }

    fun dropNumber(isNumber: (Int) -> Boolean) {
        val number = lines.lastOrNull()?.let(::numberIn) ?: return
        if (isNumber(number)) lines.removeAt(lines.lastIndex)
    }

    fun dropHalfACue(number: Int) {
        val last = lines.size - 1
        if (last < 1 || numberIn(lines[last - 1]) != number || !HALF_A_CUE.matches(lines[last])) return
        lines.subList(last - 1, last + 1).clear()
    }

    fun take(): String = lines.joinToString("\n").also {
        lines.clear()
        length = 0
        endsBlank = false
    }
}

private fun numberIn(line: String): Int? =
    if (line.length > 40) null else line.trim { it.isWhitespace() || it.category == CharCategory.FORMAT }.toIntOrNull()

private class Times(val startMs: Long, val endMs: Long, val settings: String)

private fun timesIn(line: String): Times? {
    val arrow = line.indexOf(ARROW)
    if (arrow < 0) return null
    val start = START.find(line.substring(maxOf(0, arrow - LONGEST_TIME), arrow)) ?: return null
    val rest = line.substring(arrow + ARROW.length)
    val end = END.find(rest.take(LONGEST_TIME)) ?: return Times(millis(start), UNTIL_NEXT, "")
    return Times(millis(start), millis(end), rest.substring(end.range.last + 1).trim().take(LONGEST_SETTINGS))
}

private fun millis(time: MatchResult): Long {
    val (hours, minutes, seconds, parts) = time.destructured
    // CloudStream's reading (`CustomSubripParser.kt:269-275`): `,5` is half a second.
    return ((hours.toLongOrNull() ?: 0) * 60 + minutes.toLong()) * 60_000 + seconds.toLong() * 1000 +
        parts.padEnd(3, '0').take(3).toLong()
}

/** Every line of [file], however it ends: also where a tool has made two of the `\r` in `\r\n`. */
private inline fun forEachLine(file: String, action: (String) -> Unit) {
    var from = 0
    while (from < file.length) {
        var to = from
        while (to < file.length && file[to] != '\n' && file[to] != '\r') to++
        action(file.substring(from, to))
        var next = to
        while (next < file.length && file[next] == '\r') next++
        // Without a `\n` behind them, each `\r` is a line's end by itself. One blank line says as much as many,
        // and a file of nothing else must not be looked through once for each.
        val isOneEnd = next < file.length && file[next] == '\n'
        if (!isOneEnd && next > to + 1) action("")
        from = if (isOneEnd) next + 1 else maxOf(next, to + 1)
    }
}
