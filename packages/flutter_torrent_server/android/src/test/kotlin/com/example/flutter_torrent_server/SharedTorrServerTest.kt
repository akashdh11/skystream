package com.example.flutter_torrent_server

import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The threads TorrServer's calls share: none may outlive its work for long. */
internal class SharedTorrServerTest {
    /** The thread that [run] runs a body on. */
    private fun threadOf(run: (() -> Unit) -> Unit): Thread {
        val thread = CompletableFuture<Thread>()
        run { thread.complete(Thread.currentThread()) }
        return thread.get(5, TimeUnit.SECONDS)
    }

    @Test
    fun aThreadWithoutWorkEnds() {
        val pool = daemonPool(1, idleMs = 50) { thread(start = false) { it.run() } }
        val first = threadOf { pool.execute(it) }
        first.join(5_000)
        assertFalse(first.isAlive, "it ended")
        assertTrue(threadOf { pool.execute(it) } !== first, "the next work gets a new one")
    }

    @Test
    fun everyThreadIsADaemonWithAMinuteToLive() {
        val shared = SharedTorrServer()
        for ((name, run) in listOf<Pair<String, (() -> Unit) -> Unit>>(
            "torrserver-go" to shared::goThread,
            "torrserver-add" to shared::add,
            "torrserver-call" to shared::call,
        )) {
            val thread = threadOf(run)
            assertEquals(name, thread.name)
            assertTrue(thread.isDaemon, name)
        }
        val pool = daemonPool(1) { thread(start = false) { it.run() } }
        assertEquals(60, pool.getKeepAliveTime(TimeUnit.SECONDS))
        assertTrue(pool.allowsCoreThreadTimeOut())
    }
}
