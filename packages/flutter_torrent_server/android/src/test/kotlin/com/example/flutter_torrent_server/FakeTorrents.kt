package com.example.flutter_torrent_server

import java.io.BufferedReader
import java.io.Closeable
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.concurrent.thread
import kotlin.test.fail
import org.json.JSONObject

/**
 * TorrServer's `/torrents`: an add answers with a torrent whose hash is
 * `hash of <link>`, a `get` with that hash's status. A link or a hash that
 * starts with `hangs` gets no answer, `refused` a 500.
 *
 * And its `/cache`, as `web/api/cache.go` answers it: the open [readers] of a
 * torrent, and a 404 for one it has [dropped].
 */
internal class FakeTorrents : Closeable {
    private val server = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
    private val open = CopyOnWriteArrayList<Socket>()
    private val unanswered = CopyOnWriteArrayList<Socket>()

    val port: Int get() = server.localPort

    /** The body of every request, in order. */
    val requests = CopyOnWriteArrayList<JSONObject>()

    /** What was asked of `/cache`: each hash, with the token that came with it. */
    val looks = CopyOnWriteArrayList<Pair<String, String?>>()

    /** The piece that each open reader stands at. */
    @Volatile var readers = listOf<Int>()
    @Volatile var dropped = false

    /** How many requests hang now. */
    val hanging: Int get() = unanswered.size

    init {
        thread(isDaemon = true, name = "fake-torrents") {
            while (!server.isClosed) {
                val client = runCatching { server.accept() }.getOrNull() ?: break
                open += client
                thread(isDaemon = true, name = "fake-torrents-client") { runCatching { serve(client) } }
            }
        }
    }

    fun awaitHanging(count: Int) {
        repeat(1_000) {
            if (hanging == count) return
            Thread.sleep(5)
        }
        fail("$hanging requests hang, not $count")
    }

    override fun close() {
        server.close()
        open.forEach { it.close() }
    }

    private fun serve(client: Socket) {
        val input = client.getInputStream().bufferedReader()
        while (true) {
            val (path, token, body) = readRequest(input) ?: return
            if (path == "/cache") {
                looks += body.getString("hash") to token
                if (dropped) answer(client, "404 Not Found", "") else answer(client, "200 OK", cache())
                continue
            }
            requests += body
            val adds = body.getString("action") == "add"
            val name = body.getString(if (adds) "link" else "hash")
            when {
                name.startsWith("hangs") -> {
                    unanswered += client
                    input.read() // until the plugin gives up
                    unanswered -= client
                    return
                }
                name == "refused" -> answer(client, "500 Internal Server Error", "")
                adds -> answer(client, "200 OK", """{"hash":"hash of $name","stat":3}""")
                else -> answer(
                    client,
                    "200 OK",
                    """{"hash":"$name","active_peers":12,"file_stats":[{"path":"Film.mp4","length":1000}]}""",
                )
            }
        }
    }

    /** `state.CacheState`, whose fields go by their names in Go. */
    private fun cache(): String {
        val open = readers.joinToString { """{"Start":${it - 1},"End":${it + 9},"Reader":$it}""" }
        return """{"Hash":"a","PiecesCount":100,"Pieces":{"4":{"Id":4}},"Readers":[$open]}"""
    }

    private data class Request(val path: String, val token: String?, val body: JSONObject)

    /** The next request; null once the client is gone. */
    private fun readRequest(input: BufferedReader): Request? {
        val path = (input.readLine() ?: return null).split(' ')[1]
        var length = 0
        var token: String? = null
        while (true) {
            val line = input.readLine() ?: return null
            if (line.isEmpty()) break
            if (line.startsWith("X-TorrServer-Token:", ignoreCase = true)) {
                token = line.substringAfter(':').trim()
            }
            if (line.startsWith("Content-Length:", ignoreCase = true)) {
                length = line.substringAfter(':').trim().toInt()
            }
        }
        val body = CharArray(length)
        var read = 0
        while (read < length) {
            val count = input.read(body, read, length - read)
            if (count < 0) return null
            read += count
        }
        return Request(path, token, JSONObject(String(body)))
    }

    private fun answer(client: Socket, status: String, body: String) {
        client.getOutputStream().apply {
            write("HTTP/1.1 $status\r\nContent-Length: ${body.length}\r\n\r\n$body".toByteArray())
            flush()
        }
    }
}
