package dev.akash.skyplayer.subtitles

import android.net.Uri
import android.os.SystemClock
import android.view.View.MeasureSpec
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.net.NetworkStack
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.screen.SkyPlayerView
import java.io.File
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The subtitles in the whole player: Dart's calls, a real ExoPlayer, and what lies over the picture then. */
@RunWith(RobolectricTestRunner::class)
internal class PlayerSubtitlesTest {
    @get:Rule
    val folder = TemporaryFolder()

    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player
    private val origin = Origin()
    private val client = OkHttpClient.Builder().dns(Origin.names).build()

    /** The answers to `addSubtitle`: whose, what, and what Dart had been told by then. */
    private val answers = mutableListOf<Triple<String, Boolean, List<String>>>()

    @After
    fun end() {
        origin.close()
        client.dispatcher.executorService.shutdown()
    }

    private val shows get() = player.screen.subtitles.cues.joinToString("+") { "${it.text}" }

    private fun awaitText(words: String) = bench.runUntil("\"$words\" shows, not \"$shows\"") { shows == words }

    private fun awaitPlaying(openId: Long = 1) =
        bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }

    private fun srt(vararg cues: Triple<Long, Long, String>) = cues.withIndex().joinToString("\n") { (i, cue) ->
        fun time(ms: Long) = "00:%02d:%02d,%03d".format(ms / 60_000, ms / 1_000 % 60, ms % 1_000)
        "${i + 1}\n${time(cue.first)} --> ${time(cue.second)}\n${cue.third}\n"
    }.toByteArray()

    private fun whole(words: String) = srt(Triple(0L, 59_000L, words))

    private fun file(name: String, bytes: ByteArray = whole(name)) =
        SubtitleMessage(Uri.fromFile(File(folder.root, name).apply { writeBytes(bytes) }).toString(), emptyMap())

    private fun online(path: String) = SubtitleMessage(origin.at(path), emptyMap())

    /** Films whose subtitles come over a real network. */
    private fun goOnline() {
        bench.openNetwork = { source ->
            SourceNetwork(bench.context, source, NetworkStack.OKHTTP, null, { it.run() }, lazyOf(client), null) {}
        }
    }

    private fun selected() = bench.events.lastOrNull { it.kind == EventKindMessage.TRACKS_CHANGED }
        ?.tracks.orEmpty().filter { it.selected }.map { it.id }

    private fun add(file: SubtitleMessage, name: String = "added") = player.addSubtitle(file) {
        answers += Triple(name, it.getOrThrow(), selected())
    }

    private fun awaitAnswers(count: Int) = bench.runUntil("$count answers came") { answers.size == count }

    private fun pickText(id: String) = player.selectTrack(TrackTypeMessage.TEXT, id)

    /** A film with a text of its own, which is picked. */
    private fun openWithOwnText(
        vararg lines: OwnLine,
        startMs: Long? = null,
        files: List<SubtitleMessage> = emptyList(),
    ) {
        bench.tracks = listOf(PlayerBench.PICTURE, PlayerBench.SOUND, ownText())
        bench.text = tracksOf(*lines)
        player.open(bench.request(openId = 1, startMs = startMs, subtitles = files))
        awaitPlaying()
        pickText("t:2:0")
    }

    @Test
    fun `a file that is added shows, and the film doesn't notice`() {
        bench.open(openId = 1)
        awaitPlaying()
        val before = bench.told.size
        add(file("Hello"))
        awaitAnswers(1)
        assertEquals(listOf(Triple("added", true, listOf("v:0:0", "a:1:0", "x:0"))), answers)
        assertEquals("Hello", shows)
        assertTrue(bench.snapshots.dropWhile { it !in bench.told.drop(before) }.all { it.playing })
        assertEquals(1, bench.builds.size)
        assertEquals(1, bench.openNetworks)
    }

    @Test
    fun `in a film without sound a file that comes during a run of seeks shows after it`() {
        bench.tracks = listOf(PlayerBench.PICTURE)
        bench.open(openId = 1)
        awaitPlaying()
        player.setScrubbing(true)
        player.seekTo(seekId = 1, positionMs = 20_000, keyframe = true)
        add(file("Hello"))
        val sinceNs = System.nanoTime()
        bench.runUntil("the file is there") { bench.now.seekId == 1L && System.nanoTime() - sinceNs > 500_000_000 }
        assertEquals("not while Media3 has switched tracks off", emptyList<Any>(), answers)
        player.setScrubbing(false)
        awaitAnswers(1)
        assertTrue(answers.single().second)
        awaitText("Hello")
    }

    @Test
    fun `a file of the source shows once it is picked, and goes when subtitles are off`() {
        player.open(bench.request(openId = 1, subtitles = listOf(file("one"), file("two"))))
        awaitPlaying()
        assertEquals("", shows)
        pickText("x:1")
        awaitText("two")
        pickText("x:0")
        awaitText("one")
        pickText("off")
        assertEquals("", shows)
    }

    @Test
    fun `a file that can't be had or read costs nothing but its answer`() {
        goOnline()
        origin.on("/page.srt") { MockResponse(body = "<html>Not here</html>") }
        origin.on("/rubbish.srt") { MockResponse(body = okio.Buffer().write(ByteArray(11 * 1024 * 1024) { 'a'.code.toByte() }).readUtf8()) }
        bench.open(openId = 1)
        awaitPlaying()
        val before = bench.told.size
        for (path in listOf("/gone.srt", "/page.srt", "/rubbish.srt")) add(online(path), path)
        awaitAnswers(3)
        assertEquals(setOf(false), answers.map { it.second }.toSet())
        assertEquals("", shows)
        assertTrue(bench.told.drop(before).none { it is EventMessage })
        assertTrue(bench.now.playing)
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `an old open's file never shows in the new one, and its answer comes once`() {
        goOnline()
        for (path in listOf("/first.srt", "/second.srt")) {
            origin.on(path) {
                MockResponse.Builder().body(whole("old").decodeToString()).headersDelay(300, TimeUnit.MILLISECONDS).build()
            }
        }
        bench.open(openId = 1)
        awaitPlaying()
        add(online("/first.srt"), "first")
        bench.runUntil("it is asked for") { origin.askedFor("/first.srt").isNotEmpty() }
        bench.open(openId = 2)
        assertEquals(listOf("first" to false), answers.map { it.first to it.second })
        add(online("/second.srt"), "second")
        player.stop()
        assertEquals(listOf("first" to false, "second" to false), answers.map { it.first to it.second })
        add(file("late"), "nothing is open")
        assertEquals(false, answers.last().second)
        bench.open(openId = 3)
        awaitPlaying(openId = 3)
        bench.runUntil("the old ones would have come") { bench.exo.currentPosition > 800 }
        assertEquals("", shows)
        assertEquals(3, answers.size)
    }

    @Test
    fun `the text goes at a stop, at the next open and when it fails`() {
        for (end in listOf(player::stop, { bench.open(openId = 9) }, { bench.failForGood(IllegalStateException()) })) {
            bench.open(openId = 1)
            awaitPlaying()
            add(file("text"))
            awaitText("text")
            end()
            awaitText("")
        }
    }

    @Test
    fun `another ExoPlayer changes nothing about a file, not even while there is none`() {
        bench.open(openId = 1, startMs = 10_000)
        awaitPlaying()
        add(file("stays"))
        awaitText("stays")
        val decoder = bench.hold()
        bench.builds.single().picture.letsGo = decoder::await
        player.playback!!.rebuild()
        assertEquals("stays", shows)
        add(file("another"), "between")
        bench.runUntil("it has been read") { player.playback!!.exo == null && File(folder.root, "another").exists() }
        assertEquals("nobody knows it yet", 1, answers.size)
        decoder.countDown()
        awaitText("another")
        awaitAnswers(2)
        assertEquals(Triple("between", true, listOf("v:0:0", "a:1:0", "x:1")), answers.last())
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `off counts at once, also while there is no ExoPlayer, and so does a change of mind`() {
        bench.open(openId = 1, startMs = 10_000)
        awaitPlaying()
        add(file("Hello"))
        awaitText("Hello")
        val decoder = bench.hold()
        bench.builds.single().picture.letsGo = decoder::await
        player.playback!!.rebuild()
        pickText("off")
        assertEquals("", shows)
        pickText("x:0")
        decoder.countDown()
        awaitText("Hello")
    }

    @Test
    fun `a seek changes a file's text also while there is no ExoPlayer`() {
        bench.open(openId = 1, startMs = 10_000)
        awaitPlaying()
        add(file("lines", srt(Triple(0L, 30_000L, "one"), Triple(40_000L, 59_000L, "two"))))
        awaitText("one")
        val decoder = bench.hold()
        bench.builds.single().picture.letsGo = decoder::await
        player.playback!!.rebuild()
        player.seekTo(seekId = 1, positionMs = 35_000, keyframe = false)
        assertEquals("", shows)
        player.seekTo(seekId = 2, positionMs = 45_000, keyframe = false)
        assertEquals("two", shows)
        decoder.countDown()
        bench.runUntil("the next one plays") { bench.builds.size == 2 && bench.now.playing }
        assertEquals("two", shows)
    }

    @Test
    fun `the last line goes with the film`() {
        bench.playShortFilm(3_000)
        bench.open(openId = 1)
        awaitPlaying()
        add(file("Hello"))
        awaitText("Hello")
        bench.runUntil(PlaybackStateMessage.ENDED)
        awaitText("")
    }

    @Test
    fun `the film's own text and a file never show together`() {
        goOnline()
        origin.on("/slow.srt") {
            MockResponse.Builder().body(whole("slow").decodeToString()).headersDelay(300, TimeUnit.MILLISECONDS).build()
        }
        openWithOwnText(*linesOf("own", 0, 60_000), files = listOf(online("/slow.srt")))
        awaitText("own")
        // It isn't read before somebody picks it, and the film's own is no longer what is picked.
        pickText("x:0")
        assertEquals("", shows)
        bench.runUntil("the slow one shows") {
            assertTrue(shows, shows in setOf("", "slow"))
            shows == "slow"
        }
        pickText("t:2:0")
        awaitText("own")
        val seen = mutableSetOf<String>()
        add(file("file"))
        // Until it is there the film's own shows on: it is still the one that is picked.
        bench.runUntil("the file shows") { seen += shows; shows == "file" }
        assertTrue("$seen", seen.all { it in setOf("own", "", "file") })
        pickText("t:2:0")
        assertEquals("", shows)
        awaitText("own")
        pickText("off")
        awaitText("")
    }

    @Test
    fun `a delay counts for a file and for the film's own text, for every open and every ExoPlayer`() {
        player.setSubtitleDelay(1_500)
        openWithOwnText(OwnLine(1_000, 2_000, "own"), *linesOf("later", 20_000, 50_000))
        awaitText("own")
        assertTrue("${bench.exo.currentPosition}", bench.exo.currentPosition in 2_450..2_900)
        awaitText("")
        assertTrue("${bench.exo.currentPosition}", bench.exo.currentPosition in 3_450..3_900)
        player.seekTo(seekId = 1, positionMs = 21_000, keyframe = false)
        player.playback!!.rebuild()
        awaitText("later")
        assertTrue("${bench.exo.currentPosition}", bench.exo.currentPosition in 22_450..22_900)
        player.setSubtitleDelay(10_000)
        awaitText("")
        player.setSubtitleDelay(0)
        awaitText("later")

        add(file("lines", srt(Triple(0L, 1_000L, "early"), Triple(21_000L, 50_000L, "file"))))
        awaitText("file")
        player.setSubtitleDelay(20_000)
        assertEquals("", shows)
        player.setSubtitleDelay(-5_000)
        assertEquals("file", shows)
    }

    @Test
    fun `text that comes later doesn't make the film end later`() {
        bench.playShortFilm(3_000)
        player.setSubtitleDelay(10_000)
        openWithOwnText(OwnLine(500, 2_900, "own"))
        // By the time that goes by: the film's place may stand still at its end.
        val since = SystemClock.elapsedRealtime()
        bench.runUntil(PlaybackStateMessage.ENDED)
        val took = SystemClock.elapsedRealtime() - since
        assertTrue("$took ms", took < 5_000)
    }

    @Test
    fun `a seek changes the text at once, also while it is paused`() {
        bench.open(openId = 1)
        awaitPlaying()
        add(file("lines", srt(Triple(0L, 10_000L, "one"), Triple(30_000L, 40_000L, "two"))))
        awaitText("one")
        player.pause()
        player.seekTo(seekId = 1, positionMs = 35_000, keyframe = false)
        bench.idle()
        assertEquals("two", shows)
        player.seekTo(seekId = 2, positionMs = 20_000, keyframe = false)
        bench.idle()
        assertEquals("", shows)
    }

    @Test
    fun `an encoding counts at once, and for the next open`() {
        val russian = srt(Triple(0L, 59_000L, "Привет, мир")).decodeToString().toByteArray(charset("windows-1251"))
        player.setSubtitleEncoding("windows-1252")
        bench.open(openId = 1)
        awaitPlaying()
        add(file("russian", russian))
        awaitText("Ïðèâåò, ìèð")
        player.setSubtitleEncoding("windows-1251")
        awaitText("Привет, мир")
        bench.open(openId = 2)
        awaitPlaying(openId = 2)
        add(file("russian", russian))
        awaitText("Привет, мир")
    }

    @Test
    fun `the look counts for every view, whenever it was set`() {
        val bold = DEFAULT_STYLE.copy(bold = true)
        player.setSubtitleStyle(bold)
        val beside = SideInsets(0.0, 0.4)
        player.setSubtitleInsets(0.25, beside)
        val first = SkyPlayerView(bench.context, player.screen)
        bench.open(openId = 1)
        awaitPlaying()
        add(file("text"))
        awaitText("text")
        // The page makes way for another while the film plays on.
        val second = SkyPlayerView(bench.context, player.screen)
        for (view in listOf(first, second)) {
            assertEquals(bold to 0.25, view.subtitles.style to view.subtitles.bottomInset)
            assertEquals(beside, view.subtitles.sideInsets)
            view.measure(MeasureSpec.makeMeasureSpec(1920, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(1080, MeasureSpec.EXACTLY))
            view.layout(0, 0, 1920, 1080)
            assertEquals(1920 to 1080, view.subtitles.width to view.subtitles.height)
        }
        assertEquals(1280f / 720, second.subtitles.pictureRatio, 0.01f)
        first.dispose()
        player.setSubtitleInsets(0.0, SideInsets.NONE)
        bench.open(openId = 2)
        assertEquals(listOf(0.25, 0.0), listOf(first, second).map { it.subtitles.bottomInset })
        assertEquals(listOf(beside, SideInsets.NONE), listOf(first, second).map { it.subtitles.sideInsets })
        assertEquals(bold, second.subtitles.style)
        second.dispose()
    }

    @Test
    fun `a delay that no film has does no harm`() {
        openWithOwnText(*linesOf("own", 0, 60_000))
        awaitText("own")
        for (ms in listOf(Long.MAX_VALUE, Long.MIN_VALUE)) {
            player.setSubtitleDelay(ms)
            awaitText("")
        }
        player.setSubtitleDelay(0)
        awaitText("own")
        assertTrue(bench.now.playing)
    }
}
