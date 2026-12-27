package dev.akash.skyplayer.session

import android.app.Application
import android.content.ComponentName
import android.content.Intent
import android.media.AudioManager
import android.net.wifi.WifiManager
import android.os.Handler
import androidx.media3.session.AndroidsSide
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.Audience
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.SkyPlayer
import dev.akash.skyplayer.SkyPlayerSink
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowPowerManager

/** The app leaves the screen: what `Presence` makes of it, and what the system has of it. */
@RunWith(RobolectricTestRunner::class)
internal class PlaysBehindTest {
    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val service = Robolectric.buildService(SkyPlaybackService::class.java)
    private val film = MediaMetadataMessage("A film", hasNext = false, hasPrevious = false, canSeek = true)

    private val hasService get() = shadowOf(app).boundServiceConnections.isNotEmpty()
    private val isAwake: Boolean
        get() {
            val network = shadowOf(app.getSystemService(WifiManager::class.java)).activeLockCount == 1
            assertEquals(network, ShadowPowerManager.getLatestWakeLock()?.isHeld == true)
            return network
        }
    private val android get() = AndroidsSide(player.session.media!!)

    @Before
    fun android() {
        val binder = service.create().get().onBind(Intent(SkyPlaybackService.LOCAL))
        val name = ComponentName(app, SkyPlaybackService::class.java)
        shadowOf(app).setComponentNameAndServiceForBindService(name, binder)
    }

    private fun play(isInBackground: Boolean) {
        player.setBackgroundPlayback(isInBackground)
        player.open(bench.request(openId = 1).copy(startMs = 10_000, metadata = film))
        awaitPlaying()
    }

    private fun awaitPlaying() = bench.runUntil("it plays") { bench.now.playing }

    private fun setOnScreen(isOnScreen: Boolean) {
        player.setOnScreen(isOnScreen)
        bench.idle()
    }

    @Test
    fun `it plays on behind other apps with the processor awake, and back on the screen without`() {
        play(isInBackground = true)
        assertFalse(isAwake)
        val exo = bench.exo
        val from = bench.snapshots.size
        setOnScreen(false)
        assertTrue(bench.now.playing)
        assertEquals("PLAYING", android.reads)
        assertTrue(hasService && isAwake)
        setOnScreen(true)
        assertTrue(bench.now.playing)
        assertTrue(hasService)
        assertFalse(isAwake)
        assertSame(exo, bench.exo)
        assertTrue("no pause shows on the way out and back", bench.snapshots.drop(from).none { it.paused })
    }

    @Test
    fun `without the viewer's wish it pauses, nothing keeps the process, and the headset is another app's`() {
        play(isInBackground = false)
        setOnScreen(false)
        assertTrue(bench.now.paused)
        assertNull(player.session.media)
        assertFalse(hasService || isAwake)
        setOnScreen(true)
        awaitPlaying()
        assertEquals("PLAYING", android.reads)
    }

    @Test
    fun `a player that is made while the app is away has nothing of the system before it is back`() {
        val away = SkyPlayer(bench.tools, SILENT, isOnScreen = false)
        away.open(bench.request(openId = 1).copy(metadata = film))
        bench.idle()
        assertNull(away.session.media)
        away.setOnScreen(true)
        assertNotNull(away.session.media)
        away.release()
    }

    @Test
    fun `paused behind other apps it lets the decoder go, and Play on the lock screen goes on from there`() {
        play(isInBackground = true)
        val session = player.session.media
        setOnScreen(false)
        android.pause()
        bench.idle()
        val at = bench.now.positionMs
        assertTrue(hasService)
        assertFalse(isAwake)
        bench.pass(40_000)
        assertNull(player.playback!!.exo)
        assertEquals("PAUSED", android.reads)
        assertTrue(hasService)

        android.play()
        awaitPlaying()
        assertEquals("PLAYING", android.reads)
        assertTrue(bench.now.positionMs in at - 500..at + 1_500)
        assertTrue(hasService && isAwake)
        assertSame(session, player.session.media)
    }

    /** After it nothing of ours is in the system, and it plays on as soon as somebody looks at it. */
    private fun assertOverUntilBack() {
        assertNull(player.session.media)
        assertFalse(hasService || isAwake)
        bench.pass(40_000)
        assertNull(player.playback!!.exo)
        player.play()
        bench.pass(1_000)
        assertNull("without the service Android 15 gives it no sound", player.playback!!.exo)
        setOnScreen(true)
        awaitPlaying()
        assertEquals("PLAYING", android.reads)
        assertTrue(hasService)
    }

    @Test
    fun `ten minutes after a pause behind other apps the headset is another app's`() {
        play(isInBackground = true)
        setOnScreen(false)
        android.pause()
        bench.pass(599_000)
        assertNotNull(player.session.media)
        bench.pass(2_000)
        assertOverUntilBack()
    }

    @Test
    fun `stop on the lock screen gives it back at once`() {
        play(isInBackground = true)
        setOnScreen(false)
        android.stop()
        bench.idle()
        assertOverUntilBack()
    }

    /** It was the viewer who said so, on the lock screen or by swiping the app away. */
    @Test
    fun `after a stop a paused film has no controls until it plays, also once somebody has seen it again`() {
        play(isInBackground = true)
        setOnScreen(false)
        android.stop()
        bench.idle()
        for (isSeen in listOf(true, false)) {
            setOnScreen(isSeen)
            bench.idle()
            assertTrue(bench.now.paused)
            assertFalse(hasService)
        }
        setOnScreen(true)
        player.play()
        awaitPlaying()
        assertTrue(hasService)
    }

    @Test
    fun `a small window that is closed leaves no Play behind that nobody answers`() {
        play(isInBackground = true)
        player.setOnScreen(false, isOff = true)
        bench.idle()
        assertTrue(bench.now.paused)
        assertNull(player.session.media)
        assertFalse(hasService || isAwake)
        // The viewer hasn't paused it.
        setOnScreen(true)
        awaitPlaying()
        assertTrue(hasService)

        player.setOnScreen(false, isOff = true)
        bench.idle()
        assertOverUntilBack()

        player.pause()
        player.setOnScreen(false, isOff = true)
        bench.idle()
        assertNull(player.session.media)
        assertFalse(hasService || isAwake)
        setOnScreen(true)
        assertEquals("PAUSED", android.reads)
    }

    /** As any other paused film. The X was the end of listening for that time, and not for good. */
    @Test
    fun `back on the screen a paused film has its controls again, whatever has ended them`() {
        play(isInBackground = true)
        player.pause()
        bench.idle()
        val ends = mapOf<String, () -> Unit>(
            "the X on its small window" to { player.setOnScreen(false, isOff = true) },
            "a TV that is switched off behind another app" to {
                setOnScreen(false)
                player.setOnScreen(false, isOff = true)
            },
            "ten minutes behind other apps" to {
                setOnScreen(false)
                bench.pass(601_000)
            },
        )
        for ((what, ends) in ends) {
            ends()
            bench.idle()
            assertNull(what, player.session.media)
            assertFalse(what, hasService || isAwake)
            // Another app is on the screen, and that of a TV may have gone off and on.
            setOnScreen(false)
            assertNull(what, player.session.media)
            assertFalse(what, hasService)

            setOnScreen(true)
            assertTrue(what, bench.now.paused)
            setOnScreen(false)
            assertEquals(what, "PAUSED", android.reads)
            assertTrue(what, hasService)
            assertFalse(what, isAwake)
            // No longer than for any other.
            bench.pass(599_000)
            assertNotNull(what, player.session.media)
            setOnScreen(true)
            assertTrue(what, bench.now.paused)
        }
        setOnScreen(false)
        android.play()
        awaitPlaying()
        assertTrue(hasService && isAwake)
    }

    /** It has never had any, as on the screen. */
    @Test
    fun `a film that was opened paused has no controls behind other apps, also after a small window`() {
        player.setBackgroundPlayback(true)
        player.open(bench.request(openId = 1).copy(metadata = film, autoPlay = false))
        bench.runUntil("it is there") { bench.now.state == PlaybackStateMessage.READY }
        for (isOff in listOf(false, true, false)) {
            player.setOnScreen(false, isOff)
            bench.idle()
            assertNull(player.session.media)
            assertFalse(hasService)
            setOnScreen(true)
            assertFalse(hasService)
        }
    }

    @Test
    fun `nor does a TV that is switched off while the film is paused behind other apps`() {
        play(isInBackground = true)
        setOnScreen(false)
        android.pause()
        bench.idle()
        assertTrue(hasService)
        player.setOnScreen(false, isOff = true)
        bench.idle()
        assertNull(player.session.media)
        assertFalse(hasService || isAwake)
        // It is on again, with another app on its screen.
        setOnScreen(false)
        assertNull(player.session.media)
        setOnScreen(true)
        assertEquals("PAUSED", android.reads)
    }

    @Test
    fun `what waits behind other apps for ten minutes without playing is over`() {
        play(isInBackground = true)
        setOnScreen(false)
        player.playback!!.rebuild(delayMs = 3_600_000)
        bench.pass(599_000)
        assertTrue(hasService && isAwake)
        bench.pass(2_000)
        assertEquals(Audience.NOBODY, player.presence.audience)
        assertNull(player.session.media)
        assertFalse(hasService || isAwake)
        assertTrue(bench.now.paused)
    }

    @Test
    fun `a call that lasts longer than the service is a pause for good`() {
        play(isInBackground = true)
        setOnScreen(false)
        val sound = shadowOf(app.getSystemService(AudioManager::class.java)).lastAudioFocusRequest.listener
        val thread = Handler(bench.exo.playbackLooper)
        thread.post { sound.onAudioFocusChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) }
        bench.runUntil("the call holds it") { bench.now.paused }
        bench.pass(601_000)
        thread.post { sound.onAudioFocusChange(AudioManager.AUDIOFOCUS_GAIN) }
        bench.pass(5_000)
        assertFalse(bench.now.playing)
        assertNull(player.session.media)
        setOnScreen(true)
        assertTrue(bench.now.paused)
    }

    @Test
    fun `Play on a headset during a call brings nobody back, and what breaks then doesn't count`() {
        play(isInBackground = true)
        setOnScreen(false)
        val sound = shadowOf(app.getSystemService(AudioManager::class.java)).lastAudioFocusRequest.listener
        Handler(bench.exo.playbackLooper).post { sound.onAudioFocusChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) }
        bench.runUntil("the call holds it") { bench.now.paused }
        android.pause()
        bench.idle()
        android.play()
        bench.idle()
        assertEquals(Audience.NOBODY, player.presence.audience)
        bench.builds.last().picture.error = IllegalStateException("broken")
        player.seekTo(seekId = 1, positionMs = 20_000, keyframe = false)
        bench.runUntil("its ExoPlayer is of no use") { player.playback!!.exo == null }

        setOnScreen(true)
        player.play()
        awaitPlaying()
        bench.builds.last().picture.error = IllegalStateException("broken again")
        bench.runUntil("it gets another one") { bench.builds.size == 3 && bench.now.playing }
    }

    @Test
    fun `a film that ends behind other apps gives everything back`() {
        bench.playShortFilm(lengthMs = 12_000)
        play(isInBackground = true)
        setOnScreen(false)
        bench.runUntil(PlaybackStateMessage.ENDED)
        bench.idle()
        assertNull(player.session.media)
        assertFalse(hasService || isAwake)
        assertEquals(Audience.NOBODY, player.presence.audience)
        bench.pass(30_000)
        bench.runUntil("the decoder is let go of") { "1 has let go" in bench.happened }
        setOnScreen(true)
        bench.pass(5_000)
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `an episode that ends there still has its minute for the next one`() {
        bench.playShortFilm(lengthMs = 12_000)
        player.setBackgroundPlayback(true)
        player.open(bench.request(openId = 1).copy(startMs = 10_000, metadata = film.copy(hasNext = true)))
        awaitPlaying()
        setOnScreen(false)
        bench.runUntil(PlaybackStateMessage.ENDED)
        bench.pass(59_000)
        assertTrue(hasService && isAwake)
        player.open(bench.request(openId = 2).copy(metadata = film))
        awaitPlaying()
        assertTrue(hasService && isAwake)
    }

    @Test
    fun `the wish may come and go while it is open`() {
        play(isInBackground = false)
        player.setBackgroundPlayback(true)
        assertTrue(hasService)
        setOnScreen(false)
        assertTrue(bench.now.playing && isAwake)
        player.setBackgroundPlayback(false)
        bench.idle()
        assertTrue(bench.now.paused)
        assertFalse(hasService || isAwake)
    }

    private companion object {
        val SILENT = object : SkyPlayerSink {
            override fun snapshot(message: SnapshotMessage) = Unit

            override fun event(message: EventMessage) = Unit
        }
    }
}
