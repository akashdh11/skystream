package dev.akash.skyplayer.net

import java.io.IOException
import java.net.Inet4Address
import java.net.InetAddress
import java.net.UnknownHostException
import java.util.concurrent.TimeUnit
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock
import okhttp3.Dispatcher
import okhttp3.Dns
import okhttp3.DnsCache
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.dnsoverhttps.DnsOverHttps

/** A DNS-over-HTTPS service: its address, and where that is, if it is known without asking any DNS. */
internal data class DohServer(val url: HttpUrl, val addresses: List<InetAddress>) {
    companion object {
        private val IPV4 = Regex("""(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}""")

        /**
         * Null without a [url], and for one that isn't HTTP. Whatever isn't a literal among the
         * [addresses] is left out, since it would be a question for a DNS itself.
         */
        fun of(url: String?, addresses: List<String>): DohServer? =
            url?.toHttpUrlOrNull()?.let { DohServer(it, addresses.mapNotNull(::literal)) }

        private fun literal(address: String): InetAddress? = try {
            if (IPV4.matches(address) || ':' in address) InetAddress.getByName(address) else null
        } catch (_: UnknownHostException) {
            null
        }
    }
}

/**
 * Names from a DNS-over-HTTPS [service], and from the [system] where that has no answer.
 *
 * A service that is dead costs [patienceMs] at most, and once. From then on nobody waits for it: every
 * name comes from the system, while the service is asked beside it, one question at a time, until it
 * answers again. The [service] has to end every question by itself.
 */
internal class SkyDns(
    private val service: Dns,
    private val system: Dns,
    private val patienceMs: Long = PATIENCE_MS,
    private val hangUp: () -> Unit = {},
) : Dns {
    /** Guards everything below, the questions' own state too. */
    private val lock = ReentrantLock()
    private val news = lock.newCondition()

    /** Whether the service answered when it was last asked, so that it is worth waiting for. */
    private var isAlive = true

    /** The one question that is out while nobody waits for the service. */
    private var trial: Question? = null

    /**
     * The next question goes over a new connection. New ones to the film's host need its name, and a silent connection
     * to the service would hold them up, and then have the name come from the system. Not for the main thread.
     */
    fun startAfresh() = hangUp()

    override fun lookup(hostname: String): List<InetAddress> {
        // A name without a dot, `localhost` among them, is one of this device or of the home's network.
        val isPublic = '.' in hostname && !isLoopbackHost(hostname)
        return (if (isPublic) ask(hostname) else null) ?: system.lookup(hostname)
    }

    /** What the service knows. Null when that is nothing, and when it isn't waited for. */
    private fun ask(hostname: String): List<InetAddress>? {
        val question = Question()
        val waits = lock.withLock {
            if (!isAlive && trial != null) return null
            if (!isAlive) trial = question
            isAlive
        }
        service.newCall(Dns.Request(hostname)).enqueue(question)
        return if (waits) question.answer() else null
    }

    private inner class Question : Dns.Callback {
        private val found = mutableListOf<InetAddress>()
        private var isOver = false
        private var deadline = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(patienceMs)

        fun answer(): List<InetAddress>? = lock.withLock {
            while (!isOver && isAlive) {
                val left = deadline - System.nanoTime()
                if (left > 0) {
                    news.awaitNanos(left)
                } else {
                    // Without any address by now it is dead, and who else waits for it needn't.
                    if (found.isEmpty()) isAlive = false
                    news.signalAll()
                    break
                }
            }
            found.toList().ifEmpty { null }
        }

        override fun onRecords(call: Dns.Call, last: Boolean, records: List<Dns.Record>) = lock.withLock {
            val addresses = records.filterIsInstance<Dns.Record.IpAddress>().map { it.address }
            // IPv4 and IPv6 are two questions. Some hosts' servers never answer the second. The other
            // way round it waits: an IPv6 address alone is of no use in a network without it.
            if (addresses.any { it is Inet4Address }) {
                deadline = minOf(deadline, System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(SECOND_FAMILY_MS))
            }
            found += addresses
            if (last) end(isAlive = true)
            news.signalAll()
        }

        override fun onFailure(call: Dns.Call, e: IOException) = lock.withLock {
            // "No such name" is an answer too.
            end(isAlive = found.isNotEmpty() || (e is UnknownHostException && e !is NoWayThere))
            news.signalAll()
        }

        private fun end(isAlive: Boolean) {
            isOver = true
            // One from before may end while the trial is still out.
            if (trial === this) trial = null
            this@SkyDns.isAlive = isAlive
        }
    }

    /** The service's own name is unknown, which is no answer of the service's. */
    private class NoWayThere : UnknownHostException()

    companion object {
        /** The longest that a dead service holds up a stream, which it does once. */
        const val PATIENCE_MS = 5_000L
        private const val SECOND_FAMILY_MS = 200L

        /**
         * The names that [server] knows. [base] is never the app's client: TLS is checked here whatever
         * the app does, and no interceptor sees this. Tests give one that needs no certificate.
         */
        fun over(
            server: DohServer,
            system: Dns,
            patienceMs: Long = PATIENCE_MS,
            base: OkHttpClient = OkHttpClient(),
        ): SkyDns {
            val client = base.newBuilder()
                // All questions go to one host. One that hangs must not take the place of another.
                .dispatcher(Dispatcher().apply { maxRequestsPerHost = maxRequests })
                .callTimeout(patienceMs, TimeUnit.MILLISECONDS)
                // Sooner than that. A question that is only called off leaves its connection for the
                // next one, dead or not. After this limit OkHttp looks whether it still lives, and
                // gives a dead one up (`Http2Stream.kt:725-728`).
                .readTimeout(patienceMs / 2, TimeUnit.MILLISECONDS)
                .build()
            val service = DnsOverHttps.Builder()
                .client(client)
                .url(server.url)
                .bootstrapDnsHosts(server.addresses.ifEmpty { null })
                .systemDns {
                    try {
                        system.lookup(it)
                    } catch (_: UnknownHostException) {
                        throw NoWayThere()
                    }
                }
                // An answer from its memory would pass for a sign of life.
                .cache(DnsCache(maxEntryCount = 0))
                .includeServiceMetadata(false)
                // Or it reads a list of all public domains first, to find the names that aren't.
                .resolvePrivateAddresses(true)
                .build()
            return SkyDns(service, system, patienceMs, hangUp = client.connectionPool::evictAll)
        }
    }
}
