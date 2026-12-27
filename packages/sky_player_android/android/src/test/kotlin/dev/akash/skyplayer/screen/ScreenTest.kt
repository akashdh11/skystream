package dev.akash.skyplayer.screen

import android.graphics.SurfaceTexture
import android.os.SystemClock
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.SkyPlayer
import dev.akash.skyplayer.SkyPlayerSink
import dev.akash.skyplayer.net.waitUntil
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage
import java.time.Duration
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowLog
import org.robolectric.shadows.ShadowSystemClock

/** Which view has the picture, when it shows, and what a surface that goes waits for. */
@RunWith(RobolectricTestRunner::class)
internal class ScreenTest {
    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player

    /** Robolectric has none. As in Android, a view has the same one again after it was lost. */
    private val surfaces = mutableMapOf<SurfaceView, Surface>()

    private fun newView(screen: Screen? = player.screen) = SkyPlayerView(bench.context, screen)

    /** A view in a window, so with a surface. */
    private fun newWindow(screen: Screen? = player.screen) = newView(screen).apply { create() }

    private val SkyPlayerView.surfaceView get() = (getChildAt(0) as ViewGroup).getChildAt(0) as SurfaceView
    private val SkyPlayerView.isOpen get() = getChildAt(childCount - 1).visibility != View.VISIBLE

    /** What Android does when the view comes into a window that is seen. */
    private fun SkyPlayerView.create() = tell { surfaceCreated(it) }

    /** What Android does when it goes, or the whole app. The surface is gone as soon as this returns. */
    private fun SkyPlayerView.destroy() = tell { surfaceDestroyed(it) }

    private fun SkyPlayerView.tell(what: SurfaceHolder.Callback.(SurfaceHolder) -> Unit) {
        val fake = shadowOf(surfaceView).fakeSurfaceHolder
        val ownSurface = surfaces.getOrPut(surfaceView) { Surface(SurfaceTexture(0)) }
        val holder = object : SurfaceHolder by fake {
            override fun getSurface() = ownSurface
        }
        for (callback in fake.callbacks.toList()) callback.what(holder)
    }

    private fun play(openId: Long = 1, autoPlay: Boolean = true) {
        bench.open(openId, autoPlay = autoPlay)
        bench.runUntil("$openId is ready") {
            bench.now.openId == openId && bench.now.state == PlaybackStateMessage.READY
        }
    }

    private val picture get() = bench.builds.last().picture

    /** Counts it down once the main thread waits for something. */
    private fun CountDownLatch.whenMainWaits(): Thread {
        val main = Thread.currentThread()
        return thread {
            waitUntil("the main thread waits") { main.state == Thread.State.TIMED_WAITING }
            countDown()
        }
    }

    // When the picture shows.

    @Test
    fun `it shows at the first picture, and not before`() {
        val view = newWindow()
        bench.prepare = { it.picture.draws = false }
        play()
        bench.runUntil("it has played a while") { bench.exo.currentPosition > 200 }
        assertFalse(view.isOpen)
        picture.draws = true
        bench.runUntil("it shows") { view.isOpen }
    }

    @Test
    fun `a file without a picture leaves it black`() {
        val view = newWindow()
        bench.tracks = listOf(PlayerBench.SOUND)
        play()
        bench.runUntil("it has played a while") { bench.exo.currentPosition > 200 }
        assertFalse(view.isOpen)
    }

    @Test
    fun `the next open covers the old picture at once, until it has one of its own`() {
        val view = newWindow()
        play()
        bench.runUntil("the first shows") { view.isOpen }
        bench.prepare = { it.picture.draws = false }
        bench.open(openId = 2)
        assertFalse(view.isOpen)
        bench.runUntil("the second plays") { bench.now.openId == 2L && bench.now.playing }
        assertFalse(view.isOpen)
        picture.draws = true
        bench.runUntil("the second shows") { view.isOpen }
    }

    @Test
    fun `an open that goes on with the same thing leaves the last picture until it has one of its own`() {
        val view = newWindow()
        play()
        bench.runUntil("the first shows") { view.isOpen }
        bench.prepare = { it.picture.draws = false }
        player.open(bench.request(openId = 2, keepPicture = true))
        bench.runUntil("the second plays") {
            assertTrue(view.isOpen)
            bench.now.openId == 2L && bench.now.playing
        }
        assertSame(view.surface, picture.surface)
        // Another film covers it, and there is nothing to leave on a surface that was lost.
        bench.prepare = {}
        bench.open(openId = 3)
        assertFalse(view.isOpen)
        bench.runUntil("the third shows") { view.isOpen }
        view.destroy()
        view.create()
        bench.prepare = { it.picture.draws = false }
        player.open(bench.request(openId = 4, keepPicture = true))
        assertFalse(view.isOpen)
    }

    @Test
    fun `a picture that was to stay goes once it is known that the next one has none`() {
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        bench.tracks = listOf(PlayerBench.SOUND)
        player.open(bench.request(openId = 2, keepPicture = true))
        assertTrue("nobody knows yet", view.isOpen)
        bench.runUntil("it plays") { bench.now.openId == 2L && bench.now.playing }
        assertFalse(view.isOpen)
    }

    @Test
    fun `one of its own stays also where the film goes on without a picture for a while`() {
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        player.open(bench.request(openId = 2, keepPicture = true))
        bench.runUntil("the second has drawn") { bench.now.openId == 2L && bench.now.playing }
        bench.tracks = listOf(PlayerBench.SOUND)
        player.playback!!.rebuild()
        // Not by what Dart was told last: that may be from before.
        bench.runUntil("it plays again") { bench.builds.size == 3 && player.playback?.exo?.isPlaying == true }
        assertTrue(view.isOpen)
    }

    @Test
    fun `after a failure the last picture stays until the next open, which may be the same film elsewhere`() {
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        bench.failForGood(IllegalStateException("broken"))
        bench.runUntil("the decoder is gone") { bench.builds.last().picture.isReleased }
        assertTrue(view.isOpen)
        bench.prepare = { it.picture.draws = false }
        play(openId = 2)
        assertFalse(view.isOpen)
    }

    @Test
    fun `a stop and the end cover it`() {
        val view = newWindow()
        for (end in listOf(player::stop, player::release)) {
            play()
            bench.runUntil("it shows") { view.isOpen }
            end()
            bench.runUntil("it is covered") { !view.isOpen }
        }
    }

    @Test
    fun `while the same open is built again the last picture stays`() {
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        bench.prepare = { it.picture.draws = false }
        player.playback!!.rebuild()
        bench.runUntil("it plays again") {
            assertTrue(view.isOpen)
            bench.builds.size == 2 && bench.now.playing
        }
        assertSame(view.surface, picture.surface)
        assertTrue(view.isOpen)
    }

    @Test
    fun `a surface that was lost and came back is black until it has a picture, also paused`() {
        val view = newWindow()
        play(autoPlay = false)
        bench.runUntil("it shows") { view.isOpen }
        view.destroy()
        assertFalse(view.isOpen)
        picture.draws = false
        view.create()
        bench.runUntil("it has the surface") { picture.surface != null }
        bench.idle()
        assertFalse(view.isOpen)
        picture.draws = true
        bench.runUntil("it shows again") { view.isOpen }
        assertTrue(bench.now.paused)
    }

    /** Has it draw one more picture. Word of that is on its way to the main thread, which stands still. */
    private fun drawUnheard() {
        val drawn = picture.pictures
        picture.draws = true
        // For its next turn. Then the clock stands still too.
        ShadowSystemClock.advanceBy(Duration.ofMillis(20))
        waitUntil("it has drawn") { picture.pictures > drawn }
        picture.draws = false
    }

    @Test
    fun `word of a picture of the last open comes too late`() {
        val view = newWindow()
        bench.prepare = { it.picture.draws = false }
        play()
        drawUnheard()
        bench.open(openId = 2)
        bench.runUntil("the second plays") { bench.now.openId == 2L && bench.now.playing }
        assertFalse(view.isOpen)
    }

    @Test
    fun `word of a picture for another view comes too late`() {
        newWindow()
        bench.prepare = { it.picture.draws = false }
        play()
        drawUnheard()
        val new = newWindow()
        bench.runUntil("it plays on") { bench.now.playing && bench.isMainIdleNow }
        assertFalse(new.isOpen)
        picture.draws = true
        bench.runUntil("the new one shows") { new.isOpen }
    }

    @Test
    fun `word of a picture on a surface that is lost comes too late`() {
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        // It draws on the surface when that comes back, but nobody has heard of it when it goes again.
        picture.draws = false
        view.destroy()
        view.create()
        waitUntil("it has the surface") { picture.surface != null }
        drawUnheard()
        ShadowSystemClock.advanceBy(Duration.ofMillis(1))
        view.destroy()
        // It may well be the same object as before.
        view.create()
        bench.idle()
        assertFalse(view.isOpen)
    }

    @Test
    fun `it plays without a view, and a view that comes later shows it`() {
        play()
        bench.runUntil("it plays") { bench.now.playing }
        assertNull(picture.surface)
        val view = newWindow()
        bench.runUntil("it shows") { view.isOpen }
        view.destroy()
        view.dispose()
        bench.runUntil("it plays on") { bench.now.playing }
    }

    // Several views.

    @Test
    fun `the newest view has the picture, and an older one gets it back`() {
        val old = newWindow()
        play()
        bench.runUntil("the old one shows") { old.isOpen }

        val new = newWindow()
        bench.runUntil("the new one shows") { new.isOpen }
        assertSame(new.surface, picture.surface)
        assertNotSame(new.surface, old.surface)
        // Its last picture stays on the page that goes.
        assertTrue(old.isOpen)

        new.destroy()
        new.dispose()
        bench.runUntil("the old one has the picture") { picture.surface === old.surface }
        assertTrue(old.isOpen)
        assertFalse(new.isOpen)
    }

    @Test
    fun `a view that goes takes nothing from a newer one`() {
        val old = newWindow()
        val new = newWindow()
        play()
        bench.runUntil("the new one shows") { new.isOpen }
        assertFalse(old.isOpen)
        old.destroy()
        old.dispose()
        bench.idle()
        assertSame(new.surface, picture.surface)
        assertTrue(new.isOpen)
    }

    @Test
    fun `after a trip off the screen the newest has it again, whichever comes back first`() {
        val old = newWindow()
        val new = newWindow()
        play()
        bench.runUntil("the new one shows") { new.isOpen }
        old.destroy()
        new.destroy()
        new.create()
        old.create()
        bench.runUntil("the new one shows") { new.isOpen }
        bench.idle()
        assertSame(new.surface, picture.surface)
        assertFalse(old.isOpen)
    }

    @Test
    fun `a view that is gone is forgotten`() {
        val view = newWindow()
        val last = view.surfaceView
        view.destroy()
        view.dispose()
        player.screen.renew()
        assertSame(last, view.surfaceView)
    }

    @Test
    fun `without a player it is black`() {
        val view = newWindow(screen = null)
        assertFalse(view.isOpen)
        view.destroy()
        view.dispose()
    }

    @Test
    fun `the factory finds the player a view is for`() {
        val factory = SkyPlayerViewFactory { id -> player.screen.takeIf { id == 1L } }
        fun viewFor(args: Any?) = factory.create(bench.context, 0, args).view as SkyPlayerView
        // As Dart's numbers come, by their size.
        val views = listOf(viewFor(mapOf("playerId" to 1)), viewFor(mapOf("playerId" to 1L)))
        val others = listOf(viewFor(mapOf("playerId" to 2)), viewFor(null))
        for (view in views + others) view.create()
        play()
        bench.runUntil("the newest one for it shows") { views.last().isOpen }
        assertTrue(others.none { it.isOpen })
    }

    // What a surface that goes waits for.

    @Test
    fun `a surface that goes waits until the decoder has left it`() {
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        val decoder = bench.hold()
        picture.changesSurface = decoder::await
        val helper = decoder.whenMainWaits()
        view.destroy()
        assertNull(picture.surface)
        helper.join()
        bench.runUntil("it plays on") { bench.now.playing }
    }

    @Test
    fun `it waits as well for a player that is still letting go`() {
        val ends = mapOf<String, () -> Unit>(
            "the next open" to { bench.open(openId = 2) },
            "a stop" to player::stop,
            "a new ExoPlayer" to { player.playback!!.rebuild() },
            "the end" to player::release,
        )
        for ((name, end) in ends) {
            val view = newWindow()
            play()
            bench.runUntil("it shows") { view.isOpen }
            val old = picture
            val decoder = bench.hold()
            old.letsGo = decoder::await
            end()
            assertFalse(name, old.isReleased)
            val helper = decoder.whenMainWaits()
            view.destroy()
            assertTrue(name, old.isReleased)
            view.dispose()
            helper.join()
        }
    }

    @Test
    fun `it waits for the old player and the new surface together, but no more than two seconds`() {
        val view = newWindow()
        val other = newWindow()
        play()
        bench.runUntil("it shows") { other.isOpen }
        val decoder = bench.hold()
        picture.letsGo = decoder::await
        bench.open(openId = 2)

        val begin = System.nanoTime()
        view.destroy()
        other.destroy()
        val took = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - begin)
        // Android ends an app that takes five.
        assertTrue("$took ms", took in 1_900..3_900)
        assertTrue(ShadowLog.getLogs().any { it.msg == "A surface goes while a decoder may still draw on it" })
        decoder.countDown()
        view.create()
        bench.runUntil("the second shows") { view.isOpen }
    }

    @Test
    fun `where nothing was built there is nothing to wait for`() {
        val view = newWindow()
        view.destroy()
        view.create()
        player.release()
        view.destroy()
        view.dispose()
        assertFalse(view.isOpen)
    }

    @Test
    fun `a decoder that hangs keeps its surface, and the next one gets another`() {
        for (end in listOf({ bench.open(openId = 2) }, player::stop)) {
            val view = newWindow()
            play()
            bench.runUntil("it shows") { view.isOpen }
            val lost = view.surfaceView
            val decoder = bench.hold()
            picture.letsGo = decoder::await
            end()
            bench.pass(5_000)
            assertNotSame(lost, view.surfaceView)
            assertNull(view.surface)
            assertFalse(view.isOpen)
            assertEquals("only we listened", 0, shadowOf(lost).fakeSurfaceHolder.callbacks.size)

            bench.open(openId = 3)
            view.create()
            bench.runUntil("the next one shows") { view.isOpen }
            assertSame(view.surface, picture.surface)
            view.destroy()
            view.dispose()
            decoder.countDown()
        }
    }

    @Test
    fun `two players don't get in each other's way`() {
        val snapshots = mutableListOf<SnapshotMessage>()
        val sink = object : SkyPlayerSink {
            override fun snapshot(message: SnapshotMessage) {
                snapshots += message
            }

            override fun event(message: EventMessage) = Unit
        }
        val other = SkyPlayer(bench.tools, sink)
        val view = newWindow()
        val otherView = newWindow(other.screen)
        play()
        val decoder = bench.hold()
        picture.letsGo = decoder::await
        other.open(bench.request(openId = 1))
        bench.runUntil("both show") { view.isOpen && otherView.isOpen }

        player.stop()
        assertFalse(view.isOpen)
        assertTrue(otherView.isOpen)
        // The first hangs. That is no concern of the second's.
        otherView.destroy()
        assertNull(picture.surface)
        otherView.create()
        bench.runUntil("the second shows again") { otherView.isOpen && snapshots.last().playing }
        decoder.countDown()
        other.release()
    }

    // How it lies there.

    @Test
    fun `the surface has the shape of the picture`() {
        fun SkyPlayerView.size(width: Int, height: Int): List<Int> {
            measure(
                View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY),
            )
            layout(0, 0, width, height)
            val frame = getChildAt(0)
            val cover = getChildAt(childCount - 1)
            assertEquals(listOf(0, 0, width, height), cover.run { listOf(left, top, right, bottom) })
            assertEquals(listOf(frame.width, frame.height), surfaceView.run { listOf(this.width, this.height) })
            return listOf(frame.left, frame.top, frame.width, frame.height)
        }
        // A DVD: 720 by 576, shown as 1024 by 576.
        bench.tracks = listOf(PlayerBench.PICTURE.buildUpon().setWidth(720).setHeight(576).setPixelWidthHeightRatio(64f / 45).build())
        val view = newWindow()
        assertEquals("without a picture", listOf(0, 0, 1000, 1000), view.size(1000, 1000))
        play()
        bench.runUntil("it shows") { view.isOpen }
        assertEquals(listOf(0, 219, 1000, 562), view.size(1000, 1000))
        assertEquals(listOf(100, 0, 1024, 576), view.size(1224, 576))
        // Also in a view that comes later.
        assertEquals(listOf(100, 0, 1024, 576), newView().size(1224, 576))
    }

    @Test
    fun `nothing in it takes focus, touches or a screen reader`() {
        val view = newView()
        assertFalse(view.hasFocusable())
        assertFalse(view.isClickable || view.surfaceView.isClickable)
        assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS, view.importantForAccessibility)
    }

    @Test
    fun `every view shows the picture as the viewer wants it, also one that comes later`() {
        val first = newView()
        player.setVideoFit(VideoFitMessage.CROP)
        player.setVideoTransform(scale = 1.5, panX = 0.1, panY = -0.1)
        val wanted = Framing(ratio = 0f, VideoFitMessage.CROP, scale = 1.5, panX = 0.1, panY = -0.1)
        assertEquals(wanted, first.framing)
        play()
        bench.runUntil("its shape is known") { first.framing.ratio > 0 }
        assertEquals(wanted.copy(ratio = 1280f / 720), first.framing)
        assertEquals(first.framing, newView().framing)
        // It outlives the open, as the port says.
        player.stop()
        bench.open(openId = 2)
        assertEquals(first.framing, newView().framing)
    }

    // Off the screen and on it again.

    @Test
    fun `whoever comes back sees the film again, whether its ExoPlayer has stayed or not`() {
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        for ((awayMs, builds) in listOf(3_000L to 1, 60_000L to 2)) {
            player.setOnScreen(false)
            view.destroy()
            bench.pass(awayMs)
            assertFalse(view.isOpen)
            player.setOnScreen(true)
            view.create()
            bench.runUntil("it shows after $awayMs ms") { view.isOpen && bench.now.playing }
            assertEquals(builds, bench.builds.size)
            assertSame(view.surface, picture.surface)
        }
    }

    @Test
    fun `who only hears it waits for no picture, and has one at the return`() {
        player.setBackgroundPlayback(true)
        val view = newWindow()
        play()
        bench.runUntil("it shows") { view.isOpen }
        player.setOnScreen(false)
        view.destroy()
        val soughtAtMs = SystemClock.elapsedRealtime()
        player.seekTo(seekId = 1, positionMs = 30_000, keyframe = false)
        bench.runUntil("it is there") { bench.now.state == PlaybackStateMessage.READY && bench.now.seekId == 1L }
        assertTrue(SystemClock.elapsedRealtime() - soughtAtMs < 1_500)
        player.setOnScreen(true)
        view.create()
        bench.runUntil("it shows") { view.isOpen }
        assertEquals(1, bench.builds.size)
    }
}
