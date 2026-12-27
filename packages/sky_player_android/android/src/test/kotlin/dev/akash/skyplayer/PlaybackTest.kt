package dev.akash.skyplayer

import android.app.Application
import android.content.ComponentCallbacks2
import android.content.Intent
import android.media.AudioManager
import android.os.Handler
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.test.utils.FakeMediaPeriod
import dev.akash.skyplayer.buffer.BackBufferSource
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Role
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.net.read
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** What changes while something is open: sound, place, and the ExoPlayer itself. */
@RunWith(RobolectricTestRunner::class)
internal class PlaybackTest {
    @get:Rule
    val net = NetworkBench()

    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player
    private val audio = shadowOf(bench.context.getSystemService(AudioManager::class.java))

    private fun play(openId: Long = 1, startMs: Long? = null) {
        bench.open(openId, startMs)
        bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }
    }

    /** What Android tells the player when another app takes the sound, or gives it back. */
    private fun soundChange(change: Int) {
        val listener = audio.lastAudioFocusRequest.listener
        // Android tells it there too.
        Handler(bench.exo.playbackLooper).post { listener.onAudioFocusChange(change) }
    }

    private fun rebuild() = player.playback!!.rebuild()

    // Sound.

    @Test
    fun `its sound is that of a film`() {
        play()
        assertEquals(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(),
            bench.exo.audioAttributes,
        )
        assertEquals(AudioManager.AUDIOFOCUS_GAIN, audio.lastAudioFocusRequest.durationHint)
    }

    @Test
    fun `a call holds it back, and it plays on by itself`() {
        play()
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("it is held back") { bench.now.paused }
        assertFalse(bench.now.playing)
        assertEquals(PlaybackStateMessage.READY, bench.now.state)
        soundChange(AudioManager.AUDIOFOCUS_GAIN)
        bench.runUntil("it plays on") { bench.now.playing }
        assertFalse(bench.now.paused)
    }

    @Test
    fun `a call of an hour is no error`() {
        play()
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("it is held back") { bench.now.paused }
        bench.pass(3_600_000)
        assertEquals(PlaybackStateMessage.READY, bench.now.state)
    }

    @Test
    fun `another player that takes the sound for good pauses it, and a new ExoPlayer stays paused`() {
        play()
        soundChange(AudioManager.AUDIOFOCUS_LOSS)
        bench.runUntil("it is paused") { bench.now.paused }
        rebuild()
        bench.runUntil("it is ready again") { bench.builds.size == 2 && bench.now.state == PlaybackStateMessage.READY }
        assertTrue(bench.now.paused)
        assertFalse(bench.exo.playWhenReady)
    }

    @Test
    fun `the sound can be lost while it opens, and a new ExoPlayer stays paused`() {
        bench.prepare = { it.source.setAllowPreparation(false) }
        bench.open(openId = 1)
        bench.runUntil("it has asked for the sound") { audio.lastAudioFocusRequest != null }
        soundChange(AudioManager.AUDIOFOCUS_LOSS)
        bench.runUntil("it is paused") { bench.now.paused }
        assertEquals(PlaybackStateMessage.OPENING, bench.now.state)

        bench.prepare = {}
        rebuild()
        bench.runUntil(PlaybackStateMessage.READY)
        assertTrue(bench.now.paused)
        assertFalse(bench.exo.playWhenReady)
        player.play()
        bench.runUntil("it plays") { bench.now.playing }
    }

    @Test
    fun `a film waits for the one before in another player, which might take the sound from it`() {
        bench.open(openId = 1, autoPlay = false)
        bench.runUntil("it is built") { bench.builds.size == 1 }
        val isBehind = bench.hold()
        Handler(bench.exo.playbackLooper).post(isBehind::await)
        // It gets to this only when it has long been left.
        player.play()
        player.release()
        val told = mutableListOf<SnapshotMessage>()
        val next = SkyPlayer(bench.tools, object : SkyPlayerSink {
            override fun snapshot(message: SnapshotMessage) {
                told += message
            }

            override fun event(message: EventMessage) = Unit
        })
        try {
            next.open(bench.request(openId = 1))
            bench.pass(500)
            assertEquals(1, bench.builds.size)
            isBehind.countDown()
            bench.runUntil("the next film plays") { told.last().playing }
            assertFalse(told.any { it.paused })
        } finally {
            next.release()
        }
    }

    @Test
    fun `headphones that are pulled out pause it, and a new ExoPlayer stays paused`() {
        play()
        bench.context.sendBroadcast(Intent(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
        bench.runUntil("it is paused") { bench.now.paused }
        rebuild()
        bench.runUntil("it is ready again") { bench.builds.size == 2 && bench.now.state == PlaybackStateMessage.READY }
        assertTrue(bench.now.paused)
    }

    @Test
    fun `a new ExoPlayer doesn't play over a call`() {
        play()
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("it is held back") { bench.now.paused }
        // During a call Android promises the sound for later, and Media3 plays at once.
        audio.setNextFocusRequestResponse(AudioManager.AUDIOFOCUS_REQUEST_DELAYED)
        rebuild()
        bench.runUntil("it is ready again") { bench.builds.size == 2 && bench.now.state == PlaybackStateMessage.READY }
        assertTrue(bench.now.paused)
        assertFalse(bench.now.playing)
        // The viewer can still want it.
        player.play()
        bench.runUntil("it plays") { bench.now.playing }
    }

    @Test
    fun `a decoder that is taken away by a call doesn't play over it when it comes back`() {
        play()
        soundChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        bench.runUntil("it is held back") { bench.now.paused }
        audio.setNextFocusRequestResponse(AudioManager.AUDIOFOCUS_REQUEST_DELAYED)
        bench.builds[0].picture.error = ExoPlaybackException.createForRenderer(
            IllegalStateException(), "MediaCodecVideoRenderer", 0, PlayerBench.PICTURE, C.FORMAT_HANDLED, null, false,
            PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED,
        )
        bench.runUntil("it is ready again") { bench.builds.size == 2 && bench.now.state == PlaybackStateMessage.READY }
        assertTrue(bench.now.paused)
        assertFalse(bench.exo.playWhenReady)
    }

    // Its buffer.

    @Test
    fun `what a shortage of memory took of the budget stays taken in every build of the open`() {
        val most = 48L shl 20
        fun caps() = bench.builds.map { it.needs.buffers.loadControl.capBytes.toLong() }
        bench.player.open(bench.request(1, maxBytes = most))
        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(listOf(most), caps())
        (bench.context.applicationContext as Application).onTrimMemory(ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL)
        rebuild()
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertEquals(listOf(most / 2, most / 2), caps())
        val stats = player.stats()
        assertEquals("24.0 MiB", stats.extra["budget"])
        assertTrue("${stats.bufferedBytes}", stats.bufferedBytes!! in 1..most)

        bench.player.open(bench.request(2, maxBytes = most))
        bench.runUntil("the second plays") { bench.now.openId == 2L && bench.now.playing }
        assertEquals("the next begins anew", most, caps().last())
        bench.pass(11_000)
        (bench.context.applicationContext as Application).onTrimMemory(ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL)
        assertEquals("nothing of the first still listens", listOf(most / 2, most / 2, most / 2), caps())
        assertEquals(null, player.apply { stop() }.stats().bufferedBytes)
    }

    @Test
    fun `an ExoPlayer is built from the decoders and the buffer of its open`() {
        bench.open(openId = 1)
        bench.runUntil("it plays") { bench.now.playing }
        val needs = bench.builds[0].needs
        val parts = Tools(bench.context).newParts(needs)
        assertSame(needs.plan, parts.renderers.plan)
        assertSame(needs.buffers.loadControl, parts.loadControl)
        assertTrue("the back buffer keeps to its share", parts.around(bench.builds[0].source) is BackBufferSource)
    }

    // Place.

    @Test
    fun `a seek is answered at once, with its target`() {
        play()
        val said = bench.told.size
        player.seekTo(seekId = 7, positionMs = 30_000, keyframe = false)
        bench.snapshots.last().run {
            assertEquals(listOf(7L, 30_000L), listOf(seekId, positionMs))
            assertEquals(PlaybackStateMessage.BUFFERING, state)
            assertFalse(playing)
        }
        assertEquals(said + 1, bench.told.size)
        bench.runUntil("it has landed") { bench.now.playing }
        assertTrue("${bench.now}", bench.now.positionMs in 30_000..31_000)
        player.seekTo(seekId = 8, positionMs = 10_000, keyframe = false)
        bench.runUntil("it has landed") { bench.now.playing }
        assertTrue("${bench.now}", bench.now.positionMs in 10_000..11_000)
        assertEquals(8L, bench.now.seekId)
    }

    @Test
    fun `a seek lands where it is to, or at the next keyframe`() {
        play()
        assertEquals(SeekParameters(300_000, 300_000), bench.exo.seekParameters)
        player.seekTo(seekId = 1, positionMs = 30_000, keyframe = true)
        assertEquals(SeekParameters.CLOSEST_SYNC, bench.exo.seekParameters)
        player.seekTo(seekId = 2, positionMs = 20_000, keyframe = false)
        assertEquals(SeekParameters(300_000, 300_000), bench.exo.seekParameters)
    }

    @Test
    fun `a seek from the end is no end any more, from its answer on`() {
        bench.playShortFilm(lengthMs = 300)
        bench.open(openId = 1)
        bench.runUntil(PlaybackStateMessage.ENDED)
        player.seekTo(seekId = 1, positionMs = 0, keyframe = false)
        assertEquals(PlaybackStateMessage.BUFFERING, bench.now.state)
        assertEquals(0L, bench.now.positionMs)
        bench.runUntil("it plays again") { bench.now.playing }
    }

    @Test
    fun `a seek where nothing can be sought is answered, and changes nothing`() {
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        play()
        bench.runUntil("it has played a while") { bench.exo.currentPosition > 200 }
        player.seekTo(seekId = 3, positionMs = 30_000, keyframe = false)
        assertEquals(3L, bench.now.seekId)
        assertEquals(PlaybackStateMessage.READY, bench.now.state)
        assertTrue("${bench.now}", bench.now.positionMs in 200..5_000)
        assertFalse(bench.now.isSeekable)
    }

    @Test
    fun `a skip forward behind a wrong length doesn't jump back`() {
        bench.timeline = PlayerBench.film(lengthMs = 300)
        bench.prepare = { it.picture.neverEnds = true }
        play()
        bench.runUntil("it has passed its length") { bench.exo.currentPosition > 500 }
        player.seekTo(seekId = 1, positionMs = 10_500, keyframe = false)
        assertEquals(1L, bench.now.seekId)
        assertTrue("${bench.now}", bench.now.positionMs in 500..5_000)
        assertTrue(bench.now.playing)
        player.seekTo(seekId = 2, positionMs = 100, keyframe = false)
        assertEquals(100L, bench.now.positionMs)
    }

    @Test
    fun `a film that is longer than it says plays on`() {
        bench.timeline = PlayerBench.film(lengthMs = 300)
        bench.prepare = { it.picture.neverEnds = true }
        play()
        // Media3 would break it off a minute behind its length.
        repeat(1_400) {
            bench.pass(50)
            Thread.sleep(1)
        }
        bench.runUntil("it is behind that minute") { bench.exo.currentPosition > 62_000 }
        assertEquals(PlaybackStateMessage.READY, bench.now.state)
    }

    @Test
    fun `a seek is answered where nothing is open`() {
        player.seekTo(seekId = 1, positionMs = 5_000, keyframe = false)
        assertEquals(listOf(1L, 0L), listOf(bench.now.seekId, bench.now.positionMs))
        play()
        player.stop()
        player.seekTo(seekId = 2, positionMs = 5_000, keyframe = false)
        assertEquals(listOf(2L, 0L), listOf(bench.now.seekId, bench.now.positionMs))
        assertEquals(PlaybackStateMessage.IDLE, bench.now.state)
    }

    // Its start, beyond the length that is known at first.

    /** Opens a film whose first index names two seconds, and the next one all of it. */
    private fun openGrowing(isLocal: Boolean, startMs: Long, meanwhile: () -> Unit = {}) {
        bench.timeline = PlayerBench.film(lengthMs = 2_000)
        bench.prepare = { it.source.setPeriodDefersOnPreparedCallback(true) }
        bench.open(openId = 1, startMs = startMs, isLocal = isLocal)
        bench.runUntil("its first index is read") { bench.player.playback?.exo?.knowsSource == true }
        meanwhile()
        val source = bench.builds.last().source
        source.setNewSourceInfo(PlayerBench.film(lengthMs = 60_000))
        bench.runUntil("all of its index is read") { bench.exo.duration == 60_000L }
        bench.runUntil("it is loaded") { source.lastCreatedActiveMediaPeriod != null }
        (source.lastCreatedActiveMediaPeriod as FakeMediaPeriod).setPreparationComplete()
    }

    @Test
    fun `a file on the device starts where it is to, also when its length comes bit by bit`() {
        openGrowing(isLocal = true, startMs = 40_000)
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue("${bench.now}", bench.now.positionMs in 40_000..41_000)
        // Nobody has seen it anywhere else.
        assertTrue(bench.snapshots.all { it.positionMs == 0L || it.positionMs >= 40_000 })
        assertEquals(1, bench.snapshots.map { it.state }.zipWithNext().count { (a, b) -> a != b && b == PlaybackStateMessage.READY })
    }

    @Test
    fun `a seek while it opens is its new start`() {
        openGrowing(isLocal = true, startMs = 40_000) {
            player.seekTo(seekId = 1, positionMs = 20_000, keyframe = false)
            assertEquals(20_000L, bench.now.positionMs)
        }
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue("${bench.now}", bench.now.positionMs in 20_000..21_000)
    }

    @Test
    fun `online it starts where Media3 can`() {
        openGrowing(isLocal = false, startMs = 40_000)
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue("${bench.now}", bench.now.positionMs in 1_900..3_500)
    }

    @Test
    fun `a start beyond the end is sought once, and no more`() {
        bench.timeline = PlayerBench.film(lengthMs = 2_000)
        bench.prepare = { it.picture.neverEnds = true }
        bench.open(openId = 1, startMs = 40_000)
        bench.runUntil("it plays") { bench.now.playing }
        bench.runUntil("it plays on") { bench.exo.currentPosition > 2_200 }
        assertEquals(PlaybackStateMessage.READY, bench.now.state)
    }

    @Test
    fun `nor does it take the film's length away`() {
        bench.playShortFilm(20_000)
        bench.open(openId = 1, startMs = 40_000, isLocal = false)
        bench.runUntil(PlaybackStateMessage.ENDED)
        assertEquals(20_000, bench.now.durationMs)
        player.seekTo(seekId = 1, positionMs = 5_000, keyframe = false)
        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(20_000, bench.now.durationMs)
    }

    // A new ExoPlayer in the same open.

    @Test
    fun `a new ExoPlayer goes on where the last one was, with the same wishes`() {
        play(startMs = 10_000)
        player.setRate(1.5)
        player.setVolume(0.4)
        bench.runUntil("it has played a while") { bench.exo.currentPosition > 10_300 }
        val old = bench.exo
        val said = bench.told.size
        rebuild()
        val at = bench.now.positionMs
        assertTrue("$at", at in 10_300..15_000)
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }

        assertNotSame(old, bench.exo)
        assertSame(old.playbackLooper, bench.exo.playbackLooper)
        assertTrue("${bench.now}", bench.now.positionMs in at..at + 1_000)
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
        assertEquals(0.4f, bench.exo.volume)
        assertEquals(1, bench.openNetworks)
        // It buffers meanwhile, and stays what it was: long, seekable, as large, in the same place.
        val between = bench.snapshots.drop(bench.snapshots.size - bench.told.drop(said).size).takeWhile { !it.playing }
        for (snapshot in between) {
            assertEquals(1L, snapshot.openId)
            assertTrue("$snapshot", snapshot.state == PlaybackStateMessage.BUFFERING || snapshot.state == PlaybackStateMessage.READY)
            assertEquals(at, snapshot.positionMs)
            assertEquals(60_000L, snapshot.durationMs)
            assertTrue(snapshot.isSeekable)
            assertEquals(listOf<Long?>(1280, 720), listOf(snapshot.videoWidth, snapshot.videoHeight))
            assertFalse(snapshot.paused)
        }
        assertEquals("its size is told once", 1, bench.events.count { it.kind == EventKindMessage.VIDEO_SIZE_CHANGED })
    }

    @Test
    fun `calls between two ExoPlayers take effect too`() {
        play()
        val decoder = bench.hold()
        bench.builds.single().picture.letsGo = decoder::await
        rebuild()
        player.pause()
        player.setRate(2.0)
        player.seekTo(seekId = 1, positionMs = 30_000, keyframe = false)
        bench.now.run {
            assertEquals(PlaybackStateMessage.BUFFERING, state)
            assertEquals(listOf(1L, 30_000L), listOf(seekId, positionMs))
            assertTrue(paused)
        }
        decoder.countDown()
        bench.runUntil("it is ready again") { bench.now.state == PlaybackStateMessage.READY }
        assertEquals(2, bench.builds.size)
        assertEquals(30_000L, bench.now.positionMs)
        assertEquals(2f, bench.exo.playbackParameters.speed)
        assertFalse(bench.exo.playWhenReady)
    }

    @Test
    fun `an open while a new ExoPlayer is due is the one that counts`() {
        play()
        val decoder = bench.hold()
        bench.builds.single().picture.letsGo = decoder::await
        rebuild()
        bench.open(openId = 2)
        decoder.countDown()
        bench.runUntil("the second plays") { bench.now.openId == 2L && bench.now.playing }
        assertEquals(2, bench.builds.size)
        assertEquals(1, bench.openNetworks)
    }

    @Test
    fun `a decoder that hangs gives its place to a new ExoPlayer in the same open`() {
        play(startMs = 10_000)
        val decoder = bench.hold()
        bench.builds.single().picture.letsGo = decoder::await
        val old = bench.exo.playbackLooper
        rebuild()
        bench.pass(5_000)
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertNotSame(old, bench.exo.playbackLooper)
        assertTrue("${bench.now}", bench.now.positionMs in 10_000..12_000)
    }

    @Test
    fun `a decoder that hangs after the end matters to nobody before the film is watched again`() {
        bench.playShortFilm(lengthMs = 300)
        bench.open(openId = 1)
        bench.runUntil(PlaybackStateMessage.ENDED)
        Handler(bench.exo.playbackLooper).post(bench.hold()::await)
        bench.pass(30_000)
        assertEquals(1, bench.builds.size)
        assertEquals(emptyList<Any>(), bench.events.filter { it.failureKind != null })
        player.seekTo(seekId = 1, positionMs = 0, keyframe = false)
        bench.pass(15_000)
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
    }

    @Test
    fun `an ExoPlayer that can't be paused is let go of all the same`() {
        play()
        val old = bench.exo
        old.addListener(object : Player.Listener {
            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = error("not on this box")
        })
        play(openId = 2)
        assertTrue(bench.builds.first().run { picture.isReleased && sound.isReleased })
        assertTrue(old.isReleased)
    }

    @Test
    fun `built again before it has got to its start, it still starts there`() {
        bench.timeline = PlayerBench.film(lengthMs = 2_000)
        bench.prepare = { it.source.setPeriodDefersOnPreparedCallback(true) }
        bench.open(openId = 1, startMs = 40_000)
        bench.runUntil("its first index is read") { player.playback?.exo?.knowsSource == true }
        bench.timeline = PlayerBench.film(lengthMs = 60_000)
        bench.prepare = {}
        rebuild()
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue("${bench.now}", bench.now.positionMs in 40_000..41_000)
    }

    @Test
    fun `no memory for an ExoPlayer ends the open and not the app`() {
        bench.newParts = { throw OutOfMemoryError("pthread_create (1040KB stack) failed") }
        bench.open(openId = 1)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(0, bench.openNetworks)
    }

    @Test
    fun `before an ExoPlayer is built, another is no question`() {
        val network = bench.hold()
        bench.openNetwork = { source -> bench.networkTo(source).also { network.await() } }
        bench.open(openId = 1, startMs = 5_000)
        rebuild()
        network.countDown()
        bench.runUntil(PlaybackStateMessage.READY)
        assertEquals(1, bench.builds.size)
        assertEquals(5_000L, bench.snapshots.first { it.state == PlaybackStateMessage.READY }.positionMs)
    }

    @Test
    fun `built again before anything is known, it starts where the source does by itself`() {
        // As a live stream does, at its edge.
        bench.timeline = PlayerBench.film(lengthMs = 60_000, startMs = 30_000)
        bench.prepare = { it.source.setAllowPreparation(false) }
        bench.open(openId = 1)
        bench.runUntil("it is built") { player.playback?.exo != null }
        bench.prepare = {}
        rebuild()
        bench.runUntil("it plays") { bench.now.playing }
        assertTrue("${bench.now}", bench.now.positionMs in 30_000..31_000)
    }

    @Test
    fun `what has ended isn't built again, or it would end twice`() {
        bench.playShortFilm(lengthMs = 300)
        bench.open(openId = 1)
        bench.runUntil(PlaybackStateMessage.ENDED)
        val said = bench.told.size
        rebuild()
        bench.pass(1_000)
        assertEquals(1, bench.builds.size)
        assertEquals(said, bench.told.size)
        assertEquals(Player.STATE_ENDED, bench.exo.playbackState)
    }

    // What the network has to know.

    @Test
    fun `the way to a playlist's source learns whether it is live, since nothing live may go to the disk`() {
        net.origin.serve("/1.ts", ByteArray(3_000))
        for (isLive in listOf(true, false)) {
            lateinit var network: SourceNetwork
            bench.openNetwork = { source -> net.open(source, diskCacheBytes = 1_000_000).also { network = it } }
            bench.timeline = PlayerBench.film(lengthMs = 60_000, isLive = isLive)
            player.open(bench.request(openId = 1, isLocal = false, type = MediaTypeMessage.HLS))
            bench.runUntil("it plays") { bench.now.playing }
            network.source(Role.MEDIA).read(net.origin.at("/1.ts"))
            assertEquals("live: $isLive", if (isLive) 0L else 3_000L, network.cachedBytes)
        }
    }

    // TorrServer has the film on this device already. All else that comes from here, like the app's own proxy, is kept.
    @Test
    fun `a torrent takes no room on the disk, whatever the app allows`() {
        for ((id, kind) in listOf(1L to SourceKindMessage.REMOTE, 2L to SourceKindMessage.TORRENT)) {
            val request = bench.request(id, isLocal = false)
            val budget = request.budget.copy(diskCacheBytes = 1_000_000)
            player.open(request.copy(source = request.source.copy(kind = kind), budget = budget))
            bench.runUntil("it plays") { bench.now.openId == id && bench.now.playing }
            assertEquals("$kind", if (id == 1L) 1_000_000L else 0L, bench.mayKeepBytes)
        }
    }
}
