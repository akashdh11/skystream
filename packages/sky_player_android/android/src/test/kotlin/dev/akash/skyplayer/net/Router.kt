package dev.akash.skyplayer.net

import java.io.Closeable
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.concurrent.thread

/**
 * Stands between a client and the server at port [behind]. After a [restart] it knows the connections
 * no more that went through it: what comes over them is lost, and neither end is told. New ones work.
 */
internal class Router(private val behind: Int) : Closeable {
    private val door = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
    private val sockets = CopyOnWriteArrayList<Socket>()

    @Volatile
    private var restarts = 0

    val port: Int get() = door.localPort

    init {
        thread(isDaemon = true) {
            try {
                while (true) {
                    val client = door.accept()
                    val server = Socket("127.0.0.1", behind)
                    sockets += listOf(client, server)
                    carry(client, server, restarts)
                    carry(server, client, restarts)
                }
            } catch (_: IOException) {
                // Closed.
            }
        }
    }

    fun restart() {
        restarts++
    }

    private fun carry(from: Socket, to: Socket, before: Int) = thread(isDaemon = true) {
        val bytes = ByteArray(8192)
        try {
            while (true) {
                val count = from.getInputStream().read(bytes)
                if (count < 0) break
                if (restarts == before) to.getOutputStream().write(bytes, 0, count)
            }
        } catch (_: IOException) {
            // Closed.
        }
    }

    override fun close() {
        door.close()
        for (socket in sockets) socket.close()
    }
}
