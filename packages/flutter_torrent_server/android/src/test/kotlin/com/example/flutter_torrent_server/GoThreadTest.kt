package com.example.flutter_torrent_server

import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Go's threads inherit the priority of the thread that calls into Go (the
 * runtime makes new threads from any thread inside a call), and they carry a
 * film's bytes: at a plain thread's nice 0 they wait behind the player's
 * threads. So every call into Go starts on a goThread.
 */
internal class GoThreadTest {
    @Test
    fun theRaiseComesFirstOnTheBodysThreadAtVideoPriority() {
        val events = mutableListOf<String>()
        val done = CountDownLatch(1)
        val thread = newGoThread(raise = { value ->
            synchronized(events) { events += "raise $value on ${Thread.currentThread().name}" }
        }) {
            synchronized(events) { events += "body on ${Thread.currentThread().name}" }
            done.countDown()
        }
        thread.start()
        assertTrue(done.await(5, TimeUnit.SECONDS), "the body ran")
        thread.join(5_000)
        assertEquals(listOf("raise -10 on torrserver-go", "body on torrserver-go"), events)
    }

    @Test
    fun aRaiseThatThrowsStillRunsTheBody() {
        val done = CountDownLatch(1)
        newGoThread(raise = { throw SecurityException("refused") }) { done.countDown() }.start()
        assertTrue(done.await(5, TimeUnit.SECONDS), "the body ran after the raise failed")
    }
}
