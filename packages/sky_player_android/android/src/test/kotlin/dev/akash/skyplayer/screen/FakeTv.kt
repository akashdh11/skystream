package dev.akash.skyplayer.screen

import android.app.Activity
import android.content.Context
import android.hardware.display.DisplayManager
import android.os.Looper
import android.view.Display
import android.view.WindowManager
import androidx.test.core.app.ApplicationProvider
import java.time.Duration
import java.util.function.Consumer
import org.robolectric.Robolectric
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowDisplayManager
import org.robolectric.util.ReflectionHelpers
import org.robolectric.util.ReflectionHelpers.ClassParameter.from

/** An activity that keeps every mode its window has asked for, in order. The first is 0: none. */
internal class TvActivity : Activity() {
    val asked = mutableListOf(0)

    override fun onWindowAttributesChanged(wishes: WindowManager.LayoutParams) {
        super.onWindowAttributesChanged(wishes)
        if (asked.lastOrNull() != wishes.preferredDisplayModeId) asked += wishes.preferredDisplayModeId
    }
}

/**
 * A display with a mode for each of [rates], as large as it is, and one more in the [other] size. The ids are
 * 1, 2 and so on, and it is in the last one of its size. It changes only when a test says so.
 */
internal class FakeTv(private vararg val rates: Float, other: Pair<Int, Int> = 720 to 576) {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val display = context.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)
    private val main = shadowOf(Looper.getMainLooper())

    private val modes: Array<Display.Mode>

    init {
        val size = display.mode
        val same = rates.mapIndexed { place, rate -> mode(place + 1, size.physicalWidth, size.physicalHeight, rate) }
        modes = (same + mode(rates.size + 1, other.first, other.second, 50f)).toTypedArray()
        ShadowDisplayManager.setSupportedModes(display.displayId, *modes)
        switchTo(rates.last())
    }

    private fun mode(id: Int, width: Int, height: Int, rate: Float): Display.Mode = ReflectionHelpers.callConstructor(
        Display.Mode::class.java,
        from(Int::class.javaPrimitiveType, id),
        from(Int::class.javaPrimitiveType, width),
        from(Int::class.javaPrimitiveType, height),
        from(Float::class.javaPrimitiveType, rate),
    )

    fun idOf(rate: Float) = rates.indexOfFirst { it == rate } + 1

    /** What the TV does when Android has taken a wish. Those who listen hear of it. */
    fun switchTo(rate: Float) {
        switchTo(modes[idOf(rate) - 1])
    }

    /** What the menus are drawn in stays as it was: many a TV with 4K draws them in 1080 lines. */
    fun switchToOtherSize() = switchTo(modes.last())

    private fun switchTo(mode: Display.Mode) {
        // Robolectric has no other way to another mode of the same size. For Android 15 and 16 it also keeps the
        // modes that apps are told of beside those that the display has, and sets only the former.
        val change = Consumer<Any> {
            ReflectionHelpers.setField(it, "supportedModes", modes)
            ReflectionHelpers.setField(it, "modeId", mode.modeId)
        }
        ReflectionHelpers.callStaticMethod<Unit>(
            ShadowDisplayManager::class.java,
            "changeDisplay",
            from(Int::class.javaPrimitiveType, display.displayId),
            from(Consumer::class.java, change),
        )
        // `Display` looks for news only every 20 ms.
        main.idleFor(Duration.ofMillis(25))
        check(display.mode.modeId == mode.modeId) { "It is at ${display.mode}" }
    }

    fun newActivity(): TvActivity = Robolectric.buildActivity(TvActivity::class.java).setup().get()
}
