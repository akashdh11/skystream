package dev.akash.skyplayer.net

import java.net.InetAddress
import java.net.UnknownHostException
import java.util.concurrent.Callable
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import okhttp3.Dns
import okhttp3.OkHttpClient
import okhttp3.Protocol
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** Against a real service on a real server. */
class SkyDnsTest {
    private val origin = Origin()
    private val service = DohService(origin)

    /** What the system was asked for. It knows every name but the service's, and leads it to [SYSTEM]. */
    private val systemAsked = CopyOnWriteArrayList<String>()
    private val system = Dns { name ->
        systemAsked += name
        if (name == DohService.NAME) {
            Thread.sleep(givesUpAfterMs)
            throw UnknownHostException(name)
        }
        listOf(InetAddress.getByName(SYSTEM))
    }

    private val silence = MockResponse.Builder().onResponseStart(SocketEffect.Stall).build()

    /** How long the system looks for the service's name until it says that there is none. */
    @Volatile
    private var givesUpAfterMs = 0L

    /** Waits for as long as the service may need. A test of the service's end makes one with less patience. */
    private val dns = dns(patienceMs = 20_000)

    private fun dns(addresses: List<String> = listOf("127.0.0.1"), patienceMs: Long = PATIENCE_MS) =
        SkyDns.over(checkNotNull(DohServer.of(service.address, addresses)), system, patienceMs)

    private fun Dns.ask(name: String): List<String?> = lookup(name).map { it.hostAddress }

    private fun millis(work: () -> Unit): Long {
        val start = System.nanoTime()
        work()
        return TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - start)
    }

    /** What a stream asks for after its first host: all of it in less time than waiting once takes. */
    private fun askForAHundredMore(dns: Dns, beside: () -> Unit = {}) {
        val end = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(PATIENCE_MS / 2)
        for (segment in 1..100) {
            beside()
            assertEquals(listOf(SYSTEM), dns.ask("cdn$segment.example"))
            assertTrue("held up again at host $segment", System.nanoTime() < end)
        }
    }

    @After
    fun end() = origin.close()

    @Test
    fun `a name the service knows comes from there, and the system never hears of it`() {
        service.knows("films.example", SERVICE)
        assertEquals(listOf(SERVICE), dns.ask("films.example"))
        assertEquals(emptyList<String>(), systemAsked)
        // Nor is the service asked for anything we have no use for.
        assertEquals(setOf(DohService.IPV4, DohService.IPV6), service.types)
    }

    @Test
    fun `the literals lead to the service, and without them the system does`() {
        // The system doesn't know its name, so only the literal can have led there.
        service.knows("films.example", SERVICE)
        assertEquals(listOf(SERVICE), dns.ask("films.example"))
        // Without a literal its name is a question for the system, and this one has no answer.
        assertEquals(listOf(SYSTEM), dns(addresses = emptyList()).ask("films.example"))
        assertEquals(listOf(DohService.NAME, "films.example"), systemAsked.distinct())
    }

    @Test
    fun `a name the service doesn't know comes from the system, and the service goes on being asked`() {
        service.knows("films.example", SERVICE)
        assertEquals(listOf(SYSTEM), dns.ask("unknown.example"))
        assertEquals(listOf(SERVICE), dns.ask("films.example"))
        assertEquals(listOf("unknown.example"), systemAsked)
    }

    @Test
    fun `a service that fails sends every name to the system`() {
        val failures = mapOf<String, (DohService.Question) -> MockResponse>(
            "an error" to { MockResponse(code = 503) },
            "a page in place of an answer" to { MockResponse(body = "<html>Sign in</html>") },
            "a closed connection" to {
                MockResponse.Builder().onResponseStart(SocketEffect.CloseSocket()).build()
            },
        )
        for ((failure, answer) in failures) {
            service.answer = answer
            service.answerIpv6 = answer
            assertEquals(failure, listOf(SYSTEM), dns().ask("films.example"))
        }
        origin.close()
        assertEquals(listOf(SYSTEM), dns().ask("films.example"))
    }

    @Test
    fun `a service that never answers costs its time once, not for every host after it`() {
        service.fallSilent()
        val dns = dns()
        val first = millis { assertEquals(listOf(SYSTEM), dns.ask("films.example")) }
        // Half its time without a word is enough to tell.
        assertTrue("$first ms", first in PATIENCE_MS / 2 until 2 * PATIENCE_MS)
        askForAHundredMore(dns)
        // Nor is it flooded: the first question, and one while it is down, each for IPv4 and for IPv6.
        Thread.sleep(200)
        assertTrue("${origin.asked.size} questions", origin.asked.size <= 4)
    }

    @Test
    fun `one that nobody can find costs its time once too`() {
        // The second time looking for it takes longer than anybody waits, and can't be cut short.
        for (time in listOf(PATIENCE_MS / 4, 3 * PATIENCE_MS)) {
            givesUpAfterMs = time
            val lost = dns(addresses = emptyList())
            val first = millis { assertEquals(listOf(SYSTEM), lost.ask("films.example")) }
            assertTrue("$first ms", first < 2 * PATIENCE_MS)
            askForAHundredMore(lost)
        }
    }

    @Test
    fun `what it said before is no sign of life`() {
        val dns = dns(patienceMs = 2 * PATIENCE_MS)
        service.knows("films.example", SERVICE)
        assertEquals(listOf(SERVICE), dns.ask("films.example"))
        service.fallSilent()
        assertEquals(listOf(SYSTEM), dns.ask("cdn.example"))
        askForAHundredMore(dns, beside = { dns.ask("films.example") })
    }

    @Test
    fun `who waits beside the first goes on with it`() {
        // Looking for the service itself can't be cut short, so only the first one's patience ends it.
        givesUpAfterMs = 3 * PATIENCE_MS
        val lost = dns(addresses = emptyList())
        val threads = Executors.newFixedThreadPool(2)
        val first = threads.submit(Callable { lost.ask("films.example") })
        Thread.sleep(PATIENCE_MS / 2)
        val second = millis { assertEquals(listOf(SYSTEM), lost.ask("cdn.example")) }
        assertEquals(listOf(SYSTEM), first.get())
        assertTrue("$second ms", second < PATIENCE_MS)
        threads.shutdown()
    }

    @Test
    fun `while it is down one question is out, also when those from before end late`() {
        val gates = ConcurrentHashMap<String, CountDownLatch>()
        fun gate(name: String) = gates.computeIfAbsent(name) { CountDownLatch(1) }
        service.answer = {
            gate(it.name).await(20, TimeUnit.SECONDS)
            MockResponse(code = 503)
        }
        service.answerIpv6 = service.answer
        // Nothing here ends because its time is up.
        val dns = dns(patienceMs = 20_000)
        val threads = Executors.newFixedThreadPool(2)
        val before = listOf("a.example", "b.example").map { threads.submit(Callable { dns.ask(it) }) }
        waitUntil("both are asked") { service.asked.size == 2 }
        gate("a.example").countDown()
        for (answer in before) assertEquals(listOf(SYSTEM), answer.get())

        dns.ask("trial.example")
        waitUntil("the trial is out") { "trial.example" in service.asked }
        gate("b.example").countDown()
        val end = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(300)
        while (System.nanoTime() < end) assertEquals(listOf(SYSTEM), dns.ask("more.example"))
        assertEquals(setOf("a.example", "b.example", "trial.example"), service.asked.toSet())
        gate("trial.example").countDown()
        threads.shutdown()
    }

    @Test
    fun `answers that come too late help nobody, and bring no trust back`() {
        val dns = dns()
        service.knows("films.example", SERVICE)
        // They come in drops. None of these is late, only the last one is.
        val drop = PATIENCE_MS * 2 / 5
        service.answer = {
            service.whatItKnows(it).newBuilder()
                .headersDelay(drop, TimeUnit.MILLISECONDS)
                .bodyDelay(drop, TimeUnit.MILLISECONDS)
                .throttleBody(20, drop, TimeUnit.MILLISECONDS)
                .build()
        }
        assertEquals(listOf(SYSTEM), dns.ask("films.example"))
        waitUntil("the second question has ended too") {
            val next = millis { assertEquals(listOf(SYSTEM), dns.ask("films.example")) }
            assertTrue("$next ms", next < PATIENCE_MS / 2)
            service.asked.size > 2
        }
    }

    @Test
    fun `a service that answers again is asked again`() {
        service.knows("films.example", SERVICE)
        service.answer = { MockResponse(code = 503) }
        service.answerIpv6 = { MockResponse(code = 503) }
        assertEquals(listOf(SYSTEM), dns.ask("films.example"))

        service.answer = service::whatItKnows
        service.answerIpv6 = { service.found(it, emptyList()) }
        waitUntil("it is asked again") { dns.ask("films.example") == listOf(SERVICE) }
    }

    @Test
    fun `an address that has come isn't held up by one that doesn't, and the service stays trusted`() {
        service.knows("films.example", SERVICE)
        service.answerIpv6 = { silence }
        val dns = dns()
        // Until some of the questions that nobody answers have ended.
        val end = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(PATIENCE_MS)
        while (System.nanoTime() < end) {
            val taken = millis { assertEquals(listOf(SERVICE), dns.ask("films.example")) }
            assertTrue("$taken ms", taken < PATIENCE_MS / 2)
        }
    }

    @Test
    fun `questions that nobody answers take no place from others`() {
        val names = (1..10).map { "cdn$it.example" }
        for (name in names) service.knows(name, SERVICE)
        service.answerIpv6 = { silence }
        // Who had to wait for one of them to end would wait for long.
        val dns = dns(patienceMs = 10_000)
        fun ask(name: String) {
            val taken = millis { assertEquals(listOf(SERVICE), dns.ask(name)) }
            assertTrue("$taken ms for $name", taken < 2_000)
        }
        for (name in names) ask(name)
        val threads = Executors.newFixedThreadPool(names.size)
        for (answer in names.map { threads.submit { ask(it) } }) answer.get()
        threads.shutdown()
    }

    @Test
    fun `an IPv6 address waits for the IPv4 one`() {
        // By itself it is of no use in a network without IPv6.
        service.knows("films.example", SERVICE)
        service.answer = {
            Thread.sleep(600)
            service.whatItKnows(it)
        }
        service.answerIpv6 = { service.found(it, listOf("2001:db8::1")) }
        val found = dns(patienceMs = 10_000).ask("films.example")
        assertEquals(setOf(SERVICE, "2001:db8:0:0:0:0:0:1"), found.toSet())
    }

    @Test
    fun `after a break it is asked over another connection at once`() {
        service.knows("films.example", SERVICE)
        fun asksOver() = origin.asked.size.let { before ->
            assertEquals(listOf(SERVICE), dns.ask("films.example"))
            origin.asked.drop(before).map { it.connectionIndex }.toSet()
        }
        val before = asksOver()
        assertTrue("there is one to take", (asksOver() - before).size < 2)
        val all = origin.asked.map { it.connectionIndex }.toSet()
        dns.startAfresh()
        assertEquals(emptySet<Int>(), asksOver() intersect all)
        assertEquals(emptyList<String>(), systemAsked)
    }

    @Test
    fun `a connection that died without a word is given up for a new one`() {
        val protocols = listOf(Protocol.H2_PRIOR_KNOWLEDGE)
        val web = Origin(protocols = protocols)
        val service = DohService(web).apply { knows("films.example", SERVICE) }
        val router = Router(web.port)
        val address = service.address.replace(":${web.port}/", ":${router.port}/")
        val server = checkNotNull(DohServer.of(address, listOf("127.0.0.1")))
        val dns = SkyDns.over(server, system, 4_000, OkHttpClient.Builder().protocols(protocols).build())
        assertEquals(listOf(SERVICE), dns.ask("films.example"))

        router.restart()
        assertEquals(listOf(SYSTEM), dns.ask("films.example"))
        waitUntil("it is asked over another") { dns.ask("films.example") == listOf(SERVICE) }
        router.close()
        web.close()
    }

    @Test
    fun `this device's own names stay here`() {
        assertEquals(listOf(SYSTEM), dns.ask("localhost"))
        assertEquals(emptyList<String>(), service.asked)
    }

    @Test
    fun `a name nobody knows is unknown`() {
        val nobody = SkyDns.over(
            checkNotNull(DohServer.of(service.address, listOf("127.0.0.1"))),
            Dns { throw UnknownHostException(it) },
        )
        assertThrows(UnknownHostException::class.java) { nobody.lookup("unknown.example") }
    }

    @Test
    fun `only an address of the web is a service`() {
        for (address in listOf(null, "", "dns.example", "tls://dns.example", "1.1.1.1", "https://")) {
            assertNull(address, DohServer.of(address, listOf("1.1.1.1")))
        }
        assertNotNull(DohServer.of("https://dns.example/dns-query", emptyList()))
    }

    @Test
    fun `only a literal is a place to find it, a name would be a question`() {
        val server = checkNotNull(
            DohServer.of(
                "https://dns.example/dns-query",
                listOf("1.1.1.1", "dns.example", "2606:4700:4700::1111", "", "999.1.1.1", "1.1.1", "fe80:nonsense"),
            ),
        )
        assertEquals(
            listOf("1.1.1.1", "2606:4700:4700:0:0:0:0:1111"),
            server.addresses.map { it.hostAddress },
        )
        // What keeps a resolver from being made anew for every open.
        assertEquals(server, DohServer.of("https://dns.example/dns-query", listOf("1.1.1.1", "2606:4700:4700::1111")))
    }

    private companion object {
        const val PATIENCE_MS = 3_000L
        const val SERVICE = "127.0.0.9"
        const val SYSTEM = "127.0.0.1"
    }
}
