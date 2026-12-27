package dev.akash.cs3engine.android

import android.os.Handler
import android.os.Looper
import android.view.View
import androidx.fragment.app.FragmentManager
import dev.akash.cs3engine.host.HostHooks
import dev.akash.cs3engine.host.RestartRequested
import java.io.IOException
import java.util.Collections
import java.util.IdentityHashMap

/**
 * Keeps a plugin's own threads and callbacks from crashing the app. Android kills the
 * process on any uncaught exception; CloudStream accepts that, but a plugin bug should not
 * take down the app that embeds the engine.
 *
 * Only errors whose stack runs through a plugin's classes are dropped (and logged): on a
 * background thread that thread ends, on the main thread the message loop continues. The
 * app hears of each through the engine ([HostHooks.pluginFailed]): an out-of-memory error
 * reaches it. So are failed requests that a coroutine left to nobody ([isLostRequest]). Every
 * other error still crashes the app.
 */
internal object PluginCrashGuard {
    @Volatile
    private var installed = false

    /** Whether the main thread runs in the loop that [install] posts. */
    @Volatile
    private var loopsOn = false

    /**
     * Deals with an error that reached the main loop: an extension's restart reloads it
     * ([RestartRequested], e.g. from an alert's button, whose listener runs in a later message); a
     * plugin's crash is reported and logged. False when the error is the app's own, which must crash
     * as before.
     */
    internal fun handle(error: Throwable, pluginIn: (Throwable) -> String?): Boolean {
        if (error is RestartRequested) {
            if (!error.reported) HostHooks.restartRequested(error)
            return true
        }
        val plugin = pluginIn(error) ?: return false
        report(error, onMainThread = true)
        HostHooks.log("$plugin crashed on the main thread; ignored: ${placesOf(error)}")
        // Its open screen, if it has one, ends: what's left of it may no longer work.
        HostHooks.pluginCrashed(error)
        return true
    }

    /**
     * Deals with an error that ended [thread] (the default handler): an extension's restart reloads it; a plugin's
     * thread is reported and logged, and ends. Anything else goes to [previous]: the app crashes. So does any error on
     * [mainThread] until it [loopsOn] in this guard's loop. From then on a plugin's only comes here from a coroutine,
     * which hands its error over and leaves the thread as it is: it is dealt with as one the loop has caught. A request
     * that failed and that nobody took ([isLostRequest]) ends nothing on either.
     */
    internal fun uncaught(
        thread: Thread,
        error: Throwable,
        mainThread: Thread?,
        pluginIn: (Throwable) -> String?,
        previous: Thread.UncaughtExceptionHandler?,
        loopsOn: Boolean = false,
    ) {
        if (error is RestartRequested) {
            if (!error.reported) HostHooks.restartRequested(error)
            return
        }
        if (thread === mainThread) {
            if (!loopsOn) {
                previous?.uncaughtException(thread, error)
                return
            }
            if (handle(error, pluginIn)) return
        } else {
            val plugin = pluginIn(error)
            if (plugin != null) {
                report(error, onMainThread = false)
                HostHooks.log("$plugin crashed on thread ${thread.name}; ignored: ${placesOf(error)}")
                return
            }
        }
        if (isLostRequest(error)) {
            HostHooks.log("a request failed on thread ${thread.name} and nobody took it; ignored: ${placesOf(error)}")
        } else {
            previous?.uncaughtException(thread, error)
        }
    }

    /**
     * Whether [error] is a request that failed in a coroutine nobody watches, as an extension's `MainScope().launch` does
     * without a network. Its stack is all the network library's, for it was made on a thread of that, so nothing says
     * whose it is; but it only means that something didn't come. A coroutine leaves a note of its own with each error it
     * hands over, and its thread goes on: an error that ends a thread has none.
     */
    private fun isLostRequest(error: Throwable): Boolean =
        error is IOException && error.suppressed.any { it.javaClass.name.startsWith("kotlinx.coroutines.") }

    /**
     * The classes of [error] and its causes with their places in the code. Their messages stay out: an extension's can
     * hold an address with the person's key in it, and Android's log is no place for one.
     */
    internal fun placesOf(error: Throwable): String {
        val told = Collections.newSetFromMap(IdentityHashMap<Throwable, Boolean>())
        return generateSequence(error) { it.cause }.takeWhile { told.add(it) }
            .joinToString("\ncaused by ") {
                it.javaClass.name + it.stackTrace.joinToString("") { place -> "\n\tat $place" }
            }
    }

    /** Tells the engine, first: out of memory, the log after it may fail. Telling it never takes the app down. */
    private fun report(error: Throwable, onMainThread: Boolean) {
        try {
            HostHooks.pluginFailed(error, onMainThread)
        } catch (_: Throwable) {
        }
    }

    /**
     * [windows]: see [MainQueue], which looks after the main thread once an error was caught there. [fragments] are the
     * app's, for [FragmentListeners].
     */
    fun install(pluginIn: (Throwable) -> String?, windows: () -> List<View>, fragments: () -> FragmentManager?) {
        if (installed) return
        installed = true

        val previous = Thread.getDefaultUncaughtExceptionHandler()
        val queue = MainQueue(windows) { error -> previous?.uncaughtException(Looper.getMainLooper().thread, error) }
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            uncaught(thread, error, Looper.getMainLooper().thread, pluginIn, previous, loopsOn)
        }

        // The main thread cannot continue once an error leaves Looper.loop(), so run the loop
        // from inside a catch. Messages then run in this nested loop for the life of the app.
        Handler(Looper.getMainLooper()).post {
            while (true) {
                try {
                    loopsOn = true
                    Looper.loop()
                } catch (error: Throwable) {
                    // Until it loops again, whatever leaves this ends the main thread, and with it the app.
                    loopsOn = false
                    if (!handle(error, pluginIn)) throw error
                    runCatching { fragments()?.let { FragmentListeners.letGo(error, it) } }
                        .onSuccess { if (it == true) HostHooks.log("an extension's listener failed at a fragment: it hears of none any more") }
                    queue.survived(error)
                }
            }
        }
    }
}
