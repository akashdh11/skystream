package dev.akash.skyplayer.session

import android.app.Activity
import android.view.KeyEvent
import androidx.media3.session.AndroidsSide
import androidx.media3.session.isGone
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.SkyPlayer
import dev.akash.skyplayer.SkyPlayerSink
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.RemoteActionMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.stream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner

/** The session with the whole player behind it, and Android at its other side. */
@RunWith(RobolectricTestRunner::class)
internal class SkySessionTest {
    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player
    private val android get() = AndroidsSide(player.session.media!!)

    private val film = MediaMetadataMessage("A film", hasNext = false, hasPrevious = false, canSeek = true, subtitle = "2025")
    private val episode = MediaMetadataMessage("A show", hasNext = true, hasPrevious = true, canSeek = true, subtitle = "S1 E2")

    private fun open(openId: Long, metadata: MediaMetadataMessage? = film, autoPlay: Boolean = true, startMs: Long? = null) {
        player.open(bench.request(openId, startMs, autoPlay).copy(metadata = metadata))
        bench.idle()
    }

    /** What Dart is told during [work], as events of remote commands. */
    private fun commands(work: () -> Unit): List<List<Any?>> {
        val before = bench.events.size
        work()
        bench.idle()
        return bench.events.drop(before).filter { it.kind == EventKindMessage.REMOTE_COMMAND }
            .map { listOf(it.remoteAction, it.remoteHandled, it.remotePositionMs) }
    }

    // What the system asks for.

    @Test
    fun `pause and play are done, and told behind the snapshot that shows them`() {
        open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(listOf(listOf(RemoteActionMessage.PAUSE, true, null)), commands { android.pause() })
        assertFalse(bench.exo.playWhenReady)
        assertEquals("PAUSED", android.reads)
        val told = bench.told.takeLast(2)
        assertTrue((told.first() as SnapshotMessage).paused)
        assertEquals(EventKindMessage.REMOTE_COMMAND, (told.last() as EventMessage).kind)

        assertEquals(listOf(listOf(RemoteActionMessage.PLAY, true, null)), commands { android.play() })
        assertTrue(bench.exo.playWhenReady)
        bench.runUntil("it plays on") { bench.now.playing }
        assertEquals("PLAYING", android.reads)
    }

    @Test
    fun `the keys of a headset and a remote do the same`() {
        open(openId = 1, episode)
        bench.runUntil("it plays") { bench.now.playing }
        fun press(key: Int) = commands {
            android.press(key)
            // One press of a headset's only button may be the first of two.
            bench.pass(1_000)
        }.map { it.first() to it[1] }
        assertEquals(listOf(RemoteActionMessage.PAUSE to true), press(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE))
        assertEquals(listOf(RemoteActionMessage.PLAY to true), press(KeyEvent.KEYCODE_HEADSETHOOK))
        assertEquals(listOf(RemoteActionMessage.PAUSE to true), press(KeyEvent.KEYCODE_MEDIA_PAUSE))
        assertEquals(listOf(RemoteActionMessage.PLAY to true), press(KeyEvent.KEYCODE_MEDIA_PLAY))
        assertEquals(listOf(RemoteActionMessage.NEXT to false), press(KeyEvent.KEYCODE_MEDIA_NEXT))
        assertEquals(listOf(RemoteActionMessage.PREVIOUS to false), press(KeyEvent.KEYCODE_MEDIA_PREVIOUS))
        assertEquals(listOf(RemoteActionMessage.SEEK_FORWARD to true), press(KeyEvent.KEYCODE_MEDIA_FAST_FORWARD))
        assertEquals(listOf(RemoteActionMessage.SEEK_BACKWARD to true), press(KeyEvent.KEYCODE_MEDIA_REWIND))
    }

    @Test
    fun `a seek is the engine's own, and its number stays Dart's`() {
        open(openId = 1, autoPlay = false)
        bench.runUntil(PlaybackStateMessage.READY)
        player.seekTo(seekId = 4, positionMs = 10_000, keyframe = false)
        bench.runUntil(PlaybackStateMessage.READY)

        val told = commands {
            android.seekTo(40_000)
            bench.idle()
            // At once, as after a seek of Dart's.
            assertEquals(40_000L, android.positionMs)
        }
        assertEquals(listOf(listOf(RemoteActionMessage.SEEK_TO, true, 40_000L)), told)
        assertEquals(4L, bench.now.seekId)
        bench.runUntil(PlaybackStateMessage.READY)
        assertEquals(40_000L, bench.now.positionMs)

        assertEquals(listOf(listOf(RemoteActionMessage.SEEK_FORWARD, true, null)), commands { android.forward() })
        assertEquals(50_000L, bench.now.positionMs)
        assertEquals(listOf(listOf(RemoteActionMessage.SEEK_BACKWARD, true, null)), commands { android.back() })
        assertEquals(40_000L, bench.now.positionMs)
    }

    @Test
    fun `where the app allows no seek, one that comes all the same does nothing`() {
        open(openId = 1, film.copy(canSeek = false), autoPlay = false, startMs = 30_000)
        bench.runUntil(PlaybackStateMessage.READY)
        assertTrue("isn't about the film itself", bench.now.isSeekable)
        val told = commands {
            android.seekTo(40_000)
            android.forward()
            android.back()
            android.press(KeyEvent.KEYCODE_MEDIA_FAST_FORWARD)
        }
        assertEquals(emptyList<Any>(), told)
        assertEquals(30_000L, bench.now.positionMs)

        player.setMediaMetadata(film)
        bench.idle()
        assertEquals(listOf(listOf(RemoteActionMessage.SEEK_FORWARD, true, null)), commands { android.forward() })
        assertEquals(40_000L, bench.now.positionMs)
    }

    @Test
    fun `next and previous are only told, and only there when the app has them`() {
        open(openId = 1, episode, startMs = 30_000)
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue(android.buttons.containsAll(setOf("next", "previous")))
        val positionMs = bench.now.positionMs
        assertEquals(listOf(listOf(RemoteActionMessage.NEXT, false, null)), commands { android.next() })
        assertEquals(listOf(listOf(RemoteActionMessage.PREVIOUS, false, null)), commands { android.previous() })
        assertTrue(bench.now.playing && bench.now.positionMs >= positionMs)

        player.setMediaMetadata(film)
        bench.idle()
        assertTrue(android.buttons.none { it == "next" || it == "previous" })
        assertEquals(emptyList<Any>(), commands { android.next() })
        assertEquals(emptyList<Any>(), commands { android.previous() })
    }

    @Test
    fun `stop pauses, and play begins again at the end`() {
        bench.playShortFilm(lengthMs = 1_000)
        open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(listOf(listOf(RemoteActionMessage.STOP, true, null)), commands { android.stop() })
        assertTrue(bench.now.paused)
        commands { android.play() }
        bench.runUntil(PlaybackStateMessage.ENDED)
        assertEquals("STOPPED", android.reads)
        assertEquals(
            listOf(listOf(RemoteActionMessage.SEEK_TO, true, 0L), listOf(RemoteActionMessage.PLAY, true, null)),
            commands { android.play() },
        )
        bench.runUntil("it plays again") { bench.now.playing }
    }

    // What the system reads.

    @Test
    fun `it buffers while it opens, then plays, with title, line and length`() {
        val network = bench.hold()
        bench.openNetwork = { source -> bench.networkTo(source).also { network.await() } }
        open(openId = 1)
        assertEquals("BUFFERING", android.reads)
        assertEquals(0f, android.speed)
        network.countDown()
        bench.runUntil("it plays") { bench.now.playing }
        android.run {
            assertEquals("PLAYING", reads)
            assertEquals(1f, speed)
            assertEquals(listOf("A film", "2025", 60_000L), listOf(title, line, lengthMs))
            assertEquals(setOf("pause", "stop", "bar", "forward", "back"), buttons)
        }
    }

    @Test
    fun `another ExoPlayer, and another open, keep the session`() {
        open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        val session = player.session.media
        val before = bench.snapshots.size
        player.playback!!.rebuild(delayMs = 500)
        bench.idle()
        assertNull(player.playback!!.exo)
        assertEquals("BUFFERING", android.reads)
        assertTrue(android.positionMs >= bench.snapshots[before - 1].positionMs)
        bench.runUntil("it plays on") { bench.now.playing && bench.builds.size == 2 }
        assertEquals("PLAYING", android.reads)

        // Without words of its own the next one keeps them.
        open(openId = 2, metadata = null)
        assertEquals(listOf("BUFFERING", "A film", 0L), android.run { listOf(reads, title, positionMs) })
        open(openId = 3, episode)
        assertEquals("A show", android.title)
        assertSame(session, player.session.media)
    }

    @Test
    fun `a failure leaves the session to the next try, and Play asks the app for one`() {
        bench.openNetwork = { throw java.io.IOException("https://secret.example/key") }
        open(openId = 1, episode)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals("NONE", android.reads)
        assertFalse(android.all, "secret" in android.all)
        assertEquals(setOf("play", "stop", "next", "previous"), android.buttons)
        assertEquals(listOf(listOf(RemoteActionMessage.PLAY, false, null)), commands { android.play() })
        assertEquals(listOf(listOf(RemoteActionMessage.PLAY, false, null)), commands {
            android.press(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
            bench.pass(1_000)
        })
        assertEquals("nothing is opened here", PlaybackStateMessage.FAILED, bench.now.state)
    }

    @Test
    fun `a channel without a window has no length and no bar`() {
        bench.timeline = stream
        // Nobody has to find out whether it is one.
        val request = bench.request(1).run { copy(metadata = film, source = source.copy(isLiveHint = true)) }
        player.open(request)
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue(bench.now.isLive)
        assertTrue("${android.lengthMs}", android.lengthMs < 0)
        assertEquals(setOf("pause", "stop"), android.buttons)
    }

    @Test
    fun `no address and no header gets out`() {
        val request = bench.request(1, uri = "file:///secret/film.mp4", headers = mapOf("Cookie" to "secret"))
        player.open(request.copy(metadata = film.copy(artworkUri = "http://127.0.0.1:1/secret.jpg")))
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue(android.all, "A film" in android.all)
        assertFalse(android.all, "secret" in android.all)
    }

    // Who has it, and until when.

    @Test
    fun `without a title there is no session, and with stop and dispose it goes`() {
        open(openId = 1, metadata = null)
        assertNull(player.session.media)
        player.setMediaMetadata(film)
        assertEquals("A film", android.title)
        player.setMediaMetadata(null)
        assertNull(player.session.media)

        player.setMediaMetadata(film)
        val session = player.session.media!!
        player.stop()
        assertNull(player.session.media)
        assertTrue(session.isGone)
        open(openId = 2, metadata = null)
        val next = player.session.media!!
        player.release()
        assertNull(player.session.media)
        assertTrue(next.isGone)
    }

    @Test
    fun `a key that the app on the screen has no use for goes to whoever has the buttons`() {
        fun newActivity() = Robolectric.buildActivity(Activity::class.java).create().get()
        val first = newActivity()
        bench.tools.sessions.attach(first)
        assertNull(first.mediaController)
        open(openId = 1)
        assertEquals(player.session.media!!.platformToken, first.mediaController.sessionToken)
        bench.tools.sessions.detach()
        assertNull(first.mediaController)

        val next = newActivity()
        bench.tools.sessions.attach(next)
        assertEquals(player.session.media!!.platformToken, next.mediaController.sessionToken)
        player.stop()
        bench.idle()
        assertNull(next.mediaController)
    }

    @Test
    fun `of two players the one that was started last has the buttons, and gives them back`() {
        val silent = object : SkyPlayerSink {
            override fun snapshot(message: SnapshotMessage) = Unit
            override fun event(message: EventMessage) = Unit
        }
        val other = SkyPlayer(bench.tools, silent)
        try {
            open(openId = 1)
            val first = player.session.media!!
            // A preview, which has no title.
            other.open(bench.request(openId = 1))
            assertNull(other.session.media)
            assertSame(first, player.session.media)
            // One that only gets ready.
            other.open(bench.request(openId = 2, autoPlay = false).copy(metadata = episode))
            assertNull(other.session.media)

            other.play()
            assertEquals("A show", AndroidsSide(other.session.media!!).title)
            assertNull(player.session.media)
            assertTrue(first.isGone)

            other.release()
            assertNull(other.session.media)
            assertEquals("A film", android.title)
            assertNotSame(first, player.session.media)
        } finally {
            if (other.playback != null) other.release()
        }
    }
}
