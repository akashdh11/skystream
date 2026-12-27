package dev.akash.skyplayer.subtitles

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.text.BidiFormatter
import android.text.Layout
import android.text.Layout.Alignment
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import android.text.style.StyleSpan
import android.util.DisplayMetrics
import android.util.TypedValue
import android.view.View
import androidx.media3.common.text.Cue
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.SubtitleView
import dev.akash.skyplayer.cs3.OutlineSpan
import dev.akash.skyplayer.cs3.RoundedBackgroundColorSpan
import dev.akash.skyplayer.pigeon.AssRenderingMessage
import dev.akash.skyplayer.pigeon.SubtitleAlignmentMessage
import dev.akash.skyplayer.pigeon.SubtitleEdgeMessage
import dev.akash.skyplayer.pigeon.SubtitleStyleMessage
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/** The port's defaults (`subtitles.dart`), until Dart sets others. */
internal val DEFAULT_STYLE = SubtitleStyleMessage(
    fontScale = 1.0,
    bold = false,
    italic = false,
    textArgb = 0xFFFFFFFF,
    edge = SubtitleEdgeMessage.NONE,
    edgeArgb = 0xFF000000,
    edgeSize = 2.0,
    backgroundArgb = 0xBF000000,
    backgroundRadius = 0.0,
    windowArgb = 0,
    bottomOffsetFraction = 0.08,
    assRendering = AssRenderingMessage.FILE_STYLE,
)

/** CloudStream's size (`SubtitlesFragment.kt:178`), in Android's units for text, which follow the system's setting. */
private const val TEXT_SP = 25f

/** Letters that show at one time. A phone held upright has room for about 800 of 25 sp. */
internal const val MOST_LETTERS = 1_500

/** How far from the side the text begins that a viewer has put there (`CustomSubtitleDecoderFactory.kt:54`). */
private const val SIDE = 0.05f

/**
 * A place that is written into the words, as in `{\an8}` (`CustomSubtitleDecoderFactory.kt:71`). Not `\d`, which is
 * any script's digit on Android: Java can't make a number of some, and this runs on the main thread.
 */
private val PLACE = Regex("""\{\\an([0-9])[0-9]*\}""", RegexOption.IGNORE_CASE)

/**
 * What subtitles look like in a window of [width] × [height] pixels: what the [SubtitleView] is set to, and
 * the step that every cue goes through before it is drawn. That is CloudStream's (GPL-3.0, `CS3IPlayer.kt:
 * 1183-1240` and `SubtitlesFragment.kt:153-264`), for text of ours and of the film's own alike.
 *
 * Who decides, where a file has something of its own:
 *
 * | | |
 * |---|---|
 * | Letters: family, size, bold, underlined | The viewer. What the file says is dropped |
 * | Italic | Either. A file marks a voice from off the screen with it |
 * | Colours of the text and behind it, the edge | The viewer. What the file says is dropped |
 * | Colour of the window around the text | The file, where it names one (VTT and television captions do) |
 * | Above, below or in the middle | The file. The viewer has no say in it |
 * | Left, centre or right | The viewer, once an alignment is set, else the file: between what covers the sides |
 * | The rim at the sides | Nobody. A text that its file would put there moves as far as it has to |
 * | How low | Whichever is highest: the file's place, the viewer's gap or the controls' |
 * | Pictures (PGS, VobSub, DVB) | The file, but they make way for the controls and for what covers a side. Not for a rim |
 *
 * One is made for each change of these, and nothing but the words for each cue. For the main thread.
 */
internal class SubtitleLook(
    metrics: DisplayMetrics,
    private val width: Int,
    private val height: Int,
    style: SubtitleStyleMessage,
    bottomInset: Double,
    pictureRatio: Float,
    sides: SideInsets = SideInsets.NONE,
    /** How much of the width stays free at each side, whatever covers it: see [RIM]. */
    rim: Double = 0.0,
) {
    private val scale = smallWindowScale(width / metrics.density, height / metrics.density)

    /** A logical pixel, which is smaller where the text is. */
    private val dp = metrics.density * scale

    val textPx = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, TEXT_SP * style.fontScale.toFloat(), metrics) * scale

    /** The text ends above this many pixels, however low its file puts it. */
    private val gap = gapPx(height, style.bottomOffsetFraction, bottomInset)
    private val room = (height - gap).toFloat()

    /** What covers the sides, and how much there is in between. The places of a file are parts of that. */
    private val coveredLeft = (width * share(sides.left)).roundToInt()
    private val coveredRight = (width * share(sides.right)).roundToInt().coerceAtMost(maxOf(0, width - coveredLeft - 1))
    private val uncovered = width - coveredLeft - coveredRight

    /** What the text leaves free at the sides, and how wide it can be in between. */
    private val fromLeft = maxOf(coveredLeft, (width * rim).roundToInt())
    private val fromRight = maxOf(coveredRight, (width * rim).roundToInt()).coerceAtMost(maxOf(0, width - fromLeft - 1))
    private val span = width - fromLeft - fromRight

    /** What Media3 leaves free on each side of the words. */
    private val padding = (textPx * MEDIA3S_PADDING + 0.5f).toInt()

    /** The viewer's gap is for text: pictures only rise above the controls. */
    private val pictureEnd = height * (1 - share(bottomInset)).toFloat()
    private val film = pictureBox(width.toFloat(), height.toFloat(), pictureRatio)

    private val background = style.backgroundArgb.toInt()
    private val radius = style.backgroundRadius.toFloat() * dp
    private val hasRoundBox = radius > 0 && Color.alpha(background) > 0

    // One without a size is none. Media3 would draw its own two pixels.
    private val edge = when (style.edge.takeIf { style.edgeSize > 0 }) {
        null,
        SubtitleEdgeMessage.NONE,
        -> CaptionStyleCompat.EDGE_TYPE_NONE
        SubtitleEdgeMessage.OUTLINE -> CaptionStyleCompat.EDGE_TYPE_OUTLINE
        SubtitleEdgeMessage.DROP_SHADOW -> CaptionStyleCompat.EDGE_TYPE_DROP_SHADOW
        SubtitleEdgeMessage.RAISED -> CaptionStyleCompat.EDGE_TYPE_RAISED
        SubtitleEdgeMessage.DEPRESSED -> CaptionStyleCompat.EDGE_TYPE_DEPRESSED
    }

    val caption = CaptionStyleCompat(
        style.textArgb.toInt(),
        if (hasRoundBox) RoundedBackgroundColorSpan.markOf(background) else background,
        style.windowArgb.toInt(),
        edge,
        style.edgeArgb.toInt(),
        typeface(style),
    )

    /** Media3 measures the words with such a one. */
    private val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).also {
        it.typeface = caption.typeface
        it.textSize = textPx
    }

    private val outline = OutlineSpan(style.edgeSize.toFloat() * dp).takeIf { edge == CaptionStyleCompat.EDGE_TYPE_OUTLINE }

    /** One for each side the lines may stand at. */
    private val boxes = if (!hasRoundBox) emptyMap() else {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = background }
        Alignment.entries.associateWith { RoundedBackgroundColorSpan(it, 2 * dp + radius / 2, radius, paint) }
    }
    private val side = style.alignment

    /** Sets up [view]. What it shows then has to come from [dress]. */
    fun applyTo(view: SubtitleView) {
        view.setStyle(caption)
        view.setFixedTextSize(TypedValue.COMPLEX_UNIT_PX, textPx)
        // All of the gap is the view's padding: Media3 keeps its own fraction only to text without a place.
        view.setBottomPaddingFraction(0f)
        view.setPadding(fromLeft, 0, fromRight, gap)
        // A picture may reach into them, and so may an edge.
        view.clipToPadding = false
        view.clipChildren = false
    }

    /** What to draw for [cues], which show at one time. */
    fun dress(cues: List<Cue>): List<Cue> {
        val (pictures, texts) = cues.partition { it.bitmap != null }
        return pictures.map(::placed) + joined(texts)
    }

    /**
     * Text at one place becomes one cue, or it would lie over the other. Fansubs write a line several
     * times, for its shadow and its edge, so each shows once.
     */
    private fun joined(cues: List<Cue>): List<Cue> {
        val places = LinkedHashMap<Any, Pair<Cue, LinkedHashMap<String, CharSequence>>>()
        var left = MOST_LETTERS
        for (given in cues) {
            if (left <= 0) break
            val all = SpannableStringBuilder(given.text?.take(MOST_LETTERS) ?: continue)
            val marks = PLACE.findAll(all.toString()).toList()
            val alignment = marks.firstOrNull()?.groupValues?.get(1)?.toInt()
            for (mark in marks.asReversed()) all.delete(mark.range.first, mark.range.last + 1)
            val words = all.trim()
            if (words.isEmpty()) continue
            val cue = (alignment?.let { at(given, it) } ?: given).withinReach()
            val lines = places.getOrPut(placeOf(cue)) { cue to LinkedHashMap() }.second
            if (words.toString() in lines) continue
            lines[words.toString()] = if (words.length <= left) words else words.take(left).trimEnd(Char::isHighSurrogate)
            left -= words.length + 1
        }
        return places.values.map { (cue, lines) -> styled(cue, lines.values.joinTo(SpannableStringBuilder(), "\n")) }
    }

    private fun styled(cue: Cue, words: Spanned): Cue {
        val dressed = cue.buildUpon().setTextSize(Cue.DIMEN_UNSET, Cue.TYPE_UNSET)
        side?.let { dressed.setSide(it, words) }
        if (span < uncovered && cue.verticalType == Cue.TYPE_UNSET) keepOffRim(dressed, words)
        val text = if (hasLettersFromTheRight(words)) marked(words, widest(dressed)) else unmarked(words)
        fun cover(span: Any?) = span?.let { text.words.setSpan(it, text.from, text.words.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) }
        cover(outline)
        cover(boxes[dressed.textAlignment ?: Alignment.ALIGN_CENTER])
        // A share of the height is one of the room above the gap to Media3. The place stays where it was.
        if (cue.isAtFraction() && cue.verticalType == Cue.TYPE_UNSET) {
            dressed.setLine(cue.line * height / room, Cue.LINE_TYPE_FRACTION)
        }
        return dressed.setText(text.words).build()
    }

    /** What is drawn, and where in it a style of the whole text begins. */
    private class Drawn(val words: SpannableStringBuilder, val from: Int)

    private fun unmarked(words: Spanned): Drawn {
        val text = SpannableStringBuilder()
        val leans = leaning(words)
        for (line in linesOf(words)) {
            if (line.first > 0) text.append('\n')
            text.append(words.substring(line.first, line.last))
            text.lean(leans, line.first, line.last, at = text.length - line.length)
        }
        return Drawn(text, 0)
    }

    /**
     * [words] with a letter that is read from right to left. Media3 puts marks around each line of such a text (`BidiUtils`),
     * which make all of them run from left to right, or on a device in Arabic or Hebrew from right to left. So each line here
     * has marks of its own inside of those, for the way in which it is read.
     *
     * **Long lines.** With marks in marks Android up to 15 breaks a line wrongly: behind the first break it puts a number or
     * a foreign word at another place among its neighbours (`AndroidBidi.directions` looks up which way a part runs as if
     * each line was the first). So lines are broken here, at the places where Media3 would do it, which is where they are as
     * long as the [widest] may be. A full stop or a number at the end of such a row goes by the letters on both sides of it,
     * and one side is in the next row now. So a mark stands there for the letter behind the break, and one for that before it.
     * And what a mark of the file's own has begun goes on in the next row, where that mark is said again. Each of them ends
     * with its row by itself.
     *
     * **Styles.** Media3 moves them along with the letters, but takes it that a line gets two marks or none. One can get a
     * single one, by its first letter and its last. So each has the same mark at both ends here, and then Media3 always adds
     * as many: two, or four on a device in Arabic or Hebrew. Those four it counts as two, so there each style is set as much
     * further on, and marks that nobody sees make room for it at the line's end. And each line gets its italics by itself:
     * a style that goes over a line's end may end before it begins, which ends the app.
     */
    private fun marked(words: Spanned, widest: Int): Drawn {
        val text = SpannableStringBuilder()
        val leans = leaning(words)
        val uncounted = BidiFormatter.getInstance().unicodeWrap(RIGHT_MARK, TextDirectionHeuristics.LTR).length - RIGHT_MARK.length - 2
        var rows = 0
        for (line in linesOf(words)) {
            val letters = words.substring(line.first, line.last)
            val way = if (runsFromTheRight(letters)) FROM_THE_RIGHT else FROM_THE_LEFT
            val open = OpenMarks(letters)
            for (row in rowsOf(letters, leans, line, widest)) {
                if (rows > 0) text.append('\n')
                val late = minOf(uncounted / 2 + uncounted * rows++, MOST_LATE)
                if (row.length == 0) continue
                text.append(RIGHT_MARK).append(way)
                text.append(open.at(row.first - line.first)).append(markBefore(letters, row.first - line.first))
                val at = text.length
                text.append(words.substring(row.first, row.last)).append(markBehind(letters, row.last - line.first))
                text.append(UP_TO_HERE).append(RIGHT_MARK)
                repeat(late) { text.append(RIGHT_MARK) }
                text.lean(leans, row.first, row.last, at + late)
            }
        }
        return Drawn(text, uncounted / 2)
    }

    /** The marks of the file's own in a [line], as they are open at one place after the other. */
    private class OpenMarks(private val line: String) {
        private val open = StringBuilder()
        private var next = 0

        /** Those at [place], which isn't before the last one that was asked for. */
        fun at(place: Int): String {
            while (next < place) {
                val mark = line[next++]
                when {
                    // It goes by its own first letter, which may be in another row.
                    mark == FIRST_ISOLATE -> open.append(if ((firstMark(line, next) ?: LEFT_MARK) == LEFT_MARK) LEFT_ISOLATE else RIGHT_ISOLATE)
                    mark in EMBEDDINGS || mark in ISOLATES -> open.append(mark)
                    mark == UP_TO_HERE -> if (open.isNotEmpty() && open.last() in EMBEDDINGS) open.setLength(open.length - 1)
                    // It ends the embeddings in it as well.
                    mark == ISOLATED_UP_TO_HERE -> open.indexOfLast { it in ISOLATES }.let { if (it >= 0) open.setLength(it) }
                }
            }
            return if (open.length <= MOST_OPEN) open.toString() else ""
        }
    }

    /** From the letter [first] up to [last], which isn't in it. */
    private class Part(val first: Int, val last: Int) {
        val length get() = last - first
    }

    private fun linesOf(words: CharSequence): List<Part> {
        val lines = mutableListOf<Part>()
        var from = 0
        while (from <= words.length) {
            val to = words.indexOfAny(LINE_ENDS, from).let { if (it < 0) words.length else it }
            lines += Part(from, to)
            from = if (words.startsWith("\r\n", to)) to + 2 else to + 1
        }
        return lines
    }

    /** The parts of a [line] with these [letters] that have room in one row each. */
    private fun rowsOf(letters: String, leans: BooleanArray, line: Part, widest: Int): List<Part> {
        if (widest <= 0 || line.length == 0) return listOf(line)
        val measured = SpannableStringBuilder(letters).apply { lean(leans, line.first, line.last, at = 0) }
        val layout = StaticLayout.Builder.obtain(measured, 0, line.length, paint, widest).build()
        return List(layout.lineCount) { number ->
            val from = layout.getLineStart(number)
            Part(line.first + from, line.first + from + measured.substring(from, layout.getLineEnd(number)).trimEnd().length)
        }
    }

    /**
     * How long a row may be where [cue] lies. Media3 lays a text out twice, and the second time it has only the room from its
     * place to the edge of the screen, or to what covers its side.
     */
    private fun widest(cue: Cue.Builder): Int {
        val share = if (cue.size == Cue.DIMEN_UNSET) 1f else cue.size
        val widest = (share * (span - 2 * padding)).toInt()
        if (cue.position == Cue.DIMEN_UNSET) return widest
        val behind = span - (span * cue.position).roundToInt()
        return when (cue.positionAnchor) {
            Cue.ANCHOR_TYPE_END -> widest
            Cue.ANCHOR_TYPE_MIDDLE -> minOf(widest, 2 * behind)
            else -> minOf(widest, behind)
        }
    }

    /** Sets the italics of the letters from [from] to [to], which stand from [at] on here. */
    private fun SpannableStringBuilder.lean(leans: BooleanArray, from: Int, to: Int, at: Int) {
        var next = from
        while (next < to) {
            val start = next
            while (next < to && leans[next] == leans[start]) next++
            if (leans[start]) setSpan(StyleSpan(Typeface.ITALIC), at + start - from, at + next - from, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
    }

    /** Which letters of [words] are italic. A file may say so a thousand times for the same ones. */
    private fun leaning(words: Spanned): BooleanArray {
        val steps = IntArray(words.length + 1)
        for (span in words.getSpans(0, words.length, StyleSpan::class.java)) {
            if (span.style and Typeface.ITALIC == 0) continue
            steps[words.getSpanStart(span)]++
            steps[words.getSpanEnd(span)]--
        }
        var depth = 0
        return BooleanArray(words.length) {
            depth += steps[it]
            depth > 0
        }
    }

    /**
     * Counts the place of the [words] anew for a room that ends at the rim, and not at the edge of the screen, where its file
     * has it. They stay where they are, unless a row would stand in the rim. What has no place is in the middle of either.
     * Words that Media3 would break anew at the edge of the screen keep the rows that their file has, and move.
     *
     * Media3 lays them out in a box, and says nowhere where that is or which part of it they take. So this does what
     * `SubtitlePainter.setupTextLayout` does.
     */
    private fun keepOffRim(cue: Cue.Builder, words: Spanned) {
        val hasSize = cue.size != Cue.DIMEN_UNSET
        val isCentred = cue.position == Cue.DIMEN_UNSET
        if (isCentred && !hasSize) return
        val room = ((uncovered - 2 * padding) * if (hasSize) cue.size else 1f).toInt()
        // Media3 shows nothing of it, wherever it is.
        if (room <= 0) return
        // With the space behind a row that is broken there.
        val widest = laidOut(unmarked(words).words, room, cue.textAlignment).run {
            (0 until lineCount).maxOf { ceil(getLineWidth(it)).toInt() }
        }
        val broad = 2 * padding + if (hasSize) maxOf(widest, room) else widest
        val at = coveredLeft + if (isCentred) uncovered / 2 else (uncovered * cue.position).roundToInt()
        val left = (at - before(if (isCentred) Cue.ANCHOR_TYPE_MIDDLE else cue.positionAnchor, broad.toFloat()).toInt())
            .coerceAtLeast(coveredLeft)
        val free = width - coveredRight - left
        if (free <= 0) return
        val rows = inRows(words, room)
        val box = if (Layout.getDesiredWidth(rows, paint) <= free) minOf(broad, free) else broad
        if (left >= fromLeft && left + box <= width - fromRight) return cue.setBox(left, box)
        // Only the rows have to be clear of the rim. A file's box is often as wide as the screen, with a word in its middle.
        val drawn = laidOut(rows, box, cue.textAlignment)
        val from = left + (0 until drawn.lineCount).minOf { floor(drawn.getLineLeft(it)).toInt() }
        val end = left + (0 until drawn.lineCount).maxOf { ceil(drawn.getLineRight(it)).toInt() }
        // As wide as Media3 needs to count the same rows, for that is how high up it begins, and no wider.
        val tight = minOf(widest + 2 * padding, span)
        val slack = maxOf(0, tight - (end - from))
        // At which side of the box they stand, or that they are in its middle.
        val before = if (from - left <= 1) 0 else if (left + box - end <= 1) slack else slack / 2
        val moved = within(from, end - from, fromLeft, width - fromRight)
        // It may reach into the rim behind the rows, where Media3 cuts it off. It can't in front of them, so what stands at its
        // far side ends up a few pixels further in than it has to.
        cue.setBox(maxOf(moved - before, fromLeft), tight)
    }

    /** Media3's box for the words, from [left] in the window on and [box] pixels wide, whatever they would take. */
    private fun Cue.Builder.setBox(left: Int, box: Int) {
        setPosition((left - fromLeft).toFloat() / span).setPositionAnchor(Cue.ANCHOR_TYPE_START)
        // Half a pixel more: it cuts off what comes behind the point.
        setSize((box - 2 * padding + 0.5f) / (span - 2 * padding))
    }

    /** The [words] with an end of a line behind each row for which there is [room], and no space before it. */
    private fun inRows(words: Spanned, room: Int): CharSequence {
        val leans = leaning(words)
        val rows = linesOf(words).flatMap { rowsOf(words.substring(it.first, it.last), leans, it, room) }
        return rows.foldIndexed(SpannableStringBuilder()) { number, text, row ->
            if (number > 0) text.append('\n')
            text.append(words.substring(row.first, row.last))
            text.apply { lean(leans, row.first, row.last, at = length - row.length) }
        }
    }

    /** As Media3 does it. */
    private fun laidOut(text: CharSequence, room: Int, alignment: Alignment?) =
        StaticLayout.Builder.obtain(text, 0, text.length, paint, room)
            .setAlignment(alignment ?: Alignment.ALIGN_CENTER)
            .setTextDirection(if (isLaidOutFromTheRight(text)) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
            .build()

    /**
     * A picture keeps its place in the film and its size. Where something covers a side of the film it goes into the room
     * beside that, and where the controls cover it, it rises above them.
     */
    private fun placed(cue: Cue): Cue {
        val bitmap = cue.bitmap ?: return cue
        val plane = planeOf(cue, bitmap)
        val w = plane.width * (if (cue.size == Cue.DIMEN_UNSET) 1f else cue.size)
        val h = if (cue.bitmapHeight == Cue.DIMEN_UNSET) w * bitmap.height / bitmap.width else plane.height * cue.bitmapHeight
        // Without a place it is at the bottom, in the middle.
        val left = plane.left + if (cue.position == Cue.DIMEN_UNSET) (plane.width - w) / 2
            else plane.width * cue.position - before(cue.positionAnchor, w)
        val top = plane.top + if (cue.line == Cue.DIMEN_UNSET) plane.height - h
            else plane.height * cue.line - before(cue.lineAnchor, h)
        val place = besideWhatCovers(Box(left, top, w, h), plane, coveredLeft.toFloat(), (width - coveredRight).toFloat())
        val risen = if (place.top + place.height > pictureEnd) maxOf(minOf(place.top, 0f), pictureEnd - place.height) else place.top
        return cue.buildUpon()
            .setPosition((place.left - fromLeft) / span).setPositionAnchor(Cue.ANCHOR_TYPE_START)
            .setLine(risen / room, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_START)
            .setSize(place.width / span).setBitmapHeight(place.height / room)
            .build()
    }

    /**
     * What the places of a picture are parts of. On a disc in HD that is a plane of 16:9 with square pixels, and it stays
     * so where a wide film's bars were cut off. In DVDs and broadcasts the plane is stretched as the film is.
     */
    private fun planeOf(cue: Cue, bitmap: Bitmap): Box {
        if (cue.size == Cue.DIMEN_UNSET || cue.bitmapHeight == Cue.DIMEN_UNSET) return film
        val planeWidth = bitmap.width / cue.size
        // It comes out of a division.
        if (planeWidth < HD_WIDTH - 1) return film
        return planeAround(film, planeWidth / (bitmap.height / cue.bitmapHeight), width.toFloat())
    }

    /** How much of something [size] long lies before its [anchor]. */
    private fun before(anchor: Int, size: Float) = when (anchor) {
        Cue.ANCHOR_TYPE_END -> size
        Cue.ANCHOR_TYPE_MIDDLE -> size / 2
        else -> 0f
    }

    companion object {
        private val LINE_ENDS = charArrayOf('\n', '\r')

        /** RIGHT-TO-LEFT, LEFT-TO-RIGHT and ARABIC LETTER MARK: letters that nobody sees. */
        private const val RIGHT_MARK = "\u200F"
        private const val LEFT_MARK = "\u200E"
        private const val ARABIC_MARK = "\u061C"

        /** RIGHT-TO-LEFT and LEFT-TO-RIGHT EMBEDDING, and POP DIRECTIONAL FORMATTING. */
        private const val FROM_THE_RIGHT = '\u202B'
        private const val FROM_THE_LEFT = '\u202A'
        private const val UP_TO_HERE = '\u202C'

        /** LEFT-TO-RIGHT, RIGHT-TO-LEFT and FIRST STRONG ISOLATE, and POP DIRECTIONAL ISOLATE. */
        private const val LEFT_ISOLATE = '\u2066'
        private const val RIGHT_ISOLATE = '\u2067'
        private const val FIRST_ISOLATE = '\u2068'
        private const val ISOLATED_UP_TO_HERE = '\u2069'
        private const val ISOLATES = "$LEFT_ISOLATE$RIGHT_ISOLATE$FIRST_ISOLATE"

        /** The other two are LEFT-TO-RIGHT and RIGHT-TO-LEFT OVERRIDE. */
        private const val EMBEDDINGS = "$FROM_THE_LEFT$FROM_THE_RIGHT\u202D\u202E"
        private const val ALL_FROM_THE_LEFT = "$FROM_THE_LEFT$LEFT_ISOLATE\u202D"
        private const val ALL_FROM_THE_RIGHT = "$FROM_THE_RIGHT$RIGHT_ISOLATE\u202E"

        /** No text has so many marks in marks. A broken file may, and each row would say all of them again. */
        private const val MOST_OPEN = 10

        /** More rows than fifty no screen has. A broken file may, and each would need two marks more than the last. */
        private const val MOST_LATE = 100

        /** On each side of the words, as a share of their size (`SubtitlePainter.INNER_PADDING_RATIO`). */
        private const val MEDIA3S_PADDING = 0.125f

        /** The narrowest picture in HD. */
        private const val HD_WIDTH = 1280

        private fun typeface(style: SubtitleStyleMessage): Typeface {
            val letters = when {
                style.bold && style.italic -> Typeface.BOLD_ITALIC
                style.bold -> Typeface.BOLD
                style.italic -> Typeface.ITALIC
                else -> Typeface.NORMAL
            }
            // Android keeps these, and gives its default for a family that it doesn't have.
            val family = style.fontFamily?.takeIf { it.isNotBlank() }
            return if (family == null) Typeface.create(Typeface.SANS_SERIF, letters) else Typeface.create(family, letters)
        }

        /** [cue] at a place of a number pad, 1 at the bottom left (`CustomSubtitleDecoderFactory.kt:159-194`). */
        private fun at(cue: Cue, alignment: Int): Cue? {
            if (alignment !in 1..9) return null
            val column = when (alignment % 3) {
                1 -> SubtitleAlignmentMessage.LEFT
                2 -> SubtitleAlignmentMessage.CENTER
                else -> SubtitleAlignmentMessage.RIGHT
            }
            val (line, anchor) = when (alignment) {
                in 1..3 -> 1 - SIDE to Cue.ANCHOR_TYPE_END
                in 4..6 -> 0.5f to Cue.ANCHOR_TYPE_MIDDLE
                else -> SIDE to Cue.ANCHOR_TYPE_START
            }
            return cue.buildUpon().setLine(line, Cue.LINE_TYPE_FRACTION).setLineAnchor(anchor)
                .setSide(column, cue.text.toString()).build()
        }

        /** To a side of the screen, whichever way the [words] are read. */
        private fun Cue.Builder.setSide(side: SubtitleAlignmentMessage, words: CharSequence): Cue.Builder {
            val isRightToLeft = isLaidOutFromTheRight(words)
            // As wide as its words: a VTT cue takes the whole width otherwise.
            setSize(Cue.DIMEN_UNSET)
            return when (side) {
                SubtitleAlignmentMessage.LEFT -> setPosition(SIDE).setPositionAnchor(Cue.ANCHOR_TYPE_START)
                    .setTextAlignment(if (isRightToLeft) Alignment.ALIGN_OPPOSITE else Alignment.ALIGN_NORMAL)
                SubtitleAlignmentMessage.CENTER -> setPosition(0.5f).setPositionAnchor(Cue.ANCHOR_TYPE_MIDDLE)
                    .setTextAlignment(Alignment.ALIGN_CENTER)
                SubtitleAlignmentMessage.RIGHT -> setPosition(1 - SIDE).setPositionAnchor(Cue.ANCHOR_TYPE_END)
                    .setTextAlignment(if (isRightToLeft) Alignment.ALIGN_NORMAL else Alignment.ALIGN_OPPOSITE)
            }
        }

        /**
         * Whether Android takes the right for the side where the lines of [words] begin. Media3's marks make it that of the
         * device's language, whatever is written, once there is a letter in them that is read from right to left.
         */
        private fun isLaidOutFromTheRight(words: CharSequence) =
            TextUtils.getLayoutDirectionFromLocale(Locale.getDefault()) == View.LAYOUT_DIRECTION_RTL && hasLettersFromTheRight(words)

        private fun hasLettersFromTheRight(words: CharSequence) =
            words.codePoints().anyMatch { Character.getDirectionality(it) in READ_FROM_THE_RIGHT }

        /**
         * Which way a [line] is read: by its first letter that isn't in an isolate, as Unicode has it. A mark of the file's own
         * before that one decides if it holds to the end of the line, and not for a word or two.
         */
        private fun runsFromTheRight(line: String): Boolean {
            var at = 0
            while (at < line.length) {
                val mark = line[at]
                if (mark in EMBEDDINGS || mark in ISOLATES) {
                    val end = endOfMark(line, at)
                    val holds = (end..<line.length).none { line[it].isLetterOrDigit() }
                    if (holds && mark in ALL_FROM_THE_RIGHT) return true
                    if (holds && mark in ALL_FROM_THE_LEFT) return false
                    if (!holds && mark in ISOLATES) at = end
                }
                markOf(line.codePointAt(at))?.let { return it != LEFT_MARK }
                at += Character.charCount(line.codePointAt(at))
            }
            return false
        }

        /** Where that ends in the [line] what the mark at [at] begins: at its end where nothing says so. */
        private fun endOfMark(line: String, at: Int): Int {
            val isIsolate = line[at] in ISOLATES
            val (begins, ends) = if (isIsolate) ISOLATES to ISOLATED_UP_TO_HERE else EMBEDDINGS to UP_TO_HERE
            var depth = 0
            for (next in at..<line.length) {
                if (line[next] in begins) depth++
                if (line[next] == ends && --depth == 0) return next
            }
            return line.length
        }

        /** The mark that is read as [letter] is, or null for what has no way of its own, as a number or a full stop. */
        private fun markOf(letter: Int): String? = when (Character.getDirectionality(letter)) {
            Character.DIRECTIONALITY_LEFT_TO_RIGHT -> LEFT_MARK
            Character.DIRECTIONALITY_RIGHT_TO_LEFT -> RIGHT_MARK
            Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC -> ARABIC_MARK
            else -> null
        }

        /** Stands for the last letter of the [line] before [at]. Nothing where there is none: the line's own way counts there. */
        private fun markBefore(line: String, at: Int): String {
            var next = at
            var isolates = 0
            while (next > 0) {
                val letter = line.codePointBefore(next)
                next -= Character.charCount(letter)
                when {
                    line[next] == ISOLATED_UP_TO_HERE -> isolates++
                    line[next] in ISOLATES -> if (isolates-- == 0) return ""
                    isolates == 0 -> markOf(letter)?.let { return it }
                }
            }
            return ""
        }

        /** Stands for what comes first in the [line] from [at] on, a letter or a number. That goes with the letter before it. */
        private fun markBehind(line: String, at: Int): String =
            firstMark(line, at) { if (Character.isDigit(line.codePointAt(it))) markBefore(line, it) else null } ?: ""

        /** Stands for the first letter of the [line] from [at] on, or for what is [other] and comes before it. */
        private inline fun firstMark(line: String, at: Int, other: (at: Int) -> String? = { null }): String? {
            var next = at
            // What is in an isolate says nothing of what is outside, and nothing outside of what is in it.
            while (next < line.length && line[next] != ISOLATED_UP_TO_HERE) {
                if (line[next] in ISOLATES) {
                    next = endOfMark(line, next) + 1
                    continue
                }
                val letter = line.codePointAt(next)
                (markOf(letter) ?: other(next))?.let { return it }
                next += Character.charCount(letter)
            }
            return null
        }

        private val READ_FROM_THE_RIGHT = setOf(
            Character.DIRECTIONALITY_RIGHT_TO_LEFT,
            Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC,
            Character.DIRECTIONALITY_RIGHT_TO_LEFT_EMBEDDING,
            Character.DIRECTIONALITY_RIGHT_TO_LEFT_OVERRIDE,
        )

        /**
         * The numbers of a file from the net can be anything, "NaN%" too, and rounding that ends the app. What is no number isn't
         * there, no box is wider than the screen, and no place is further outside than the screen is wide.
         */
        private fun Cue.withinReach(): Cue {
            fun Float.within(least: Float, most: Float) =
                if (isNaN() || this == Cue.DIMEN_UNSET) Cue.DIMEN_UNSET else coerceIn(least, most)
            return buildUpon().setPosition(position.within(-1f, 2f)).setSize(size.within(0f, 1f))
                .setLine(if (line.isNaN()) Cue.DIMEN_UNSET else line, lineType).build()
        }

        private fun Cue.isAtFraction() = line != Cue.DIMEN_UNSET && lineType == Cue.LINE_TYPE_FRACTION

        /**
         * What two cues have in common that would lie over each other: the third of the screen, and the place
         * sideways. A line without a place is at the bottom, in the middle.
         */
        private fun placeOf(cue: Cue): Any {
            val third: Any = when {
                cue.line == Cue.DIMEN_UNSET -> 2
                cue.lineType == Cue.LINE_TYPE_NUMBER -> if (cue.line < 0) 2 else "line ${cue.line}"
                else -> (cue.line * 3).toInt().coerceIn(0, 2)
            }
            val isCentred = cue.position == Cue.DIMEN_UNSET ||
                cue.position == 0.5f && cue.positionAnchor != Cue.ANCHOR_TYPE_START && cue.positionAnchor != Cue.ANCHOR_TYPE_END
            return third to if (isCentred) null else cue.positionAnchor to (cue.position * 1000).toInt()
        }
    }
}
