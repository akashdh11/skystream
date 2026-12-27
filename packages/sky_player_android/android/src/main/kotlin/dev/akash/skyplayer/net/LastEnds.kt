package dev.akash.skyplayer.net

import android.net.Uri
import java.util.concurrent.TimeUnit

/** No stream is spread over that many servers. */
private const val MOST_SERVERS = 16

/**
 * When a connection of ours to a server was over for the last time. One that allows a single connection may count that for
 * a second or two more, for it hears late that we have let go, and refuses the next one meanwhile. One for all that the
 * engine opens: the film before may have come from the same server.
 */
internal class LastEnds(private val nowNs: () -> Long = System::nanoTime) {
    private val ends = object : LinkedHashMap<String, Long>(MOST_SERVERS, 0.75f, true) {
        override fun removeEldestEntry(eldest: Map.Entry<String, Long>) = size > MOST_SERVERS
    }

    /** A connection to [address] that its server hadn't refused is over. */
    fun ended(address: Uri) = synchronized(ends) { ends[serverOf(address)] = nowNs() }

    /** How many milliseconds ago that was, or null. */
    fun agoMs(address: Uri): Long? =
        synchronized(ends) { ends[serverOf(address)] }?.let { TimeUnit.NANOSECONDS.toMillis(nowNs() - it) }

    /**
     * Where a redirect led nobody knows who asks, and it leads there again. Behind the app's own proxy each address may be on
     * another server.
     */
    private fun serverOf(address: Uri): String {
        val host = address.host.orEmpty().lowercase()
        return if (isLoopbackHost(host)) address.toString() else "$host:${address.port}"
    }
}
