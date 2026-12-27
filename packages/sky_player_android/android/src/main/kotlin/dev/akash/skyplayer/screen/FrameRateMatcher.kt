package dev.akash.skyplayer.screen

import android.app.Activity
import android.content.Context
import android.hardware.display.DisplayManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.Display

/**
 * Has a TV show as many pictures a second as the film has, by the display mode that the app's window asks
 * for. There is one for all players, and the player that opened last says what for.
 *
 * Every change of the mode is two black seconds, so there is one only where it has to be: the next film of
 * the same rate finds the mode there. The window gets back what it asked for before
 * - at once when the player ends, or the activity leaves the engine for good,
 * - a while after a stop or a failure: the next episode, or another source of this one, often comes then,
 * - by itself whenever the window isn't seen, or is gone together with its app: Android goes by the windows
 *   on the screen only.
 *
 * For the main thread.
 */
internal class FrameRateMatcher(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val displays get() = context.getSystemService(DisplayManager::class.java)
    private var activity: Activity? = null

    /** Whose film the mode is for. */
    private var player: Any? = null

    /** What the window asks for because of us, and what it asked for before that. */
    private var asked: DisplayMode? = null
    private var before = NO_WISH

    /** The mode that Android had chosen then. */
    private var own: DisplayMode? = null

    /** When the window asked last. */
    private var askedAtMs = 0L

    private var waiting: Waiting? = null
    private val restIsOver = Runnable(::giveBack)

    /** A device test says here which rates the display has. Android takes no notice of a mode that isn't there. */
    @Volatile
    var ratesForTest: FloatArray? = null

    /** What the engine's activity is now. */
    fun attach(next: Activity) {
        activity = next
        val mode = asked ?: return
        val wish = next.window.attributes.preferredDisplayModeId
        // It may be the same activity again, and then this is our own.
        if (wish != mode.id) before = wish
        next.ask(mode.id)
    }

    /** The activity goes. For another one that [comesBack] at once the mode stays. */
    fun detach(comesBack: Boolean) {
        if (!comesBack && asked != null) activity?.ask(before)
        activity = null
        waiting?.end()
    }

    /** Whether there is anything to choose from. */
    val hasChoice: Boolean get() = activity?.display()?.run { now().siblings(all()).size > 1 } ?: false

    /** [player] opens something whose rate isn't known yet. Until it is, the mode stays. */
    fun stay(player: Any) {
        this.player = player
        main.removeCallbacks(restIsOver)
    }

    /**
     * Has the display follow a film of [rate] pictures a second, one of the usual rates, for [player]. Null
     * is one that nobody can follow. [onReady] is called once, when the display is ready for it: at once, or
     * when the TV has changed its mode, or after [LIMIT_MS] whatever happens.
     */
    fun match(player: Any, rate: Double?, onReady: () -> Unit) {
        stay(player)
        waiting?.end()
        val activity = activity ?: return onReady()
        val display = activity.display()
        val all = display.all()
        val isOnItsWay = SystemClock.uptimeMillis() < askedAtMs + LIMIT_MS
        val now = (if (isOnItsWay) asked ?: own else asked)?.takeIf { it in all } ?: display.now()
        val mode = rate?.let { modeFor(it, now, all) }
        when {
            mode == null && asked == null -> onReady()
            mode == null -> {
                giveBack()
                waiting = Waiting(own?.id, onReady)
            }
            mode == now -> if (isOnItsWay && display.now() != now) waiting = Waiting(now.id, onReady) else onReady()
            else -> {
                if (asked == null) {
                    before = activity.window.attributes.preferredDisplayModeId
                    own = now
                }
                asked = mode
                Log.i(TAG, "The display goes from ${now.rate} to ${mode.rate} Hz for $rate pictures a second")
                activity.ask(mode.id)
                waiting = Waiting(mode.id, onReady)
            }
        }
    }

    /**
     * The window of [player] is on the screen again, and with it what it asks for: Android had given the display its own
     * rate back meanwhile, and the TV goes black once more. [onReady] is called as with [match].
     */
    fun comesBack(player: Any, onReady: () -> Unit) {
        val mode = asked?.takeIf { player === this.player } ?: return onReady()
        // Android says that the mode is there before the TV shows it.
        val isChanging = waiting != null
        waiting?.end()
        if (!isChanging && activity?.display()?.now() == mode) return onReady()
        askedAtMs = SystemClock.uptimeMillis()
        waiting = Waiting(mode.id, onReady)
    }

    /** What [player] had open is over. It may open the next one soon. */
    fun rest(player: Any) {
        if (player !== this.player || asked == null) return
        main.removeCallbacks(restIsOver)
        main.postDelayed(restIsOver, REST_MS)
    }

    /** [player] is no more, or wants nothing of the display. */
    fun leave(player: Any) {
        if (player !== this.player) return
        this.player = null
        giveBack()
    }

    private fun giveBack() {
        main.removeCallbacks(restIsOver)
        if (asked == null) return
        asked = null
        Log.i(TAG, "The display goes back to ${own?.rate} Hz")
        activity?.ask(before)
    }

    private fun Activity.ask(modeId: Int) {
        val wishes = window.attributes
        if (wishes.preferredDisplayModeId == modeId) return
        wishes.preferredDisplayModeId = modeId
        window.attributes = wishes
        askedAtMs = SystemClock.uptimeMillis()
    }

    @Suppress("DEPRECATION") // The newer one is there from Android 11 on.
    private fun Activity.display(): Display = windowManager.defaultDisplay

    private fun Display.now() = mode.toDisplayMode()

    private fun Display.all(): List<DisplayMode> {
        val rates = ratesForTest ?: return supportedModes.map { it.toDisplayMode() }
        val now = now()
        return listOf(now) + rates.mapIndexed { place, rate -> now.copy(id = FIRST_FOR_TEST + place, rate = rate) }
    }

    private fun Display.Mode.toDisplayMode() = DisplayMode(modeId, physicalWidth, physicalHeight, refreshRate)

    /** Waits until the display has the mode [target], which was asked for just now, and the TV shows it. */
    private inner class Waiting(private val target: Int?, private val onReady: () -> Unit) :
        DisplayManager.DisplayListener, Runnable {
        private val untilMs = askedAtMs + LIMIT_MS

        init {
            displays.registerDisplayListener(this, main)
            main.postAtTime(this, untilMs)
        }

        override fun onDisplayChanged(displayId: Int) {
            val display = activity?.display() ?: return
            if (displayId != display.displayId || display.mode.modeId != target) return
            displays.unregisterDisplayListener(this)
            main.removeCallbacks(this)
            main.postAtTime(this, minOf(untilMs, SystemClock.uptimeMillis() + TV_NEEDS_MS))
        }

        override fun onDisplayAdded(displayId: Int) = Unit

        override fun onDisplayRemoved(displayId: Int) = Unit

        override fun run() = end()

        fun end() {
            if (waiting === this) waiting = null
            displays.unregisterDisplayListener(this)
            main.removeCallbacks(this)
            onReady()
        }
    }

    private companion object {
        const val TAG = "SkyPlayer"

        /** `WindowManager.LayoutParams.preferredDisplayModeId`: Android chooses. */
        const val NO_WISH = 0
        const val FIRST_FOR_TEST = 1_001

        /** The film waits no longer for the display. */
        const val LIMIT_MS = 2_000L

        /** Android tells of the new mode when the box sends it. The TV then takes a moment to show it. */
        const val TV_NEEDS_MS = 1_000L

        /** An app looks for the next episode, or for another source, no longer than about that. */
        const val REST_MS = 10_000L
    }
}
