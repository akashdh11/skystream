package dev.akash.skyplayer.tracks

import androidx.media3.common.Format
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage.FORCED_ONLY
import dev.akash.skyplayer.pigeon.TrackFlagMessage.COMMENTARY
import dev.akash.skyplayer.pigeon.TrackFlagMessage.EXTERNAL
import dev.akash.skyplayer.pigeon.TrackFlagMessage.FORCED
import dev.akash.skyplayer.pigeon.TrackFlagMessage.HEARING_IMPAIRED
import dev.akash.skyplayer.pigeon.TrackTypeMessage.AUDIO
import dev.akash.skyplayer.pigeon.TrackTypeMessage.TEXT
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Subtitle files beside a stream: ours to show, but chosen and listed with its own tracks. */
@RunWith(RobolectricTestRunner::class)
class OpenTracksTest {
    private val benches = mutableListOf<TrackBench>()

    @After
    fun release() = benches.forEach { it.player.release() }

    private fun file(language: String?, label: String? = null, mime: String? = null) =
        SubtitleMessage("https://subs.example/secret.srt", emptyMap(), language, label, mimeType = mime)

    /** An open that plays: a film in English with English subtitles. */
    private fun playing(tracks: OpenTracks): Pair<TrackBench, NotingSource> {
        val source = NotingSource(source(picture(1080), sound("en", "english"), text("en", "stream's")))
        val bench = TrackBench(tracks).also { benches += it }
        bench.open(source)
        bench.untilReady()
        return bench to source
    }

    @Test
    fun `files are listed behind the stream's own tracks, and say what they are`() {
        val files = listOf(
            file("en", "English", "application/x-subrip"),
            file("Português (Brasil)"),
            file("spa", "https://subs.example/secret.srt"),
            file(null, null, "text/vtt"),
            file("fr", "Forced"),
            file("en", "English [SDH]"),
            file("en", "Director's commentary"),
        )
        val (bench) = playing(OpenTracks(wishes(), files))
        val list = bench.told.last().drop(3)
        assertEquals(List(files.size) { "x:$it" }, list.map { it.id })
        assertEquals(
            listOf("English", "Português (Brasil)", "Spanish", "Track 5", "Forced", "English [SDH]", "Director's commentary"),
            list.map { it.label },
        )
        assertEquals(listOf("en", "pt-BR", "es", null, "fr", "en", "en"), list.map { it.language })
        assertEquals(listOf("subrip", null, null, "webvtt", null, null, null), list.map { it.codec })
        assertEquals(
            listOf(null, null, null, null, FORCED, HEARING_IMPAIRED, COMMENTARY).map { listOfNotNull(EXTERNAL, it).toSet() },
            list.map { it.flags.toSet() },
        )
        assertFalse("not a word of where they are", "secret" in bench.told.toString())
    }

    @Test
    fun `a file is chosen where the stream has nothing in the language`() {
        val tracks = OpenTracks(wishes(text = listOf("pt", "en")), listOf(file("en"), file("por")))
        val (bench, source) = playing(tracks)
        assertEquals("x:1", tracks.file)
        assertEquals(listOf("v:0:0", "a:1:0", "x:1"), bench.selected)
        assertEquals("Media3 shows none beside it", listOf(listOf("1080", "english")), source.names)
        assertEquals("told once", 1, bench.told.size)
    }

    @Test
    fun `the stream's own goes before a file, and then there is no file to load`() {
        val tracks = OpenTracks(wishes(text = listOf("en")), listOf(file("en")))
        val (bench) = playing(tracks)
        assertEquals(null, tracks.file)
        assertEquals(listOf("v:0:0", "a:1:0", "t:2:0"), bench.selected)
    }

    @Test
    fun `a picked file is selected at once, and leaves when another is picked`() {
        val tracks = OpenTracks(wishes(text = listOf("en")), listOf(file("fr"), file("de")))
        val (bench) = playing(tracks)
        assertTrue(bench.pick(TEXT, "x:1"))
        assertEquals("x:1", tracks.file)
        assertEquals("never two at a time", listOf("v:0:0", "a:1:0", "x:1"), bench.selected)
        bench.pick(TEXT, "t:2:0")
        assertEquals(null, tracks.file)
        bench.until("the stream's own") { bench.selected == listOf("v:0:0", "a:1:0", "t:2:0") }
        bench.pick(TEXT, "x:0")
        assertEquals("x:0", tracks.file)
        bench.pick(TEXT, "off")
        assertEquals(null, tracks.file)
        bench.until("none") { bench.selected == listOf("v:0:0", "a:1:0") }
    }

    @Test
    fun `an added file is in the list and selected`() {
        val tracks = OpenTracks(wishes(text = listOf("en")), listOf(file("fr")))
        val (bench) = playing(tracks)
        assertEquals("x:1", tracks.add(file("de", "Deutsch"), tracks.willAdd()))
        val list = bench.tell()!!
        assertEquals("x:1", tracks.file)
        assertEquals(listOf("stream's", "French", "Deutsch"), list.filter { it.type == TEXT }.map { it.label })
        assertEquals(listOf("x:1"), list.filter { it.type == TEXT && it.selected }.map { it.id })
        assertEquals("x:2", tracks.add(file("de", "Deutsch"), tracks.willAdd()))
        assertEquals("Deutsch 2", bench.tell()!!.last().label)
    }

    @Test
    fun `a file that comes late doesn't take the place of what was picked since`() {
        val tracks = OpenTracks(wishes(text = listOf("en")), listOf(file("fr")))
        val (bench) = playing(tracks)
        val slow = tracks.willAdd()
        val slower = tracks.willAdd()
        val quick = tracks.willAdd()
        assertEquals("x:1", tracks.add(file("de", "quick"), quick))
        assertEquals("x:2", tracks.add(file("de", "slow"), slow))
        assertEquals("both are there", listOf("stream's", "French", "quick", "slow"), bench.tell()!!.filter { it.type == TEXT }.map { it.label })
        assertEquals("x:1", tracks.file)
        for (pick in listOf("off", "auto", "x:0")) {
            val late = tracks.willAdd()
            bench.pick(TEXT, pick)
            val before = tracks.file
            tracks.add(file("de"), late)
            bench.tell()
            assertEquals(pick, before, tracks.file)
        }
        // Another type is no word on subtitles, nor is a pick that there isn't.
        val next = tracks.willAdd()
        bench.pick(AUDIO, "a:1:0")
        assertFalse(bench.pick(TEXT, "x:99"))
        val id = tracks.add(file("de"), next)
        bench.tell()
        assertEquals(id, tracks.file)
        tracks.add(file("de"), slower)
        bench.tell()
        assertEquals(id, tracks.file)
    }

    @Test
    fun `where a chosen file can't be had, the next one is chosen`() {
        val tracks = OpenTracks(wishes(text = listOf("pt", "en")), listOf(file("pt"), file("pt-BR")))
        val (bench) = playing(tracks)
        assertEquals("x:0", tracks.file)
        tracks.lost("x:0")
        assertTrue("told again", bench.tell() != null)
        assertEquals("x:1", tracks.file)
        tracks.lost("x:1")
        bench.tell()
        assertEquals("then the stream's own", null, tracks.file)
        bench.until("the stream's own") { bench.selected == listOf("v:0:0", "a:1:0", "t:2:0") }
    }

    @Test
    fun `where a picked file can't be had, the one from before is on again`() {
        val tracks = OpenTracks(wishes(text = listOf("en")), listOf(file("fr"), file("de")))
        val (bench) = playing(tracks)
        bench.pick(TEXT, "x:0")
        bench.pick(TEXT, "x:1")
        tracks.lost("x:1")
        bench.tell()
        assertEquals("x:0", tracks.file)
        tracks.lost("x:0")
        bench.tell()
        assertEquals(null, tracks.file)
        bench.until("the automatic one") { bench.selected == listOf("v:0:0", "a:1:0", "t:2:0") }

        assertTrue("it is still there to be tried again", bench.pick(TEXT, "x:1"))
        assertEquals("x:1", tracks.file)
        tracks.lost("x:0")
        bench.tell()
        assertEquals("a late word on another one changes nothing", "x:1", tracks.file)
    }

    @Test
    fun `a pick that can't be played goes back by one, each type for itself, and then it is automatic`() {
        val tracks = OpenTracks(wishes(text = listOf("en")))
        val (bench) = playing(tracks)
        val automatic = bench.selected
        assertFalse("nothing is picked", tracks.goBack(AUDIO))
        bench.pick(AUDIO, "a:1:0")
        bench.pick(AUDIO, "a:1:0")
        assertTrue(tracks.goBack(AUDIO))
        assertFalse("the same twice is one pick", tracks.goBack(AUDIO))
        bench.pick(TEXT, "off")
        assertFalse("nothing can't be too much", tracks.goBack(TEXT))
        bench.pick(TEXT, "auto")
        bench.until("all is as it was") { bench.selected == automatic }
    }

    @Test
    fun `a file may be the forced one of the sound`() {
        val tracks = OpenTracks(wishes(subtitles = FORCED_ONLY), listOf(file("fr", "Forced"), file("en", "Forced")))
        val (bench) = playing(tracks)
        assertEquals("x:1", tracks.file)
        bench.pick(AUDIO, "off")
        assertEquals("no sound, nothing foreign in it", null, tracks.file)
    }

    @Test
    fun `what plays is known by its id, also where a merged source has put a number in front`() {
        fun plays(own: Format, playing: Format) = own.isPlayedAs(playing)
        assertTrue(plays(picture(720, id = "2"), picture(720, id = "2")))
        assertTrue(plays(picture(720, id = "0:2"), picture(720, id = "2")))
        assertFalse(plays(picture(720, id = "2"), picture(720, id = "1")))
        assertFalse(plays(picture(720, id = "0:12"), picture(720, id = "2")))
        assertTrue("without ids", plays(picture(720, 3_000_000), picture(720, 3_000_000)))
        assertFalse("without ids", plays(picture(720, 3_000_000), picture(720, 2_000_000)))
    }

    @Test
    fun `between two players nothing is told, and the file stays`() {
        val tracks = OpenTracks(wishes(text = listOf("pt")), listOf(file("pt")))
        val (first) = playing(tracks)
        assertEquals("x:0", tracks.file)
        val second = TrackBench(tracks).also { benches += it }
        assertEquals(null, tracks.news(second.player))
        assertEquals("x:0", tracks.file)
        assertEquals(listOf("v:0:0", "a:1:0", "x:0"), first.selected)
    }
}
