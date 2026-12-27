package dev.akash.skyplayer.cs3

import androidx.media3.common.MimeTypes
import androidx.media3.common.text.Cue
import dev.akash.skyplayer.subtitles.SubtitleTimeline
import java.nio.charset.Charset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class SubtitleReaderTest {
    private fun read(file: String, mimeType: String? = null) = readSubtitles(file.toByteArray(), null, mimeType)

    private fun SubtitleTimeline<CueText>.cues(atMs: Long): List<Cue> = at(atMs).what.flatMap { it.cues() }
    private fun SubtitleTimeline<CueText>?.words(atMs: Long) = this!!.cues(atMs).map { it.text.toString() }

    @Test
    fun `an SRT file, with its tags and its places`() {
        val file = read(
            "1\n00:00:01,000 --> 00:00:02,000\n<i>It's</i> <font color=\"#ff0000\">Tom &amp; Jerry</font>\n- Yes\n\n" +
                "2\n00:00:03,000 --> 00:00:04,000\n{\\an8}{\\i1}A sign{\\i0}\n",
        )
        assertEquals(listOf("It's Tom & Jerry\n- Yes"), file.words(1000))
        assertEquals(emptyList<String>(), file.words(2000))
        assertEquals(listOf("A sign"), file.words(3000))
        val sign = file!!.cues(3000).single()
        assertEquals(0.08f to Cue.ANCHOR_TYPE_START, sign.line to sign.lineAnchor)
    }

    @Test
    fun `an old Russian file is read to its last word`() {
        // In UTF-8 it is nearly twice as long. CloudStream cuts it off at its old length.
        val file = List(150) { n -> "${n + 1}\n00:%02d:%02d,000 --> 00:%02d:%02d,900\n".format(n / 60, n % 60, n / 60, n % 60) +
            "Это русская реплика ${n + 1}, я тебя вижу\n\n" }.joinToString("")
        val cues = readSubtitles(file.toByteArray(Charset.forName("windows-1251")), null, "application/x-subrip")
        assertEquals(listOf("Это русская реплика 1, я тебя вижу"), cues.words(0))
        assertEquals(listOf("Это русская реплика 150, я тебя вижу"), cues.words(149_500))
    }

    @Test
    fun `the files of the device checks are read`() {
        fun file(name: String) = readSubtitles(javaClass.getResourceAsStream("/$name")!!.readBytes(), null, null)
        val russian = file("subs_cp1251.srt")
        assertEquals(listOf("Это русская реплика 1, время 00:00, я тебя вижу"), russian.words(0))
        assertEquals(listOf("Это русская реплика 150, время 09:56, я тебя вижу"), russian.words(596_000))
        val styled = file("styled.ass")
        assertEquals(listOf("Styled line one"), styled.words(2000))
        assertEquals(200 / 1080f, styled!!.cues(2000).single().line)
        assertEquals(listOf("Styled line two"), styled.words(10_000))
    }

    @Test
    fun `the encoding that was named counts, and a wrong one is no end`() {
        val file = "1\n00:00:01,000 --> 00:00:02,000\nمرحبا\n".toByteArray(Charset.forName("windows-1256"))
        assertEquals(listOf("مرحبا"), readSubtitles(file, "windows-1256", null).words(1000))
        assertNull(readSubtitles(file, "UTF-16", null))
    }

    @Test
    fun `a VTT file, with its places`() {
        val file = read(
            "WEBVTT - by hand\nKind: captions\n\nSTYLE\n::cue { color: red }\n\n" +
                "intro\n00:01.000 --> 00:02.000 line:10% align:start\n<v Bob><b>Hello</b> &lt;you&gt;\nthere\n\n" +
                "NOTE nobody sees this\n\n00:03,000 --> 01:00:04,000\nWith a comma\n",
        )
        assertEquals(listOf("Hello <you>\nthere"), file.words(1500))
        assertEquals(0.1f, file!!.cues(1500).single().line, 0.001f)
        assertEquals(listOf("With a comma"), file.words(3_603_999))
    }

    @Test
    fun `a file is what it says inside, whatever it was called`() {
        val vtt = "\uFEFF \n\u200BWEBVTT\n\n00:01.000 --> 00:02.000 line:0\nHello\n"
        assertEquals(0f, read(vtt, MimeTypes.APPLICATION_SUBRIP)!!.cues(1000).single().line, 0f)
        val srt = "1\n00:00:01,000 --> 00:00:02,000\n{\\an8}Hello\n"
        for (type in listOf(MimeTypes.TEXT_VTT, MimeTypes.TEXT_SSA, MimeTypes.APPLICATION_TTML, "text/plain", null)) {
            assertEquals(type, listOf("Hello"), read(srt, type).words(1000))
        }
        // It starts neither with "1" nor with a number at all.
        for (head in listOf("0\n", "2\n", "", "\n\n", "[Music by nobody]\n\n1\n")) {
            assertEquals(head, listOf("Hello"), read("$head${srt.removePrefix("1\n")}").words(1000))
        }
    }

    @Test
    fun `an ASS file is plain text, with its places`() {
        val file = read(ASS)
        assertEquals(listOf("Styled line one"), file.words(2000))
        val one = file!!.cues(2000).single()
        assertEquals(0.5f to 200 / 1080f, one.position to one.line)
        assertEquals(listOf("Two\nlines"), file.words(10_000))
        assertEquals(Cue.ANCHOR_TYPE_START, file.cues(10_000).single().lineAnchor)
        assertEquals(listOf("With, commas"), file.words(20_000))
    }

    @Test
    fun `the drawings of an ASS file are no words`() {
        val file = read(ASS + "Dialogue: 0,0:01:00.00,0:01:02.00,Default,,0,0,0,,{\\p1\\c&HFF&}m 0 0 l 100 0 100 9{\\p0}Shop\n" +
            "Dialogue: 0,0:01:00.00,0:01:02.00,Default,,0,0,0,,{\\bord0\\p4}m 0 0 l 100 0 100 9\n" +
            "Dialogue: 0,0:01:00.00,0:01:02.00,Default,,0,0,0,,{\\pos(1,2)\\pbo3}Bar\n")
        assertEquals(listOf("Shop", "Bar"), file.words(60_000).filter { it.isNotBlank() })
    }

    @Test
    fun `an ASS file from which something is missing`() {
        val events = "Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,Hello"
        assertEquals(listOf("Hello"), read("[Script Info]\n\n[Events]\n$events").words(1000))
        assertEquals(listOf("Hello"), read("[Events]\nFormat: Start, Text\n$events", MimeTypes.TEXT_SSA).words(1000))
        // The older format, which has another name for its styles and `Marked` for the layer.
        val old = "[Script Info]\nScriptType: v4.00\n[V4 Styles]\nFormat: Name\nStyle: Default\n[Events]\n" +
            "Format: Marked, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n" +
            "Dialogue: Marked=0,0:00:01.00,0:00:02.00,Default,,0,0,0,,Hello"
        assertEquals(listOf("Hello"), read(old).words(1000))
        assertNull(read("[Script Info]\nTitle: x\n[Events]\nDialogue: 0,0:00"))
    }

    @Test
    fun `a TTML file, with or without its first line`() {
        val body = "<tt xmlns=\"http://www.w3.org/ns/ttml\"><body><div>" +
            "<p begin=\"00:00:01.000\" end=\"00:00:02.000\">Grüße<br/>und <span>mehr</span></p>" +
            "<p begin=\"3s\" dur=\"1500ms\">Two</p></div></body></tt>"
        for (first in listOf("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n", "", "<!-- by hand -->\n")) {
            val file = read(first + body)
            assertEquals(listOf("Grüße\nund mehr"), file.words(1000))
            assertEquals(emptyList<String>(), file.words(2500))
            assertEquals(listOf("Two"), file.words(4400))
        }
        // The first line names an encoding, and the file is in it.
        for (charset in listOf("ISO-8859-1", "UTF-16LE")) {
            val file = "<?xml version=\"1.0\" encoding=\"$charset\"?>$body".toByteArray(Charset.forName(charset))
            val cues = readSubtitles(file, if (charset == "UTF-16LE") null else charset, null)
            assertEquals(listOf("Grüße\nund mehr"), cues.words(1000))
        }
    }

    @Test
    fun `a picture in a TTML file is never unpacked, and its text is read all the same`() {
        // It can't be unpacked: whoever tries that throws, and the text of this moment is gone.
        val file = read(
            "<tt xmlns=\"http://www.w3.org/ns/ttml\" xmlns:smpte=\"http://www.smpte-ra.org/schemas/2052-1/2010/smpte-tt\">" +
                "<head><metadata><smpte:image xml:id=\"big\" encoding=\"Base64\">a=b</smpte:image></metadata></head>" +
                "<body><div begin=\"1s\" end=\"3s\" smpte:backgroundImage=\"#big\"><p>Hello</p></div></body></tt>",
        )
        assertEquals(listOf("Hello"), file.words(1000))
        assertEquals(1, file!!.cues(1000).size)
    }

    @Test
    fun `a TTML file names no encoding any more, however long its first line is, and in no second one`() {
        val body = "<tt xmlns=\"http://www.w3.org/ns/ttml\"><body><p begin=\"1s\" end=\"2s\">Grüße</p></body></tt>"
        val first = "<?xml version=\"1.0\"${" ".repeat(600)}encoding=\"ISO-8859-1\"?>"
        assertEquals(listOf("Grüße"), read(first + body).words(1000))
        // Android's parser would take this one, and read on in letters that nobody has looked at before.
        val second = "<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?>"
        assertEquals(listOf("Grüße"), read("<?xml version=\"1.0\"?>$second$body").words(1000))
    }

    @Test
    fun `what isn't a subtitle, or is one of another kind, is not read`() {
        val others = mapOf(
            "empty" to "",
            "blank" to " \r\n\t\r\n",
            "a web page" to "<!DOCTYPE html>\n<html><body><!-- 1 --> <p>File not found</p></body></html>",
            "XHTML" to "<?xml version=\"1.0\"?>\n<html xmlns=\"http://www.w3.org/1999/xhtml\"><body>No</body></html>",
            "JSON" to "{\"error\":\"expired\"}",
            "half of a TTML file" to "<?xml version=\"1.0\"?><tt xmlns=\"http://www.w3.org/ns/ttml\"><body><div><p begin=\"1s\"",
            "a VTT file without a cue" to "WEBVTT\n\n",
            "MicroDVD" to "{1}{1}25.000\n{25}{50}Hello|there\n{75}{100}More",
            "VobSub's index" to "# VobSub index file, v7 (do not modify this line!)\nsize: 720x576\n" +
                "id: en, index: 0\ntimestamp: 00:00:01:000, filepos: 000000000\n",
        )
        for ((what, file) in others) {
            for (type in listOf(null, MimeTypes.APPLICATION_SUBRIP, MimeTypes.TEXT_VTT, MimeTypes.APPLICATION_TTML)) {
                assertNull("$what as $type", read(file, type))
            }
        }
        val random = ByteArray(200_000).also { kotlin.random.Random(1).nextBytes(it) }
        assertNull(readSubtitles(random, null, MimeTypes.APPLICATION_SUBRIP))
    }

    @Test
    fun `thousands of cues at one time are read in every format, and a look at them is short`() {
        val times = List(20_000) { "0:%02d:%02d.%02d".format(it / 6000, it / 100 % 60, it % 100) }
        val files = mapOf(
            "SRT" to times.joinToString("") { "1\n$it --> 1:00:00,0\nWord $it\n\n" },
            "VTT" to "WEBVTT\n\n" + times.joinToString("") { "0${it}0 --> 01:00:00.000\nWord $it\n\n" },
            "ASS" to ASS + times.joinToString("") { "Dialogue: 0,$it,1:00:00.00,Default,,0,0,0,,Word $it\n" },
        )
        for ((format, file) in files) {
            val words = read(file).words(3_500_000)
            assertTrue("$format: ${words.size}", words.size in 2..30)
            assertEquals(format, "Word ${times.last()}", words.last())
        }
        val layers = 2000
        val ttml = "<tt xmlns=\"http://www.w3.org/ns/ttml\"><body><div>" +
            times.take(layers).joinToString("") { "<p begin=\"0$it\" end=\"01:00:00.00\">Word $it</p>" } + "</div></body></tt>"
        assertNotNull(read(ttml))
    }

    @Test
    fun `a cue of half a megabyte is cut, and one that can't be read is empty`() {
        val file = read("1\n00:00:01,000 --> 00:00:02,000\n${"<b>x</b> {\\an8 ".repeat(40_000)}\n")
        assertTrue(file.words(1000).sumOf { it.length } <= LONGEST_CUE)
        val deep = "<tt xmlns=\"http://www.w3.org/ns/ttml\"><body><div><p begin=\"1s\" end=\"2s\">" +
            "<span>".repeat(100_000) + "x" + "</span>".repeat(100_000) + "</p></div></body></tt>"
        assertNull(read(deep))
        val long = "<tt xmlns=\"http://www.w3.org/ns/ttml\"><body><div><p begin=\"1s\" end=\"2s\">" +
            "x".repeat(500_000) + "</p></div></body></tt>"
        assertEquals(LONGEST_CUE, read(long).words(1000).single().length)
    }

    @Test
    fun `a comment full of closing tags hides no tags within tags`() {
        val deep = "<tt xmlns=\"http://www.w3.org/ns/ttml\"><!--${"</p>".repeat(3_000)}--><body><div>" +
            "<p begin=\"1s\" end=\"2s\">" + "<span>".repeat(2_000) + "x" + "</span>".repeat(2_000) + "</p></div></body></tt>"
        assertNull(read(deep))
    }

    @Test
    fun `advertising in a file is left out`() {
        val ad = "Support us and become VIP member \nto remove all ads from www.OpenSubtitles.org"
        val file = "1\n00:00:01,000 --> 00:00:02,000\n$ad\n\n2\n00:00:03,000 --> 00:00:04,000\nHello\n$ad\n"
        assertEquals(emptyList<String>(), read(file).words(1000))
        assertEquals(listOf("Hello"), read(file).words(3000))
        assertTrue(readSubtitles(file.toByteArray(), null, null, advertising = emptyList()).words(1000).single().startsWith("Support"))
    }

    @Test
    fun `advertising with an address in it is left out, and blanks without an end hold nobody up`() {
        val ad = "Please rate this subtitle at www.osdb.link/abc12 \nHelp other users to choose the best subtitles"
        val file = read("WEBVTT\n\n00:01.000 --> 00:02.000\nHello\n$ad\n\n00:03.000 --> 00:04.000\n$ad\n")
        assertEquals(listOf("Hello"), file.words(1000))
        assertEquals(emptyList<String>(), file.words(3000))
        // With CloudStream's own words for it this takes seconds, and minutes for the longest cue.
        val blanks = "Please rate this subtitle at" + "\t".repeat(1_500) + "."
        val cues = read("WEBVTT\n\n00:01.000 --> 00:02.000\n$blanks\n")!!
        val from = System.nanoTime()
        assertEquals(1, cues.cues(1000).size)
        val tookMs = (System.nanoTime() - from) / 1_000_000
        assertTrue("$tookMs ms", tookMs < 500)
    }

    @Test
    fun `letters of every script come through as they are`() {
        val words = "\u200Fשלום\u200F, e\u0301 \uD83D\uDC68\u200D\uD83D\uDC69\u200D\uD83D\uDC67 مرحبا नमस्ते"
        for (file in listOf(
            "1\n00:00:01,000 --> 00:00:02,000\n$words\n",
            "WEBVTT\n\n00:01.000 --> 00:02.000\n$words\n",
            "[Events]\nDialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,$words\n",
            "<tt xmlns=\"http://www.w3.org/ns/ttml\"><body><div><p begin=\"1s\" end=\"2s\">$words</p></div></body></tt>",
        )) assertEquals(listOf(words), read(file).words(1000))
    }

    private companion object {
        val ASS = """
            [Script Info]
            ScriptType: v4.00+
            PlayResX: 1920
            PlayResY: 1080

            [V4+ Styles]
            Format: Name, Fontname, Fontsize, PrimaryColour, Bold, Italic, Alignment
            Style: Default,Arial,64,&H0000FFFF,0,0,2

            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Comment: 0,0:00:00.00,0:01:00.00,Default,,0,0,0,,Nobody sees this
            Dialogue: 0,0:00:20.00,0:00:21.00,Default,,0,0,0,,With, commas
            Dialogue: 0,0:00:02.00,0:00:08.00,Default,,0,0,0,,{\pos(960,200)\c&H0000FF&}Styled line one
            Dialogue: 0,0:00:10.00,0:00:16.00,Default,,0,0,0,,{\an7\i1}Two\Nlines

        """.trimIndent()
    }
}
