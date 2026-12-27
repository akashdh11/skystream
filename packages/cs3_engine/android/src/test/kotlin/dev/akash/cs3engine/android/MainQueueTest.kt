package dev.akash.cs3engine.android

import android.app.Activity
import android.app.Dialog
import android.content.Context
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.view.Choreographer
import android.view.View
import android.view.ViewTreeObserver
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import dev.akash.cs3engine.android.ui.WindowHook
import dev.akash.cs3engine.host.HostHooks
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowSystemClock
import org.robolectric.util.ReflectionHelpers
import java.time.Duration
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** An extension's window that fails in its layout pass takes the passes behind it in that frame along. */
@RunWith(RobolectricTestRunner::class)
class MainQueueTest {
    private class Boom : RuntimeException()

    /** What an extension's window shows: it fails as it is put into its window, in the window's first layout pass. */
    private class Failing(context: Context) : View(context) {
        override fun onAttachedToWindow(): Unit = throw Boom()
    }

    private val main = shadowOf(Looper.getMainLooper())
    private lateinit var activity: Activity
    private val content by lazy { FrameLayout(activity) }
    private val own: View get() = activity.window.decorView
    private val roots = mutableListOf<View>()
    private val logged = mutableListOf<String>()
    private val ended = mutableListOf<Throwable>()
    private val queue = MainQueue({ roots.filter { it in shown() } }) { ended += it }

    /** Android's own list: a window that failed inside its pass stays in it until a later message, however it was closed. */
    private fun shown(): List<View> {
        val global = ReflectionHelpers.callStaticMethod<Any>(Class.forName("android.view.WindowManagerGlobal"), "getInstance")
        return ReflectionHelpers.getField(global, "mViews")
    }

    @Before
    fun start() {
        HostHooks.log = { logged += it }
        activity = Robolectric.buildActivity(Activity::class.java).setup().visible().get()
        activity.setContentView(content)
        roots += own
        // Told anew by the test that wants it: each test has a window manager of its own, which the hook doesn't know.
        ReflectionHelpers.setField(WindowHook, "installed", false)
        run(200)
    }

    @After
    fun reset() {
        HostHooks.log = { System.err.println("[cs3] $it") }
    }

    /** The main loop as the guard runs it, an extension's errors told to [queue]; how many there were. */
    private fun run(ms: Long): Int {
        var errors = 0
        repeat((ms / 10).toInt()) {
            runCatching { main.idleFor(Duration.ofMillis(10)) }.exceptionOrNull()?.let {
                if (it !is Boom) throw it
                errors++
                queue.survived(it)
            }
        }
        return errors
    }

    private fun dialog(view: View) = Dialog(activity).apply {
        setContentView(view)
        show()
        roots += window!!.decorView
    }

    /** The first error of a frame, which nothing is told of. */
    private fun fail(): Throwable = runCatching { main.idleFor(Duration.ofMillis(100)) }.exceptionOrNull() ?: throw AssertionError("nothing failed")

    private fun plainRuns(ms: Long = 1000): Boolean {
        var ran = false
        Handler(Looper.getMainLooper()).post { ran = true }
        run(ms)
        return ran
    }

    private fun draws(root: View): Boolean {
        var drew = false
        val listener = ViewTreeObserver.OnPreDrawListener { drew = true; true }
        root.viewTreeObserver.addOnPreDrawListener(listener)
        root.requestLayout()
        run(200)
        root.viewTreeObserver.removeOnPreDrawListener(listener)
        return drew
    }

    @Test
    fun `without help the main thread runs no plain message any more, and the app's window draws no more`() {
        dialog(Failing(activity))
        content.requestLayout()
        assertTrue(fail() is Boom)
        var ran = false
        Handler(Looper.getMainLooper()).post { ran = true }
        main.idleFor(Duration.ofSeconds(1))
        assertFalse(ran)
        assertFalse(draws(own))
    }

    @Test
    fun `the app's window asks for its pass before an extension's first, so an error in that takes nothing along`() {
        WindowHook.install(object : WindowHook.Listener {
            override fun adding(root: View, params: WindowManager.LayoutParams) = Unit
            override fun updating(root: View, params: WindowManager.LayoutParams) = Unit
            override fun removed(root: View) = Unit
        })
        dialog(Failing(activity))
        content.requestLayout()
        assertTrue(fail() is Boom)
        logged.clear()
        assertTrue(plainRuns())
        assertTrue(draws(own))
        assertTrue(logged.isEmpty(), "nothing had to be mended: $logged")
    }

    @Test
    fun `the app's window is put back, draws, and plain messages run`() {
        dialog(Failing(activity))
        content.requestLayout()
        assertTrue(plainRuns())
        assertTrue(own.isAttachedToWindow)
        assertTrue(draws(own))
        assertEquals(1, logged.count { "put back" in it }, logged.toString())
        assertTrue(ended.isEmpty())
    }

    @Test
    fun `an error that took nothing along changes no window`() {
        var detached = false
        own.addOnAttachStateChangeListener(
            object : View.OnAttachStateChangeListener {
                override fun onViewAttachedToWindow(v: View) = Unit
                override fun onViewDetachedFromWindow(v: View) {
                    detached = true
                }
            },
        )
        queue.survived(Boom())
        assertTrue(plainRuns())
        assertFalse(detached)
        assertTrue(logged.isEmpty(), logged.toString())
    }

    @Test
    fun `another window that lost its pass is closed as a person would, and one that still draws stays`() {
        val healthy = dialog(TextView(activity))
        val text = TextView(activity)
        var cancelled = false
        val lost = dialog(text)
        lost.setOnCancelListener { cancelled = true }
        run(100)
        dialog(Failing(activity))
        text.requestLayout()
        assertTrue(plainRuns())
        assertTrue(cancelled)
        assertFalse(lost.isShowing)
        assertTrue(healthy.isShowing && healthy.window!!.decorView.isAttachedToWindow)
        assertTrue(own.isAttachedToWindow)
        assertTrue(logged.none { "put back" in it }, logged.toString())
        assertTrue(ended.isEmpty())
    }

    @Test
    fun `a window of another thread's is left alone, and doesn't keep the help away`() {
        val thread = HandlerThread("extension").apply { start() }
        lateinit var other: Dialog
        val shown = CountDownLatch(1)
        Handler(thread.looper).post {
            other = Dialog(activity).apply { setContentView(TextView(activity)) }
            other.show()
            shown.countDown()
        }
        assertTrue(shown.await(5, TimeUnit.SECONDS))
        roots += other.window!!.decorView
        dialog(Failing(activity))
        content.requestLayout()
        assertTrue(plainRuns())
        assertTrue(draws(own))
        assertTrue(other.isShowing)
        assertTrue(ended.isEmpty(), logged.toString())
        thread.quit()
    }

    @Test
    fun `what can't be helped ends the app with the error that jammed it`() {
        dialog(Failing(activity))
        content.requestLayout()
        val error = fail()
        roots.clear()
        queue.survived(error)
        run(2000)
        assertSame(error, ended.single())
    }

    @Test
    fun `errors that go on in every frame don't keep the help away`() {
        // An animation of the extension's, that lays its window out in every frame, and fails there.
        val view = object : View(activity), Choreographer.FrameCallback {
            override fun onMeasure(width: Int, height: Int): Unit = throw Boom()
            override fun doFrame(time: Long) {
                // It would go on, but each frame moves the test's clock to the next, which is due at once: no end to that.
                if (rootView.parent == null) return
                // At the window itself: Android hands no view's request on to one whose last pass failed.
                activity.windowManager.updateViewLayout(rootView, rootView.layoutParams)
                Choreographer.getInstance().postFrameCallback(this)
            }
        }
        val window = dialog(view)
        Choreographer.getInstance().postFrameCallback(view)
        content.requestLayout()
        assertTrue(run(500) >= 3)
        assertTrue(plainRuns())
        assertTrue(draws(own))
        assertFalse(window.isShowing)
        assertTrue(ended.isEmpty(), logged.toString())
    }

    @Test
    fun `nor do those of a frame's beginning, before the look's own turn`() {
        dialog(Failing(activity))
        content.requestLayout()
        val error = fail()
        var left = 40
        Choreographer.getInstance().postFrameCallback(object : Choreographer.FrameCallback {
            override fun doFrame(time: Long) {
                if (left-- > 0) Choreographer.getInstance().postFrameCallback(this)
                throw Boom()
            }
        })
        queue.survived(error)
        assertTrue(run(500) >= 3)
        assertTrue(plainRuns())
        assertTrue(draws(own))
        assertTrue(ended.isEmpty(), logged.toString())
    }

    @Test
    fun `an extension's window that fails as it draws, its pass behind it, is closed when one help wasn't enough`() {
        // In every frame it takes the pass of the app's window along, which was asked for after its own.
        val view = object : View(activity), Choreographer.FrameCallback, ViewTreeObserver.OnPreDrawListener {
            override fun doFrame(time: Long) {
                if (rootView.parent == null) return
                activity.windowManager.updateViewLayout(rootView, rootView.layoutParams)
                content.requestLayout()
                Choreographer.getInstance().postFrameCallback(this)
            }

            override fun onPreDraw(): Boolean {
                // The last to hear of it, as a view's own drawing is.
                viewTreeObserver.removeOnPreDrawListener(this)
                viewTreeObserver.addOnPreDrawListener(this)
                throw Boom()
            }
        }
        val window = dialog(view)
        run(100)
        view.viewTreeObserver.addOnPreDrawListener(view)
        Choreographer.getInstance().postFrameCallback(view)
        assertTrue(run(500) >= 3)
        run(500)
        assertTrue(plainRuns())
        assertTrue(draws(own))
        assertFalse(window.isShowing)
        assertTrue(ended.isEmpty(), logged.toString())
    }

    @Test
    fun `errors that go on in every message, with nothing jammed, change no window and don't end the app`() {
        val plain = Handler(Looper.getMainLooper())
        var left = 300
        plain.post(object : Runnable {
            override fun run() {
                ShadowSystemClock.advanceBy(Duration.ofMillis(10))
                if (left-- > 0) plain.post(this)
                throw Boom()
            }
        })
        assertTrue(run(4000) >= 300)
        assertTrue(logged.isEmpty(), logged.toString())
        assertTrue(ended.isEmpty())
        assertTrue(plainRuns())
        assertTrue(draws(own))
    }

    @Test
    fun `nor does a long line of messages that all fail`() {
        val plain = Handler(Looper.getMainLooper())
        repeat(60) {
            plain.post {
                ShadowSystemClock.advanceBy(Duration.ofMillis(10))
                throw Boom()
            }
        }
        assertEquals(60, run(1000))
        assertTrue(logged.isEmpty(), logged.toString())
        assertTrue(ended.isEmpty())
        assertTrue(plainRuns())
    }

    @Test
    fun `a view of an extension's in the app's own window that fails in every pass jams nothing`() {
        var measured = 0
        content.addView(object : View(activity) {
            override fun onMeasure(width: Int, height: Int): Unit = throw Boom().also { measured++ }
        })
        assertTrue(plainRuns())
        assertTrue(measured in 1..3, "$measured passes")
        assertTrue(ended.isEmpty())
    }
}
