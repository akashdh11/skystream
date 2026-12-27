package com.example.flutter_torrent_server

import android.os.Process
import kotlin.concurrent.thread

/**
 * A thread for calls into Go, at video priority, not started yet.
 *
 * The Go runtime makes its threads from whichever thread is inside a call into
 * Go, and each inherits that thread's priority and name. They carry a film's
 * bytes: at a plain thread's nice 0 they wait their turn behind the player's
 * threads, and the film can arrive slower than it plays. [raise] runs first,
 * on the new thread; a raise the system refuses leaves the thread as it was.
 */
internal fun newGoThread(raise: (Int) -> Unit = ::raisePriority, body: () -> Unit): Thread =
    thread(start = false, isDaemon = true, name = "torrserver-go") {
        try {
            raise(Process.THREAD_PRIORITY_VIDEO)
        } catch (error: RuntimeException) {
            // A SecurityException or IllegalArgumentException: Go starts at
            // the thread's own priority, as before. An exception that left a
            // Kotlin thread would end the app.
        }
        body()
    }

private fun raisePriority(value: Int) = Process.setThreadPriority(value)
