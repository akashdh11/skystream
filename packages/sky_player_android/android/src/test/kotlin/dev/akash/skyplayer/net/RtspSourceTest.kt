package dev.akash.skyplayer.net

import androidx.media3.common.C
import dev.akash.skyplayer.FakePicture
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowLog

/** A media server's channels and recordings in the whole player. Only the decoders pretend. */
@RunWith(RobolectricTestRunner::class)
internal class RtspSourceTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()

    private lateinit var server: RtspServer
    private val others = threads()

    @After
    fun close() {
        // Whatever was played, nobody hears where it was, nor who has watched it.
        bench.player.stop()
        // What another test has left open is told of by its folder, which has that test's name with all its words.
        val logs = ShadowLog.getLogs().map { "${it.msg} ${it.throwable?.stackTraceToString()}" }
            .map { it.replace(Regex("""robolectric-\S+"""), "") }
        for (said in logs + bench.told.map(Any::toString)) {
            for (secret in listOf("camera.example", "viewer", "pass")) assertFalse(said, secret in said)
        }
        try {
            bench.runUntil("no thread is left") { (threads() - others).isEmpty() }
        } catch (e: AssertionError) {
            val left = (threads() - others).joinToString("\n") { "$it\n  " + it.stackTrace.joinToString("\n  ") }
            throw AssertionError("${e.message}\n$left", e)
        }
        bench.runUntil("the server is left alone") { server.open == 0 }
        server.close()
    }

    /** What Media3 loads with. One thread is for all of its players, and lives as long as the app. */
    private fun threads() = Thread.getAllStackTraces().keys.filter {
        it.isAlive && it.name.startsWith("ExoPlayer:") && it.name != "ExoPlayer:BackgroundExecutor"
    }

    private fun play(uri: String = server.at(), startMs: Long? = null, isLiveHint: Boolean? = true) {
        bench.isReal = true
        bench.openNetwork = { net.open(it.copy(isLiveHint = isLiveHint)) }
        bench.player.open(bench.request(1, startMs, isLocal = false, uri = uri))
    }

    private fun seek(ms: Long) = bench.player.seekTo(seekId = ms, positionMs = ms, keyframe = false)

    private fun awaitPlaying() = bench.runUntil("it plays") { bench.now.playing }

    private val failures: List<EventMessage> get() = bench.events.filter { it.kind == EventKindMessage.FAILED }

    private fun assertFails(kind: FailureKindMessage, status: Int? = null) {
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(kind to status?.toLong(), failures.last().failureKind to failures.last().httpStatus)
    }

    private fun asked(method: String) = server.asked.filter { it.method == method }

    // Channels.

    @Test
    fun `a channel plays over its own line, and can't be sought in`() {
        server = RtspServer()
        play()
        awaitPlaying()
        bench.runUntil("it goes on") { bench.now.positionMs > 1_000 }
        assertTrue(bench.now.isLive)
        assertFalse(bench.now.isSeekable)
        assertTrue(asked("SETUP").all { "TCP" in it["Transport"]!! })
        assertEquals(2, asked("SETUP").size)
        assertEquals(emptyList<EventMessage>(), failures)
    }

    @Test
    fun `it comes back after a break of five seconds`() {
        server = RtspServer()
        play()
        awaitPlaying()
        server.isDown = true
        server.hangUp()
        bench.runUntil("the break shows") { bench.now.state == PlaybackStateMessage.BUFFERING }
        val brokeAt = System.nanoTime()
        bench.runUntil("the app hears of it") { failures.isNotEmpty() }
        assertEquals(FailureKindMessage.NETWORK to true, failures.last().failureKind to failures.last().recoverable)
        bench.runUntil("five seconds are over") { System.nanoTime() - brokeAt > 5_000_000_000 }
        server.isDown = false
        awaitPlaying()
        assertTrue(bench.snapshots.none { it.state == PlaybackStateMessage.ENDED })
    }

    @Test
    fun `while it is paused only so much is read, and then it goes on`() {
        server = RtspServer()
        server.pictureBytes = 60_000
        play()
        awaitPlaying()
        bench.player.pause()
        // At ten pictures a second that is 600 kB a second. The buffer takes two seconds.
        var before = -1L
        bench.runUntil("the server can't get rid of any more") {
            val now = server.sentBytes
            Thread.sleep(500)
            (now == before).also { before = now }
        }
        assertTrue("$before", before < 16_000_000)
        bench.player.play()
        val from = bench.now.positionMs
        bench.runUntil("it goes on") { bench.now.positionMs > from + 3_000 && bench.now.playing }
        assertTrue(server.sentBytes > before)
    }

    @Test
    fun `back to live is a new beginning`() {
        server = RtspServer()
        play()
        awaitPlaying()
        bench.runUntil("it goes on") { bench.now.positionMs > 1_000 }
        bench.player.seekToLiveEdge()
        bench.runUntil("the server is asked") { asked("PLAY").size == 2 }
        bench.runUntil("it plays") { bench.now.playing && bench.exo.currentPosition in 300..3_000 }
        assertEquals(emptyList<EventMessage>(), failures)
    }

    @Test
    fun `a picture that is switched off comes back without asking the server`() {
        server = RtspServer()
        play()
        awaitPlaying()
        fun picture(isOff: Boolean) {
            bench.exo.trackSelectionParameters = bench.exo.trackSelectionParameters.buildUpon()
                .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, isOff).build()
        }
        picture(isOff = true)
        val from = bench.exo.currentPosition
        bench.runUntil("the sound goes on") { bench.exo.currentPosition > from + 1_500 && bench.now.playing }
        picture(isOff = false)
        val back = bench.exo.currentPosition
        bench.runUntil("both go on") { bench.exo.currentPosition > back + 1_500 && bench.now.playing }
        assertEquals(1, asked("PLAY").size)
        assertEquals(emptyList<EventMessage>(), failures)
    }

    // Recordings.

    @Test
    fun `a recording has a length, can be sought in both ways, and ends`() {
        server = RtspServer(lengthMs = 60_000)
        play(isLiveHint = false)
        awaitPlaying()
        assertEquals(60_000L, bench.now.durationMs)
        assertTrue(bench.now.isSeekable)
        assertFalse(bench.now.isLive)
        for (target in listOf(40_000L, 40_300L, 20_000L, 0L, 57_000L)) {
            seek(target)
            bench.runUntil("it plays at $target") {
                bench.now.playing && bench.exo.currentPosition in target + 300..target + 2_500
            }
        }
        bench.runUntil(PlaybackStateMessage.ENDED)
        // Until a slow server has answered, nothing comes. That isn't the end once more.
        server.answer = {
            if (it.method == "PLAY") Thread.sleep(700)
            null
        }
        seek(0)
        val before = bench.snapshots.size
        bench.runUntil("it plays from the start") { bench.now.playing && bench.exo.currentPosition in 300..2_500 }
        assertTrue(bench.snapshots.drop(before).none { it.state == PlaybackStateMessage.ENDED })
        // A decoder that was told of an end takes nothing more, and the clock runs on without it.
        val picture = bench.builds.last().picture
        picture.flow = FakePicture.Flow.SHOWN
        bench.runUntil("pictures come") { picture.counters.queuedInputBufferCount > 10 }
        assertEquals(1, server.accepted)
        assertEquals(emptyList<EventMessage>(), failures)
    }

    @Test
    fun `it begins where it is to begin, and a break isn't its end`() {
        server = RtspServer(lengthMs = 60_000)
        play(startMs = 30_000, isLiveHint = false)
        awaitPlaying()
        assertTrue(bench.exo.currentPosition >= 30_000)
        assertEquals("npt=30.000-", asked("PLAY").single()["Range"])
        server.hangUp()
        bench.runUntil("it has begun again") { server.accepted > 1 }
        awaitPlaying()
        assertTrue(bench.exo.currentPosition in 30_000..36_000)
        assertTrue(bench.snapshots.none { it.state == PlaybackStateMessage.ENDED })
    }

    @Test
    fun `a server that hangs up just before the end has shown all of it`() {
        server = RtspServer(lengthMs = 60_000)
        server.lastMs = 57_000
        server.hangsUp = true
        play(startMs = 55_000, isLiveHint = false)
        bench.runUntil(PlaybackStateMessage.ENDED)
        assertEquals(1, server.accepted)
        assertEquals(emptyList<EventMessage>(), failures)
    }

    @Test
    fun `a server that can't pause, or doesn't say so, gets a new session for a seek`() {
        server = RtspServer(lengthMs = 60_000)
        play(isLiveHint = false)
        awaitPlaying()
        for ((answer, target) in listOf("RTSP/1.0 405 Method Not Allowed" to 40_000L, "" to 20_000L)) {
            val before = server.accepted
            server.answer = { answer.takeIf { _ -> it.method == "PAUSE" } }
            seek(target)
            bench.runUntil("it plays at $target") {
                bench.now.playing && bench.exo.currentPosition in target + 300..target + 3_000
            }
            assertEquals(before + 1, server.accepted)
        }
    }

    @Test
    fun `one that is longer than was promised plays on, and silence is its end`() {
        server = RtspServer(lengthMs = 10_000)
        server.lastMs = 17_000
        play(startMs = 8_000, isLiveHint = false)
        bench.runUntil("it is past its length") { bench.now.positionMs > 12_000 }
        server.isMute = true
        bench.runUntil("it waits") { bench.now.state == PlaybackStateMessage.BUFFERING }
        val waitsSince = System.nanoTime()
        bench.runUntil("that takes two seconds") { System.nanoTime() - waitsSince > 2_000_000_000 }
        server.isMute = false
        bench.runUntil("it goes on") { bench.now.playing && bench.now.positionMs > 14_500 }
        assertTrue(bench.snapshots.none { it.state == PlaybackStateMessage.ENDED })
        bench.runUntil(PlaybackStateMessage.ENDED)
        assertEquals(1, server.accepted)
        assertEquals(emptyList<EventMessage>(), failures)
    }

    @Test
    fun `where the server has nothing at a place near the end, that is the end`() {
        server = RtspServer(lengthMs = 60_000)
        play(isLiveHint = false)
        awaitPlaying()
        server.answer = { "RTSP/1.0 457 Invalid Range".takeIf { _ -> it.method == "PLAY" } }
        seek(59_900)
        bench.runUntil(PlaybackStateMessage.ENDED)
    }

    @Test
    fun `a server that never says where it plays plays only from the start`() {
        server = RtspServer(lengthMs = 60_000)
        server.edit = { _, answer -> answer.substringBefore("\r\nRTP-Info") }
        play(isLiveHint = false)
        awaitPlaying()
        assertFalse(bench.now.isSeekable)
        bench.runUntil("it goes on") { bench.now.positionMs > 1_000 }
        server.hangUp()
        // Media3's clock would begin at zero again, and at its end the rest would begin once more, for ever.
        assertFails(FailureKindMessage.UNSUPPORTED)
    }

    // Who may watch.

    @Test
    fun `the name and the password of the link open the door, whatever is in them`() {
        for (byDigest in listOf(true, false)) {
            server = RtspServer()
            server.viewer = "viewer:p@ss:w/rd"
            server.asksByDigest = byDigest
            play(server.at(user = "viewer:p@ss:w%2Frd"))
            awaitPlaying()
            assertEquals(emptyList<EventMessage>(), failures)
            assertTrue(server.asked.none { "viewer" in it.address })
            if (byDigest) {
                bench.player.stop()
                bench.runUntil("the server is left alone") { server.open == 0 }
                server.close()
            }
        }
    }

    @Test
    fun `the wrong ones don't, and the app hears the server's number`() {
        server = RtspServer()
        server.viewer = "viewer:password"
        play(server.at(user = "viewer:passport"))
        assertFails(FailureKindMessage.NETWORK, 401)
        play()
        assertFails(FailureKindMessage.NETWORK, 401)
    }

    // What a server says no with.

    @Test
    fun `a refusal goes by its number, as in HTTP, whenever it comes`() {
        server = RtspServer()
        val kinds = mapOf(
            400 to FailureKindMessage.NETWORK,
            403 to FailureKindMessage.EXPIRED,
            404 to FailureKindMessage.NETWORK,
            453 to FailureKindMessage.NETWORK,
            503 to FailureKindMessage.NETWORK,
        )
        for ((status, kind) in kinds) {
            for (method in listOf("OPTIONS", "DESCRIBE", "SETUP", "PLAY")) {
                // This is how a much used server does it: without the number of the request.
                server.answer = { "RTSP/1.0 $status No\r\nCSeq: none\r\nAllow: DESCRIBE".takeIf { _ -> it.method == method } }
                play()
                assertFails(kind, status)
            }
        }
    }

    @Test
    fun `nobody follows a server that sends one on, to wherever it is`() {
        val other = RtspServer()
        server = RtspServer()
        for (target in listOf(other.at(), "http://films.example/film", "udp://@239.1.1.1:5000", server.at("/other"))) {
            for (status in listOf(301, 302, 303, 305)) {
                server.answer = { "RTSP/1.0 $status Moved\r\nLocation: $target".takeIf { _ -> it.method == "DESCRIBE" } }
                play()
                assertFails(FailureKindMessage.UNSUPPORTED)
            }
        }
        assertEquals(0, other.accepted)
        assertTrue(server.asked.none { it.address.endsWith("/other") })
        other.close()
    }

    @Test
    fun `where the server won't send over its line it is asked for UDP`() {
        server = RtspServer()
        server.answer = {
            "RTSP/1.0 461 Unsupported Transport".takeIf { _ -> it.method == "SETUP" && "TCP" in it["Transport"]!! }
        }
        play()
        awaitPlaying()
        bench.runUntil("it goes on") { bench.now.positionMs > 1_000 }
        assertTrue("TCP" !in asked("SETUP").last()["Transport"]!!)
        server.hangUp()
        // The next session knows it.
        val before = asked("SETUP").size
        bench.runUntil("it plays again") { asked("SETUP").size > before && bench.now.playing }
        assertTrue(asked("SETUP").drop(before).none { "TCP" in it["Transport"]!! })
    }

    @Test
    fun `and where it won't do that either, that is its last word`() {
        server = RtspServer()
        server.answer = { "RTSP/1.0 461 Unsupported Transport".takeIf { _ -> it.method == "SETUP" } }
        play()
        assertFails(FailureKindMessage.NETWORK, 461)
    }

    // Servers that don't do as they should.

    @Test
    fun `whatever a server says, the app lives on`() {
        server = RtspServer()
        val odd = mapOf<String, (RtspServer.Request) -> String?>(
            "no RTSP" to { "HTTP/1.1 200 OK" },
            "nothing in it" to { "RTSP/1.0 200 OK".takeIf { _ -> it.method == "DESCRIBE" } },
            "no description" to { "RTSP/1.0 200 OK\r\n\r\n<html>Hello</html>".takeIf { _ -> it.method == "DESCRIBE" } },
            "no session" to { "RTSP/1.0 200 OK".takeIf { _ -> it.method == "SETUP" } },
            "no track that anybody knows" to {
                "RTSP/1.0 200 OK\r\n\r\nv=0\r\nm=video 0 RTP/AVP 33\r\na=control:t\r\n".takeIf { _ -> it.method == "DESCRIBE" }
            },
        )
        for ((what, answer) in odd) {
            server.answer = answer
            play()
            bench.runUntil("$what is a failure") { bench.now.state == PlaybackStateMessage.FAILED }
            assertTrue(what, failures.last().failureKind in listOf(FailureKindMessage.SOURCE, FailureKindMessage.UNSUPPORTED))
        }
    }

    @Test
    fun `what is odd in an answer doesn't keep the rest from playing`() {
        server = RtspServer()
        server.edit = { request, answer ->
            when (request.method) {
                "OPTIONS" -> "$answer, SOMETHING_ELSE\r\nno header"
                // An empty name, a clock instead of a time, and two tracks that can't be read.
                "DESCRIBE" -> answer.replace("s=Films", "s=").replace("npt=now-", "clock=20260101T000000Z-")
                    .replace("t=0 0\r\n", "") + "m=audio 0 RTP/AVP 98\r\na=rtpmap:98 mpeg4-generic/48000/2\r\n" +
                    "m=application 0 RTP/AVP 107\r\na=rtpmap:107 vnd.onvif.metadata/90000\r\na=control:t\r\n"
                // Other channels than those it was asked for.
                "SETUP" -> answer.replace("timeout=60", "timeout=0;other=1").replace("=0-1", "=6-7").replace("=2-3", "=0-1")
                "PLAY" -> answer.replace("npt=0.000-", "clock=20260101T000000Z-").replace("camera.example", "192.0.2.7")
                else -> answer
            }
        }
        play()
        awaitPlaying()
        bench.runUntil("it goes on") { bench.now.positionMs > 1_500 }
        // With no patience at all Media3 would do nothing but ask.
        assertEquals(1, asked("OPTIONS").size)
        assertEquals(emptyList<EventMessage>(), failures)
    }

    @Test
    fun `a server that says nothing, or plays nothing, is a failure of the network`() {
        server = RtspServer()
        server.answer = { "" }
        play()
        assertFails(FailureKindMessage.NETWORK)
        server.answer = { null }
        server.isMute = true
        play()
        assertFails(FailureKindMessage.NETWORK)
        assertEquals(1, asked("PLAY").size)
    }

    @Test
    fun `reports are no media`() {
        server = RtspServer()
        server.reports = true
        play()
        awaitPlaying()
        assertEquals(1, server.accepted)
        server.isMute = true
        bench.runUntil("the app hears of it") { failures.isNotEmpty() }
        assertEquals(FailureKindMessage.NETWORK, failures.last().failureKind)
    }

    @Test
    fun `a server may ask, too, and needn't answer when it hears that somebody is still there`() {
        server = RtspServer()
        server.edit = { _, answer -> answer.replace("timeout=60", "timeout=10") }
        play()
        awaitPlaying()
        server.answer = { "".takeIf { _ -> it.method == "OPTIONS" } }
        for (method in listOf("SET_PARAMETER", "GET_PARAMETER", "OPTIONS", "ANNOUNCE", "REDIRECT", "SOMETHING_ELSE")) {
            server.ask(method)
        }
        // By then each answer would be overdue.
        bench.runUntil("it goes on") { bench.now.positionMs > 15_000 }
        assertEquals(List(6) { "405" to "9" }, asked("RTSP/1.0").map { it.address to it["CSeq"] })
        assertTrue(asked("OPTIONS").size > 1)
        assertEquals(1, server.accepted)
        assertEquals(emptyList<EventMessage>(), failures)
    }

    @Test
    fun `no server can make Media3 take on more than it can bear`() {
        server = RtspServer()
        server.edit = { request, answer ->
            when (request.method) {
                // Media3 would wait for so much.
                "DESCRIBE" -> answer.replace("\r\n\r\n", "\r\nX-Content-Length: 999999999\r\n\r\n") +
                    "m=audio 0 RTP/AVP 0\r\na=control:track1\r\n".repeat(5_000)
                else -> answer
            }
        }
        play()
        bench.runUntil("the server is asked for the tracks") { asked("PLAY").isNotEmpty() || failures.isNotEmpty() }
        assertEquals(16, asked("SETUP").size)
        server.edit = { request, answer ->
            if (request.method == "SETUP") answer.replace("Transport: ", "Transport: Content-Length: 999999999;") else answer
        }
        play()
        assertFails(FailureKindMessage.SOURCE)
    }

    @Test
    fun `whoever stops while the server thinks doesn't wait for it`() {
        server = RtspServer()
        server.answer = { "".takeIf { _ -> it.method == "DESCRIBE" } }
        play()
        bench.runUntil("the server is asked") { asked("DESCRIBE").isNotEmpty() }
        val began = System.nanoTime()
        bench.player.stop()
        bench.runUntil("no thread is left") { (threads() - others).isEmpty() }
        assertTrue(System.nanoTime() - began < 5_000_000_000)
    }

    @Test
    fun `nor is there anything at an address without a server`() {
        server = RtspServer()
        play("rtsp:///live")
        assertFails(FailureKindMessage.SOURCE)
        play("rtsp://camera.example:99999/live")
        assertFails(FailureKindMessage.SOURCE)
        play(server.at().replace("${server.port}", "1"))
        assertFails(FailureKindMessage.NETWORK)
    }
}
