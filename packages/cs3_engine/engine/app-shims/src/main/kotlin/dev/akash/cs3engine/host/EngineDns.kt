package dev.akash.cs3engine.host

import android.os.Looper
import android.os.SystemClock
import com.fasterxml.jackson.databind.ObjectMapper
import okhttp3.Call
import okhttp3.Connection
import okhttp3.ConnectionPool
import okhttp3.Dns
import okhttp3.EventListener
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Response
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NoRouteToHostException
import java.net.Proxy
import java.net.UnknownHostException
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong

/**
 * DNS over HTTPS for the engine's own clients ([client]): while the app has it on ([set]), the app is asked where a host
 * is, and its resolver, which finds the hosts of the app's own requests, says (plan NP-05, Task 15A). The question goes
 * out as a `dnsRequest` event, and the answer comes back through the `dnsReply` method ([reply]). An `OkHttpClient` an
 * extension makes from scratch keeps the system's DNS, as in CloudStream.
 *
 * - The system's DNS finds the names the outside world can't know, and whatever is looked up on Android's main thread,
 *   over which the answer would have to come. An extension that holds that thread up until another one's request is
 *   through (`runBlocking` in a click) holds the answer up too: that lookup takes the system's DNS after its 5 s.
 * - What the app said of a host counts for a minute. Lookups of one host share a question, and each waits until 5 s after
 *   it went out, then takes the system's DNS. An answer that comes later serves the lookups after it; a question nobody
 *   answered is asked again after a minute.
 * - A host its service blocks (`0.0.0.0`) isn't found at all; one it has no address for, the system's DNS finds.
 * - The app's address never makes a site unreachable: where it takes no TCP connection, the host stays with the system's
 *   DNS for ten minutes, as long as that finds it, and the request is made once more ([Repeat]). A call that
 *   [Connects] can't see, a web socket's or one of a client with a listener of the extension's own, isn't made again.
 *   The next one finds the host, unless the address was silent: nothing tells that from a slow site.
 *
 * No log line and no exception made here holds a host or an address.
 */
object EngineDns : Dns {
    /** How long a lookup waits for the app, from its question on. */
    private const val ANSWER_MS = 5_000L

    /** How long what the app said counts, and after how long a question it left open is asked again. */
    private const val KEEP_MS = 60_000L

    /** How long a host stays with the system's DNS once the app's address for it took no connection. */
    private const val SYSTEM_MS = 600_000L

    /** How long an address of the app's has been silent when a call that ends says so. */
    private const val SILENT_MS = 3_000L

    /** The most hosts kept; the oldest go first. */
    private const val HOSTS = 512

    /** Names only a home network knows, or this device. */
    private val NEAR = listOf(".localhost", ".local", ".lan", ".home.arpa", ".internal")

    /** The time in milliseconds, and the wait for an answer: a test moves its own. */
    internal open class Clock {
        open fun now(): Long = SystemClock.elapsedRealtime()

        open fun await(answered: CountDownLatch, ms: Long) {
            answered.await(ms, TimeUnit.MILLISECONDS)
        }
    }

    @Volatile
    internal var clock = Clock()

    @Volatile
    internal var system: Dns = Dns.SYSTEM

    /** The question about a host, and what the app said to it. Guarded by [hosts], but for [answered]. */
    private class Question(val rid: Long, val askedAt: Long) {
        /** Opens with the answer, or when [set] makes the question void. */
        val answered = CountDownLatch(1)
        var answer: Answer? = null
        var answeredAt = askedAt
        var void = false

        /** Until when the system's DNS finds the host, whatever the app said. */
        var systemUntil = askedAt

        fun counts(now: Long): Boolean = now < systemUntil || now - answeredAt < KEEP_MS
    }

    /** What the app said of a host: its [address], none when it knows none, or that its service blocks it. */
    private class Answer(val address: InetAddress?, val blocked: Boolean)

    /** What a lookup gives when the app said it, and when: [Connects] knows by it whose address a call goes to. */
    private class Given(val host: String, val address: InetAddress, val at: Long) : List<InetAddress> by listOf(address)

    /** What the app gave a call on this thread last, for [Repeat]. */
    private val givenHere = ThreadLocal<Given?>()

    @Volatile
    private var on = false
    private val hosts = object : LinkedHashMap<String, Question>() {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Question>): Boolean = size > HOSTS
    }
    private val ids = AtomicLong()
    private val mapper = ObjectMapper()

    /** The connections of the clients made here. A client made from one of them (`newBuilder()`) shares its pool. */
    private val pools = CopyOnWriteArraySet<ConnectionPool>()

    /**
     * The client [builder] makes, finding its hosts here. So do the clients extensions make from it. [Repeat] goes behind
     * the interceptors [builder] has.
     */
    fun client(builder: OkHttpClient.Builder): OkHttpClient =
        builder.dns(this).eventListener(Connects).addInterceptor(Repeat).build().also { pools += it.connectionPool }

    /**
     * Turns it [on], or off. What the app said is forgotten, the questions under way are void, and the clients' idle
     * connections close, also when it stays on: the person may have chosen another service.
     */
    fun set(on: Boolean) {
        synchronized(hosts) {
            this.on = on
            for (question in hosts.values) {
                question.void = true
                question.answered.countDown()
            }
            hosts.clear()
        }
        pools.forEach { it.evictAll() }
    }

    /** The app's answer to question [rid]: an IPv4 [address] as text. Anything else says that it has none. */
    fun reply(rid: Long, address: String?) {
        val bytes = address?.let(::ipv4)
        synchronized(hosts) {
            val (host, question) = hosts.entries.firstOrNull { it.value.rid == rid } ?: return
            if (question.answer != null) return
            question.answer = when {
                bytes == null -> Answer(null, blocked = false)
                bytes.all { it.toInt() == 0 } -> Answer(null, blocked = true)
                else -> Answer(InetAddress.getByAddress(host, bytes), blocked = false)
            }
            question.answeredAt = clock.now()
            question.answered.countDown()
        }
    }

    override fun lookup(hostname: String): List<InetAddress> {
        if (!on) return system.lookup(hostname)
        val host = hostname.lowercase().removeSuffix(".")
        if ('.' !in host || NEAR.any { host.endsWith(it) } || Looper.getMainLooper().isCurrentThread) return system.lookup(hostname)
        val answer = ask(host)
        if (answer?.blocked == true) throw UnknownHostException("the DNS over HTTPS service blocks this host")
        if (answer?.address != null) return Given(host, answer.address, clock.now()).also(givenHere::set)
        try {
            return system.lookup(hostname)
        } catch (e: UnknownHostException) {
            // Not left to the system's DNS any longer, if it was: a device that was offline finds the host by the app again.
            synchronized(hosts) { hosts[host]?.systemUntil = clock.now() }
            throw e
        }
    }

    /** What the app says of [host], asked unless what it said still counts. Null when it says nothing in time. */
    private fun ask(host: String): Answer? {
        while (true) {
            var new = false
            val question = synchronized(hosts) {
                if (!on) return null
                val now = clock.now()
                hosts[host]?.takeIf { it.counts(now) } ?: Question(ids.incrementAndGet(), now).also {
                    // Taken out first, so that it is the newest.
                    hosts.remove(host)
                    hosts[host] = it
                    new = true
                }
            }
            if (new) HostHooks.event(mapper.writeValueAsString(mapOf("event" to "dnsRequest", "rid" to question.rid, "host" to host)))
            try {
                clock.await(question.answered, question.askedAt + ANSWER_MS - clock.now())
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
                throw InterruptedIOException("interrupted")
            }
            synchronized(hosts) {
                // A void question is asked anew, unless DNS over HTTPS is off now.
                if (!question.void) return question.answer.takeIf { clock.now() >= question.systemUntil }
            }
        }
    }

    /** The bytes of [text] when it is an IPv4 address. [InetAddress.getByName] would look up what isn't. */
    private fun ipv4(text: String): ByteArray? {
        val numbers = text.split('.').map { part ->
            if (part.length !in 1..3 || part.any { it !in '0'..'9' }) return null
            part.toInt()
        }
        if (numbers.size != 4 || numbers.any { it > 255 }) return null
        return ByteArray(4) { numbers[it].toByte() }
    }

    /**
     * What the app gave took no TCP connection ([error]): its host stays with the system's DNS for a while, unless the
     * app has said something else of it since.
     */
    private fun giveUp(given: Given, error: IOException) {
        synchronized(hosts) {
            val question = hosts[given.host] ?: return
            if (question.answer?.address != given.address) return
            val now = clock.now()
            val known = now < question.systemUntil
            question.systemUntil = now + SYSTEM_MS
            if (known) return
        }
        HostHooks.log("DNS over HTTPS: an address took no connection (${error.javaClass.simpleName}), so its host is left to the system's DNS")
    }

    /** How far a call has got, as [Connects] sees it. */
    private class Progress {
        /** Whether [Connects] sees the call at all. */
        @Volatile
        var seen = false

        /** What the app gave for the host the call goes to, until TCP is connected there. */
        @Volatile
        var given: Given? = null

        /** Whether that took no connection, and the call hasn't been repeated for it. */
        @Volatile
        var failed = false

        /** Whether the call has had a connection, to this host or one before a redirect, and may have sent something. */
        @Volatile
        var connected = false
    }

    private fun Call.progress(): Progress = tag(Progress::class.java) { Progress() }

    /** Sees where a call's connection fails. TCP's failure alone counts against an address of the app's. */
    private object Connects : EventListener() {
        override fun callStart(call: Call) {
            call.progress().seen = true
        }

        override fun dnsEnd(call: Call, domainName: String, inetAddressList: List<InetAddress>) {
            call.progress().given = inetAddressList as? Given
        }

        // TCP is connected. What fails from here on isn't the address: a network may cut a site's TLS by its name.
        override fun secureConnectStart(call: Call) {
            call.progress().given = null
        }

        override fun connectionAcquired(call: Call, connection: Connection) {
            val progress = call.progress()
            progress.given = null
            progress.connected = true
        }

        override fun connectFailed(
            call: Call,
            inetSocketAddress: InetSocketAddress,
            proxy: Proxy,
            protocol: Protocol?,
            ioe: IOException,
        ) {
            // A call that ends takes its connection along: that is [callFailed]'s.
            if (call.isCanceled()) return
            val progress = call.progress()
            giveUp(progress.given ?: return, ioe)
            progress.given = null
            progress.failed = true
        }

        // Its time ran out, or its extension gave up, before the connection's own time did. NiceHttp's `timeout` gives both
        // the same, so with one the call always ends first.
        override fun callFailed(call: Call, ioe: IOException) {
            val given = call.progress().given ?: return
            if (clock.now() - given.at >= SILENT_MS) giveUp(given, ioe)
        }
    }

    /**
     * Makes a request once more, by the system's DNS now, when the app's address took no connection and its call has sent
     * nothing yet. After a redirect it has: the first site would get a POST twice. An extension's own interceptors come
     * after this one and run again, with whatever they send by calls of their own.
     */
    private object Repeat : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response {
            val progress = chain.call().progress()
            givenHere.remove()
            try {
                return chain.proceed(chain.request())
            } catch (e: IOException) {
                // Whether a call that [Connects] doesn't see has sent something before isn't known. Of one it does see it knows
                // whose address failed, which may be another host's, after a redirect.
                if (!progress.seen && (e is ConnectException || e is NoRouteToHostException)) givenHere.get()?.let { giveUp(it, e) }
                if (!progress.failed || progress.connected) throw e
            } finally {
                givenHere.remove()
            }
            progress.failed = false
            return chain.proceed(chain.request())
        }
    }
}
