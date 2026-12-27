package dev.akash.skyplayer.subtitles

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Typeface
import android.text.Layout
import android.text.Layout.Alignment
import android.text.SpannableString
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.style.BackgroundColorSpan
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.view.View.MeasureSpec.EXACTLY
import android.view.View.MeasureSpec.makeMeasureSpec
import android.view.ViewGroup
import androidx.media3.common.text.Cue
import androidx.media3.ui.CaptionStyleCompat
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.cs3.OutlineSpan
import dev.akash.skyplayer.cs3.RoundedBackgroundColorSpan
import dev.akash.skyplayer.pigeon.SubtitleAlignmentMessage
import dev.akash.skyplayer.pigeon.SubtitleEdgeMessage
import dev.akash.skyplayer.pigeon.SubtitleStyleMessage
import java.text.Bidi
import java.util.Locale
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** On a television of 1920 × 1080 with two pixels to a logical one, drawn by Android's own code. */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w960dp-h540dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class SubtitleLookTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()

    /** Without the box, which nearly all of these have no use for, and with a line round the letters. */
    private val plain = DEFAULT_STYLE.copy(edge = SubtitleEdgeMessage.OUTLINE, backgroundArgb = 0)
    private val layer = SubtitleLayer(context).apply {
        style = plain
        sized(1920, 1080)
    }

    private fun SubtitleLayer.sized(width: Int, height: Int) {
        measure(makeMeasureSpec(width, EXACTLY), makeMeasureSpec(height, EXACTLY))
        layout(0, 0, width, height)
    }

    private fun look(style: SubtitleStyleMessage = plain, inset: Double = 0.0, pictureRatio: Float = 0f) =
        SubtitleLook(context.resources.displayMetrics, 1920, 1080, style, inset, pictureRatio)

    private fun cue(text: CharSequence, place: Cue.Builder.() -> Unit = {}) = Cue.Builder().setText(text).apply(place).build()

    private val sign: Cue.Builder.() -> Unit = {
        setLine(0.05f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_START)
        setPosition(0.5f).setPositionAnchor(Cue.ANCHOR_TYPE_MIDDLE)
    }

    /** What [cues] leave on an empty picture: the first and last row and column with a colour in it. */
    private data class Marks(val left: Int, val top: Int, val right: Int, val bottom: Int)

    /** The last two, for tests that compare them. Java doesn't count their 8 MB each, and wouldn't free thousands of them. */
    private val pictures = ArrayDeque<Bitmap>()

    @After
    fun freePictures() = pictures.forEach(Bitmap::recycle)

    private fun drawn(layer: SubtitleLayer = this.layer): Bitmap {
        layer.sized(layer.width, layer.height)
        if (pictures.size == 2) pictures.removeFirst().recycle()
        val picture = Bitmap.createBitmap(layer.width, layer.height, Bitmap.Config.ARGB_8888).also(pictures::add)
        val canvas = Canvas(picture)
        layer.draw(canvas)
        // It would keep the picture's memory as long as it lies about itself.
        canvas.setBitmap(null)
        return picture
    }

    private fun Bitmap.marks(fromRow: Int = 0, toRow: Int = height, isMark: (Int) -> Boolean = { Color.alpha(it) > 60 }): Marks? {
        val row = IntArray(width)
        var marks: Marks? = null
        for (y in fromRow until toRow) {
            getPixels(row, 0, width, 0, y, width, 1)
            val first = row.indexOfFirst(isMark)
            if (first < 0) continue
            val last = row.indexOfLast(isMark)
            marks = Marks(minOf(first, marks?.left ?: first), marks?.top ?: y, maxOf(last, marks?.right ?: last), y)
        }
        return marks
    }

    // What the viewer sets.

    @Test
    fun `every field of the style arrives`() {
        val style = plain.copy(textArgb = 0x80FFFF00, windowArgb = 0xFF112233, edgeArgb = 0xFF445566, backgroundArgb = 0x99000000)
        val caption = look(style).caption
        assertEquals(0x80FFFF00.toInt(), caption.foregroundColor)
        assertEquals(0xFF112233.toInt(), caption.windowColor)
        assertEquals(0xFF445566.toInt(), caption.edgeColor)
        assertEquals(0x99000000.toInt(), caption.backgroundColor)
        assertEquals(Typeface.create("serif", Typeface.BOLD_ITALIC), look(plain.copy(fontFamily = "serif", bold = true, italic = true)).caption.typeface)
        assertEquals(Typeface.SANS_SERIF, look().caption.typeface)
        assertEquals(50f, look().textPx, 0.01f)
        assertEquals(75f, look(plain.copy(fontScale = 1.5)).textPx, 0.01f)
        val edges = mapOf(
            SubtitleEdgeMessage.NONE to CaptionStyleCompat.EDGE_TYPE_NONE,
            SubtitleEdgeMessage.OUTLINE to CaptionStyleCompat.EDGE_TYPE_OUTLINE,
            SubtitleEdgeMessage.DROP_SHADOW to CaptionStyleCompat.EDGE_TYPE_DROP_SHADOW,
            SubtitleEdgeMessage.RAISED to CaptionStyleCompat.EDGE_TYPE_RAISED,
            SubtitleEdgeMessage.DEPRESSED to CaptionStyleCompat.EDGE_TYPE_DEPRESSED,
        )
        for ((edge, expected) in edges) assertEquals(edge.name, expected, look(plain.copy(edge = edge)).caption.edgeType)
        assertEquals(CaptionStyleCompat.EDGE_TYPE_NONE, look(plain.copy(edgeSize = 0.0)).caption.edgeType)
    }

    @Test
    fun `the outline is as thick as was asked for, in logical pixels`() {
        val spans = look(plain.copy(edgeSize = 3.0)).dress(listOf(cue("Hi"))).single().spans<OutlineSpan>()
        assertEquals(6f, spans.single().widthPx, 0.01f)
        layer.show(listOf(cue("H")))
        val thin = drawn().marks()!!
        layer.style = plain.copy(edgeSize = 10.0)
        val thick = drawn().marks()!!
        // Half of the line lies outside of the letter: 10 px of it now, 2 px before.
        assertEquals(8, thin.left - thick.left)
    }

    private inline fun <reified T : Any> Cue.spans(): List<T> =
        (text as? Spanned)?.getSpans(0, text!!.length, T::class.java)?.toList().orEmpty()

    // The file's own look against the viewer's.

    @Test
    fun `a file's colours, letters and sizes go, and its places and italics stay`() {
        val words = SpannableString("Red and leaning").apply {
            setSpan(ForegroundColorSpan(Color.RED), 0, 3, 0)
            setSpan(BackgroundColorSpan(Color.BLUE), 0, 3, 0)
            setSpan(StyleSpan(Typeface.BOLD), 0, 7, 0)
            setSpan(StyleSpan(Typeface.BOLD_ITALIC), 8, 15, 0)
        }
        val dressed = look().dress(listOf(cue(words) { sign(); setTextSize(0.2f, Cue.TEXT_SIZE_TYPE_FRACTIONAL) })).single()
        assertEquals("Red and leaning", dressed.text.toString())
        assertEquals(1, dressed.spans<OutlineSpan>().size)
        assertEquals(listOf("leaning"), dressed.italics())
        assertEquals(2, dressed.spans<Any>().size)
        assertEquals(Cue.TYPE_UNSET, dressed.textSizeType)
        assertEquals(Cue.ANCHOR_TYPE_START, dressed.lineAnchor)
        assertEquals(0.5f, dressed.position, 0f)
    }

    @Test
    fun `an alignment of the viewer's wins sideways only, for scripts that run the other way too`() {
        val left = look(plain.copy(alignment = SubtitleAlignmentMessage.LEFT))
        for (text in listOf("Hello", "שלום")) {
            val dressed = left.dress(listOf(cue(text, sign))).single()
            assertEquals(Cue.ANCHOR_TYPE_START to 0.05f, dressed.positionAnchor to dressed.position)
            assertEquals(Cue.ANCHOR_TYPE_START, dressed.lineAnchor)
        }
        layer.style = plain.copy(alignment = SubtitleAlignmentMessage.RIGHT)
        layer.show(listOf(cue("Hello") { setSize(1f) }))
        val marks = drawn().marks()!!
        assertTrue("$marks", marks.left > 1500 && marks.right in 1750..1830)
    }

    /** Media3 lays lines out by the language of the device, once there is one of these scripts in them. */
    private fun inEachLanguage(test: (String) -> Unit) {
        val own = Locale.getDefault()
        try {
            for (language in listOf("en", "ar")) {
                Locale.setDefault(Locale.forLanguageTag(language))
                test(language)
            }
        } finally {
            Locale.setDefault(own)
        }
    }

    /** What is drawn of the first line of two, and of the second. */
    private fun twoLines(): Pair<Marks, Marks> {
        val picture = drawn()
        val all = picture.marks()!!
        val middle = (all.top + all.bottom) / 2
        return picture.marks(all.top, middle)!! to picture.marks(middle, all.bottom + 1)!!
    }

    @Test
    fun `each of two lines stands at the viewer's side`() = inEachLanguage { language ->
        // No letter's foot may reach into the line below.
        for (text in listOf("Abcdefhiklmnor\nAb", "אבגדהוזחטיכלמנ\nאב", "Abcdefhiklmnor\nאב")) for (side in SubtitleAlignmentMessage.entries) {
            layer.style = plain.copy(edge = SubtitleEdgeMessage.NONE, alignment = side)
            layer.show(listOf(cue(text)))
            val (long, short) = twoLines()
            val what = "$text, $side, $language: $long, $short"
            when (side) {
                SubtitleAlignmentMessage.LEFT -> assertEquals(what, long.left.toFloat(), short.left.toFloat(), 12f)
                SubtitleAlignmentMessage.CENTER -> assertEquals(what, long.left + long.right.toFloat(), short.left + short.right.toFloat(), 24f)
                SubtitleAlignmentMessage.RIGHT -> assertEquals(what, long.right.toFloat(), short.right.toFloat(), 12f)
            }
        }
    }

    @Test
    fun `a line that is read from right to left ends at its left`() = inEachLanguage { language ->
        layer.style = plain.copy(edge = SubtitleEdgeMessage.NONE)
        val lines = listOf(
            "אבגדה" to true, "Abcdefg" to false, "كلال" to true,
            // A mark of the file's own before the first letter holds for the whole line, or for its first word.
            "\u202BAbcdefg" to true, "\u2067Abcdefg" to true, "\u202Aאבגדה" to false,
            "\u202BAbcd אבגדה\u202C" to true, "\u202BAbcd \u202Aאב\u202C Efgh\u202C" to true, "\u2068אבגדה\u2069" to true,
            "\u2068Abcd\u2069 אבגדה" to true, "\u2066Abcd\u2069 אבגדה" to true, "\u202A1969\u202C אבגדה" to true,
            "\u2067אבגדה\u2069 Abcd" to false, "\u202B1969\u202C Abcd" to false,
        )
        for ((text, endsAtTheLeft) in lines.map { (word, atTheLeft) -> "$word......." to atTheLeft }) {
            layer.show(listOf(cue(text)))
            val picture = drawn()
            val all = picture.marks()!!
            // The dots are at the foot of the line only, and these letters all reach to its top.
            val letters = picture.marks(all.top, all.top + (all.bottom - all.top) / 3)!!
            val (left, right) = letters.left - all.left to all.right - letters.right
            assertEquals("$text, $language: $letters of $all", endsAtTheLeft, left > right)
        }
    }

    /**
     * A number or a foreign word behind the break stands where it would in a line of its own. Android has it elsewhere, in
     * the marks that Media3 puts around such a line, up to Android 15.
     */
    @Test
    @Config(sdk = [34, 36])
    fun `a line that is too long for the screen is read on in the right order`() = inEachLanguage { language ->
        fun shown(text: String, place: Cue.Builder.() -> Unit = {}): Bitmap {
            layer.show(listOf(cue(text, place)))
            return drawn()
        }
        val half: Cue.Builder.() -> Unit = { setSize(0.5f).setPosition(0.5f).setPositionAnchor(Cue.ANCHOR_TYPE_MIDDLE) }
        /** So many of [word] as almost fill [room], and then [rest], which begins with a long word: as one line, and as two. */
        fun longLine(word: String, rest: String, room: Int): Pair<String, String> {
            val line = generateSequence(word) { "$it $word" }.first { shown(it).marks()!!.run { right - left } > room * 0.85 }
            return "$line ${rest.removePrefix(FROM_THE_RIGHT)}" to "$line\n$rest"
        }
        val lines = listOf(
            "שלום" to "אבגדהוזחטיכלמנסעפצ 1969 מאז... 12 כן",
            "مرحبا" to "نعمنعمنعمنعمنعمنعم NASA و Apollo 11 هناك",
            // By itself it would be a line from the left.
            "שלום" to "${FROM_THE_RIGHT}ABCDEFGHIJKLMNOP אב 12 גד",
            "Hello" to "Abcdefghijklmnopqr שלום 1969 אב, and 12",
        )
        layer.style = plain
        val long = lines.map { (word, rest) -> longLine(word, rest, room = 1920) to longLine(word, rest, room = 960) }
        for (style in listOf(plain, plain.copy(backgroundArgb = 0xFF0000FF, backgroundRadius = 4.0))) {
            layer.style = style
            for ((whole, inHalf) in long) {
                assertTrue("${whole.first}, $language", shown(whole.first).sameAs(shown(whole.second)))
                assertTrue("${inHalf.first} in half of the room, $language", shown(inHalf.first, half).sameAs(shown(inHalf.second, half)))
            }
        }
    }

    /**
     * Where foreign words go on over a break, a full stop or a number between them stands as in the whole line. In a line of
     * its own it would go to the other end of its row.
     */
    @Test
    @Config(sdk = [34, 36])
    fun `a row that ends between foreign words has everything in the right order`() = inEachLanguage { language ->
        layer.style = plain
        val lines = listOf(
            "אתמול בלילה ראינו את Mr. & Mrs. Smith (2005), ואחר כך את New York, New York! What? No! 12:30, 50% אבל לא עד הסוף.",
            "He said: שלום, שלום! לא, 1969... מה? כן, 12:30! and left. Then he came back, אמר (לי) \"כן!\" and that was all of it.",
            "شاهدنا البارحة فيلم Mr. & Mrs. Smith (2005)، ثم فيلم New York, New York! What? No! في سنة 2010-2015 أو 11:30 تقريبا.",
            "\u202BNetflix מציגה: Mr. & Mrs. Smith, 1969, New York, New York! ואחר כך עוד סרט אחד ארוך מאוד, 3-D, 50%, $20.\u202C",
            // Titles in marks of their own, which begin in one row and end in the next.
            "אתמול בלילה ראינו את \u202AI love you, my dear. And then I left.\u202C למה? אמר לי, \u202AWhat? No! New York!\u202C נהדר!",
            "אתמול בלילה ראינו את \u2066I love you, my dear. And then I left.\u2069 למה? אמר לי, \u2068What? No! New York!\u2069 נהדר!",
            // The end of the first title says nothing of the number behind the second.
            "אתמול בלילה ראינו את \u2066What? No!\u2069 \u2066Big Buck Bunny\u2069 1969, וגם \u2066What? No!\u2069 \u2066Sintel\u2069 11:30 למה?",
            // What stands behind the end of the line's own mark goes by the device's language in Media3.
            "\u202Bאתמול בלילה ראינו את Big Buck Bunny, ואחר כך עוד סרט אחד ארוך מאוד, וזה היה נהדר\u202C...",
        )
        assertInOrder(lines, language)
    }

    /**
     * A title goes by its own first letter, whatever its second row begins with. Android 14 has a fault of its own where a
     * word from the right is in a title from the left, and that in a line from the right.
     */
    @Test
    fun `a title with a word of the line's language goes on over a break as it has begun`() = inEachLanguage { language ->
        layer.style = plain
        assertInOrder(listOf("אתמול בלילה ראינו את \u2068What? No! שלום, New York! שלום, Mr. Smith!\u2069 נהדר, אמר לי כל הסרט!"), language)
    }

    /** For every place where a row may end, the same as by Unicode's rules for the whole line. */
    private fun assertInOrder(lines: List<String>, language: String) {
        var breaks = 0
        for (width in 500..1_900 step 50) {
            layer.sized(width, 1080)
            for (line in lines) {
                val layout = laidOut(line)
                val letters = line.indices.filter { line[it].isSeen() }
                var next = 0
                for (row in 0..<layout.lineCount) {
                    val shown = layout.letters(row)
                    if (shown.isEmpty()) continue
                    val here = letters.subList(next, next + shown.length).also { next += shown.length }
                    if (next < letters.size) breaks++
                    assertEquals("$language, $width wide, row $row of $line", line.inOrder(here.first(), here.last() + 1), shown)
                }
                assertEquals(letters.size, next)
            }
        }
        assertTrue("$breaks", breaks > 20 * lines.size)
    }

    private fun Char.isSeen() = !isWhitespace() && this !in MARKS

    /** The letters of a [row] from the left to the right, as Android has laid it out. */
    private fun Layout.letters(row: Int): String {
        val directions = getLineDirections(row)
        val runs = directions.javaClass.getDeclaredField("mDirections").also { it.isAccessible = true }.get(directions) as IntArray
        val letters = text.substring(getLineStart(row), getLineEnd(row))
        val parts = runs.toList().chunked(2).filter { (from) -> from < letters.length }.map { (from, how) ->
            // The length, and above that the level. An odd one runs from the right.
            val part = letters.substring(from, minOf(letters.length, from + (how and 0x3ffffff)))
            if (how ushr 26 and 1 == 1) part.backwards() else part
        }
        return (if (getParagraphDirection(row) < 0) parts.asReversed() else parts).joinToString("").filter { it.isSeen() }
    }

    /** The same by Unicode's rules, for the part of a line that a row shows. */
    private fun String.inOrder(from: Int, to: Int): String {
        val row = Bidi(this, Bidi.DIRECTION_DEFAULT_LEFT_TO_RIGHT).createLineBidi(from, to)
        val letters = Array<Any>(to - from) { this[from + it] }
        Bidi.reorderVisually(ByteArray(letters.size) { row.getLevelAt(it).toByte() }, 0, letters, 0, letters.size)
        return letters.joinToString("").filter { it.isSeen() }
    }

    /** By the letter: [reversed] keeps the two halves of one together. */
    private fun String.backwards() = String(CharArray(length) { this[length - 1 - it] })

    /** What Media3 has laid out for a text: with its marks, and the styles where it has put them. */
    private fun laidOut(text: CharSequence, place: Cue.Builder.() -> Unit = {}): StaticLayout {
        layer.show(listOf(cue(text, place)))
        drawn()
        fun Any.field(name: String): Any = javaClass.getDeclaredField(name).also { it.isAccessible = true }.get(this)!!
        val painters = (layer.getChildAt(0) as ViewGroup).getChildAt(0).field("painters") as List<*>
        return painters.first()!!.field("textLayout") as StaticLayout
    }

    private val mixedLines = listOf(
        "אתמול ראינו את Big Buck Bunny בפעם ה-3, ואחר כך דיברנו עליו עם Ton Roosendaal עד 23:45 בלילה, וזה היה נהדר!",
        "Netflix מציגה סרט חדש של הבמאי המפורסם מאוד סטיבן שפילברג Steven Spielberg and his friends",
        "\u202BNetflix מציגה סרט חדש של הבמאי המפורסם מאוד סטיבן שפילברג Steven Spielberg and his friends",
        "One and two\nשלוש 3\n\nNASA: לא!\nand the last",
        "شاهدنا فيلم Sintel في مدينة Durian Open سنة 2010 مع 3 أصدقاء، ثم قرأنا عنه في موقع Blender Foundation حتى الساعة 11:30 مساءً.\nنعم",
    )

    /** It takes it that a line gets two marks or none, and moves the styles by that. */
    @Test
    fun `every letter keeps its style within Media3's marks`() = inEachLanguage { language ->
        layer.style = plain.copy(edgeSize = 6.0, backgroundArgb = 0xFF0000FF, backgroundRadius = 4.0)
        fun CharSequence.letters() = indices.filter { this[it].isSeen() }
        for (text in mixedLines) for (italics in listOf(0..<text.length, 20..<text.length - 2, 5..<9)) {
            val words = SpannableString(text).apply { setSpan(StyleSpan(Typeface.ITALIC), italics.first, italics.last + 1, 0) }
            val drawn = laidOut(words).text as Spanned
            val letters = drawn.letters()
            val what = "$text, italic in $italics, $language"
            assertEquals(what, text.letters().map { text[it] }, letters.map { drawn[it] })
            fun <T> with(style: Class<T>) = letters.map { drawn.getSpans(it, it + 1, style).size }
            assertEquals("$what: leans", text.letters().map { if (it in italics) 1 else 0 }, with(StyleSpan::class.java))
            assertEquals("$what: outline", letters.map { 1 }, with(OutlineSpan::class.java))
            assertEquals("$what: box", letters.map { 1 }, with(RoundedBackgroundColorSpan::class.java))
        }
    }

    /** It lays a text out twice, and the second time a place at the side leaves it less room. */
    @Test
    fun `a row isn't broken once more, wherever the text stands`() = inEachLanguage { language ->
        val places = mapOf<String, Cue.Builder.() -> Unit>(
            "nowhere" to {},
            "from 0.3 on" to { setPosition(0.3f).setPositionAnchor(Cue.ANCHOR_TYPE_START) },
            "from 0.6 on, without an anchor" to { setPosition(0.6f) },
            "around 0.7" to { setPosition(0.7f).setPositionAnchor(Cue.ANCHOR_TYPE_MIDDLE) },
            "around 0.3" to { setPosition(0.3f).setPositionAnchor(Cue.ANCHOR_TYPE_MIDDLE) },
            "up to 0.6" to { setPosition(0.6f).setPositionAnchor(Cue.ANCHOR_TYPE_END) },
            "half as wide, from 0.4 on" to { setSize(0.5f).setPosition(0.4f).setPositionAnchor(Cue.ANCHOR_TYPE_START) },
        )
        val rooms = (1_000..1_900 step 225).map { it to SideInsets.NONE } +
            listOf(1_900 to SideInsets(0.0, 0.4), 1_900 to SideInsets(0.35, 0.0), 1_675 to SideInsets(0.1, 0.25))
        for ((width, covered) in rooms) {
            layer.sized(width, 1080)
            layer.sideInsets = covered
            val free = width * (1 - covered.left - covered.right)
            for (side in listOf(null, SubtitleAlignmentMessage.LEFT, SubtitleAlignmentMessage.RIGHT)) {
                layer.style = plain.copy(alignment = side)
                for ((name, place) in places) for (text in mixedLines) {
                    val layout = laidOut(text, place)
                    val rows = layout.text.split('\n')
                    assertEquals("$text, $name, $side, $width wide, $covered, $language: $rows", rows.size, layout.lineCount)
                    // Else there is nothing to see here.
                    if (free < 1_500 && text.length > 80) assertTrue("$rows", rows.size > text.count { it == '\n' } + 1)
                }
            }
        }
        layer.sideInsets = SideInsets.NONE
    }

    @Test
    fun `every row of a line is read the way that the line is`() {
        for ((text, way) in mixedLines.take(3) zip listOf('\u202B', '\u202A', '\u202B')) {
            val rows = SubtitleLook(context.resources.displayMetrics, 900, 1080, plain, 0.0, 0f).dress(listOf(cue(text))).single().text!!.split('\n')
            assertTrue("$rows", rows.size > 1)
            for (row in rows) assertEquals("$rows", way, row[1])
        }
    }

    @Test
    fun `italics over the end of a line are drawn, for scripts that run the other way too`() = inEachLanguage { language ->
        for (text in listOf("שלום\n<אב\n>בג", "שלום\n<אבגדה\n>בג", "<שלום\nאב\n>בג", "Hello\n<ab\n>cd", "مرحبا\nنعم <لا\n>طيب", "שלום\r\n<אב\r\n>בג")) {
            val words = SpannableStringBuilder(text)
            val from = words.indexOf('<').also { words.delete(it, it + 1) }
            val to = words.indexOf('>').also { words.delete(it, it + 1) }
            words.setSpan(StyleSpan(Typeface.ITALIC), from, to, 0)
            val laidOut = laidOut(words).text as Spanned
            assertTrue("$text, $language", drawn().marks() != null)
            val lines = words.substring(from, to).split("\r\n", "\n").filter { it.isNotEmpty() }
            assertEquals("$text, $language", lines, laidOut.italics().map { it.filter { letter -> letter !in MARKS } })
        }
    }

    @Test
    fun `a place written into the words is taken, and isn't shown`() {
        val dressed = look().dress(listOf(cue("{\\an8}Sign"), cue("Line"), cue("{\\AN8}{\\an1}"))).map { it.text.toString() to it.lineAnchor }
        assertEquals(listOf("Sign" to Cue.ANCHOR_TYPE_START, "Line" to Cue.TYPE_UNSET), dressed)
    }

    @Test
    fun `lines at one place become one, each of them once, and a sign above stays by itself`() {
        val shadow = "Sign" to sign
        val dressed = look().dress(
            listOf(cue(shadow.first, shadow.second), cue("One\n"), cue("Two") { setLine(-1f, Cue.LINE_TYPE_NUMBER) }, cue(shadow.first, shadow.second),
                cue("  "), cue("Three") { setLine(0.92f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_END)
                    setPosition(0.5f).setPositionAnchor(Cue.ANCHOR_TYPE_MIDDLE) }),
        )
        assertEquals(listOf("Sign", "One\nTwo\nThree"), dressed.map { it.text.toString() })
    }

    @Test
    fun `italics stay with their words when places are taken out and lines are joined`() {
        val voice = SpannableString("{\\an8} From off the screen ").apply { setSpan(StyleSpan(Typeface.ITALIC), 0, length, 0) }
        val both = SpannableString("He says: no!").apply { setSpan(StyleSpan(Typeface.ITALIC), 9, 11, 0) }
        val dressed = look().dress(listOf(cue(voice), cue("Hello"), cue(both), cue("no!")))
        assertEquals(listOf("From off the screen", "Hello\nHe says: no!\nno!"), dressed.map { it.text.toString() })
        assertEquals(listOf(listOf("From off the screen"), listOf("no")), dressed.map { it.italics() })
    }

    /** The parts of a text that lean. */
    private fun Spanned.italics() = getSpans(0, length, StyleSpan::class.java).onEach { assertEquals(Typeface.ITALIC, it.style) }
        .map { substring(getSpanStart(it), getSpanEnd(it)) }

    private fun Cue.italics() = (text as Spanned).italics()

    @Test
    fun `letters of every script stay as they are`() {
        val words = "\u200Fשלום\u200F, e\u0301 \uD83D\uDC68\u200D\uD83D\uDC69\u200D\uD83D\uDC67 नमस्ते"
        // Around them stands which way they are read, and a mark at each end.
        assertEquals("\u200F\u202B$words\u202C\u200F", look().dress(listOf(cue(words))).single().text.toString())
    }

    @Test
    fun `italics in italics are said once for each line`() {
        val words = SpannableString("ab\n".repeat(400))
        repeat(500) { words.setSpan(StyleSpan(Typeface.ITALIC), it, words.length - it, 0) }
        val text = look().dress(listOf(cue(words))).single().text as Spanned
        val italics = text.getSpans(0, text.length, StyleSpan::class.java)
        assertTrue("${italics.size}", italics.size in 300..400)
    }

    @Test
    fun `however much there is to show, the main thread gets little of it`() {
        for (words in listOf(1, 100, 10_000)) {
            val dressed = look().dress(List(1000) { cue("$it ${"word ".repeat(words)}") })
            assertTrue("$words", dressed.sumOf { it.text!!.length } in MOST_LETTERS * 3 / 4..MOST_LETTERS)
        }
        // The marks of its rows come to that.
        inEachLanguage {
            val length = look().dress(listOf(cue("א\n".repeat(MOST_LETTERS)))).single().text!!.length
            assertTrue("$it: $length", length < 100 * MOST_LETTERS)
        }
    }

    @Test
    fun `nothing is made anew for a cue but its words`() {
        val look = look(plain.copy(backgroundArgb = 0xFF000000, backgroundRadius = 4.0))
        val (one, two) = List(2) { look.dress(listOf(cue("Hello"))).single() }
        assertSame(one.spans<OutlineSpan>().single(), two.spans<OutlineSpan>().single())
        assertSame(one.spans<RoundedBackgroundColorSpan>().single(), two.spans<RoundedBackgroundColorSpan>().single())
        // Media3 keeps its layout of a text that is the same as the last.
        assertEquals(one.text, two.text)
    }

    // Places.

    @Test
    fun `the larger of the viewer's gap and the controls' is below the text, and a sign above stays`() {
        layer.show(listOf(cue("Hxx", sign), cue("Hxx")))
        fun rows() = drawn().run { marks(0, 540)!!.top to marks(540)!!.bottom }
        val (sign, line) = rows()
        layer.bottomInset = 0.25
        // A quarter of the height in place of 8 %.
        assertEquals(sign to line - 184, rows())
        layer.style = plain.copy(bottomOffsetFraction = 0.18)
        assertEquals(sign to line - 184, rows())
        layer.bottomInset = 0.0
        assertEquals(sign to line - 108, rows())
    }

    @Test
    fun `a line that its file puts at the bottom rises with the gap as well`() {
        val bottom: Cue.Builder.() -> Unit = { setLine(0.95f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_END) }
        val middle: Cue.Builder.() -> Unit = { setLine(0.5f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_MIDDLE) }
        fun bottomOf(place: Cue.Builder.() -> Unit): Int {
            layer.show(listOf(cue("Hxx", place)))
            return drawn().marks()!!.bottom
        }
        val plainLine = bottomOf { }
        assertEquals(plainLine, bottomOf(bottom))
        val centre = bottomOf(middle)
        layer.bottomInset = 0.25
        assertEquals(plainLine - 184, bottomOf(bottom))
        assertEquals(centre.toFloat(), bottomOf(middle).toFloat(), 1f)
        layer.bottomInset = 0.0
        layer.style = plain.copy(bottomOffsetFraction = 0.0)
        // No lower than its file says: 5 % above the bottom.
        assertEquals(plainLine + (0.03 * 1080).toInt(), bottomOf(bottom))
    }

    @Test
    fun `the text stands in the middle of what is left beside a panel, as large, and breaks there`() {
        fun marksOf(words: String, place: Cue.Builder.() -> Unit = {}): Marks {
            layer.show(listOf(cue(words, place)))
            return drawn().marks()!!
        }
        val alone = marksOf("Hxx")
        // One line in the whole window, and too long for half of it.
        val long = generateSequence("word") { "$it word" }.first { line -> marksOf(line).let { it.right - it.left } > 1200 }
        val row = marksOf(long)
        for (sides in listOf(SideInsets(0.0, 0.5), SideInsets(0.5, 0.0))) {
            layer.sideInsets = sides
            // Up to what covers a side, and to the rim at the other.
            val from = maxOf((1920 * sides.left).toInt(), 96)
            val end = minOf((1920 * (1 - sides.right)).toInt(), 1824)
            val beside = marksOf("Hxx")
            assertEquals("$sides", alone.copy(left = beside.left, right = beside.right), beside)
            assertEquals("$sides", alone.right - alone.left, beside.right - beside.left)
            assertEquals("$sides", (from + end) / 2f, (beside.left + beside.right) / 2f, 3f)
            val broken = marksOf(long)
            assertTrue("$sides", broken.left >= from && broken.right < end)
            assertTrue("$sides", broken.bottom - broken.top > 2 * (row.bottom - row.top) - 10)
            // One that its file puts at a side, too.
            val aside = marksOf("Hxx") { setPosition(0.95f).setPositionAnchor(Cue.ANCHOR_TYPE_END) }
            assertEquals("$sides", minOf(1920 * sides.left.toFloat() + 912, 1824f), aside.right.toFloat(), 12f)
        }
        layer.sideInsets = SideInsets.NONE
        assertEquals(alone, marksOf("Hxx"))
        // Nobody covers all of a window, and it does no harm.
        layer.sideInsets = SideInsets(5.0, Double.NaN)
        drawn()
        layer.sideInsets = SideInsets(0.7, 0.7)
        drawn()
    }

    private fun SubtitleLayer.marksOf(cue: Cue): Marks {
        show(listOf(cue))
        return drawn(this).marks()!!
    }

    private val sharp = plain.copy(edge = SubtitleEdgeMessage.NONE)
    private val short = "Hxx"
    private val long = generateSequence("word") { "$it word" }.first { it.length > 220 }

    /** One that lets a text go up to the edge of the screen. */
    private val bare = SubtitleLayer(context, rim = 0.0).apply {
        style = sharp
        sized(1920, 1080)
    }

    /** An H and a d leave a pixel or two of their own room free. */
    private fun assertClear(name: String, marks: Marks) = assertTrue("$name: $marks", marks.left >= 95 && marks.right <= 1825)

    /** 5 % at each side: Android asks for it on a TV, and on a phone a line from edge to edge is hard to read. */
    @Test
    fun `no row comes near the edge, whatever its file and the viewer say`() {
        // A row as long as it can be.
        val full = generateSequence("i") { "${it}i" }.takeWhile { bare.marksOf(cue(it)).run { right - left < 1880 && bottom - top < 80 } }.last()
        for (side in listOf(null) + SubtitleAlignmentMessage.entries) {
            for (one in listOf(bare, layer)) one.style = sharp.copy(alignment = side)
            for (words in listOf(long, full, "\u05E9\u05DC\u05D5\u05DD ".repeat(50).trim())) {
                assertClear("$side", layer.marksOf(cue(words)))
                assertClear("$side", layer.marksOf(cue("{\\an9}$words")))
            }
            assertTrue("it would", bare.marksOf(cue(full)).run { left < 95 || right > 1825 })
            // Whoever is clear of it stays: in the middle, or where the viewer has put it.
            assertEquals("$side", bare.marksOf(cue(short)).left.toFloat(), layer.marksOf(cue(short)).left.toFloat(), 1f)
        }
    }

    /** A phone of 411 × 914 logical pixels, and 37 letters: a film's line has up to 42. */
    @Test
    @Config(qualifiers = "w411dp-h914dp-420dpi")
    fun `on a phone held upright a long line stays clear of both edges and goes on below`() {
        layer.sized(1080, 2400)
        val row = layer.marksOf(cue(short))
        val line = layer.marksOf(cue("We should have been home before dark."))
        assertTrue("$line", line.left >= 53 && line.right <= 1027)
        assertTrue("$line is of two rows, one is $row", line.bottom - line.top > 1.5 * (row.bottom - row.top))
    }

    /** "position:NaN%" in a file from the net is enough: whoever rounds that ends the app. */
    @Test
    fun `no number in a file ends the app, and a text with none for its place is seen`() {
        layer.style = sharp
        val odd = listOf(Float.NaN, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY, 1e30f, -1e30f)
        val anchors = listOf(Cue.ANCHOR_TYPE_START, Cue.ANCHOR_TYPE_MIDDLE, Cue.ANCHOR_TYPE_END)
        for (one in listOf(bare, layer)) for (words in listOf(short, long, "\u05E9\u05DC\u05D5\u05DD ".repeat(50).trim())) {
            for (number in odd) for (anchor in anchors) {
                val placed = cue(words).buildUpon().setPosition(number).setPositionAnchor(anchor)
                for (size in odd + 1f) {
                    one.show(listOf(placed.setSize(size).setLine(number, Cue.LINE_TYPE_FRACTION).build()))
                    drawn(one)
                }
            }
            val none = cue(words).buildUpon().setPosition(Float.NaN).setSize(Float.NaN).setLine(Float.NaN, Cue.LINE_TYPE_FRACTION)
            assertEquals(one.marksOf(cue(words)), one.marksOf(none.build()))
        }
    }

    /**
     * Each place that a file may name: where it says that the text begins, ends or has its middle, how wide its box is, and where
     * in that box the text stands.
     */
    @Test
    fun `a place that its file names stays, and a text in the rim moves as far as it has to`() {
        layer.style = sharp
        var stay = 0
        var move = 0
        for (words in listOf(short, long.take(40), "\u05E9\u05DC\u05D5\u05DD \u05E2\u05D5\u05DC\u05DD")) for (position in listOf(0f, 0.3f, 0.5f, 0.97f)) {
            for (anchor in listOf(Cue.ANCHOR_TYPE_START, Cue.ANCHOR_TYPE_MIDDLE, Cue.ANCHOR_TYPE_END)) {
                for (size in listOf(Cue.DIMEN_UNSET, 0.35f, 0.5f, 1f)) for (alignment in listOf(null) + Alignment.entries) {
                    val placed = cue(words) {
                        setPosition(position).setPositionAnchor(anchor).setSize(size).setTextAlignment(alignment)
                        setLine(0.5f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_END)
                    }
                    val name = "${words.length} letters at $position, $anchor, $size wide, $alignment"
                    // Media3 keeps 6 pixels free on each side of the words, and room for the space behind a row. At the left that
                    // can't be in the rim: words in the middle of their box move by half of it, those at its far side by all.
                    val isInMiddle = alignment == null || alignment == Alignment.ALIGN_CENTER
                    val free = if (isInMiddle) 13 else if (alignment.name in listOf("ALIGN_NORMAL", "ALIGN_LEFT")) 0 else 25
                    // Nothing of it is on the screen, with or without a rim.
                    bare.show(listOf(placed))
                    val before = drawn(bare).marks() ?: continue
                    val marks = layer.marksOf(placed)
                    assertClear(name, marks)
                    // As its file has it. Without a rim the edge of the screen may break it anew.
                    val whole = bare.marksOf(placed.buildUpon().setPosition(0f).setPositionAnchor(Cue.ANCHOR_TYPE_START).build())
                    val isBroken = before.bottom - before.top > whole.bottom - whole.top
                    // A letter leaves some of its own room free, too: up to 4 pixels.
                    val isClear = !isBroken && before.left >= 100 + free && before.right < 1820
                    if (isClear) stay++ else move++
                    val broad = whole.right - whole.left
                    assertEquals("$name: as many rows, as high up", whole.top to whole.bottom, marks.top to marks.bottom)
                    assertEquals("$name: as wide", broad.toFloat(), marks.right - marks.left.toFloat(), 1f)
                    // It may have had room enough where it was.
                    if (isBroken && marks.left < before.right && marks.right > before.left) continue
                    val isAtLeft = !isBroken && before.left < 100 + free
                    val expected = if (isBroken) 1824 - broad else before.left.coerceAtMost(1824 - broad).coerceAtLeast(96)
                    val further = if (isClear) 2 else if (isAtLeft) 5 + free else if (isInMiddle) 5 + free / 2 else 5
                    assertEquals("$name: $before", expected.toFloat(), marks.left.toFloat(), further.toFloat())
                }
            }
        }
        assertTrue("$stay stay, $move move", stay > 50 && move > 50)
    }

    @Test
    fun `beside a panel the text keeps clear of the other edge, and a picture only of the panel`() {
        layer.style = sharp
        val bitmap = Bitmap.createBitmap(20, 10, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.WHITE) }
        val picture = Cue.Builder().setBitmap(bitmap).setPosition(0f).setPositionAnchor(Cue.ANCHOR_TYPE_START)
            .setLine(0.5f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_START).setSize(1f).setBitmapHeight(0.1f).build()
        assertEquals(Marks(0, 540, 1919, 647), layer.marksOf(picture))
        val sides = SideInsets(0.0, 0.3)
        for (one in listOf(bare, layer)) one.sideInsets = sides
        // As wide as what is left, up to the edge of the screen, and its middle is as high up as before.
        assertEquals(Marks(0, 556, 1343, 631), layer.marksOf(picture))
        assertEquals(bare.marksOf(picture), layer.marksOf(picture))
        val row = layer.marksOf(cue(long))
        assertTrue("$row", row.left >= 95 && row.right <= 1344)
        // Its place is a part of what the panel leaves free, as ever.
        val aside = cue(short) { setPosition(0.5f).setPositionAnchor(Cue.ANCHOR_TYPE_START) }
        assertEquals(bare.marksOf(aside).left.toFloat(), layer.marksOf(aside).left.toFloat(), 1f)
        val atPanel = cue(short) { setPosition(1f).setPositionAnchor(Cue.ANCHOR_TYPE_END) }
        assertEquals(bare.marksOf(atPanel).right.toFloat(), layer.marksOf(atPanel).right.toFloat(), 1f)
    }

    @Test
    fun `a picture keeps its place and its size, and makes way for the controls and what covers a side`() {
        val bitmap = Bitmap.createBitmap(20, 10, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.WHITE) }
        fun picture(line: Float) = Cue.Builder().setBitmap(bitmap).setPosition(0.4f).setPositionAnchor(Cue.ANCHOR_TYPE_START)
            .setLine(line, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_START).setSize(0.2f).setBitmapHeight(0.1f).build()
        layer.show(listOf(picture(0.1f), picture(0.85f)))
        fun places() = drawn().run { listOf(marks(0, 540), marks(540)) }
        val top = Marks(768, 108, 1151, 215)
        assertEquals(listOf(top, Marks(768, 918, 1151, 1025)), places())
        layer.bottomInset = 0.25
        assertEquals(listOf(top, Marks(768, 702, 1151, 809)), places())
        // The whole film's 1920 into 960: half as large, and each at the edge that it is at.
        layer.sideInsets = SideInsets(0.0, 0.5)
        assertEquals(listOf(Marks(384, 54, 575, 107), Marks(384, 756, 575, 809)), places())
        layer.bottomInset = 0.0
        assertEquals(listOf(Marks(384, 54, 575, 107), Marks(384, 999, 575, 1052)), places())
        layer.sideInsets = SideInsets(0.5, 0.0)
        assertEquals(listOf(Marks(1344, 54, 1535, 107), Marks(1344, 999, 1535, 1052)), places())
        layer.sideInsets = SideInsets.NONE
        assertEquals(listOf(top, Marks(768, 918, 1151, 1025)), places())
        // In a window of another shape it stays where the film's own picture is.
        layer.bottomInset = 0.0
        layer.pictureRatio = 16f / 9
        layer.sized(1080, 1920)
        layer.show(listOf(picture(0.85f)))
        val film = pictureBox(1080f, 1920f, 16f / 9)
        val marks = drawn().marks()!!
        assertEquals(film.top + 0.85f * film.height, marks.top.toFloat(), 1.5f)
        assertEquals(0.1f * film.height, (marks.bottom - marks.top + 1).toFloat(), 1.5f)
        assertEquals(432, marks.left)
    }

    @Test
    fun `a disc's subtitles keep their shape in a film whose bars were cut off`() {
        val bitmap = Bitmap.createBitmap(384, 108, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.WHITE) }
        val line = Cue.Builder().setBitmap(bitmap).setPosition(0.4f).setPositionAnchor(Cue.ANCHOR_TYPE_START)
            .setLine(0.85f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_START).setSize(0.2f).setBitmapHeight(0.1f).build()
        layer.pictureRatio = 1920f / 800
        layer.show(listOf(line))
        // In the bar, where the disc has it. It was drawn for the whole screen.
        assertEquals(Marks(768, 918, 1151, 1025), drawn().marks())
        layer.sized(1080, 1920)
        val marks = drawn().marks()!!
        assertEquals(384f / 108, (marks.right - marks.left + 1f) / (marks.bottom - marks.top + 1), 0.1f)
        // Below a film that fills the window it would be cut off.
        layer.sized(1920, 800)
        assertEquals(Marks(768, 692, 1151, 799), drawn().marks())
    }

    @Test
    fun `the size of the text follows a window that changes`() {
        layer.show(listOf(cue("H")))
        val large = drawn().marks()!!
        layer.sized(480, 270)
        val small = drawn().marks()!!
        val ratio = (small.bottom - small.top).toFloat() / (large.bottom - large.top)
        assertEquals(smallWindowScale(240f, 135f), ratio, 0.06f)
        assertTrue(small.bottom < 270 * 0.92f)
    }

    // The box behind the text.

    @Test
    fun `the box with round corners is drawn once and lies behind every edge`() {
        for (edge in SubtitleEdgeMessage.entries) {
            layer.style = plain.copy(edge = edge, backgroundArgb = 0x800000FF, backgroundRadius = 8.0, textArgb = 0xFFFFFFFF, edgeArgb = 0xFFFF0000, edgeSize = 4.0)
            layer.show(listOf(cue("HHHH")))
            val picture = drawn()
            val box = picture.marks()!!
            // Beside the letters: half see-through blue, once.
            val pixel = picture.getPixel(box.left + 2, (box.top + box.bottom) / 2)
            assertEquals("$edge", 128f, Color.alpha(pixel).toFloat(), 3f)
            // The corner is cut away.
            assertEquals("$edge", 0, Color.alpha(picture.getPixel(box.left, box.top)))
            if (edge == SubtitleEdgeMessage.OUTLINE) {
                assertTrue(picture.marks { Color.red(it) > 200 && Color.blue(it) < 60 && Color.alpha(it) > 200 } != null)
            }
        }
    }

    @Test
    fun `the box lies behind each line where that is, for every script and side`() {
        val box = plain.copy(edge = SubtitleEdgeMessage.NONE, backgroundArgb = 0xFF0000FF, backgroundRadius = 4.0)
        for (text in listOf("A long line of words\nHi", "שורה ארוכה של מילים\nכן")) {
            for (alignment in listOf(null, *SubtitleAlignmentMessage.entries.toTypedArray())) {
                layer.style = box.copy(alignment = alignment)
                layer.show(listOf(cue(text)))
                val picture = drawn()
                val all = picture.marks()!!
                val middle = (all.top + all.bottom) / 2
                for ((from, to) in listOf(all.top to middle - 4, middle + 4 to all.bottom)) {
                    val blue = picture.marks(from, to) { Color.blue(it) > 200 && Color.red(it) < 60 }!!
                    val white = picture.marks(from, to) { Color.red(it) > 200 }!!
                    val what = "$text, $alignment: $blue around $white"
                    assertTrue(what, blue.left < white.left && blue.right > white.right)
                    assertEquals(what, (white.left - blue.left).toFloat(), (blue.right - white.right).toFloat(), 8f)
                }
            }
        }
    }

    @Test
    fun `without a radius Media3 draws the box, and without a colour nobody does`() {
        val square = look(plain.copy(backgroundArgb = 0xFF000000))
        assertEquals(0xFF000000.toInt(), square.caption.backgroundColor)
        assertEquals(0, square.dress(listOf(cue("Hi"))).single().spans<RoundedBackgroundColorSpan>().size)
        val none = look(plain.copy(backgroundArgb = 0x00FF0000, backgroundRadius = 9.0))
        assertEquals(0, Color.alpha(none.caption.backgroundColor))
        assertNull(none.dress(listOf(cue("Hi"))).single().spans<RoundedBackgroundColorSpan>().firstOrNull())
    }

    private companion object {
        /** What says which way a text is read, and isn't seen. */
        const val MARKS = "\u061C\u200E\u200F\u202A\u202B\u202C\u2066\u2067\u2068\u2069"

        /** RIGHT-TO-LEFT MARK. */
        const val FROM_THE_RIGHT = "\u200F"
    }
}
