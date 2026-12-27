package dev.akash.skyplayer.errors

import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.test.utils.FakeRenderer
import dev.akash.skyplayer.net.Ladder
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.Speed
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.transportStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What has been loaded is played before the error of what can't be. Media3's own player and sources, over a real server. */
@RunWith(RobolectricTestRunner::class)
internal class PlaysOutTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = ErrorBench(net)
    private val origin get() = bench.origin

    /** One whose decoder is on its way from the keyframe as long as it [isLate]. Its stream may have all that it needs. */
    private class Late(type: Int) : FakeRenderer(type) {
        @Volatile
        var isLate = false

        override fun isReady() = !isLate && super.isReady()
    }

    private val picture = Late(C.TRACK_TYPE_VIDEO)
    private val sound = Late(C.TRACK_TYPE_AUDIO)
    private val text = FakeText()
    private lateinit var ladder: Ladder

    private fun open(path: String, kind: StreamKind, startMs: Long = 0) {
        bench.newRenderers = { listOf(picture, sound, text) }
        bench.open(path, kind, times = ErrorBench.TIMES, startMs = startMs)
        val wishes = bench.exo.trackSelectionParameters.buildUpon().setSelectUndeterminedTextLanguage(true)
        bench.exo.trackSelectionParameters = wishes.build()
    }

    /** Until all that can be had is there. */
    private fun runUntilNothingComes(toMs: Long) = bench.runUntil("nothing more comes") {
        bench.errors.size > 0 || !bench.exo.isLoading && bench.exo.bufferedPosition >= toMs
    }

    private fun serveSound(segments: Int, gone: Int) {
        origin.serve("/sound.m3u8", playlist(segments) { "/$it.aac" })
        for (number in 0 until segments) if (number != gone) origin.serve("/$number.aac", sound(SEGMENT_S))
    }

    private fun assertStopsAt(ms: Long) {
        bench.runUntilError()
        assertEquals(ms.toDouble(), bench.exo.currentPosition.toDouble(), 700.0)
    }

    @Test
    fun `a film that was cut off fails where its data ends, however late its picture is, and keeps its subtitles`() {
        val film = longFilm(clusters = 30, lines = 2)
        // In the middle of a picture. Media3 would take a clean cut for the end.
        origin.serve("/film.mkv", film.bytes.copyOf(film["cluster10"].toInt() + 20))
        picture.isLate = true
        open("/film.mkv", StreamKind.FILE)
        runUntilNothingComes(toMs = 18_000)
        bench.runFor(2_000)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertEquals("nothing of it plays yet", 0L, bench.exo.currentPosition)
        picture.isLate = false
        // All of its lines have been read by then, and Media3 asks each stream while it waits.
        bench.runUntil("it is six seconds in") { bench.exo.currentPosition > 6_000 }
        assertEquals(2, text.sampleBufferReadCount)
        picture.isLate = true
        bench.runUntil("it waits") { bench.exo.playbackState == Player.STATE_BUFFERING }
        bench.runFor(2_000)
        assertNotEquals("the subtitles are still on", Renderer.STATE_DISABLED, text.state)
        picture.isLate = false
        assertStopsAt(19_000)
        assertEquals(End.CUT_OFF, bench.sources.end.ofData(hasShown = true))
    }

    @Test
    fun `where a segment is gone for good, the film plays up to there, also after a jump inside its buffer`() {
        serveSound(segments = 5, gone = 2)
        open("/sound.m3u8", StreamKind.HLS)
        runUntilNothingComes(toMs = 20_000)
        bench.runUntil("it plays") { bench.exo.currentPosition > 1_000 }
        sound.isLate = true
        bench.exo.seekTo(8_000)
        bench.runFor(2_000)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        sound.isLate = false
        assertStopsAt(20_000)
        assertEquals("the jump found all there", 1, origin.askedFor("/0.aac").size)
        assertEquals(404, failureOf(bench.errors.last()).httpStatus)
    }

    @Test
    fun `where less is left than a start asks for, it plays all the same`() {
        serveSound(segments = 5, gone = 2)
        open("/sound.m3u8", StreamKind.HLS, startMs = 19_500)
        assertStopsAt(20_000)
        assertTrue("${bench.states}", Player.STATE_READY in bench.states)
    }

    @Test
    fun `after a jump out of its buffer it is loaded again`() {
        serveSound(segments = 5, gone = 2)
        open("/sound.m3u8", StreamKind.HLS)
        runUntilNothingComes(toMs = 20_000)
        bench.exo.seekTo(30_000)
        bench.runUntilEnded()
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    // Picture and sound that are loaded by themselves.

    @Test
    fun `subtitles that can't be had don't keep the film from loading on`() {
        serveSound(segments = 5, gone = -1)
        origin.serve("/text.m3u8", playlist(5) { "/$it.vtt" })
        origin.serve("/film.m3u8", WITH_TEXT.encodeToByteArray())
        // More than two segments. The text's loader has stopped, and Media3 doesn't let the others get far ahead of it.
        bench.newLoadControl = { DefaultLoadControl.Builder().setBufferDurationsMs(50_000, 50_000, 25_000, 25_000).build() }
        open("/film.m3u8", StreamKind.HLS)
        bench.runUntilEnded()
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertEquals(Renderer.STATE_DISABLED, text.state)
    }

    /**
     * A film of 80 s with subtitles, a line in each of their eight parts, and in place of some what [instead] gives.
     * Its sound has a time of its own, by which Media3 knows where the lines belong.
     */
    private fun openWithText(instead: (part: Int) -> MockResponse?) {
        origin.serve("/film.m3u8", WITH_TEXT.encodeToByteArray())
        origin.serve("/sound.m3u8", playlist(PARTS) { "/$it.ts" })
        origin.serve("/text.m3u8", playlist(PARTS) { "/$it.vtt" })
        for (part in 0 until PARTS) {
            origin.serve("/$part.ts", transportStream(part * 1_000L * SEGMENT_S, 1_000L * SEGMENT_S))
            fun time(second: Int) = (part * SEGMENT_S + second).let { "00:%02d:%02d.000".format(it / 60, it % 60) }
            val line = "WEBVTT\n\n${time(4)} --> ${time(6)}\nLine $part\n".encodeToByteArray()
            // Before there is a picture nothing is asked for again.
            origin.on("/$part.vtt") { instead(part)?.let { bench.onceItPlays { it } } ?: Origin.part(line, it).build() }
        }
        open("/film.m3u8", StreamKind.HLS)
    }

    private fun askedForText() = List(PARTS) { origin.askedFor("/$it.vtt").size }

    /** It loads ahead while nothing of what is there is played, and comes to its end with so many lines. */
    private fun assertPlaysThrough(lines: Int) {
        bench.runUntilReady()
        bench.exo.pause()
        bench.runUntil("much of it is loaded") { bench.exo.totalBufferedDuration > 45_000 }
        bench.exo.play()
        bench.runUntilEnded()
        assertEquals(lines, text.sampleBufferReadCount)
        assertNotEquals("the subtitles are still on", Renderer.STATE_DISABLED, text.state)
        assertEquals(emptyList<String>(), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `where a part of the subtitles is gone they go on with the next, and the film loads on`() {
        openWithText { part -> if (part == 1) ErrorBench.status(404) else null }
        assertPlaysThrough(lines = PARTS - 1)
        assertEquals(listOf(1, 4, 1, 1, 1, 1, 1, 1), askedForText())
    }

    @Test
    fun `where many are gone each is asked for once, and those that are there come`() {
        openWithText { part -> if (part in 1..5) ErrorBench.status(404) else null }
        assertPlaysThrough(lines = 3)
        assertEquals(listOf(1, 4, 1, 1, 1, 1, 1, 1), askedForText())
    }

    @Test
    fun `also from the first on`() {
        openWithText { part -> if (part <= 1) ErrorBench.status(404) else null }
        assertPlaysThrough(lines = PARTS - 2)
    }

    @Test
    fun `where their server is dead, it is soon left alone, and the film has no outage`() {
        openWithText { MockResponse.Builder().onResponseStart(SocketEffect.ShutdownConnection).build() }
        assertPlaysThrough(lines = 0)
        val asked = askedForText()
        assertTrue("$asked", asked[0] > 1 && asked[1] > 0 && asked[2] == 0)
    }

    @Test
    fun `beside a sound that gives them no time they are off, as nothing would come of them`() {
        serveSound(segments = 5, gone = -1)
        origin.serve("/text.m3u8", playlist(5) { "/$it.vtt" })
        origin.serve("/film.m3u8", WITH_TEXT.encodeToByteArray())
        open("/film.m3u8", StreamKind.HLS)
        bench.runUntilEnded()
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertEquals(Renderer.STATE_DISABLED, text.state)
    }

    @Test
    fun `beside such a sound they go on all the same, where the picture gives them its time`() {
        val texts = WITH_TEXT.lines()[1]
        openWithTwoSounds(
            main = { it.replace("#EXT-X-STREAM-INF:", "$texts\n#EXT-X-STREAM-INF:SUBTITLES=\"s\",") },
            before = {
                origin.serve("/text.m3u8", playlist(3) { "/$it.vtt" })
                for (part in listOf(0, 2)) {
                    val line = "WEBVTT\n\n00:${part}4.000 --> 00:${part}6.000\nLine\n".encodeToByteArray()
                    origin.serve("/$part.vtt", line)
                }
                origin.on("/1.vtt") { bench.onceItPlays { ErrorBench.status(404) } }
            },
        )
        bench.runUntilEnded()
        assertEquals(2, text.sampleBufferReadCount)
        assertNotEquals(Renderer.STATE_DISABLED, text.state)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `where their playlist can't be had, they are off, and the film has no outage`() {
        openWithText { null }
        origin.on("/text.m3u8") { ErrorBench.status(503) }
        bench.runUntilEnded()
        assertEquals(emptyList<String>(), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    /** A film with an English and a German sound of 30 s each, and with pictures for 32 s that are apart. */
    private fun openWithTwoSounds(
        main: (String) -> String = { it },
        before: () -> Unit = {},
        onAsked: (String) -> MockResponse? = { null },
    ) {
        ladder = Ladder(origin, Speed(1e9), segments = 8)
        ladder.onAsked = onAsked
        val german = APART.lines()[1].replace("English", "Deutsch").replace("\"en\"", "\"de\"")
            .replace("/sound", "/german").replace("DEFAULT=YES", "DEFAULT=NO")
        origin.serve("/film.m3u8", main(APART.replace("#EXT-X-STREAM", "$german\n#EXT-X-STREAM")).encodeToByteArray())
        serveSound(segments = 3, gone = -1)
        origin.serve("/german.m3u8", playlist(3) { "/german$it.aac" })
        for (number in 0 until 3) origin.serve("/german$number.aac", sound(SEGMENT_S))
        before()
        open("/film.m3u8", StreamKind.HLS)
    }

    private fun chooseGerman() {
        val wishes = bench.exo.trackSelectionParameters.buildUpon().setPreferredAudioLanguage("de")
        bench.exo.trackSelectionParameters = wishes.build()
    }

    @Test
    fun `another sound is taken without a new start of the picture`() {
        openWithTwoSounds()
        bench.runUntil("it plays") { bench.exo.currentPosition > 2_000 }
        chooseGerman()
        bench.runUntil("the other sound comes") { origin.askedFor("/german0.aac").isNotEmpty() }
        bench.runUntil("it goes on") { bench.exo.currentPosition > 12_000 }
        assertEquals("the picture's and the sound's starts", 1 to 2, picture.enabledCount to sound.enabledCount)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `once the picture can't be had, another sound ends the film and doesn't leave it standing`() {
        // Media3 loads nothing more then. The picture has seconds left, and the new sound will never come.
        openWithTwoSounds { if (it == "high 3") ErrorBench.status(404) else null }
        runUntilNothingComes(toMs = 11_000)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        chooseGerman()
        bench.runUntilError()
        assertTrue("${bench.exo.currentPosition}", bench.exo.currentPosition < 11_000)
        assertEquals(404, failureOf(bench.errors.last()).httpStatus)
    }

    @Test
    fun `what is on its way is waited for, also while the picture's error is held back`() {
        val comes = CountDownLatch(1)
        openWithTwoSounds(before = {
            val sound = sound(SEGMENT_S)
            origin.on("/0.aac") {
                comes.await(20, TimeUnit.SECONDS)
                Origin.part(sound, it).build()
            }
        }) { if (it == "high 2") ErrorBench.status(404) else null }
        bench.runUntil("the picture has no more") { ladder.asked.contains("high 2") }
        bench.runFor(5_000)
        assertEquals("the sound is on its way", emptyList<PlaybackException>(), bench.errors)
        comes.countDown()
        assertStopsAt(8_000)
    }

    @Test
    fun `but not for ever`() {
        val named = "${WITH_TEXT.lines()[1]}\n#EXT-X-STREAM"
        openWithTwoSounds(
            main = { it.replace("#EXT-X-STREAM", named).replace("AUDIO=\"a\"", "AUDIO=\"a\",SUBTITLES=\"s\"") },
            before = {
                origin.serve("/text.m3u8", playlist(3) { "/$it.vtt" })
                // A byte a second, for minutes. One that says nothing at all is hung up on by the client, after a while.
                val text = " ".repeat(300).encodeToByteArray()
                origin.on("/0.vtt") { Origin.part(text, it).throttleBody(1, 1, TimeUnit.SECONDS).build() }
            },
            // Nothing is tried again before the first picture, and on a busy Mac this may be asked for by then.
        ) { if (it == "high 2") bench.onceItPlays { ErrorBench.status(404) } else null }
        // Only then does Media3 load nothing more: the new sound would come before.
        bench.runUntil("the picture has failed") {
            ladder.asked.count { it == "high 2" } > ErrorBench.TIMES.answerMs.size
        }
        bench.runFor(500)
        chooseGerman()
        bench.runFor(10_000)
        assertEquals("the text may still come", emptyList<PlaybackException>(), bench.errors)
        bench.runUntilError()
        assertTrue("it stood at ${bench.exo.currentPosition}", bench.exo.currentPosition < 7_000)
        assertEquals(404, failureOf(bench.errors.last()).httpStatus)
        assertEquals("the text is still on its way", 1, origin.askedFor("/0.vtt").size)
    }

    @Test
    fun `it passes on every method that Media3 gives a body of its own`() {
        // Kotlin's delegates leave those out, without a word.
        val period = Class.forName("dev.akash.skyplayer.errors.PlaysOutPeriod")
        val stream = period.declaredClasses.single { it.simpleName == "Stream" }
        for ((ours, media3) in mapOf(period to MediaPeriod::class.java, stream to SampleStream::class.java)) {
            val passed = ours.declaredMethods.map { it.name }.toSet()
            val left = media3.methods.filter { it.isDefault && it.name !in passed }.map { it.name }
            assertEquals(media3.simpleName, emptyList<String>(), left)
        }
    }

    private companion object {
        const val PARTS = 8
        const val WITH_TEXT = """#EXTM3U
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,URI="/text.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=64000,CODECS="mp4a.40.2",SUBTITLES="s"
/sound.m3u8
"""
    }
}
