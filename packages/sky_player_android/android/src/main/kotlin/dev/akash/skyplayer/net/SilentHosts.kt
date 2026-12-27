package dev.akash.skyplayer.net

import java.io.IOException
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.SocketTimeoutException
import java.util.concurrent.ConcurrentHashMap
import okhttp3.Call
import okhttp3.Connection
import okhttp3.Dns
import okhttp3.EventListener
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Response

/** What a server says to somebody whom a link wasn't made for. */
private val REFUSALS = setOf(401, 403)

/**
 * What follows when a server has taken a request and then nothing more has come until our patience was over
 * ([TIMEOUT_MS]). For one open.
 *
 * Over HTTP/1 OkHttp closes such a connection. Over HTTP/2 it may be this one answer alone that doesn't come, so OkHttp
 * only pings, and for another second it takes the connection for a good one (`Http2Connection.kt:530`, `:556`). Our
 * next try comes at once, would go over it, and be silent for as long again.
 *
 * And in some networks a connection over IPv6 is made, and then nothing that is any larger comes through. OkHttp always
 * begins with IPv6 (`InetAddressOrder.kt`), and stays with whatever connects first. So a host that has fallen silent
 * there is asked over IPv4 from then on, if it has that. Where IPv4 doesn't connect or falls silent too, both get
 * another chance. And where it refuses: many a link is signed for the address that the viewer had when it was made, and
 * that was the other one.
 */
internal class SilentHosts {
    /** Those that aren't asked over IPv6. */
    private val hosts: MutableSet<String> = ConcurrentHashMap.newKeySet()

    /** What [dns] knows, without the addresses that aren't asked. */
    fun over(dns: Dns): Dns = OthersOnly(this, dns)

    /** On another network they may all be fine. */
    fun forget() = hosts.clear()

    /** Whether [host] isn't asked over IPv6. */
    operator fun contains(host: String) = host in hosts

    /**
     * The same client, which tells on whatever thread it is at work when the next request needs another connection than
     * those that the client has. What runs over them may be fine.
     */
    fun over(client: OkHttpClient, needsOther: () -> Unit): OkHttpClient = client.alsoTelling { Ear(needsOther) }

    /** Hears of one call, of one thing after the other, but not always on the same thread. */
    private inner class Ear(private val needsOther: () -> Unit) : EventListener() {
        /** The host of the present hop. */
        @Volatile
        private var host = ""

        @Volatile
        private var connection: Connection? = null

        @Volatile
        private var hasNoIpv4 = false

        override fun dnsStart(call: Call, domainName: String) {
            host = domainName
            connection = null
            hasNoIpv4 = false
        }

        override fun connectionAcquired(call: Call, connection: Connection) {
            this.connection = connection
        }

        override fun connectFailed(
            call: Call,
            inetSocketAddress: InetSocketAddress,
            proxy: Proxy,
            protocol: Protocol?,
            ioe: IOException,
        ) {
            if (inetSocketAddress.address is Inet4Address) hasNoIpv4 = true
        }

        override fun responseFailed(call: Call, ioe: IOException) {
            val connection = connection ?: return
            if (ioe !is SocketTimeoutException) return
            val route = connection.route()
            val host = route.address.url.host
            val isIpv6 = route.socketAddress.address is Inet6Address
            // To a proxy it is the proxy's address.
            val isNews = if (route.proxy.type() != Proxy.Type.DIRECT) false
            else if (isIpv6) hosts.add(host) else hosts.remove(host)
            val isShared = connection.protocol().let { it == Protocol.HTTP_2 || it == Protocol.H2_PRIOR_KNOWLEDGE }
            // An older connection to that host may wait there, and is taken before anybody asks for addresses.
            if (isShared || isNews) needsOther()
        }

        override fun responseHeadersEnd(call: Call, response: Response) {
            if (response.code !in REFUSALS) return
            val route = connection?.route() ?: return
            val isIpv4 = route.proxy.type() == Proxy.Type.DIRECT && route.socketAddress.address is Inet4Address
            if (isIpv4 && hosts.remove(route.address.url.host)) needsOther()
        }

        /**
         * Of several addresses one connects, and the others are said to have failed. So this counts only in the end.
         */
        override fun callFailed(call: Call, ioe: IOException) {
            if (connection == null && hasNoIpv4 && !call.isCanceled()) hosts.remove(host)
        }
    }
}

/** One like another for the same open: OkHttp only shares connections between requests with the same DNS. */
private data class OthersOnly(private val hosts: SilentHosts, private val dns: Dns) : Dns {
    override fun lookup(hostname: String): List<InetAddress> {
        val all = dns.lookup(hostname)
        return if (hostname in hosts) all.filter { it !is Inet6Address }.ifEmpty { all } else all
    }

    /** What [dns] answers by itself may be more than addresses. */
    override fun newCall(request: Dns.Request): Dns.Call =
        if (request.hostname in hosts) super.newCall(request) else dns.newCall(request)
}

/** The same client, and one more hears of its calls. A client has one place for that, and whoever is there stays. */
internal fun OkHttpClient.alsoTelling(listener: () -> EventListener): OkHttpClient {
    val before = eventListenerFactory
    return newBuilder().eventListenerFactory { call -> before.create(call) + listener() }.build()
}
