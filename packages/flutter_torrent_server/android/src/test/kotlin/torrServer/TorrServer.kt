package torrServer

import java.util.concurrent.CopyOnWriteArrayList

/**
 * Stands in for the Go library's class of this name, whose native code a unit
 * test can't load: the tests' classes come before the library's.
 */
object TorrServer {
    /** Every call in order: its name as it comes, and `<name> done` as it returns. */
    val log = CopyOnWriteArrayList<String>()

    /** The name of each thread a call came on. */
    val threads = CopyOnWriteArrayList<String>()

    /** What each call does. */
    @Volatile var start: () -> Long = { 1 }
    @Volatile var stop: () -> Unit = {}

    @JvmStatic
    @Suppress("UNUSED_PARAMETER")
    fun startTorrentServer(dir: String, token: String): Long = logged("start", start)

    @JvmStatic
    fun stopTorrentServer() = logged("stop", stop)

    fun reset() {
        log.clear()
        threads.clear()
        start = { 1 }
        stop = {}
    }

    private fun <T> logged(name: String, body: () -> T): T {
        threads += Thread.currentThread().name
        log += name
        return body().also { log += "$name done" }
    }
}
