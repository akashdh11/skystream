package dev.akash.cs3engine.android

import android.app.Activity
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.os.SystemClock
import android.view.Choreographer
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.view.WindowManager
import android.window.OnBackInvokedDispatcher
import androidx.activity.OnBackPressedDispatcherOwner
import dev.akash.cs3engine.android.ui.Dialogs
import dev.akash.cs3engine.host.HostHooks

/**
 * Keeps the main thread's messages running after an extension's error was caught there ([PluginCrashGuard]).
 *
 * Android runs a frame's layout passes, one per window, out of one list, and an error in one of them ends the list: the
 * passes behind it are gone, though each of those windows takes its own for coming. Such a window draws no more, and
 * the barrier it put into the message queue, so that nothing overtakes its pass, stays there: no ordinary message runs
 * again, while frames, touches and Flutter's own go on. No screen of an extension opens then, and nothing that the
 * engine tells reaches the app. An extension's window mostly fails in its first pass, and [WindowHook] has the app's
 * window ask for its own before that; this is for the rest.
 *
 * After each such error two messages are sent, a plain one and right behind it one that no barrier holds up ([Look]). The
 * second runs and the first doesn't: a barrier stands before it. One that some pass will still take away is gone by the
 * frame after, so three frames tell, however busy the thread is. Nothing more is done unless it is stuck. Then every
 * window is asked for a pass, and those that get none are helped: the app's is taken out and put back, which is Android's
 * own way to forget a pass, and an extension's is closed. If that doesn't help for about a second, the error ends the app
 * ([end]), as it would have without the guard: that starts anew, a jammed one doesn't.
 */
internal class MainQueue(
    /** The roots of all windows of the process, the oldest first. */
    private val windows: () -> List<View>,
    /** Ends the app with the error that jammed it. */
    private val end: (Throwable) -> Unit,
) {
    private val plain = Handler(Looper.getMainLooper())

    private var look: Look? = null

    /** When windows were last helped, by the uptime clock. */
    private var helped: Long? = null

    /** [error] was caught on the main thread, which goes on. Main thread. */
    fun survived(error: Throwable) {
        val going = look
        if (going != null && !going.isFree) return going.goOn()
        going?.over()
        look = Look(error).also { it.begin() }
    }

    /** Looks after [error], and after those that come meanwhile. */
    private inner class Look(private val error: Throwable) : Choreographer.FrameCallback {
        /**
         * The number of the last pair of messages, and of the last of each kind that ran. Another error, or the help itself,
         * can leave a barrier behind those that wait already: they run then, and only one sent later is held up.
         */
        private var sent = 0
        private var ran = 0
        private var passed = 0

        /** The pair that this step waits for. The newest may never run while errors go on, with nothing jammed. */
        private var due = 0

        /** Whether plain messages run, as far as is known. */
        val isFree get() = ran == sent

        /** How many frames there were since a barrier is known to hold the step's pair up, and since when that is. */
        private var frames = 0
        private var since = 0L

        /** The passes the windows are asked for, until they are looked at. */
        private var asked: List<Pass>? = null
        private var rounds = 0

        fun begin() {
            send()
            step()
        }

        private fun send() {
            val number = ++sent
            plain.post { ran = number }
            plain.sendMessage(Message.obtain(plain) { passed = number }.apply { isAsynchronous = true })
        }

        private fun step() {
            due = sent
            next()
        }

        /** Another error took this frame's end along, this look's own call maybe with it: it counts as the frame. */
        fun goOn() {
            send()
            Choreographer.getInstance().removeFrameCallback(this)
            doFrame(0)
        }

        override fun doFrame(frameTimeNanos: Long) {
            if (isFree) return over()
            if (ran >= due) {
                // The thread runs, and only what newer errors sent still waits.
                forget()
                rounds = 0
                frames = 0
                return step()
            }
            // In line behind others so far, which may fail one after the other: that alone holds nothing up for good.
            if (passed < due) {
                frames = 0
                return next()
            }
            val now = SystemClock.uptimeMillis()
            if (frames++ == 0) since = now
            // A burst of touches can bring errors faster than any message runs.
            if (frames < LOOK_FRAMES || now - since < LOOK_MS) return next()
            frames = 0
            val passes = asked
            if (passes == null) {
                if (rounds++ == ROUNDS) return giveUp()
                asked = windows().filter(::isOfMain).map(::Pass)
            } else {
                forget()
                // Helping once wasn't enough: an extension's window can have its pass and fail after it, as it draws.
                val again = helped.let { it != null && now - it < AGAIN_MS }
                helped = now
                if (!passes.all { (it.came && (isOwn(it.root) || !again)) || help(it.root) }) return giveUp()
                send()
            }
            step()
        }

        private fun next() = Choreographer.getInstance().postFrameCallback(this)

        fun over() {
            Choreographer.getInstance().removeFrameCallback(this)
            forget()
            look = null
        }

        private fun forget() {
            asked?.forEach(Pass::forget)
            asked = null
        }

        private fun giveUp() {
            HostHooks.log("the main thread stays jammed after an extension's error: the app ends with it")
            over()
            end(error)
        }
    }

    /** A layout pass that [root]'s window is asked for, and whether it [came]: it is about to draw at its end. */
    private class Pass(val root: View) : ViewTreeObserver.OnPreDrawListener {
        var came = false
            private set

        init {
            root.viewTreeObserver.addOnPreDrawListener(this)
            root.requestLayout()
        }

        override fun onPreDraw(): Boolean {
            came = true
            return true
        }

        fun forget() = root.viewTreeObserver.removeOnPreDrawListener(this)
    }

    /** An extension can show a dialog from a thread of its own, with a queue of its own: no other may ask it for a pass. */
    private fun isOfMain(root: View) = root.handler.let { it == null || it.looper === Looper.getMainLooper() }

    /** [root]'s window gets no pass any more. False when that was the app's, and Android doesn't take it back. */
    private fun help(root: View): Boolean {
        if (isOwn(root)) return putBack(root)
        HostHooks.log("an extension's error jammed the main thread: another window than the app's is closed")
        // As a person would, so that whoever waits for its dialog hears of it.
        runCatching { Dialogs.of(root)?.cancel() }
        if (root !in windows()) return true
        runCatching { managerOf(root).removeViewImmediate(root) }
        // One that failed inside its pass goes with a later message only: nothing in it may fail again until then.
        if (root in windows()) runCatching { (root as? ViewGroup)?.removeAllViews() }
        return true
    }

    private fun putBack(root: View): Boolean {
        HostHooks.log("an extension's error took the app's window its layout pass: the window is put back")
        return runCatching {
            val manager = managerOf(root)
            val params = root.layoutParams
            manager.removeViewImmediate(root)
            manager.addView(root, params)
            hearBack(Dialogs.windowOf(root)?.context as? Activity)
        }.onFailure { HostHooks.log("the app's window isn't taken back: ${it.javaClass.name}") }.isSuccess
    }

    /** From Android 13 on a window hears Back through what was registered with it, which one put up anew has lost. */
    private fun hearBack(activity: Activity?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || activity !is OnBackPressedDispatcherOwner) return
        activity.onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT) {
            activity.onBackPressedDispatcher.onBackPressed()
        }
    }

    private fun managerOf(root: View) = root.context.getSystemService(WindowManager::class.java)

    companion object {
        /** Whether [root]'s window is an activity's: all of those are the app's own. */
        fun isOwn(root: View): Boolean =
            (root.layoutParams as? WindowManager.LayoutParams)?.type == WindowManager.LayoutParams.TYPE_BASE_APPLICATION

        /** The first may have been under way already, and the second takes a barrier away that has a pass to come. */
        private const val LOOK_FRAMES = 3
        private const val LOOK_MS = 100L

        /** About a second. An error in the frame of the help can take the app's window its pass again. */
        private const val ROUNDS = 4

        /** A help this soon after the last one has to reach further. */
        private const val AGAIN_MS = 10_000L
    }
}
