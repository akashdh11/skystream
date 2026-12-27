package com.example.flutter_torrent_server

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.json.JSONObject
import torrServer.TorrServer

private const val AUTH_TOKEN_HEADER = "X-TorrServer-Token"

private const val ADDS = 4
private const val CALLS = 2

/** Where TorrServer listens, and the [token] it takes. */
internal class ServerAddress(val port: Long, val token: String) {
    /** Sends [body] to TorrServer's `/`[path]. */
    fun post(path: String, body: JSONObject, readTimeout: Int): HttpURLConnection {
        val conn = URL("http://127.0.0.1:$port/$path").openConnection() as HttpURLConnection
        conn.setRequestProperty(AUTH_TOKEN_HEADER, token)
        // A server that takes no connection in 5 s is gone.
        // HttpURLConnection's own limits are none.
        conn.connectTimeout = 5_000
        conn.readTimeout = readTimeout
        conn.requestMethod = "POST"
        conn.doOutput = true
        conn.setRequestProperty("Content-Type", "application/json")
        conn.outputStream.use { it.write(body.toString().toByteArray()) }
        return conn
    }
}

/** The text TorrServer answers with. */
internal fun HttpURLConnection.answer(): String {
    val code = responseCode
    if (code != 200) throw IOException("Server returned $code")
    return inputStream.bufferedReader().use { it.readText() }
}

/**
 * What the plugins of a process's Flutter engines share: there is one
 * TorrServer in it, and it can outlive the engine that started it.
 */
internal class SharedTorrServer {
    private val go = daemonPool(1) { newGoThread(body = it::run) }
    private val adds = daemonPool(ADDS) { daemon("torrserver-add", it) }
    private val calls = daemonPool(CALLS) { daemon("torrserver-call", it) }

    /** The adds that wait for their torrent's metadata, the oldest first. */
    private val waiting = ArrayDeque<HttpURLConnection>()

    /**
     * The engine that started TorrServer last. Read and written on
     * [goThread]'s thread only.
     */
    var owner: Any? = null

    /**
     * What the last start answered, whichever engine asked for it: the running
     * server takes the newest start's token only. Null once it is stopped.
     */
    @Volatile var address: ServerAddress? = null

    /**
     * Stops TorrServer if [engine] started it last, on [goThread]'s thread.
     * One that a newer engine has started since is that one's.
     */
    fun stopServerOf(engine: Any) {
        if (owner !== engine) return
        // Another app may listen there by now.
        address = null
        TorrServer.stopTorrentServer()
    }

    /**
     * The piece that each open reader of the torrent [hash] stands at. A
     * reader is open as long as a `/stream` request is. TorrServer gives a
     * torrent that is asked for here another minute (`GetTorrent`,
     * `torr/apihelper.go`).
     */
    fun readers(hash: String): List<Int> {
        val address = address ?: throw IOException("No server")
        val sent = address.post(
            "cache",
            JSONObject().put("action", "get").put("hash", hash),
            readTimeout = 5_000,
        )
        // It has dropped the torrent, so nobody reads it.
        if (sent.responseCode == HttpURLConnection.HTTP_NOT_FOUND) return emptyList()
        val readers = JSONObject(sent.answer()).optJSONArray("Readers") ?: return emptyList()
        return List(readers.length()) { readers.getJSONObject(it).getInt("Reader") }
    }

    /**
     * TorrServer's starts and stops: one at a time, in the order they were
     * asked for, so a start during a stop waits for it and a stop during a
     * start ends what that starts.
     */
    fun goThread(body: () -> Unit) = go.executeSafely(body)

    /** Any request but an add. */
    fun call(body: () -> Unit) = calls.executeSafely(body)

    /**
     * An add, which waits for its torrent's metadata: minutes, for a torrent
     * nobody seeds, and nobody says when the viewer has gone on to another
     * source. So one more than there are threads for ends the oldest wait.
     */
    fun add(body: () -> Unit) {
        val oldest = synchronized(waiting) {
            if (waiting.size < ADDS) null else waiting.removeFirst()
        }
        if (oldest != null) call { oldest.disconnect() }
        adds.executeSafely(body)
    }

    /** Runs [body], the wait of the add that [connection] sent. */
    fun <T> whileWaiting(connection: HttpURLConnection, body: () -> T): T {
        synchronized(waiting) { waiting.addLast(connection) }
        try {
            return body()
        } finally {
            synchronized(waiting) { waiting.remove(connection) }
        }
    }

    /** What [body] throws ends here: past its thread it would end the app. */
    private fun ThreadPoolExecutor.executeSafely(body: () -> Unit) = execute { runCatching(body) }

    companion object {
        /** This process's. */
        val instance = SharedTorrServer()
    }
}

/**
 * Runs what it is given on [size] threads at most, in order; the rest waits.
 * [newThread] makes them, daemons all, and one without work for [idleMs] ends.
 */
internal fun daemonPool(
    size: Int,
    idleMs: Long = 60_000,
    newThread: (Runnable) -> Thread,
): ThreadPoolExecutor =
    ThreadPoolExecutor(size, size, idleMs, TimeUnit.MILLISECONDS, LinkedBlockingQueue(), newThread)
        .apply { allowCoreThreadTimeOut(true) }

private fun daemon(name: String, body: Runnable): Thread =
    thread(start = false, isDaemon = true, name = name) { body.run() }
