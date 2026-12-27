package dev.akash.skyplayer.cs3

import dev.akash.skyplayer.subtitles.UNTIL_NEXT
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CueBlocksTest {
    /** The cues as `1000-2000 text|second line`. */
    private fun read(file: String, endsAtBlank: Boolean = false) = timedBlocks(file, endsAtBlank).map {
        "${it.startMs}-${if (it.endMs == UNTIL_NEXT) "" else it.endMs} ${it.text.replace('\n', '|')}"
    }

    @Test
    fun `a clean file`() = assertEquals(
        listOf("1000-2500 One|two", "3600000-3661001 Three"),
        read("1\n00:00:01,000 --> 00:00:02,500\nOne\ntwo\n\n2\n01:00:00,000 --> 01:01:01,001\nThree\n\n"),
    )

    @Test
    fun `times are read however they are written`() {
        val times = mapOf(
            "00:00:01.5 --> 00:00:02.25" to "1500-2250",
            "0:0:1 --> 0:0:2" to "1000-2000",
            "00:01,000-->00:02,000" to "1000-2000",
            "61:01,000 --> 61:02,000" to "3661000-3662000",
            "  00:00:01 , 000   -->   00:00:02 ,123456 " to "1000-2123",
            "00:00:01,000 --> 00:00:02,000  X1:100 X2:200 Y1:10 Y2:20" to "1000-2000",
            "7 00:00:01,000 --> 00:00:02,000" to "1000-2000",
            "00:00:01,000 -->" to "1000-",
            "00:00:01,000 --> ??" to "1000-",
            "00:00:05,000 --> 00:00:02,000" to "5000-2000",
        )
        for ((line, expected) in times) assertEquals(line, listOf("$expected text"), read("$line\ntext\n"))
    }

    @Test
    fun `an arrow in the words is no time`() {
        val file = "1\n00:00:01,000 --> 00:00:02,000\nLeft --> right\n--> there\n"
        assertEquals(listOf("1000-2000 Left --> right|--> there"), read(file))
        assertEquals(emptyList<String>(), read("<!-- 12 --> <p>Not found</p>\n<!-- a:b --> x"))
    }

    @Test
    fun `without a blank line between them cues are still told apart, and their numbers are no words`() {
        val file = "1\n00:01,0 --> 00:02,0\nOne\n2\n00:03,0 --> 00:04,0\nTwo\n3\n00:05,0 --> 00:06,0\n1984\n"
        assertEquals(listOf("1000-2000 One", "3000-4000 Two", "5000-6000 1984"), read(file))
    }

    @Test
    fun `a missing number loses no cue, and in a file without numbers a number is words`() {
        val some = "1\n00:01,0 --> 00:02,0\nOne\n\n00:03,0 --> 00:04,0\nTwo\n\n3\n00:05,0 --> 00:06,0\nThree\n"
        assertEquals(listOf("1000-2000 One", "3000-4000 Two", "5000-6000 Three"), read(some))
        val none = "00:01,0 --> 00:02,0\n1984\n\n00:03,0 --> 00:04,0\nTwo\n"
        assertEquals(listOf("1000-2000 1984", "3000-4000 Two"), read(none))
    }

    @Test
    fun `every kind of line end will do, also doubled ones`() {
        val file = "1\n00:01,0 --> 00:02,0\nOne\ntwo\n\n2\n00:03,0 --> 00:04,0\nThree\n"
        for (end in listOf("\r\n", "\r", "\r\r\n", "\n\n")) {
            assertEquals(end, listOf("1000-2000 One|two", "3000-4000 Three"), read(file.replace("\n", end)))
        }
        for (end in listOf("\r\n", "\r", "\r\r\n")) {
            val cues = read(file.replace("\n", end), endsAtBlank = true)
            assertEquals(end, listOf("1000-2000 One|two", "3000-4000 Three"), cues)
        }
    }

    @Test
    fun `where a blank line ends a cue, notes and styles behind it are no words`() {
        val file = "WEBVTT\n\nSTYLE\n::cue { color: red }\n\nintro\n00:01.000 --> 00:02.000 line:10%\nOne\n\n" +
            "NOTE hidden\n\n00:03.000 --> 00:04.000\n\nNOTE this too\n\n00:05.000 --> 00:06.000\nTwo"
        assertEquals(listOf("1000-2000 One", "3000-4000 ", "5000-6000 Two"), read(file, endsAtBlank = true))
        assertEquals("line:10%", timedBlocks(file, endsAtBlank = true).first().settings)
    }

    @Test
    fun `a file cut off in the middle keeps what is there`() {
        val file = "1\n00:01,0 --> 00:02,0\nOne\n\n2\n00:03,0 --> 00:04,0\nTwo and mo"
        assertEquals(listOf("1000-2000 One", "3000-4000 Two and mo"), read(file))
        for (rest in listOf(" --> 00:04", "0 --> ", "> 00:04", "-> 00:04")) {
            assertEquals(rest, "1000-2000 One", read(file.substringBeforeLast(rest)).first())
        }
        // A clock at the end of the film is no half of a cue.
        assertEquals(listOf("1000-2000 One|12:30"), read("1\n00:01,0 --> 00:02,0\nOne\n12:30"))
        assertEquals(emptyList<String>(), read(""))
    }

    @Test
    fun `half a megabyte in one line, or a hundred thousand cues, are no trouble`() {
        val line = "{\\an8".repeat(100_000)
        val cue = timedBlocks("1\n00:01,0 --> 00:02,0\n$line\n", endsAtBlank = false).single()
        assertTrue(cue.text.length <= LONGEST_CUE)
        assertEquals(emptyList<String>(), read("1:".repeat(250_000) + "-->" + "0".repeat(100_000)))
        assertEquals(emptyList<String>(), read("-->".repeat(200_000)))
        assertEquals(emptyList<String>(), read("9".repeat(500_000)))
        // Each of these is a line's end by itself.
        assertEquals(listOf("1000-2000 One|two"), read("1\r00:01,0 --> 00:02,0\rOne${"\r".repeat(3_000_000)}two"))
        assertEquals(MOST_CUES, timedBlocks("0:1-->0:2\na\n\n".repeat(MOST_CUES + 10), endsAtBlank = false).size)
    }
}
