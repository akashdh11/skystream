package dev.akash.skyplayer.net

import androidx.media3.common.C
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import dev.akash.skyplayer.DashChannel
import dev.akash.skyplayer.HlsChannel
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.PlayerParts
import dev.akash.skyplayer.errors.PlaysOut
import dev.akash.skyplayer.mp4Fragment
import dev.akash.skyplayer.mp4Front
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec
import mockwebserver3.RecordedRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A file, an HLS and a DASH stream, from the player to a real server and Media3's own sources. */
@RunWith(RobolectricTestRunner::class)
internal class SourceFactoryTest {
    @get:Rule
    val net = NetworkBench()

    @get:Rule
    val bench = PlayerBench()

    private fun factoryFor(kind: StreamKind): SourceFactory {
        val source = sourceOf("http://films.example/film", kind)
        return SourceFactory(source, net.open(source))
    }

    @Test
    fun `each kind has its own source, at its address, and each ExoPlayer a new one`() {
        val expected = mapOf(
            StreamKind.HLS to HlsMediaSource::class.java,
            StreamKind.DASH to DashMediaSource::class.java,
            StreamKind.FILE to ProgressiveMediaSource::class.java,
        )
        for ((kind, type) in expected) {
            val factory = factoryFor(kind)
            val source = factory.create()
            assertEquals(type, (source as PlaysOut).media3.javaClass)
            assertEquals("http://films.example/film", source.mediaItem.localConfiguration!!.uri.toString())
            assertNotSame(source, factory.create())
            factory.network.close()
        }
    }

    @Test
    fun `the scheme of the app's link comes first, whatever kind the app takes it for`() {
        for (kind in StreamKind.entries) {
            for ((uri, type) in mapOf(
                "udp://@239.1.1.1:5000" to ProgressiveMediaSource::class.java,
                "rtsp://films.example/live" to RtspSource::class.java,
            )) {
                val source = sourceOf(uri, kind)
                val factory = SourceFactory(source, net.open(source))
                val made = factory.create()
                assertEquals(uri, type, ((made as? PlaysOut)?.media3 ?: made).javaClass)
                assertEquals(uri, StreamKind.FILE, factory.kind)
                factory.network.close()
            }
        }
    }

    @Test
    fun `how far behind its end a channel plays is the app's wish, or else the stream's own matter`() {
        bench.openNetwork = { source -> net.open(source) }
        takeRealSources()
        for (wishMs in listOf(null, 8_000L)) {
            val request = bench.request(1, isLocal = false, uri = net.origin.at("/a.m3u8"), type = MediaTypeMessage.HLS)
            bench.player.open(request.copy(liveTargetOffsetMs = wishMs))
            bench.runUntil("it is built") { bench.player.playback?.exo != null }
            val live = bench.exo.currentMediaItem!!.liveConfiguration
            // The playlist says it, see HeldBack: this would be counted from the clock.
            assertEquals(C.TIME_UNSET, live.targetOffsetMs)
            assertEquals(if (wishMs == null) C.RATE_UNSET else 1.03f, live.maxPlaybackSpeed)
        }
    }

    /** Opens [path] in the player, and waits until the server is asked for [media]. */
    private fun play(path: String, type: MediaTypeMessage, media: String): SourceNetwork {
        lateinit var network: SourceNetwork
        bench.openNetwork = { source -> net.open(source, diskCacheBytes = 1_000_000).also { network = it } }
        takeRealSources()
        val headers = mapOf("X-Theirs" to "yes", "authorization" to "made-up")
        bench.player.open(bench.request(1, isLocal = false, uri = net.origin.at(path), headers = headers, type = type))
        bench.runUntil("the server is asked for $media") { net.origin.askedFor(media).isNotEmpty() }
        return network
    }

    /** The bench has a made source of its own, unless its parts name none. */
    private fun takeRealSources() {
        bench.newParts = {
            val parts = bench.newBuild(it).parts
            PlayerParts(parts.renderers, parts.loadControl, parts.trackSelector)
        }
    }

    private fun assertAskedWithHeaders(vararg paths: String) {
        for (path in paths) {
            val asked = net.origin.askedFor(path)
            assertTrue(path, asked.isNotEmpty())
            assertTrue(path, asked.all { it.one("X-Theirs") == "yes" && it.one("User-Agent") == DEFAULT_USER_AGENT })
        }
    }

    @Test
    fun `a DASH stream's media goes to the disk, its manifest doesn't`() {
        net.origin.serve("/dash/film.mpd", MANIFEST.encodeToByteArray())
        // There is no track in it, so Media3 asks for it again and again.
        net.origin.serve("/dash/init.mp4", ByteArray(SEGMENT))
        val network = play("/dash/film.mpd", MediaTypeMessage.DASH, media = "/dash/init.mp4")
        assertAskedWithHeaders("/dash/film.mpd", "/dash/init.mp4")
        assertOnDisk(network, segments = 1)
    }

    @Test
    fun `an HLS stream's media goes to the disk, its playlist doesn't`() {
        net.origin.serve("/hls/film.m3u8", PLAYLIST.encodeToByteArray())
        for (number in 1..3) net.origin.serve("/hls/$number.ts", EMPTY_PACKETS)
        val network = play("/hls/film.m3u8", MediaTypeMessage.HLS, media = "/hls/1.ts")
        bench.runUntil("the server is asked for the last one") { net.origin.askedFor("/hls/3.ts").isNotEmpty() }
        assertAskedWithHeaders("/hls/film.m3u8", "/hls/1.ts", "/hls/3.ts")
        assertOnDisk(network, segments = 3)
    }

    @Test
    fun `behind a redirect of its playlist or its manifest a stream plays on without the source's login`() {
        val cdn = "cdn.example"
        net.origin.redirect("/hls", net.origin.at("/hls/film.m3u8", host = cdn))
        val list = PLAYLIST.replace("2.ts", net.origin.at("/hls/2.ts", host = "third.example"))
        net.origin.serve("/hls/film.m3u8", list.encodeToByteArray())
        for (number in 1..3) net.origin.serve("/hls/$number.ts", EMPTY_PACKETS)
        play("/hls", MediaTypeMessage.HLS, media = "/hls/1.ts")
        bench.runUntil("the server is asked for the last one") { net.origin.askedFor("/hls/3.ts").isNotEmpty() }

        net.origin.redirect("/dash", net.origin.at("/dash/film.mpd", host = cdn))
        net.origin.serve("/dash/film.mpd", MANIFEST.encodeToByteArray())
        net.origin.serve("/dash/init.mp4", ByteArray(SEGMENT))
        play("/dash", MediaTypeMessage.DASH, media = "/dash/init.mp4")

        assertAskedWithHeaders("/hls", "/hls/1.ts", "/hls/2.ts", "/dash", "/dash/init.mp4")
        val withLogin = net.origin.asked.filter { it.one("Authorization") != null }.map { it.url.encodedPath }.toSet()
        assertEquals(setOf("/hls", "/dash"), withLogin)
    }

    /** Whether one of [host]'s segments was asked for after [list] had been read there twice more. */
    private fun hasGoneOn(host: String, list: String): Boolean {
        val there = net.origin.asked.filter { it.isAt(host) }
        val third = there.withIndex().filter { (_, it) -> it.url.encodedPath == list }.getOrNull(2) ?: return false
        return there.drop(third.index).any { it.url.encodedPath.matches(Regex(".*\\.(aac|m4s)")) }
    }

    private fun RecordedRequest.isAt(host: String) = one("Host")!!.startsWith(host)

    private fun assertOnlyHomeGetsTheLogin() {
        for (request in net.origin.asked) {
            val login = "made-up".takeIf { request.isAt(HOME) }
            assertEquals("${request.one("Host")}${request.url.encodedPath}", login, request.one("Authorization"))
        }
    }

    @Test
    fun `a channel's list and manifest get the login each time, and behind a redirect never`() {
        for (type in listOf(MediaTypeMessage.HLS, MediaTypeMessage.DASH)) {
            for (host in listOf(HOME, CDN)) {
                val path = "/$type/$host"
                if (type == MediaTypeMessage.HLS) HlsChannel(net.origin, path) else DashChannel(net.origin, path)
                net.origin.redirect("/moved$path", net.origin.at(path, host = CDN))
                play(if (host == HOME) path else "/moved$path", type, media = path)
                bench.runUntil("$host has been asked for $path again") { hasGoneOn(host, path) }
            }
        }
        assertOnlyHomeGetsTheLogin()
    }

    @Test
    fun `a key gets the login from the source's own server, whoever names it, and from no other`() {
        val key = ByteArray(16) { it.toByte() }
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), IvParameterSpec(ByteArray(16)))
        val segment = cipher.doFinal(EMPTY_PACKETS)
        for ((folder, host, keyUri) in listOf(
            Triple("/a", HOME, "key"),
            Triple("/b", CDN, "key"),
            Triple("/c", CDN, net.origin.at("/c/key")),
        )) {
            val line = "#EXT-X-KEY:METHOD=AES-128,URI=\"$keyUri\",IV=0x${"0".repeat(32)}\n#EXTINF:10,\n1.ts"
            net.origin.serve("$folder/film.m3u8", PLAYLIST.replace("#EXTINF:10,\n1.ts", line).encodeToByteArray())
            net.origin.serve("$folder/key", key)
            for (number in 1..3) net.origin.serve("$folder/$number.ts", segment)
            net.origin.redirect("$folder/moved", net.origin.at("$folder/film.m3u8", host = CDN))
            play(if (host == HOME) "$folder/film.m3u8" else "$folder/moved", MediaTypeMessage.HLS, media = "$folder/key")
            bench.runUntil("the key opens them") { net.origin.askedFor("$folder/3.ts").isNotEmpty() }
            assertAskedWithHeaders("$folder/key")
            assertEquals(host == HOME || folder == "/c", net.origin.askedFor("$folder/key").all { it.isAt(HOME) })
        }
        assertOnlyHomeGetsTheLogin()
    }

    @Test
    fun `a film is as long as its picture, whatever its sound and its subtitles say`() {
        fun list(name: String, segments: Int) = buildString {
            append("#EXTM3U\n#EXT-X-TARGETDURATION:10\n")
            for (number in 1..segments) append("#EXTINF:10,\n$name$number.ts\n")
            append("#EXT-X-ENDLIST\n")
        }
        val lengths = mapOf("picture" to 3, "sound" to 5, "text" to 9)
        for ((name, segments) in lengths) {
            net.origin.serve("/hls/$name.m3u8", list(name, segments).encodeToByteArray())
            for (number in 1..segments) net.origin.serve("/hls/$name$number.ts", EMPTY_PACKETS)
        }
        net.origin.serve("/hls/all.m3u8", LONGER_SOUND.encodeToByteArray())
        // The sound's longer list has been read by then.
        play("/hls/all.m3u8", MediaTypeMessage.HLS, media = "/hls/sound1.ts")
        bench.runUntil("its length is told") { bench.now.durationMs > 0 }
        bench.pass(1_000)
        assertEquals(30_000L, bench.now.durationMs)
    }

    /** That [segments] of them are there, at least, and nothing else. */
    private fun assertOnDisk(network: SourceNetwork, segments: Int) {
        bench.runUntil("they are on the disk") { network.cachedBytes >= segments * SEGMENT }
        assertEquals(0L, network.cachedBytes % SEGMENT)
    }

    @Test
    fun `a file goes to the disk`() {
        // Not just any bytes: what turns out to be no media is taken off the disk again.
        val film = mp4Front() + mp4Fragment(startMs = 0)
        net.origin.serve("/film.mp4", film)
        val network = play("/film.mp4", MediaTypeMessage.PROGRESSIVE, media = "/film.mp4")
        assertAskedWithHeaders("/film.mp4")
        bench.runUntil("it is on the disk") { network.cachedBytes == film.size.toLong() }
    }

    private companion object {
        const val HOME = "films.example"
        const val CDN = "cdn.example"
        const val SEGMENT = 16 * 188

        /** A transport stream with nothing in it. */
        val EMPTY_PACKETS = ByteArray(SEGMENT) { index ->
            when (index % 188) {
                0 -> 0x47
                1 -> 0x1F
                2 -> 0xFF
                3 -> 0x10
                else -> 0
            }.toByte()
        }
        const val LONGER_SOUND = """#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,URI="sound.m3u8"
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,URI="text.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=1280x720,CODECS="avc1.64001f,mp4a.40.2",AUDIO="a",SUBTITLES="s"
picture.m3u8
"""
        const val PLAYLIST = """#EXTM3U
#EXT-X-VERSION:3
#EXT-X-TARGETDURATION:10
#EXTINF:10,
1.ts
#EXTINF:10,
2.ts
#EXTINF:10,
3.ts
#EXT-X-ENDLIST
"""
        const val MANIFEST = """<?xml version="1.0"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" mediaPresentationDuration="PT30S" minBufferTime="PT2S"
    profiles="urn:mpeg:dash:profile:isoff-live:2011">
  <Period>
    <AdaptationSet contentType="video" mimeType="video/mp4">
      <Representation id="1" bandwidth="1000000" width="1280" height="720" codecs="avc1.64001f">
        <SegmentTemplate initialization="init.mp4" media="${'$'}Number${'$'}.m4s" startNumber="1" duration="10" />
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>
"""
    }
}
