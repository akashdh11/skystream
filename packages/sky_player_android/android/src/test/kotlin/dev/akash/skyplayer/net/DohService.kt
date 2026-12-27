package dev.akash.skyplayer.net

import java.net.InetAddress
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CopyOnWriteArraySet
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okio.Buffer
import okio.ByteString.Companion.decodeBase64

/** A DNS-over-HTTPS service on [origin]. It says what it [knows], or what a test puts in place of that. */
internal class DohService(private val origin: Origin) {
    private val knows = ConcurrentHashMap<String, String>()

    /** The names it was asked for, once for each time. */
    val asked = CopyOnWriteArrayList<String>()

    /** What it was asked about them, by the numbers of the DNS. */
    val types = CopyOnWriteArraySet<Int>()

    /** What it answers to a question for a name's IPv4 address. */
    @Volatile
    var answer: (Question) -> MockResponse = ::whatItKnows

    /** What it answers to a question for a name's IPv6 address. */
    @Volatile
    var answerIpv6: (Question) -> MockResponse = { found(it, emptyList()) }

    init {
        origin.on(PATH) { request ->
            val question = Question(request)
            types += question.type
            if (question.type == IPV4) {
                asked += question.name
                answer(question)
            } else {
                answerIpv6(question)
            }
        }
    }

    /** Its address, under a name the system's DNS needn't know. */
    val address = origin.at(PATH, host = NAME)

    fun knows(name: String, address: String) {
        knows[name] = address
    }

    /** From now on it takes every question and answers none. */
    fun fallSilent() {
        val silence = MockResponse.Builder().onResponseStart(SocketEffect.Stall).build()
        answer = { silence }
        answerIpv6 = { silence }
    }

    fun whatItKnows(question: Question): MockResponse {
        val address = knows[question.name] ?: return reply(question, code = NO_SUCH_NAME, emptyList())
        return found(question, listOf(address))
    }

    fun found(question: Question, addresses: List<String>) = reply(question, code = 0, addresses)

    /** RFC 1035: the header, the question again, and a record for each address. */
    private fun reply(question: Question, code: Int, addresses: List<String>): MockResponse {
        val message = Buffer()
            .writeShort(0)
            .writeShort(0x8180 or code)
            .writeShort(1).writeShort(addresses.size).writeShort(0).writeShort(0)
            .write(question.bytes)
        for (address in addresses) {
            val bytes = InetAddress.getByName(address).address
            message.writeShort(0xc00c).writeShort(question.type).writeShort(1).writeInt(60)
                .writeShort(bytes.size).write(bytes)
        }
        return MockResponse.Builder().addHeader("Content-Type", "application/dns-message").body(message).build()
    }

    /** The question of a request: a name in pieces, each behind its length, then the type and the class. */
    class Question(request: RecordedRequest) {
        val name: String
        val type: Int
        val bytes: ByteArray

        init {
            val message = checkNotNull(request.url.queryParameter("dns")?.decodeBase64())
            var at = HEADER
            val labels = mutableListOf<String>()
            while (message[at] > 0) {
                labels += message.substring(at + 1, at + 1 + message[at]).utf8()
                at += 1 + message[at]
            }
            name = labels.joinToString(".")
            type = message[at + 2].toInt()
            bytes = message.substring(HEADER, at + 5).toByteArray()
        }
    }

    companion object {
        const val NAME = "doh.example"
        private const val PATH = "/dns-query"
        private const val HEADER = 12
        const val IPV4 = 1
        const val IPV6 = 28
        private const val NO_SUCH_NAME = 3
    }
}
