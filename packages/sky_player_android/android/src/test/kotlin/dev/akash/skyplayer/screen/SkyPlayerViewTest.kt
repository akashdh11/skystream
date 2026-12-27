package dev.akash.skyplayer.screen

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.graphics.Rect
import android.graphics.SurfaceTexture
import android.graphics.drawable.ColorDrawable
import android.os.Looper
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.FrameLayout
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.pigeon.VideoFitMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage.CROP
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import java.lang.reflect.Proxy
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
class SkyPlayerViewTest {
    private val view = SkyPlayerView(ApplicationProvider.getApplicationContext<Context>(), screen = null).apply {
        measure(
            View.MeasureSpec.makeMeasureSpec(1920, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY),
        )
        layout(0, 0, 1920, 1080)
    }

    @Test
    fun `nothing shows through the surface while it has no picture`() {
        val children = (0 until view.childCount).map(view::getChildAt)
        val cover = children.last()
        val frame = children.first() as ViewGroup
        assertTrue(frame !== cover && frame.getChildAt(0) is SurfaceView)
        assertEquals(View.VISIBLE, cover.visibility)
        assertEquals(Color.BLACK, (cover.background as ColorDrawable).color)
        assertEquals(listOf(0, 0, 1920, 1080), listOf(cover.left, cover.top, cover.right, cover.bottom))
    }

    @Test
    fun `up to Android 7 the picture asks for the place above Flutter's own surface`() {
        fun layerOf(level: Int): Int {
            val view = SkyPlayerView(ApplicationProvider.getApplicationContext<Context>(), screen = null, level)
            val frame = view.getChildAt(0) as ViewGroup
            val first = (frame.getChildAt(0) as SurfaceView).compositionOrder
            view.renew()
            assertEquals(first, (frame.getChildAt(0) as SurfaceView).compositionOrder)
            return first
        }
        val plain = SurfaceView(ApplicationProvider.getApplicationContext()).compositionOrder
        assertEquals(plain, layerOf(26))
        // Still behind the window, which has the page and the controls.
        assertTrue(layerOf(25) in plain + 1..-1)
    }

    @Test
    fun `up to Android 9 the surface has to go by itself when Flutter hides the view`() {
        for ((level, goes) in mapOf(24 to true, 28 to true, 29 to false)) with(InFlutter(level)) {
            show(true)
            assertTrue(surfaceIsThere(1_000))
            // Without a picture it covers nothing, and a decoder may just begin on it.
            show(false)
            assertTrue(surfaceIsThere(5_000))
            // The first one comes behind the page.
            view.open()
            assertTrue(surfaceIsThere(100))
            assertEquals("Android $level", !goes, surfaceIsThere(1_000))
            show(true)
            assertTrue(surfaceIsThere(0))

            // Flutter hides it for a few frames, too, when it begins to show the view. A surface that went then would
            // cost the decoder its place.
            view.open()
            show(false)
            assertTrue(surfaceIsThere(100))
            show(true)
            assertTrue(surfaceIsThere(1_000))

            show(false)
            assertEquals("Android $level", !goes, surfaceIsThere(1_000))
            view.renew()
            assertEquals("Android $level, a new one", !goes, surfaceIsThere(1_000))
            show(true)
            assertTrue(surfaceIsThere(0))
        }
    }

    @Test
    fun `a first picture on a page that shows stays, and a lost surface has none`() {
        for (level in listOf(24, 28)) with(InFlutter(level)) {
            show(true)
            view.surfaceCreated(holder)
            view.open()
            assertTrue("Android $level", surfaceIsThere(1_000))
            // The next one has no picture yet: a page over it costs it nothing.
            view.surfaceDestroyed(holder)
            view.surfaceCreated(holder)
            show(false)
            assertTrue("Android $level, a new one", surfaceIsThere(5_000))
        }
    }

    /** The view as Flutter has it on Android [level]: in a view of its own, which it hides and shows. */
    private class InFlutter(level: Int) {
        private val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val view = SkyPlayerView(activity, screen = null, level)
        private val parent = FrameLayout(activity).apply { addView(view) }

        /** The bench never makes a surface by itself. */
        val holder = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SurfaceHolder::class.java)) { _, _, _ ->
            Surface(SurfaceTexture(0))
        } as SurfaceHolder

        init {
            activity.setContentView(parent)
        }

        /** Android tells what lies in it by itself, but only in a window that can be seen, and the bench has none. */
        fun show(isShown: Boolean) {
            parent.visibility = if (isShown) View.VISIBLE else View.GONE
            view.onVisibilityAggregated(isShown)
        }

        fun surfaceIsThere(afterMs: Long): Boolean {
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(afterMs))
            return (view.getChildAt(0) as ViewGroup).getChildAt(0).visibility == View.VISIBLE
        }
    }

    private val frame get() = view.getChildAt(0) as ViewGroup
    private val picture get() = frame.getChildAt(0) as SurfaceView

    private fun layOut(width: Int, height: Int) {
        view.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY),
        )
        view.layout(0, 0, width, height)
    }

    /** Where the picture is on the screen, by what the views themselves say: left, top, right, bottom. */
    private fun seen(): List<Float> {
        // Android scales around the middle unless it is told another point. Robolectric doesn't say so.
        assertFalse(picture.isPivotSet)
        val left = frame.left + picture.x + picture.width / 2f * (1 - picture.scaleX)
        val top = frame.top + picture.y + picture.height / 2f * (1 - picture.scaleY)
        return listOf(left, top, left + picture.width * picture.scaleX, top + picture.height * picture.scaleY)
    }

    @Test
    fun `the views put the picture where the geometry says`() {
        for ((width, height) in listOf(1920 to 1080, 1080 to 2400, 853 to 481)) {
            for (ratio in listOf(0f, 9f / 16, 4f / 3, 16f / 9, 2.39f)) for (fit in VideoFitMessage.entries) {
                for (pinch in listOf(Framing(), Framing(scale = 1.7, panX = 0.1, panY = -0.2), Framing(scale = 0.6))) {
                    view.framing = pinch.copy(ratio = ratio, fit = fit)
                    layOut(width, height)
                    val lies = placementOf(width, height, view.framing)
                    val expected = lies.run { listOf(x.start, y.start, x.start + x.length, y.start + y.length) }
                    for ((want, got) in expected.zip(seen())) {
                        assertEquals("${view.framing} in $width x $height: $expected, but ${seen()}", want.toFloat(), got, 0.05f)
                    }
                }
            }
        }
    }

    @Test
    fun `only the picture moves`() {
        // The subtitles come to lie here.
        val beside = View(view.context)
        view.addView(beside, MATCH_PARENT, MATCH_PARENT)
        val others = listOf(beside, frame, view.getChildAt(1))
        view.framing = Framing(ratio = 16f / 9, scale = 2.0, panX = 0.2, panY = 0.1)
        layOut(1920, 1080)
        for (other in others) {
            assertEquals(listOf(0f, 0f, 1f, 1f), listOf(other.x, other.y, other.scaleX, other.scaleY))
            assertEquals(1920 to 1080, other.width to other.height)
        }
        assertEquals(listOf(-576f, -432f, 3264f, 1728f), seen())
    }

    @Test
    fun `a pinch covers the black bars, up to the edges of the area`() {
        view.framing = Framing(ratio = 2.39f, scale = 2.0)
        layOut(1920, 1080)
        val shown = Rect()
        picture.getGlobalVisibleRect(shown)
        assertEquals(Rect(0, 0, 1920, 1080), shown)
    }

    @Test
    fun `a pinch needs no new layout, and a turned phone no new pinch`() {
        view.framing = Framing(ratio = 16f / 9, fit = CROP)
        layOut(1920, 1080)
        view.framing = view.framing.copy(scale = 1.5, panX = 0.1)
        assertFalse(view.isLayoutRequested)
        assertEquals(1.5f, picture.scaleX, 0.001f)
        assertEquals(192f, picture.translationX, 1f)
        layOut(1080, 1920)
        assertEquals(108f, picture.translationX, 1f)
    }

    @Test
    fun `the surface that takes the place of a lost one lies as that did`() {
        view.framing = Framing(ratio = 2f, fit = CROP, scale = 1.5, panY = 0.1)
        layOut(1920, 1080)
        val before = seen()
        val old = picture
        view.renew()
        assertNotSame(old, picture)
        layOut(1920, 1080)
        assertEquals(before, seen())
    }
}
