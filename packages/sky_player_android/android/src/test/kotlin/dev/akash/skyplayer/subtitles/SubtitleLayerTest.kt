package dev.akash.skyplayer.subtitles

import android.app.Activity
import android.graphics.Region
import android.os.Looper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The subtitles in a window, where a film's `SurfaceView` lies behind them. */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w960dp-h540dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class SubtitleLayerTest {
    /**
     * Over a `SurfaceView` Android shows of a window only where a view says that it draws. Pictures and the
     * tails of letters reach below the end of the text, and were cut off there.
     */
    @Test
    fun `whatever is drawn below the end of the text shows over a film`() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val layer = SubtitleLayer(activity)
        activity.setContentView(layer)
        for (inset in listOf(0.0, 0.3)) {
            layer.bottomInset = inset
            shadowOf(Looper.getMainLooper()).idle()
            assertTrue(layer.isLaidOut && layer.height > 0)
            val (left, top) = IntArray(2).also(layer::getLocationInWindow)
            val seeThrough = Region(left, top, left + layer.width, top + layer.height)
            layer.gatherTransparentRegion(seeThrough)
            assertEquals("with controls of $inset", Region(), seeThrough)
        }
    }
}
