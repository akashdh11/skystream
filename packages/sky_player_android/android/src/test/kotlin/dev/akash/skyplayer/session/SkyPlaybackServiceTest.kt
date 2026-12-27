package dev.akash.skyplayer.session

import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.ComponentName
import android.content.Intent
import android.graphics.Bitmap
import android.net.wifi.WifiManager
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.RemoteActionMessage
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowPowerManager

/** The service with the whole player before it. Android's part, which makes it and ends it, is played here. */
@RunWith(RobolectricTestRunner::class)
internal class SkyPlaybackServiceTest {
    @get:Rule
    val bench = PlayerBench()

    @get:Rule
    val folder = TemporaryFolder()
    private val player = bench.player
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val controller = Robolectric.buildService(SkyPlaybackService::class.java)
    private val service get() = controller.get()
    private val notifications get() = app.getSystemService(NotificationManager::class.java)
    private val wifi get() = shadowOf(app.getSystemService(WifiManager::class.java))
    private val isBound get() = shadowOf(app).boundServiceConnections.isNotEmpty()

    private val film = MediaMetadataMessage("A film", hasNext = false, hasPrevious = false, canSeek = true, subtitle = "2025")

    @Before
    fun android() {
        controller.create()
        val binder = service.onBind(Intent(SkyPlaybackService.LOCAL))
        shadowOf(app).setComponentNameAndServiceForBindService(
            ComponentName(app, SkyPlaybackService::class.java), binder,
        )
    }

    private fun play(isInBackground: Boolean = true, metadata: MediaMetadataMessage? = film) {
        player.setBackgroundPlayback(isInBackground)
        player.open(bench.request(openId = 1).copy(metadata = metadata))
        bench.runUntil("it plays") { bench.now.playing }
        bench.idle()
    }

    /** The notification that keeps the service in the foreground. */
    private val shown: Notification? get() = shadowOf(service).lastForegroundNotification
        ?.takeIf { !shadowOf(service).isForegroundStopped }

    private fun text(name: String) = shown!!.extras.getCharSequence(name)?.toString()

    @Test
    fun `it runs in the foreground with the title as soon as it plays`() {
        play()
        assertTrue(isBound)
        assertEquals(listOf("A film", "2025"), listOf(text(Notification.EXTRA_TITLE), text(Notification.EXTRA_TEXT)))
        assertNotNull(shown!!.extras.getParcelable(Notification.EXTRA_MEDIA_SESSION))
        val start = shadowOf(app).nextStartedService
        assertEquals(SkyPlaybackService::class.java.name, start.component!!.className)
        // Android hands the start on, and it stays.
        assertEquals(Service.START_NOT_STICKY, service.onStartCommand(start, 0, 1))
        assertFalse(shadowOf(service).isStoppedBySelf)
        // The screen is on: no lock is needed.
        assertEquals(0, wifi.activeLockCount)
    }

    @Test
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    fun `it shows the picture once that is there`() {
        val poster = File(folder.root, "poster.png")
        poster.outputStream().use {
            Bitmap.createBitmap(200, 300, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        play(metadata = film.copy(artworkUri = poster.toURI().toString()))
        fun hasPicture() = notifications.activeNotifications.singleOrNull()?.notification?.getLargeIcon() != null
        bench.runUntil("the notification has a picture", ::hasPicture)
        // It is kept for the way back.
        assertTrue(poster.delete())
        player.setOnScreen(false)
        player.pause()
        bench.pass(601_000)
        assertNull(player.session.media)
        assertFalse(hasPicture())
        player.setOnScreen(true)
        player.play()
        bench.runUntil("the next one has it too", ::hasPicture)
    }

    @Test
    fun `without background playback there is none`() {
        play(isInBackground = false)
        assertFalse(isBound)
        assertEquals(null, shadowOf(app).peekNextStartedService())
        player.setBackgroundPlayback(true)
        bench.idle()
        assertTrue(isBound)
        assertNotNull(shown)
        player.setBackgroundPlayback(false)
        bench.idle()
        assertGone()
    }

    @Test
    fun `it plays on without a title, and nobody sees it`() {
        play(metadata = null)
        assertTrue(isBound)
        assertNotNull(shown)
    }

    @Test
    fun `the processor stays awake while nobody sees it, and not a moment longer`() {
        play()
        fun lock() = ShadowPowerManager.getLatestWakeLock()?.isHeld == true
        assertFalse(lock())
        player.session.isOnScreen = false
        player.session.tell()
        assertTrue(lock())
        assertEquals(1, wifi.activeLockCount)
        // It lasts over a new ExoPlayer, and over the wait for one.
        player.playback!!.rebuild(delayMs = 500)
        bench.idle()
        assertTrue(lock())
        bench.runUntil("it plays on") { bench.now.playing && bench.builds.size == 2 }
        player.pause()
        assertFalse(lock())
        assertEquals(0, wifi.activeLockCount)
        assertNotNull(shown)
    }

    @Test
    fun `it goes with stop, with dispose, and when the notification is wiped away`() {
        play()
        player.stop()
        bench.idle()
        assertGone()

        android()
        play()
        val wipe = shadowOf(shown!!.deleteIntent).savedIntent
        service.onStartCommand(wipe, 0, 1)
        bench.idle()
        assertTrue(bench.now.paused)
        assertEquals(RemoteActionMessage.STOP, bench.events.last { it.kind == EventKindMessage.REMOTE_COMMAND }.remoteAction)
        assertGone()

        android()
        player.play()
        bench.idle()
        assertTrue(isBound)
        player.release()
        bench.idle()
        assertGone()
    }

    @Test
    fun `an app that is swiped away falls silent`() {
        play()
        service.onTaskRemoved(null)
        bench.idle()
        assertFalse(bench.exo.playWhenReady)
        assertGone()
    }

    @Test
    fun `the notification's buttons work`() {
        play()
        assertEquals(1, shown!!.actions.size)
        service.onStartCommand(shadowOf(shown!!.actions.single().actionIntent).savedIntent, 0, 1)
        bench.pass(1_000)
        assertTrue(bench.now.paused)
        player.setMediaMetadata(film.copy(hasNext = true, hasPrevious = true))
        bench.idle()
        assertEquals(3, notifications.activeNotifications.single().notification.actions.size)
    }

    @Test
    fun `one that Android brings back without a player ends`() {
        assertEquals(Service.START_NOT_STICKY, service.onStartCommand(null, 0, 1))
        assertTrue(shadowOf(service).isStoppedBySelf)
    }

    private fun assertGone() {
        assertFalse(isBound)
        assertTrue(shadowOf(service).isStoppedBySelf)
        assertTrue(shadowOf(service).isForegroundStopped)
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(0, notifications.activeNotifications.size)
        assertEquals(0, wifi.activeLockCount)
    }
}
