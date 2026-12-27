package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.MimeTypes
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.faultOf
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import java.io.File
import java.io.IOException
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.ServerSocket
import java.net.SocketTimeoutException
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Which links lead out of the web, and that nothing but the app's own link does. */
@RunWith(RobolectricTestRunner::class)
internal class TransportTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()

    /** A media server that must never be asked. */
    private val server = ServerSocket(0, 5, InetAddress.getByName("127.0.0.1")).apply { soTimeout = 1 }

    @After
    fun close() = server.close()

    @Test
    fun `the scheme of the app's link says which way leads to a source`() {
        val expected = mapOf(
            "udp://@239.1.1.1:5000" to Transport.UDP,
            "udp://127.0.0.1:5000" to Transport.UDP,
            " UDP://@239.1.1.1:5000" to Transport.UDP,
            "rtsp://films.example/live" to Transport.RTSP,
            "Rtsp://films.example/live" to Transport.RTSP,
            "http://films.example/udp://a" to Transport.WEB,
            "https://films.example/?from=rtsp://a" to Transport.WEB,
            "/films/udp:/film.mp4" to Transport.WEB,
            "" to Transport.WEB,
        ) + listOf("rtmp", "rtmps", "rtp", "mms", "mmsh", "rtsps", "rtspt", "srt", "udplite", "file", "content")
            .associate { "$it://films.example/live" to Transport.WEB }
        for ((uri, transport) in expected) {
            assertEquals(uri, transport, sourceOf(uri).transport)
            // What the app calls a file on the device is one, whatever its name.
            assertEquals(uri, Transport.WEB, sourceOf(uri, isLocal = true).transport)
        }
    }

    // What the web names. Each of these ways to an address is tried with each of the schemes.

    private val schemes = listOf("udp", "rtsp", "rtmp", "UDP", "Rtsp")

    private fun address(scheme: String) = "$scheme://films.example:${server.localPort}/live"

    /** Opens [path] in the whole player, which has to refuse it for good. */
    private fun assertRefused(what: String, path: String, type: MediaTypeMessage) {
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        val before = bench.events.size
        bench.player.open(bench.request(1, isLocal = false, uri = net.origin.at(path), type = type))
        bench.runUntil("$what is refused") { bench.now.state == PlaybackStateMessage.FAILED }
        val failure = bench.events.drop(before).last { it.kind == EventKindMessage.FAILED }
        assertEquals(what, FailureKindMessage.UNSUPPORTED, failure.failureKind)
        assertFalse(what, "films.example" in failure.message.orEmpty())
        assertNobodyCame(what)
        bench.player.stop()
    }

    private fun assertNobodyCame(what: String) {
        assertThrows(what, SocketTimeoutException::class.java) { server.accept() }
        // Nobody listens there either.
        DatagramSocket(server.localPort, InetAddress.getByName("127.0.0.1")).close()
    }

    @Test
    fun `a redirect leads nowhere else`() {
        for (scheme in schemes) {
            for (type in MediaTypeMessage.entries) {
                net.origin.redirect("/film", address(scheme))
                assertRefused("$type to $scheme", "/film", type)
            }
        }
    }

    @Test
    fun `nor does a playlist, whatever it names`() {
        val lists = mapOf<String, (String) -> String>(
            "a segment" to { "#EXTINF:10,\n$it" },
            "a front" to { "#EXT-X-MAP:URI=\"$it\"\n#EXTINF:10,\n/1.mp4" },
            "a key" to { "#EXT-X-KEY:METHOD=AES-128,URI=\"$it\"\n#EXTINF:10,\n/1.ts" },
        )
        for (scheme in schemes) {
            for ((what, text) in lists) {
                val list = "#EXTM3U\n#EXT-X-VERSION:6\n#EXT-X-TARGETDURATION:10\n${text(address(scheme))}\n#EXT-X-ENDLIST\n"
                net.origin.serve("/a.m3u8", list.encodeToByteArray())
                assertRefused("$what at $scheme", "/a.m3u8", MediaTypeMessage.HLS)
            }
            val list = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000000\n${address(scheme)}\n"
            net.origin.serve("/a.m3u8", list.encodeToByteArray())
            assertRefused("a playlist at $scheme", "/a.m3u8", MediaTypeMessage.HLS)
        }
    }

    @Test
    fun `nor does a manifest`() {
        for (scheme in schemes) {
            val manifest = """<?xml version="1.0"?>
                <MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" mediaPresentationDuration="PT30S"
                    minBufferTime="PT2S" profiles="urn:mpeg:dash:profile:isoff-live:2011">
                  <BaseURL>${address(scheme)}/</BaseURL>
                  <Period><AdaptationSet contentType="video" mimeType="video/mp4">
                    <Representation id="1" bandwidth="1000000" width="1280" height="720" codecs="avc1.64001f">
                      <SegmentTemplate initialization="i.mp4" media="${'$'}Number${'$'}.m4s" startNumber="1" duration="10"/>
                    </Representation>
                  </AdaptationSet></Period>
                </MPD>"""
            net.origin.serve("/a.mpd", manifest.trimIndent().encodeToByteArray())
            assertRefused("a manifest's part at $scheme", "/a.mpd", MediaTypeMessage.DASH)
        }
    }

    private fun assertRefused(what: String, read: () -> Unit) {
        val error = assertThrows(what, IOException::class.java) { read() }
        assertEquals(what, LoadFault.FINAL, faultOf(error))
        assertEquals(what, FailureKindMessage.UNSUPPORTED, failureOf(error).kind)
        assertNobodyCame(what)
    }

    @Test
    fun `nor a subtitle, nor what lies on the device`() {
        // Media3's own way to a file on the device takes both `udp:` and `rtmp:`.
        val network = net.open(sourceOf("file:///film.m3u8", isLocal = true))
        for (scheme in schemes) {
            val address = address(scheme)
            assertRefused("a subtitle at $scheme") { network.subtitle(subtitleAt(address)).read(address) }
            for (role in Role.entries - Role.LICENCE) assertRefused("$role at $scheme") { network.source(role).read(address) }
            // OkHttp knows no other addresses than those of the web.
            assertThrows(IOException::class.java) { network.source(Role.LICENCE).read(address) }
            assertNobodyCame("a licence at $scheme")
            assertRefused("a file at $scheme") { network.file().read(address) }
        }
        network.close()
    }

    @Test
    fun `a file on the device still plays, and so does what it names on the web`() {
        val file = File.createTempFile("film", ".ts").apply { writeText("0123") }
        val network = net.open(sourceOf(file.path, isLocal = true))
        for (address in listOf(file.path, Uri.fromFile(file).toString(), "data:text/plain,0123")) {
            assertEquals(address, "0123", network.file().read(address))
            assertEquals(address, "0123", network.source(Role.MEDIA).read(address))
            assertEquals(address, "0123", network.subtitle(subtitleAt(address)).read(address))
        }
        net.origin.serve("/1.ts", "4567".encodeToByteArray())
        val address = net.origin.at("/1.ts", host = "127.0.0.1")
        assertEquals("4567", network.source(Role.MEDIA).read(address))
        assertEquals("4567", network.subtitle(subtitleAt(address)).read(address))
        network.close()
        file.delete()
    }

    private fun subtitleAt(address: String) =
        SkySubtitle(address, requestHeaders(), language = null, label = null, charset = null, MimeTypes.TEXT_VTT)
}
