package dev.akash.skyplayer

import androidx.media3.exoplayer.DecoderCounters
import dev.akash.skyplayer.decode.optionsWith
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.errors.playlist
import dev.akash.skyplayer.errors.sound
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.extract.info
import dev.akash.skyplayer.extract.seconds
import dev.akash.skyplayer.extract.tracks
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.pigeon.DrmSchemeMessage
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicInteger
import mockwebserver3.MockResponse
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A film that is got ready beside the one that plays, from a real server and through the disk cache. */
@RunWith(RobolectricTestRunner::class)
internal class NextFilmTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player

    /** How often a way to a source was got ready. */
    private val networks = AtomicInteger()

    @Before
    fun `two films of two minutes`() {
        bench.isReal = true
        bench.speed = 4
        bench.openNetwork = { source ->
            networks.incrementAndGet()
            net.open(source, diskCacheBytes = 100_000_000)
        }
        for (film in listOf("film", "next")) serve(film)
    }

    private fun serve(film: String, isLive: Boolean = false) {
        net.origin.serve("/$film/index.m3u8", playlist(SEGMENTS, isLive))
        for (number in 0 until SEGMENTS) net.origin.serve("/$film/$number.aac", sound(seconds = 10))
    }

    private fun request(film: String, openId: Long = 1) = to("/$film/index.m3u8", openId)

    private fun to(address: String, openId: Long, maxBufferMs: Long = 20_000): OpenRequest = bench.request(
        openId,
        isLocal = false,
        uri = net.origin.at(address),
        type = if (address.endsWith(".m3u8")) MediaTypeMessage.HLS else MediaTypeMessage.PROGRESSIVE,
        maxBufferMs = maxBufferMs,
    ).run { copy(budget = budget.copy(diskCacheBytes = 1)) }

    private fun play(film: String, openId: Long = 1, startMs: Long? = null) {
        player.open(request(film, openId).copy(startMs = startMs))
        bench.runUntil("$film plays") { bench.now.openId == openId && bench.now.playing }
    }

    private fun preload(film: String) = request(film).run { player.preload(source, budget) }

    private fun asked(path: String) = net.origin.askedFor(path).size

    /** The threads of ExoPlayers with one of their own, as only the next film's has. */
    private val isLoading get() = Thread.getAllStackTraces().keys.any { it.isAlive && it.name == "ExoPlayer:Playback" }

    private fun awaitReady() {
        bench.runUntil("it loads") { asked("/next/2.aac") > 0 }
        bench.runUntil("it is ready") { !isLoading }
    }

    @Test
    fun `its first half minute is there before its open, which asks for nothing of it again`() {
        play("film")
        lateinit var untouched: DecoderCounters
        bench.prepare = { untouched = it.sound.counters }
        preload("next")
        awaitReady()
        assertSame("it has no decoder", untouched, bench.builds[1].sound.counters)
        assertEquals(listOf(1, 1, 1), (0..2).map { asked("/next/$it.aac") })
        assertEquals("no more than that", 0, asked("/next/5.aac"))
        assertTrue(bench.now.playing)
        assertEquals(1L, bench.now.openId)

        // The app says that a film begins at its beginning. Of one that is only got ready it can't.
        play("next", openId = 2, startMs = 0)
        bench.runUntil("it is 25 s in") { bench.now.positionMs > 25_000 }
        assertEquals(listOf(1, 1, 1), (0..2).map { asked("/next/$it.aac") })
        assertEquals("the same way to the source, with its cookies", 2, networks.get())
        assertTrue(bench.events.none { it.kind == EventKindMessage.FAILED })
    }

    @Test
    fun `it waits for as long as the film itself loads`() {
        val isHeld = holds("/film/1.aac")
        play("film")
        preload("next")
        bench.runUntil("the way is ready") { networks.get() == 2 }
        bench.runUntil("it is 4 s in") { bench.now.positionMs > 4_000 }
        assertEquals(0, asked("/next/index.m3u8"))
        isHeld.countDown()
        awaitReady()
    }

    @Test
    fun `a host that has turned the film away isn't asked for the next one, and another host is`() {
        val refusals = AtomicInteger(2)
        net.origin.on("/film/1.aac") {
            if (refusals.getAndDecrement() > 0) MockResponse(code = 403) else Origin.part(sound(seconds = 10), it).build()
        }
        // Its playlist comes from one host, and its parts from another: that one refuses.
        net.origin.serve("/film/index.m3u8", playlist(SEGMENTS) { net.origin.at("/film/$it.aac", host = "parts.example") })
        play("film")
        bench.runUntil("the film loads again") { asked("/film/2.aac") > 0 }
        preload("next")
        bench.runUntil("it is 12 s in") { bench.now.positionMs > 12_000 }
        assertEquals(0, asked("/next/index.m3u8"))
        val elsewhere = request("next").run { source.copy(uri = net.origin.at("/next/index.m3u8", host = "other.example")) }
        player.preload(elsewhere, request("next").budget)
        awaitReady()
    }

    @Test
    fun `whatever comes instead lets go of it`() {
        val ways = mapOf(
            "another film" to { play("film", openId = 2) },
            // The server doesn't know that one.
            "another one to get ready" to { preload("nothing") },
            "a stop" to { player.stop() },
            "little memory" to { player.trim(15) },
        )
        for ((name, way) in ways) {
            val isHeld = holds("/next/0.aac")
            play("film")
            preload("next")
            bench.runUntil("it loads") { asked("/next/0.aac") > 0 }
            assertTrue(isLoading)
            way()
            bench.runUntil("$name: nothing loads") { !isLoading }
            isHeld.countDown()
            player.stop()
            waitForAllClosed(name)
            net.origin.asked.clear()
        }
    }

    /** [path] is asked for, and nothing comes until what this gives is counted down. */
    private fun holds(path: String): CountDownLatch {
        val isHeld = CountDownLatch(1)
        net.origin.on(path) {
            isHeld.await()
            Origin.part(sound(seconds = 10), it).build()
        }
        return isHeld
    }

    @Test
    fun `once the film needs the link again it has no connection any more, and later it goes on`() {
        val next = holds("/next/0.aac")
        val film = holds("/film/9.aac")
        play("film")
        preload("next")
        bench.runUntil("it loads") { asked("/next/0.aac") > 0 }
        player.seekTo(seekId = 1, positionMs = 95_000, keyframe = false)
        bench.runUntil("the film loads") { asked("/film/9.aac") > 0 }
        bench.runUntil("nothing else does") { !isLoading }
        next.countDown()
        assertEquals("nor asks", 1, asked("/next/0.aac"))
        film.countDown()
        bench.runUntil("the film goes on") { bench.now.playing && bench.now.positionMs > 95_000 }
        awaitReady()
        assertEquals("the same way to the source", 2, networks.get())
    }

    /** What the opens share is let go of a while after the last of them. */
    private fun waitForAllClosed(name: String) {
        bench.runUntil("$name: all is closed") { net.waiting.isNotEmpty() }
        net.waiting.clear()
    }

    @Test
    fun `another DNS ends it at once, and the open asks that one`() {
        val isHeld = holds("/next/0.aac")
        play("film")
        preload("next")
        bench.runUntil("it loads") { asked("/next/0.aac") > 0 }
        player.configure(optionsWith())
        assertTrue("nothing new for DNS", isLoading)
        player.configure(optionsWith().copy(dohUrl = "https://dns.example/dns-query"))
        bench.runUntil("it is let go of") { !isLoading }
        isHeld.countDown()
        play("next", openId = 2)
        assertEquals("a way of its own", 3, networks.get())
    }

    @Test
    fun `what is ready serves only an open that would make the same way`() {
        val (_, film) = request("next")
        val budget = request("next").budget
        val options = optionsWith()
        val way = Way(film, budget, options)
        val subtitle = SubtitleMessage("https://host.example/en.srt", headers = emptyMap())
        assertEquals(way, Way(film.copy(subtitles = listOf(subtitle)), budget, options))
        assertEquals("only the DNS counts", way, Way(film, budget, options = null))
        for ((name, other) in mapOf(
            "another DNS" to Way(film, budget, options.copy(dohUrl = "https://dns.example/dns-query")),
            "no disk cache" to Way(film, budget.copy(diskCacheBytes = 0), options),
            "headers" to Way(film.copy(headers = mapOf("a" to "b")), budget, options),
            "a licence's headers" to Way(film.copy(licenseHeaders = mapOf("a" to "b")), budget, options),
            "DRM" to Way(film.copy(drm = DrmSchemeMessage.WIDEVINE), budget, options),
            "an interceptor" to Way(film.copy(interceptorHandle = "a"), budget, options),
            "a channel" to Way(film.copy(isLiveHint = true), budget, options),
        )) assertNotEquals(name, way, other)
    }

    @Test
    fun `a channel is no film to get ready`() {
        serve("next", isLive = true)
        play("film")
        preload("next")
        bench.runUntil("it is asked for") { asked("/next/index.m3u8") > 0 }
        bench.runUntil("it is let go of") { !isLoading }
        val before = asked("/next/index.m3u8")
        player.open(request("next", openId = 2))
        bench.runUntil("it is opened") { asked("/next/index.m3u8") > before }
        assertEquals("nothing was kept of it", 3, networks.get())
    }

    @Test
    fun `what the server refuses fails in silence, and isn't asked for again`() = isRefused("/next/0.aac")

    @Test
    fun `nor does it wait for ever where the refusal comes behind what its player needs`() = isRefused("/next/1.aac")

    /**
     * The other answer of a server that has no more connections to give. What the disk kept of that would be the next film.
     * Of a segment by the name of `.ts` Media3 says nothing: it finds no media in it, and goes on.
     */
    @Test
    fun `a page that comes in its place isn't there any more at its open`() {
        net.origin.serve("/named/index.m3u8", playlist(SEGMENTS) { "/next/$it.ts" })
        for (number in 1 until SEGMENTS) net.origin.serve("/next/$number.ts", sound(seconds = 10))
        val links = listOf("/next.aac" to "/next.aac", "/next/index.m3u8" to "/next/0.aac", "/named/index.m3u8" to "/next/0.ts")
        for ((i, link) in links.withIndex()) {
            val (address, path) = link
            var isBusy = true
            net.origin.on(path) {
                if (isBusy) MockResponse(body = "<html>Too many connections</html>")
                else Origin.part(sound(seconds = 10), it).build()
            }
            play("film", openId = i * 2L + 1)
            val next = to(address, openId = i * 2L + 2)
            player.preload(next.source, next.budget)
            bench.runUntil("$path is asked for") { asked(path) > 0 }
            bench.runUntil("$path is let go of") { !isLoading }
            isBusy = false
            player.open(next)
            bench.runUntil("$path plays") { bench.now.openId == next.openId && bench.now.positionMs > 1_000 }
            assertTrue(path, bench.events.none { it.kind == EventKindMessage.FAILED })
        }
    }

    /** Where another place is asked for, some servers send all of the film from its start. */
    private fun sendsAll(path: String, film: ByteArray) =
        net.origin.on(path) { MockResponse.Builder().code(200).body(Buffer().write(film)).build() }

    /** Its start is played from the disk while the server sends once more what is there. */
    @Test
    fun `a server that sends only whole films doesn't end it behind its first half minute`() {
        sendsAll("/next.aac", sound(seconds = 60, frame = 5_000))
        play("film")
        val next = to("/next.aac", openId = 2, maxBufferMs = 180_000)
        player.preload(next.source, next.budget)
        bench.runUntil("it loads") { asked("/next.aac") > 0 }
        bench.runUntil("it is ready") { !isLoading }
        val before = asked("/next.aac")
        // The disk is faster than a decoder that has to start.
        bench.prepare = { it.sound.isSilent = true }
        player.open(next)
        bench.runUntil("the rest is asked for") { asked("/next.aac") > before }
        val places = net.origin.askedFor("/next.aac").map { it.from() }
        assertTrue("$places, $before of them ahead of time", (places[before] ?: 0) > 4_000_000)
        // Whoever refused this answer would have no picture yet that the film could go on with.
        bench.runUntil("all of it is there") { bench.now.bufferedMs >= 59_000 }
        bench.builds.last().sound.isSilent = false
        bench.runUntil("it is over") { bench.now.openId == 2L && bench.now.state == PlaybackStateMessage.ENDED }
        assertTrue(bench.events.none { it.kind == EventKindMessage.FAILED })
    }

    /** All of a film would come over the link before its index at the end does. */
    @Test
    fun `it doesn't read through a whole film to get to its index`() {
        sendsAll("/next.mkv", longFilm(30, gap = 9_000_000).bytes)
        play("film")
        val next = to("/next.mkv", openId = 2)
        player.preload(next.source, next.budget)
        bench.runUntil("the index is asked for") { asked("/next.mkv") > 1 }
        bench.runUntil("it is let go of") { !isLoading }
        assertEquals(2, asked("/next.mkv"))
        player.open(next)
        bench.runUntil("it plays without one") { bench.now.openId == 2L && bench.now.positionMs > 1_000 }
        assertTrue(bench.events.none { it.kind == EventKindMessage.FAILED })
    }

    /** It begins at its start: where it was left, only its open says. */
    @Test
    fun `it doesn't read through a film without an index either`() {
        val film = MatroskaFile(info(300_000.0), tracks(), *seconds(0 until 300, pictureBytes = 60_000) { it % 4 == 0 })
        sendsAll("/next.mkv", film.bytes)
        play("film")
        val next = to("/next.mkv", openId = 2)
        player.preload(next.source, next.budget)
        bench.runUntil("it loads") { asked("/next.mkv") > 0 }
        bench.runUntil("it is let go of") { !isLoading }
        assertEquals(1, asked("/next.mkv"))
        player.open(next.copy(startMs = 250_000))
        bench.runUntil("the app hears that it has to begin at its start") { bench.events.any { it.kind == EventKindMessage.FAILED } }
        assertEquals(FailureKindMessage.WHOLE_FILE_ONLY, bench.events.single { it.kind == EventKindMessage.FAILED }.failureKind)
        val places = net.origin.askedFor("/next.mkv").map { it.from() ?: 0 }
        assertTrue("$places", places.all { it < 4_000_000 })
    }

    private fun isRefused(path: String) {
        net.origin.on(path) { MockResponse(code = 429) }
        play("film")
        preload("next")
        bench.runUntil("its media is asked for") { asked(path) > 0 }
        bench.runUntil("it is let go of") { !isLoading }
        assertEquals(1, asked(path))
        assertTrue(bench.events.none { it.kind == EventKindMessage.FAILED })
        assertEquals(PlaybackStateMessage.READY, bench.now.state)
        assertTrue(bench.now.playing)
    }

    @Test
    fun `only what the disk cache keeps is got ready`() {
        val (_, film) = request("next")
        val budget = request("next").budget
        assertTrue(canBeReadied(film, budget))
        assertTrue(canBeReadied(film.copy(isLiveHint = false), budget))
        assertFalse("no disk cache", canBeReadied(film, budget.copy(diskCacheBytes = 0)))
        for ((name, other) in mapOf(
            "a channel" to film.copy(isLiveHint = true),
            "a torrent" to film.copy(kind = SourceKindMessage.TORRENT),
            "a file here" to film.copy(kind = SourceKindMessage.LOCAL),
            "the app's own server" to film.copy(uri = "http://127.0.0.1:8080/film.mp4"),
            "what is sent to this device" to film.copy(uri = "udp://@239.1.1.1:5000"),
            "a media server's session" to film.copy(uri = "rtsp://films.example/film"),
            "Widevine" to film.copy(drm = DrmSchemeMessage.WIDEVINE),
            "keys" to film.copy(clearKeys = mapOf("a" to "b")),
        )) assertFalse(name, canBeReadied(other, budget))
    }

    private companion object {
        const val SEGMENTS = 12
    }
}
