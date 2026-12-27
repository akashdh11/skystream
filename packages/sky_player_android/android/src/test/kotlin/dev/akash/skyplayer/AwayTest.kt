package dev.akash.skyplayer

import android.media.AudioManager
import android.os.Handler
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.exoplayer.ExoPlaybackException
import dev.akash.skyplayer.decode.optionsWith
import dev.akash.skyplayer.errors.Errors
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.screen.SkyPlayerView
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.MockResponseBody
import okio.BufferedSink
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** Somebody leaves the app in the middle of a film and comes back: what the viewer finds, and what Dart hears. */
@RunWith(RobolectricTestRunner::class)
internal class AwayTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player
    private val audio = shadowOf(bench.context.getSystemService(AudioManager::class.java))
    private val failures get() = bench.events.filter { it.kind == EventKindMessage.FAILED }

    /** Whether a test is about something that fails with somebody there to see it. */
    private var mayFail = false

    @After
    fun `nothing is told as failed`() {
        if (!mayFail) assertEquals(emptyList<Any>(), failures)
    }

    private fun play(startMs: Long? = 10_000) {
        bench.open(openId = 1, startMs = startMs)
        awaitPlaying()
    }

    private fun awaitPlaying() = bench.runUntil("it plays") { bench.now.playing }

    private fun leave() {
        player.setOnScreen(false)
        bench.idle()
    }

    private fun comeBack(hasOthersSound: Boolean = false) = player.setOnScreen(true, hasOthersSound)

    /** Away for so long that the ExoPlayer is let go of. */
    private fun leaveForLong() {
        leave()
        bench.pass(30_000)
        bench.runUntil("the decoder is let go of") { "${bench.builds.size} has let go" in bench.happened }
        assertNull(player.playback!!.exo)
    }

    private fun soundChange(change: Int) {
        val listener = audio.lastAudioFocusRequest.listener
        Handler(bench.exo.playbackLooper).post { listener.onAudioFocusChange(change) }
    }

    /** Without those that say the same as the one before. */
    private fun <T> List<T>.changes() = filterIndexed { i, it -> i == 0 || it != this[i - 1] }

    private fun reclaimed() = ExoPlaybackException.createForRenderer(
        IllegalStateException(), "MediaCodecVideoRenderer", 0, PlayerBench.PICTURE, C.FORMAT_HANDLED, null, false,
        PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED,
    )

    /** What was told from the place [from] on. */
    private fun since(from: Int) = bench.told.drop(from).filterIsInstance<SnapshotMessage>()

    @Test
    fun `back in time it plays on from where it was, in the same ExoPlayer`() {
        play()
        leave()
        assertTrue(bench.now.paused)
        assertFalse(bench.now.playing)
        val at = bench.now.positionMs
        bench.pass(15_000)
        assertEquals(at, bench.now.positionMs)
        val exo = bench.exo
        val from = bench.told.size
        comeBack()
        awaitPlaying()
        assertSame(exo, bench.exo)
        assertFalse(bench.now.paused)
        assertTrue("$at, ${since(from)}", since(from).all { it.positionMs in at - 100..at + 1_000 })
    }

    @Test
    fun `after a while the decoder is free, and back it goes on from where it was`() {
        play()
        val at = bench.now.positionMs
        leaveForLong()
        assertEquals(1, bench.builds.size)
        assertTrue(bench.now.paused)
        assertEquals(BUFFERING, bench.now.state)
        bench.pass(300_000)
        assertEquals(1, bench.builds.size)

        val from = bench.told.size
        comeBack()
        awaitPlaying()
        assertEquals(2, bench.builds.size)
        val told = since(from)
        assertEquals(listOf(BUFFERING, READY), told.map { it.state }.distinct())
        assertTrue("$at, $told", told.all { it.positionMs in at - 500..at + 1_500 && it.durationMs == 60_000L })
    }

    @Test
    fun `after more than ten minutes it stands paused at its place, with its picture, until somebody presses play`() {
        val view = SkyPlayerView(bench.context, player.screen)
        // Robolectric's has none.
        val surface = newSurface()
        val holder = object : SurfaceHolder by shadowOf(SurfaceView(bench.context)).fakeSurfaceHolder {
            override fun getSurface() = surface
        }
        fun isPictureSeen() = view.getChildAt(view.childCount - 1).visibility != View.VISIBLE
        view.surfaceCreated(holder)
        play()
        bench.runUntil("it is seen") { isPictureSeen() }
        val at = bench.now.positionMs
        // Android takes the surface of an app that is left.
        view.surfaceDestroyed(holder)
        leaveForLong()
        bench.pass(575_000)
        assertFalse(isPictureSeen())
        val from = bench.told.size
        comeBack()
        view.surfaceCreated(holder)
        bench.runUntil("it is seen again") { bench.builds.size == 2 && isPictureSeen() }
        bench.pass(5_000)
        assertEquals(READY, bench.now.state)
        assertEquals(1, bench.builds.last().picture.pictures)
        val told = since(from)
        assertTrue("$told", told.none { it.playing } && told.all { it.paused })
        assertEquals(false, bench.now.isDormant)
        assertTrue("$at, ${bench.now}", bench.now.positionMs in at - 500..at + 1_500)

        player.play()
        awaitPlaying()
        leave()
        bench.pass(20_000)
        comeBack()
        awaitPlaying()
    }

    @Test
    fun `so does one that has kept its ExoPlayer on a TV that was off, and not a moment earlier`() {
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        play(startMs = null)
        bench.runUntil("two seconds in") { bench.now.positionMs > 2_000 }
        for ((awayMs, goesOn) in listOf(599_000L to true, 601_000L to false)) {
            player.setOnScreen(isOnScreen = false, isOff = true)
            bench.pass(awayMs)
            comeBack()
            bench.pass(1_000)
            assertEquals("$awayMs", listOf(goesOn, !goesOn), listOf(bench.exo.playWhenReady, bench.now.paused))
            if (goesOn) awaitPlaying()
        }
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `Dart hears once that the film is put down, and once that it is taken up`() {
        play()
        val from = bench.told.size
        leave()
        bench.pass(29_000)
        assertFalse("the ExoPlayer is still there", since(from).any { it.isDormant == true })
        bench.pass(1_000)
        assertNull(player.playback!!.exo)
        bench.pass(300_000)
        assertEquals(1, since(from).count { it.isDormant == true })
        bench.now.run { assertEquals(listOf(true, true, false), listOf(isDormant, paused, playing)) }

        comeBack()
        awaitPlaying()
        assertEquals(listOf(false, true, false), since(from).map { it.isDormant }.changes())
        val back = since(from).last { it.isDormant == true }.let { since(from).indexOf(it) } + 1
        assertFalse("${since(from)[back]}", since(from)[back].paused)
    }

    @Test
    fun `what is asked for while it is put down counts from the return on`() {
        play()
        leaveForLong()
        val from = bench.told.size
        player.pause()
        player.seekTo(seekId = 5, positionMs = 40_000, keyframe = false)
        bench.idle()
        assertEquals(40_000L, bench.now.positionMs)
        assertEquals(5L, bench.now.seekId)
        player.play()
        player.pause()
        // Another film, and a stop in between.
        player.stop()
        assertEquals(listOf(false, false), bench.now.run { listOf(isDormant, paused) })
        bench.open(openId = 2, startMs = 20_000)
        bench.pass(60_000)
        assertEquals(1, bench.builds.size)
        assertTrue("from its first snapshot on", since(from).filter { it.openId == 2L }.all { it.isDormant == true })
        player.pause()
        bench.idle()
        comeBack()
        bench.runUntil(READY)
        assertEquals(2, bench.builds.size)
        assertEquals(listOf(false, true, false), bench.now.run { listOf(isDormant, paused, playing) })
        assertTrue("${bench.now}", bench.now.positionMs in 19_500..20_500)
    }

    @Test
    fun `when Android wants the memory the ExoPlayer goes at once`() {
        play()
        player.trim(40)
        assertNotNull(player.playback!!.exo)
        leave()
        player.trim(20)
        assertNotNull(player.playback!!.exo)
        player.trim(40)
        assertNull(player.playback!!.exo)
        comeBack()
        awaitPlaying()
    }

    @Test
    fun `what the viewer has paused stays paused, before or meanwhile, kept or let go of`() {
        play()
        player.pause()
        leave()
        comeBack()
        assertTrue(bench.now.paused)
        player.play()
        awaitPlaying()

        leaveForLong()
        player.pause()
        comeBack()
        bench.runUntil("it is there again") { bench.builds.size == 2 && bench.now.state == READY }
        assertTrue(bench.now.paused)
        assertFalse(bench.exo.playWhenReady)
    }

    @Test
    fun `what is to play while the app is away waits for its return`() {
        play()
        player.pause()
        leave()
        player.play()
        assertTrue(bench.now.paused)
        assertFalse(bench.exo.playWhenReady)
        comeBack()
        awaitPlaying()
    }

    // Others who want the sound.

    @Test
    fun `whoever answers a call finds the film paused`() {
        play()
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("it is held back") { bench.now.paused }
        leave()
        soundChange(AudioManager.AUDIOFOCUS_GAIN)
        comeBack()
        bench.pass(100)
        assertTrue(bench.now.paused)
        assertFalse(bench.exo.playWhenReady)
    }

    @Test
    fun `nor does it play over a call that is still going on`() {
        play()
        leave()
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("Media3 knows") { bench.exo.playbackSuppressionReason != 0 }
        comeBack()
        soundChange(AudioManager.AUDIOFOCUS_GAIN)
        bench.runUntil("the call is over") { bench.exo.playbackSuppressionReason == 0 }
        assertTrue(bench.now.paused)
    }

    @Test
    fun `the buffer's rules know of a call, in which Media3 still says that it plays`() {
        play()
        val control = bench.builds.last().needs.buffers.loadControl
        assertFalse(control.isHeld)
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("the call holds it") { control.isHeld }
        soundChange(AudioManager.AUDIOFOCUS_GAIN)
        bench.runUntil("the call is over") { !control.isHeld }
    }

    @Test
    fun `another app that took the sound meanwhile keeps it`() {
        play()
        leave()
        soundChange(AudioManager.AUDIOFOCUS_LOSS)
        bench.runUntil("Media3 has said so") { bench.now.paused }
        // It says so first, and gives the sound up after that, on a thread of its own.
        bench.runUntil("it has given it up") { audio.lastAbandonedAudioFocusRequest != null }
        comeBack()
        bench.pass(100)
        assertTrue(bench.now.paused)
        player.play()
        awaitPlaying()
    }

    @Test
    fun `so does one that plays when nothing of ours is left to hear of it`() {
        play()
        leaveForLong()
        comeBack(hasOthersSound = true)
        bench.runUntil("it is there again") { bench.builds.size == 2 && bench.now.state == READY }
        assertTrue(bench.now.paused)
    }

    @Test
    fun `a sound at the return is no reason while Media3 has kept it for us`() {
        play()
        leave()
        comeBack(hasOthersSound = true)
        awaitPlaying()
    }

    // What breaks.

    @Test
    fun `a decoder that is taken meanwhile is no failure`() {
        play()
        val at = bench.now.positionMs
        leave()
        bench.builds[0].picture.error = reclaimed()
        bench.runUntil("it is let go of") { player.playback!!.exo == null }
        assertEquals(BUFFERING, bench.now.state)
        comeBack()
        awaitPlaying()
        assertEquals(2, bench.builds.size)
        assertTrue(bench.now.positionMs in at - 500..at + 1_500)
    }

    @Test
    fun `nor is one whose loss shows only at the return, and the next loss has all its tries`() {
        play()
        leave()
        comeBack()
        bench.builds[0].picture.error = reclaimed()
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertEquals(emptyList<Any>(), failures)

        mayFail = true
        bench.builds[1].picture.error = reclaimed()
        bench.runUntil("it plays again") { bench.builds.size == 3 && bench.now.playing }
        assertEquals(listOf(true), failures.map { it.recoverable })
    }

    @Test
    fun `a link that has expired meanwhile is told at once, for the app has a new one`() {
        mayFail = true
        play()
        leaveForLong()
        bench.prepare = { it.picture.error = Errors.source(Errors.status(403), PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS) }
        comeBack()
        bench.runUntil("it is told") { failures.isNotEmpty() }
        assertEquals(listOf(FailureKindMessage.EXPIRED), failures.map { it.failureKind })
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `a decoder that breaks while somebody watches is told as before`() {
        mayFail = true
        play()
        bench.builds[0].picture.error = reclaimed()
        bench.runUntil("it is told") { failures.isNotEmpty() }
    }

    @Test
    fun `a decoder that hangs meanwhile is left to itself`() {
        play()
        leave()
        Handler(bench.exo.playbackLooper).post(bench.hold()::await)
        // Not at the thirty seconds, but since nobody answers.
        bench.pass(14_000)
        assertNull(player.playback!!.exo)
        comeBack()
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
    }

    // What is still opening.

    @Test
    fun `what is opened while the app is away is built at its return, and then it plays`() {
        leave()
        bench.open(openId = 1, startMs = 10_000)
        bench.idleUntil("its network is there") { bench.openNetworks == 1 }
        bench.pass(120_000)
        assertEquals(0, bench.builds.size)
        assertEquals(OPENING, bench.now.state)
        assertEquals(10_000L, bench.now.positionMs)
        comeBack()
        awaitPlaying()
        assertTrue(bench.now.positionMs >= 10_000)
    }

    @Test
    fun `an open that the viewer leaves waits, and begins anew`() {
        bench.prepare = { it.source.setAllowPreparation(false) }
        bench.open(openId = 1, startMs = 10_000)
        bench.runUntil("it is built") { bench.builds.size == 1 }
        leaveForLong()
        assertEquals(OPENING, bench.now.state)
        bench.prepare = {}
        comeBack()
        awaitPlaying()
        assertTrue(bench.now.positionMs >= 10_000)
    }

    @Test
    fun `one whose way to the source breaks meanwhile is tried again, and only then told`() {
        val way = bench.openNetwork
        bench.openNetwork = { throw IOException("no network") }
        leave()
        bench.open(openId = 1)
        bench.idleUntil("it has been tried") { bench.threads.none { it == "SkyPlayer open" } }
        bench.pass(60_000)
        assertEquals(OPENING, bench.now.state)
        bench.openNetwork = way
        comeBack()
        awaitPlaying()
    }

    @Test
    fun `a way to the source that takes for ever isn't too late while nobody waits`() {
        mayFail = true
        val held = bench.hold()
        val way = bench.openNetwork
        bench.openNetwork = {
            held.await()
            way(it)
        }
        bench.open(openId = 1)
        bench.pass(20_000)
        leave()
        bench.pass(60_000)
        comeBack()
        bench.pass(29_000)
        assertEquals(emptyList<Any>(), failures)
        bench.pass(1_000)
        assertEquals(listOf(false), failures.map { it.recoverable })
    }

    // Films that can't simply be begun anew.

    @Test
    fun `a film in which nothing can be sought keeps its ExoPlayer, as long as Android lets it`() {
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        play(startMs = null)
        bench.runUntil("two seconds in") { bench.now.positionMs > 2_000 }
        val exo = bench.exo
        leave()
        bench.pass(60_000)
        player.trim(40)
        val at = bench.now.positionMs
        comeBack()
        awaitPlaying()
        assertSame(exo, bench.exo)
        assertTrue(bench.now.positionMs >= at)

        leave()
        bench.pass(60_000)
        assertSame(exo, bench.exo)
    }

    /** The app has other sources, and knows how to begin this one again where it has none. */
    @Test
    fun `and where Android has taken its decoder, the app hears of it at the return, and nothing begins at the start`() {
        mayFail = true
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        // It shows while the app is away, or only once it is back.
        for ((turn, showsAway) in listOf(true, false).withIndex()) {
            bench.happened.clear()
            bench.open(openId = turn + 1L)
            bench.runUntil("two seconds in") { bench.now.openId == turn + 1L && bench.now.positionMs > 2_000 }
            val from = bench.told.size
            leave()
            val picture = bench.builds.last().picture
            if (showsAway) {
                picture.error = reclaimed()
                bench.runUntil("Android has taken its decoder") { player.playback!!.exo == null }
                assertEquals(turn, failures.size)
            }
            comeBack()
            if (!showsAway) picture.error = reclaimed()
            bench.runUntil("it is told") { failures.size == turn + 1 }
            assertEquals(FailureKindMessage.WHOLE_FILE_ONLY, failures.last().failureKind)
            assertEquals(false, failures.last().recoverable)
            bench.pass(5_000)
            assertEquals(turn + 1, bench.builds.size)
            assertTrue("${since(from)}", since(from).filter { it.openId == turn + 1L }.all { it.positionMs >= 1_900 })
        }
    }

    @Test
    fun `nor does one go of which only the part is known that has come`() {
        val parts = List(30) { mp4Fragment(it * 2_000L) }
        val first = parts.take(15).fold(mp4Front(), ByteArray::plus)
        val rest = parts.drop(15).fold(ByteArray(0), ByteArray::plus)
        // The rest comes once it plays. If all of it were there before the player looks, it would never see the length grow.
        val plays = CountDownLatch(1)
        net.origin.on("/film") {
            MockResponse.Builder().body(object : MockResponseBody {
                override val contentLength = (first.size + rest.size).toLong()

                override fun writeTo(sink: BufferedSink) {
                    sink.write(first).flush()
                    plays.await(20, TimeUnit.SECONDS)
                    sink.write(rest)
                }
            }).build()
        }
        playReal(startMs = null)
        bench.runUntil("eight seconds in") { bench.now.positionMs >= 8_000 }
        plays.countDown()
        bench.runUntil("all of it has come") { bench.exo.duration == 60_000L }
        leave()
        bench.pass(60_000)
        assertNotNull(player.playback!!.exo)
        val at = bench.now.positionMs
        comeBack()
        awaitPlaying()
        assertTrue(bench.now.positionMs >= at)
        assertEquals(1, bench.builds.size)
    }

    /** Two minutes, of which the header knows of twenty seconds. */
    @Test
    fun `a film that goes on behind the length it says goes on there in the next ExoPlayer too`() {
        net.origin.serve("/film", longFilm(clusters = 60, seconds = 20).bytes)
        playReal(startMs = null)
        bench.runUntil("behind its length") { bench.now.positionMs > 22_000 }
        for (turn in 2..3) {
            leaveForLong()
            val at = bench.now.positionMs
            val from = bench.told.size
            comeBack()
            bench.runUntil("it plays for the $turn. time") { bench.builds.size == turn && bench.now.playing }
            assertTrue("$at, ${bench.now}", bench.now.positionMs in at - 2_500..at + 2_500)
            bench.runUntil("it plays on") { bench.now.positionMs > at + 6_000 }
            // It is told until the place is clearly behind it, and then no more.
            val lengths = since(from).map { it.durationMs }.distinct()
            assertTrue("$lengths", lengths == listOf(20_000L, 0L) || lengths == listOf(0L))
        }
    }

    private fun playReal(startMs: Long?) {
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.speed = 10
        player.open(bench.request(openId = 1, startMs, isLocal = false, uri = net.origin.at("/film")))
        awaitPlaying()
    }

    // The end.

    @Test
    fun `an end stays one, and is told once`() {
        bench.playShortFilm(lengthMs = 300)
        bench.open(openId = 1)
        bench.runUntil(PlaybackStateMessage.ENDED)
        val from = bench.told.size
        leaveForLong()
        comeBack()
        bench.pass(5_000)
        assertEquals(1, bench.builds.size)
        assertTrue(since(from).all { it.state == PlaybackStateMessage.ENDED })
        // And from there it can be watched again.
        player.seekTo(seekId = 1, positionMs = 0, keyframe = false)
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
    }

    // To be heard.

    @Test
    fun `with background playback it plays on in the same ExoPlayer, there and back`() {
        player.setBackgroundPlayback(true)
        play()
        val exo = bench.exo
        val from = bench.told.size
        leave()
        val at = bench.now.positionMs
        bench.runUntil("it goes on") { bench.now.positionMs > at + 500 }
        comeBack()
        bench.runUntil("and on") { bench.now.positionMs > at + 1_500 }
        assertSame(exo, bench.exo)
        assertTrue(since(from).all { it.playing && !it.paused })
    }

    @Test
    fun `whoever pauses what they hear frees the decoder a while later, and can go on`() {
        player.setBackgroundPlayback(true)
        play()
        val heard = mutableListOf<Audience>()
        player.presence.tell { heard += it }
        leave()
        player.pause()
        bench.pass(30_000)
        bench.runUntil("the decoder is let go of") { "1 has let go" in bench.happened }
        player.play()
        awaitPlaying()
        assertEquals(2, bench.builds.size)
        assertEquals("play is the return", false, bench.now.isDormant)
        comeBack()
        assertEquals(listOf(Audience.LISTENS, Audience.NOBODY, Audience.LISTENS, Audience.WATCHES), heard)
    }

    /** How many pictures the last ExoPlayer's decoder was given. */
    private val taken get() = bench.builds.last().picture.counters.queuedInputBufferCount

    /** An hour, at ten times its speed, whose pictures are counted. */
    private fun playLong(openId: Long = 1) {
        bench.speed = 10
        bench.timeline = PlayerBench.film(lengthMs = 119_000)
        bench.prepare = { it.picture.flow = FakePicture.Flow.SHOWN }
        bench.open(openId)
        bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }
    }

    private fun assertDecodes(ms: Long, does: Boolean) {
        val before = taken
        val from = bench.now.positionMs
        bench.runUntil("$ms ms more of the film") { bench.now.positionMs > from + ms }
        assertEquals("${bench.now.positionMs}", does, taken > before + 3)
    }

    @Test
    fun `a film that is heard for half a minute needs no picture until somebody looks`() {
        player.setBackgroundPlayback(true)
        playLong()
        val from = bench.told.size
        leave()
        val leftAt = bench.now.positionMs
        assertDecodes(26_000, does = true)
        bench.runUntil("half a minute is over") { bench.now.positionMs > leftAt + 31_000 }
        assertDecodes(20_000, does = false)
        val heard = since(from)
        assertTrue(heard.all { it.playing && it.state == READY })
        comeBack()
        assertDecodes(3_000, does = true)
        assertEquals(1, bench.builds.size)
        assertEquals("nobody is told of it", emptyList<Any>(), bench.told.drop(from).filterIsInstance<EventMessage>())
    }

    @Test
    fun `whoever is back sooner has it all along, and each time counts anew`() {
        player.setBackgroundPlayback(true)
        playLong()
        repeat(2) {
            leave()
            assertDecodes(20_000, does = true)
            comeBack()
            assertDecodes(3_000, does = true)
        }
        assertDecodes(15_000, does = true)
    }

    @Test
    fun `the next film that begins while one listens shows how large it is, and rests then`() {
        player.setBackgroundPlayback(true)
        playLong()
        leave()
        bench.runUntil("the first one rests") { bench.now.positionMs > 33_000 }
        assertDecodes(3_000, does = false)
        playLong(openId = 2)
        assertDecodes(20_000, does = true)
        bench.runUntil("it rests") { bench.now.positionMs > 33_000 }
        assertDecodes(3_000, does = false)
        assertTrue(bench.events.any { it.openId == 2L && it.kind == EventKindMessage.VIDEO_SIZE_CHANGED })
    }

    @Test
    fun `a pause and Play on the headset leave the picture at rest`() {
        player.setBackgroundPlayback(true)
        playLong()
        leave()
        bench.runUntil("it rests") { bench.now.positionMs > 33_000 }
        player.pause()
        bench.runUntil("it stands") { !bench.now.playing }
        player.play()
        bench.runUntil("it goes on") { bench.now.playing }
        assertDecodes(5_000, does = false)
        comeBack()
        assertDecodes(3_000, does = true)
    }

    @Test
    fun `a film that is put down while it rests has its picture in the next ExoPlayer`() {
        player.setBackgroundPlayback(true)
        playLong()
        leave()
        bench.runUntil("it rests") { bench.now.positionMs > 33_000 }
        player.pause()
        bench.runUntil("it is let go of") { "1 has let go" in bench.happened }
        comeBack()
        player.play()
        awaitPlaying()
        assertDecodes(3_000, does = true)
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `a call leaves the picture at rest`() {
        player.setBackgroundPlayback(true)
        playLong()
        leave()
        bench.runUntil("it rests") { bench.now.positionMs > 33_000 }
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("it stands") { !bench.now.playing }
        soundChange(AudioManager.AUDIOFOCUS_GAIN)
        bench.runUntil("it goes on") { bench.now.playing }
        assertDecodes(5_000, does = false)
        comeBack()
        assertDecodes(3_000, does = true)
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `in tunnel mode picture and sound stay together`() {
        player.setBackgroundPlayback(true)
        player.configure(optionsWith(tunneling = true))
        playLong()
        leave()
        bench.runUntil("half a minute is over") { bench.now.positionMs > 33_000 }
        assertDecodes(5_000, does = true)
    }

    @Test
    fun `a preview beside the film goes its own way`() {
        val silent = object : SkyPlayerSink {
            override fun snapshot(message: SnapshotMessage) = Unit
            override fun event(message: EventMessage) = Unit
        }
        val other = SkyPlayer(bench.tools, silent)
        try {
            player.setBackgroundPlayback(true)
            play()
            leave()
            other.setOnScreen(false)
            other.trim(40)
            assertTrue(bench.now.playing)
            assertNotNull(player.playback!!.exo)
        } finally {
            other.release()
        }
    }
}
