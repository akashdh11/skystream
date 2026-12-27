package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy.LoadErrorInfo
import androidx.media3.test.utils.FakeRenderer
import dev.akash.skyplayer.mp4Fragment
import dev.akash.skyplayer.mp4Front
import dev.akash.skyplayer.net.Ladder
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.Speed
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.net.one
import dev.akash.skyplayer.net.waitUntil
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import okhttp3.Headers.Companion.headersOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val LIST = "/live/list.m3u8"

/** A film whose pictures and sound are apart. */
internal const val APART = """#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,URI="/sound.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=640000,RESOLUTION=128x72,CODECS="avc1.42c00a,mp4a.40.2",AUDIO="a"
/high/index.m3u8
"""

private const val HEAD_WITH_FRONT = """#EXTM3U
#EXT-X-VERSION:7
#EXT-X-TARGETDURATION:10
#EXT-X-PLAYLIST-TYPE:VOD
#EXT-X-MAP:URI="front.mp4"
"""

private const val WITH_TEXT = """#EXTM3U
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,URI="/text.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=64000,CODECS="mp4a.40.2",SUBTITLES="s"
/live/list.m3u8
"""

/** Media3's player and its own HLS and DASH sources with our rules, over a server that goes wrong. */
@RunWith(RobolectricTestRunner::class)
internal class LoadRulesTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = ErrorBench(net)
    private val origin get() = bench.origin

    /** What the server says in place of a segment, by its number. */
    @Volatile
    private var instead: ((Int) -> MockResponse?) = { null }

    private fun serveStream(segments: Int = 12) {
        origin.serve(LIST, playlist(segments))
        for (number in 0 until segments) serveSegment(number)
    }

    private fun serveSegment(number: Int) {
        val bytes = sound(SEGMENT_S)
        origin.on("/live/$number.aac") { instead(number) ?: Origin.part(bytes, it).build() }
    }

    private fun askedFor(number: Int) = origin.askedFor("/live/$number.aac").size

    private fun play(
        kind: StreamKind = StreamKind.HLS,
        path: String = LIST,
        diskCacheBytes: Long = 0,
        times: OutageTimes = OutageTimes(),
    ) {
        bench.open(path, kind, diskCacheBytes, times = times)
        bench.runUntilReady()
    }

    private fun failure() = failureOf(bench.errors.last())

    // An HLS stream.

    @Test
    fun `media that fails for fifty seconds goes on by itself, and Media3 doesn't give up`() {
        // Every five seconds while the buffer plays, every two while the picture stands.
        val hangsUp = MockResponse.Builder().onResponseStart(SocketEffect.ShutdownConnection).build()
        failsForFiftySeconds(hangsUp, tries = 30..90)
    }

    @Test
    fun `so does what the server has no time for, and it isn't asked more often than every eight seconds`() =
        failsForFiftySeconds(ErrorBench.status(503), tries = 12..18)

    private fun failsForFiftySeconds(answer: MockResponse, tries: IntRange) {
        serveStream()
        instead = { if (it >= 6) answer else null }
        play()
        bench.runUntil("the picture stands") { bench.exo.playbackState == Player.STATE_BUFFERING }
        assertEquals("the buffer has played out", 60_000.0, bench.exo.currentPosition.toDouble(), 1_500.0)
        bench.runFor(50_000)
        assertTrue("${askedFor(6)} tries", askedFor(6) in tries)
        instead = { null }
        bench.runUntilEnded()
        assertEquals(listOf("stands"), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `media that stays away is over after a minute, and Media3 hasn't said a word`() {
        serveStream()
        instead = { if (it >= 3) ErrorBench.status(503) else null }
        play()
        bench.runUntil("the picture stands") { bench.told.isNotEmpty() }
        bench.runFor(55_000)
        assertEquals(listOf("stands"), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        // A try that fails after the minute counts.
        bench.runFor(6_000)
        assertEquals(listOf("stands", "over"), bench.told)
    }

    @Test
    fun `while it is paused nothing is over`() {
        // Every three seconds, or whoever presses play would wait for longer.
        val hangsUp = MockResponse.Builder().onResponseStart(SocketEffect.ShutdownConnection).build()
        failsWhilePaused(hangsUp, tries = 25..36)
    }

    @Test
    fun `nor where the server has no time, which is asked no more often than while somebody waits`() =
        failsWhilePaused(ErrorBench.status(503), tries = 10..14)

    private fun failsWhilePaused(answer: MockResponse, tries: IntRange) {
        serveStream()
        instead = { if (it >= 1) answer else null }
        play()
        bench.runUntil("the picture stands") { bench.told.isNotEmpty() }
        bench.exo.pause()
        val before = askedFor(1)
        bench.runFor(100_000)
        assertTrue("${askedFor(1) - before} tries", askedFor(1) - before in tries)
        assertEquals(listOf("stands"), bench.told)
    }

    @Test
    fun `before the first picture a playlist and a segment are each tried once more, then it fails`() {
        serveStream()
        origin.on(LIST) { ErrorBench.status(503) }
        bench.open(LIST, StreamKind.HLS)
        bench.runUntilError()
        assertEquals(2, origin.askedFor(LIST).size)

        bench.close()
        serveStream()
        instead = { ErrorBench.status(502) }
        bench.open(LIST, StreamKind.HLS)
        bench.runUntilError()
        assertEquals(Failure(FailureKindMessage.NETWORK, failure().message, 502), failure())
        assertEquals(2, askedFor(0))
    }

    @Test
    fun `where the picture has come, a sound whose server is busy at first is waited for`() {
        val hasPicture = CountDownLatch(1)
        Ladder(origin, Speed(1e9), segments = 3).onAsked = { name ->
            // It asks for the second one, so it has the first.
            if (name == "high 1") hasPicture.countDown()
            null
        }
        val refusals = AtomicInteger(3)
        origin.serve("/film.m3u8", APART.encodeToByteArray())
        origin.serve("/sound.m3u8", playlist(1) { "/sound.aac" })
        origin.on("/sound.aac") {
            hasPicture.await(10, TimeUnit.SECONDS)
            if (refusals.getAndDecrement() > 0) ErrorBench.status(503) else Origin.part(sound(SEGMENT_S), it).build()
        }
        play(path = "/film.m3u8")
        assertEquals(4, origin.askedFor("/sound.aac").size)
        bench.runUntil("it goes on") { bench.exo.currentPosition > 3_000 }
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `before the first picture a link that has expired isn't tried again`() {
        serveStream()
        instead = { ErrorBench.status(403) }
        bench.open(LIST, StreamKind.HLS)
        bench.runUntilError()
        assertEquals(FailureKindMessage.EXPIRED, failure().kind)
        assertEquals(1, askedFor(0))
    }

    /** The second part is asked for as soon as the first one is there, and that may be before anything plays. */
    @Test
    fun `a film whose second part is refused before the first picture plays on over it`() {
        serveStream()
        val refusals = AtomicInteger(2)
        instead = { if (it == 1 && refusals.getAndDecrement() > 0) ErrorBench.status(403) else null }
        bench.open(LIST, StreamKind.HLS, times = ErrorBench.STREAM_TIMES)
        // The player's word about the picture comes by the main thread, which doesn't get its turn here.
        waitUntil("it is refused") { bench.outage.isRefused }
        assertFalse(bench.outage.wasReady)
        bench.runUntilEnded()
        assertEquals(listOf("refused"), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    /** Media3 loads both as one, and names the address of the second. */
    @Test
    fun `what a part begins with waits for its turn too where it is refused, and then the part comes at once`() {
        val parts = (0 until 12).joinToString("") { "#EXTINF:$SEGMENT_S,\n$it.m4s\n" }
        origin.serve(LIST, "$HEAD_WITH_FRONT$parts#EXT-X-ENDLIST\n".encodeToByteArray())
        for (number in 0 until 12) {
            origin.serve("/live/$number.m4s", mp4Fragment(number * SEGMENT_S * 1_000L, pieces = 100, ms = SEGMENT_S * 1_000))
        }
        val refuses = AtomicBoolean()
        origin.on("/live/front.mp4") {
            if (refuses.get()) ErrorBench.status(403) else Origin.part(mp4Front(), it).build()
        }
        play(times = ErrorBench.STREAM_TIMES)
        refuses.set(true)
        val before = origin.askedFor("/live/front.mp4").size
        // Nothing of what is there is loaded, and so it begins with that file again.
        bench.exo.seekTo(105_000)
        bench.runUntil("it is told") { bench.told.isNotEmpty() }
        bench.runFor(30_000)
        val asked = origin.askedFor("/live/front.mp4").size - before
        // By the table eight. The waits go by the real clock.
        assertTrue("$asked", asked in 3..24)
        assertEquals("the part itself isn't asked for", 0, origin.askedFor("/live/10.m4s").size)
        refuses.set(false)
        bench.runUntilReady()
        bench.runUntilEnded()
        assertEquals(listOf("refused"), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `a link that is refused in the middle is told at once, and is over a minute after the buffer`() {
        serveStream()
        instead = { if (it >= 2) bench.onceItPlays { ErrorBench.status(403) } else null }
        play(times = ErrorBench.STREAM_TIMES)
        bench.runUntil("it is told") { bench.told.isNotEmpty() }
        assertTrue("${bench.exo.currentPosition}", bench.exo.currentPosition < 5_000)
        bench.runUntil("the picture stands") { bench.exo.playbackState == Player.STATE_BUFFERING }
        assertEquals(20_000.0, bench.exo.currentPosition.toDouble(), 1_500.0)
        bench.runFor(58_000)
        assertEquals(listOf("refused"), bench.told)
        // Once the minute is over the next refusal counts, and the engine has ended the open by then.
        assertEquals("Media3 has said nothing", emptyList<PlaybackException>(), bench.errors)
        bench.runFor(3_000)
        assertEquals(listOf("refused", "over"), bench.told)
        // After 0.5, 1 and 5 s, and with ten seconds left at once, every five and in the end every ten. Those waits go by
        // the real clock, which runs ahead of the player's on a busy computer.
        assertTrue("${askedFor(2)} tries", askedFor(2) in 9..45)
    }

    @Test
    fun `a stream that is refused for fifteen seconds under a full buffer never stops`() {
        serveStream()
        val refusals = AtomicInteger(5)
        instead = { if (it == 4 && refusals.getAndDecrement() > 0) ErrorBench.status(403) else null }
        play(times = ErrorBench.STREAM_TIMES)
        bench.runUntilEnded()
        assertEquals(emptyList<PlaybackException>(), bench.errors)
        assertEquals("all of them", true, refusals.get() < 0)
        assertEquals(1, bench.states.count { it == Player.STATE_BUFFERING })
    }

    @Test
    fun `another quality is taken first`() {
        val film = longFilm(3)
        origin.serve("/dash/film.mpd", manifest(seconds = 6, qualities = listOf("high-", "low-")))
        for (name in listOf("high-", "low-")) {
            origin.serve("/dash/${name}init.webm", film.bytes.copyOf(film["cluster0"].toInt()))
            for (number in 0..2) {
                val end = if (number < 2) film["cluster${number + 1}"] else film["gap"]
                origin.serve("/dash/$name$number.webm", film.bytes.copyOfRange(film["cluster$number"].toInt(), end.toInt()))
            }
        }
        // Whichever is taken first has lost its second segment.
        val lost = AtomicReference<String>()
        for (name in listOf("high-", "low-")) {
            val bytes = film.bytes.copyOfRange(film["cluster1"].toInt(), film["cluster2"].toInt())
            origin.on("/dash/${name}1.webm") {
                if (lost.compareAndSet(null, name)) ErrorBench.status(404) else Origin.part(bytes, it).build()
            }
        }
        play(StreamKind.DASH, "/dash/film.mpd")
        bench.runUntilEnded()
        assertEquals(listOf(1, 1), listOf("high-", "low-").map { origin.askedFor("/dash/${it}1.webm").size })
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    /** A server may refuse what it doesn't have. */
    @Test
    fun `a quality that is refused is left for another one at once, and nobody hears of it`() {
        val ladder = Ladder(origin, Speed(1e9), segments = 10)
        val away = CopyOnWriteArrayList<String>()
        ladder.onAsked = { name ->
            if (name == "high 4") bench.onceItPlays { null } else if (name == "high 6") ErrorBench.status(403) else null
        }
        play(path = "/master.m3u8", times = ErrorBench.STREAM_TIMES)
        bench.outage.onFailure = { if (it.isTurnedAway) away += it.address }
        bench.runUntilEnded()
        assertEquals("${ladder.asked}", listOf(1, 1), listOf("high 6", "low 6").map { name -> ladder.asked.count { it == name } })
        assertEquals("but the host has turned us away", listOf(origin.at("/high/6.ts")), away)
        assertEquals(emptyList<String>(), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `a part on whose request we hang up is asked for again at once, in the same quality, and nobody hears of it`() {
        val ladder = Ladder(origin, Speed(1e9), segments = 10)
        val failed = CopyOnWriteArrayList<FailedLoad>()
        val hangUps = AtomicInteger(2)
        ladder.onAsked = { name ->
            // While the player waits for its answer.
            if (name == "high 4" && hangUps.getAndDecrement() > 0) bench.onceItPlays { bench.network.startAfresh() }
            null
        }
        play(path = "/master.m3u8", times = ErrorBench.STREAM_TIMES)
        bench.outage.onFailure = failed::add
        bench.runUntilEnded()
        val asked = listOf("high 4", "low 4").map { name -> ladder.asked.count { it == name } }
        assertEquals("${ladder.asked}", listOf(3, 0), asked)
        assertEquals(emptyList<FailedLoad>(), failed)
        assertEquals(emptyList<String>(), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `a server that has no time right after that is asked once more for the same, as after no hang-up`() {
        val ladder = Ladder(origin, Speed(1e9), segments = 10)
        val turns = AtomicInteger()
        ladder.onAsked = { name ->
            when (if (name == "high 4") turns.incrementAndGet() else 0) {
                1 -> null.also { bench.onceItPlays { bench.network.startAfresh() } }
                2 -> ErrorBench.status(503)
                else -> null
            }
        }
        play(path = "/master.m3u8", times = ErrorBench.STREAM_TIMES)
        bench.runUntilEnded()
        val asked = listOf("high 4", "low 4").map { name -> ladder.asked.count { it == name } }
        assertEquals("${ladder.asked}", listOf(3, 0), asked)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `where all qualities are refused the film is, and only the last one is asked for again`() {
        val ladder = Ladder(origin, Speed(1e9), segments = 16)
        ladder.onAsked = { name ->
            if (name == "high 4") bench.onceItPlays { null } else if (name.endsWith(" 6")) ErrorBench.status(403) else null
        }
        play(path = "/master.m3u8", times = ErrorBench.STREAM_TIMES)
        bench.runUntil("it is told") { bench.told.isNotEmpty() }
        bench.runUntil("the picture stands") { bench.exo.playbackState == Player.STATE_BUFFERING }
        assertEquals("${ladder.asked}", 1, ladder.asked.count { it == "high 6" })
        bench.runFor(30_000)
        assertEquals(listOf("refused"), bench.told)
        assertTrue("${ladder.asked}", ladder.asked.count { it == "low 6" } > 4)
        ladder.onAsked = { null }
        bench.runUntilEnded()
        assertEquals(listOf("refused"), bench.told)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `a text whose playlist or parts are refused isn't the film`() {
        for (refused in listOf("/text.m3u8", "/0.vtt")) {
            serveStream(segments = 4)
            origin.serve("/film.m3u8", WITH_TEXT.encodeToByteArray())
            origin.serve("/text.m3u8", playlist(4) { "/$it.vtt" })
            for (number in 0 until 4) origin.serve("/$number.vtt", "WEBVTT\n\n".encodeToByteArray())
            origin.on(refused) { ErrorBench.status(403) }
            bench.newRenderers = { listOf(FakeRenderer(C.TRACK_TYPE_AUDIO), FakeText()) }
            bench.open("/film.m3u8", StreamKind.HLS, times = ErrorBench.STREAM_TIMES)
            showText(false)
            bench.runUntilReady()
            // The viewer turns the words on.
            showText(true)
            bench.runUntilEnded()
            assertEquals(refused, 4, origin.askedFor(refused).size)
            assertEquals(refused, emptyList<String>(), bench.told)
            assertEquals(refused, emptyList<PlaybackException>(), bench.errors)
            bench.close()
            origin.asked.clear()
        }
    }

    private fun showText(isOn: Boolean) {
        val wishes = bench.exo.trackSelectionParameters.buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_TEXT, !isOn)
        bench.exo.trackSelectionParameters = wishes.build()
    }

    @Test
    fun `but while it plays, a server without time is asked for the same once more`() {
        for (refusals in 1..2) {
            val left = AtomicInteger(refusals)
            val ladder = Ladder(origin, Speed(1e9), segments = 10)
            ladder.onAsked = { name ->
                if (name == "high 4") bench.onceItPlays { null }
                else if (name == "high 6" && left.getAndDecrement() > 0) ErrorBench.status(503) else null
            }
            bench.open("/master.m3u8", StreamKind.HLS)
            bench.runUntilEnded()
            assertEquals(listOf("high 6", "high 6"), ladder.asked.filter { it == "high 6" })
            assertEquals("$refusals: ${ladder.asked}", refusals == 2, "low 6" in ladder.asked)
            assertEquals(emptyList<PlaybackException>(), bench.errors)
            bench.close()
        }
    }

    /** Somebody who watches doesn't wait for that. */
    @Test
    fun `and one that wants to be left alone for a while isn't`() {
        for ((says, asked) in mapOf("20" to 1, "1" to 2)) {
            val left = AtomicInteger(1)
            val ladder = Ladder(origin, Speed(1e9), segments = 10)
            ladder.onAsked = { name ->
                if (name == "high 4") bench.onceItPlays { null }
                else if (name == "high 6" && left.getAndDecrement() > 0) MockResponse(503, headersOf("Retry-After", says))
                else null
            }
            bench.open("/master.m3u8", StreamKind.HLS)
            bench.runUntilEnded()
            assertEquals(says, asked, ladder.asked.count { it == "high 6" })
            assertEquals("$says: ${ladder.asked}", asked == 1, "low 6" in ladder.asked)
            assertEquals(emptyList<PlaybackException>(), bench.errors)
            bench.close()
        }
    }

    // Web pages.

    @Test
    fun `a segment that comes as a web page once is asked for again, also with a disk cache`() {
        for (diskCacheBytes in listOf(0L, 10_000_000L)) {
            serveStream(segments = 4)
            var pages = 0
            instead = {
                when (it) {
                    // Nothing goes to the disk before it is known that this is a film. The next one does.
                    2 -> bench.onceItPlays { null }
                    3 -> if (pages++ == 0) ErrorBench.page() else null
                    else -> null
                }
            }
            play(diskCacheBytes = diskCacheBytes)
            bench.runUntilEnded()
            // From its start, or a few bytes of the page would stay in front of the sound.
            assertEquals(listOf(0, 0), origin.askedFor("/live/3.aac").map { it.from() ?: 0 })
            assertEquals(emptyList<PlaybackException>(), bench.errors)
            bench.close()
            origin.asked.clear()
        }
    }

    @Test
    fun `a film that is a web page isn't media, and the next open asks the server again`() {
        val film = longFilm(3)
        var pages = 0
        origin.on("/film.mkv") { if (pages++ == 0) ErrorBench.page() else Origin.part(film.bytes, it).build() }
        bench.open("/film.mkv", diskCacheBytes = 10_000_000)
        bench.runUntilError()
        assertEquals(FailureKindMessage.SOURCE, failure().kind)
        assertEquals(1, origin.asked.size)
        bench.exo.release()
        bench.build()
        bench.runUntilEnded()
        assertEquals(1, bench.errors.size)
    }

    // Answers without a length, or cut short.

    @Test
    fun `a playlist and segments without a length play`() {
        origin.on(LIST) { Origin.withoutLength(playlist(4), it) }
        val bytes = sound(SEGMENT_S)
        for (number in 0..3) origin.on("/live/$number.aac") { Origin.withoutLength(bytes, it) }
        play()
        bench.runUntilEnded()
        assertEquals(listOf(1, 1, 1, 1), List(4, ::askedFor))
    }

    @Test
    fun `a playlist that is declared as a file is read as one after that, with a length or without`() {
        for (hasLength in listOf(true, false)) {
            val list = playlist(3)
            origin.on(LIST) { if (hasLength) Origin.part(list, it).build() else Origin.withoutLength(list, it) }
            for (number in 0..2) serveSegment(number)
            bench.open(LIST, StreamKind.FILE)
            val error = bench.runUntilError()
            val known = KnownOfOpen(kind = bench.sources.kind, firstBytes = bench.sources.firstBytes)
            assertEquals(Recovery.ReadAs(StreamKind.HLS), recoveryFrom(error, known))
            bench.exo.release()
            bench.sources.readAs(StreamKind.HLS)
            bench.build()
            bench.runUntilEnded()
            bench.close()
            origin.asked.clear()
        }
    }

    @Test
    fun `a segment without a length that breaks off in a sample is asked for its rest`() {
        val film = longFilm(6)
        fun part(name: String, next: String) = film.bytes.copyOfRange(film[name].toInt(), film[next].toInt())
        origin.serve("/dash/film.mpd", manifest(seconds = 12))
        origin.serve("/dash/init.webm", film.bytes.copyOf(film["cluster0"].toInt()))
        for (number in 0..5) {
            val bytes = part("cluster$number", if (number < 5) "cluster${number + 1}" else "gap")
            var isWhole = number != 3
            origin.on("/dash/$number.webm") {
                // Its last sample is five bytes long.
                val sent = if (isWhole) bytes else bench.onceItPlays { bytes.copyOf(bytes.size - 2) }
                isWhole = true
                Origin.withoutLength(if (it.headers["Range"] == null) sent else bytes, it)
            }
        }
        bench.open("/dash/film.mpd", StreamKind.DASH)
        bench.runUntilEnded()
        val asked = origin.askedFor("/dash/3.webm").map { it.one("Range") }
        assertEquals("$asked", 2, asked.size)
        assertTrue("$asked", asked[1]!!.removePrefix("bytes=").removeSuffix("-").toInt() > 0)
        assertEquals(emptyList<PlaybackException>(), bench.errors)
    }

    @Test
    fun `a segment that is cut off for good isn't tried for a minute`() {
        // Nothing comes behind its first half, and the server says so each time.
        val film = longFilm(3)
        val whole = film.bytes.copyOfRange(film["cluster1"].toInt(), film["cluster2"].toInt())
        origin.serve("/dash/film.mpd", manifest(seconds = 6))
        origin.serve("/dash/init.webm", film.bytes.copyOf(film["cluster0"].toInt()))
        origin.serve("/dash/0.webm", film.bytes.copyOfRange(film["cluster0"].toInt(), film["cluster1"].toInt()))
        val cut = whole.copyOf(whole.size - 2)
        origin.on("/dash/1.webm") { bench.onceItPlays { Origin.part(cut, it).build() } }
        origin.serve("/dash/2.webm", film.bytes.copyOfRange(film["cluster2"].toInt(), film["gap"].toInt()))
        play(StreamKind.DASH, "/dash/film.mpd")
        val error = bench.runUntilError()
        assertEquals(4, origin.askedFor("/dash/1.webm").size)
        assertEquals("a segment's end is no film's", Recovery.GiveUp(failureOf(error)), recoveryFrom(
            error,
            KnownOfOpen(kind = StreamKind.DASH, wasReady = true, end = End.END, restartAfterMs = 0),
        ))
    }

    /** The [qualities] are how the names of their files begin. */
    private fun manifest(seconds: Int, qualities: List<String> = listOf("")): ByteArray {
        val representations = qualities.withIndex().joinToString("") { (turn, name) ->
            """<Representation id="$turn" bandwidth="${200_000 - turn * 100_000}" width="640" height="360" codecs="vp8">
                <SegmentTemplate initialization="${name}init.webm" media="$name${'$'}Number${'$'}.webm" startNumber="0"
                    duration="2" />
            </Representation>"""
        }
        return """<?xml version="1.0"?>
            <MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" mediaPresentationDuration="PT${seconds}S"
                minBufferTime="PT2S" profiles="urn:mpeg:dash:profile:isoff-live:2011">
              <Period>
                <AdaptationSet contentType="video" mimeType="video/webm">$representations</AdaptationSet>
              </Period>
            </MPD>
        """.trimIndent().encodeToByteArray()
    }

    // Without which parts a channel goes on.

    /**
     * How often each part is asked for, one after the other, where the server says [status] for all of them. The last one
     * stops the channel, and it goes on without those before. Behind the first a part may come after all ([someCome]).
     */
    private fun asksForLost(status: Int, someCome: Boolean = false): List<Int> {
        val outage = Outage(isTorrent = false, { 0 }).apply { pictures(areThere = true) }
        val rules = LoadRules(StreamKind.HLS, outage, SourceEnd(null), { true }, { false }) {}
        val asks = mutableListOf<Int>()
        fun goesOnWithout(part: Int): Boolean {
            val spec = DataSpec(Uri.parse("https://channels.example/$part.ts"))
            val load = LoadEventInfo.Builder(part.toLong(), spec, 0).build()
            val what = MediaLoadData(
                C.DATA_TYPE_MEDIA, C.TRACK_TYPE_DEFAULT, null, C.SELECTION_REASON_UNKNOWN, null,
                6_000L * part, 6_000L * (part + 1),
            )
            asks += 0
            for (errors in 1..9) {
                asks[asks.lastIndex] = errors
                val afterMs = rules.getRetryDelayMsFor(LoadErrorInfo(load, what, Errors.status(status), errors))
                if (afterMs == C.TIME_UNSET) return false
                if (outage.gapAt(spec.uri.toString(), 0) != null) {
                    if (someCome) outage.arrived(C.TRACK_TYPE_DEFAULT)
                    return true
                }
            }
            error("It is asked for again and again")
        }
        (0..5).firstOrNull { !goesOnWithout(it) }
        return asks
    }

    @Test
    fun `a channel goes on without three parts, and without one that is refused`() {
        assertEquals("a server that is late has the next one soon", List(4) { 4 }, asksForLost(status = 404))
        assertEquals(listOf(4, 1), asksForLost(status = 403))
    }

    @Test
    fun `a gap counts no more once something has come behind it`() =
        assertEquals(List(6) { 4 }, asksForLost(status = 403, someCome = true))

    // What only listens needs no picture.

    /** In HLS a picture is of the kind of whatever may be more than one thing. */
    @Test
    fun `a picture that nobody sees isn't asked for again, and the outage hears nothing of it`() {
        val outage = Outage(isTorrent = false, { 0 }).apply { pictures(areThere = true) }
        var rests = true
        val rules = LoadRules(StreamKind.HLS, outage, SourceEnd(null), { false }, { false }, { rests }) {}
        fun isAskedAgain(trackType: Int): Boolean {
            val spec = DataSpec(Uri.parse("https://films.example/$trackType.ts"))
            val load = LoadEventInfo.Builder(trackType.toLong(), spec, 0).build()
            val what = MediaLoadData(C.DATA_TYPE_MEDIA, trackType, null, C.SELECTION_REASON_UNKNOWN, null, 0, 6_000)
            return rules.getRetryDelayMsFor(LoadErrorInfo(load, what, Errors.status(403), 1)) != C.TIME_UNSET
        }
        val pictures = listOf(C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_DEFAULT)
        assertEquals(listOf(false, false), pictures.map(::isAskedAgain))
        assertFalse(outage.isRefused)
        assertTrue(isAskedAgain(C.TRACK_TYPE_AUDIO))
        assertTrue(outage.isRefused)
        rests = false
        assertEquals(listOf(true, true), pictures.map(::isAskedAgain))
    }

    // How often Media3 may try.

    @Test
    fun `only a DASH manifest has a number of tries`() {
        fun tries(kind: StreamKind, type: Int) =
            LoadRules(kind, Outage(false, { 0 }), SourceEnd(null), { false }, { false }) {}.getMinimumLoadableRetryCount(type)
        val (media, manifest) = C.DATA_TYPE_MEDIA to C.DATA_TYPE_MANIFEST
        assertEquals(3, tries(StreamKind.DASH, manifest))
        for ((kind, type) in listOf(
            StreamKind.DASH to media, StreamKind.HLS to media, StreamKind.HLS to manifest, StreamKind.FILE to media,
        )) {
            assertEquals(Int.MAX_VALUE, tries(kind, type))
        }
    }
}
