package dev.akash.skyplayer.net

import java.util.TreeMap
import okhttp3.Response
import org.chromium.net.UrlResponseInfo

/** Stands with the headers of an answer that came over HTTP/2 or 3. No server sends it: we add it. */
private const val IN_FRAMES = "Sky-In-Frames"

/**
 * Whether an answer with these [headers] says where it ends, also where it names no length. Over HTTP/1 only one that is
 * sent in chunks does: any other ends when the connection is closed, and nobody can say why it was.
 */
internal fun saysItsEnd(headers: Map<String, List<String>>) = headers.any { (name, values) ->
    name.equals(IN_FRAMES, ignoreCase = true) ||
        name.equals("Transfer-Encoding", ignoreCase = true) && values.any { it.contains("chunked", ignoreCase = true) }
}

/** Whether an answer over this protocol comes in frames, of which the last one says so. Both stacks use the same names. */
private fun isInFrames(protocol: String) = listOf("h2", "h3", "quic").any(protocol::startsWith)

/** The same, and its headers say how it came. */
internal fun Response.sayingHowItCame(): Response =
    if (isInFrames(protocol.toString())) newBuilder().header(IN_FRAMES, "1").build() else this

internal fun UrlResponseInfo.sayingHowItCame(): UrlResponseInfo =
    if (isInFrames(negotiatedProtocol.orEmpty())) InFrames(this) else this

private class InFrames(private val info: UrlResponseInfo) : UrlResponseInfo() {
    override fun getAllHeaders(): Map<String, List<String>> =
        TreeMap<String, List<String>>(String.CASE_INSENSITIVE_ORDER).apply {
            putAll(info.allHeaders)
            put(IN_FRAMES, listOf("1"))
        }

    override fun getAllHeadersAsList(): List<Map.Entry<String, String>> = info.allHeadersAsList
    override fun getUrl(): String = info.url
    override fun getUrlChain(): List<String> = info.urlChain
    override fun getHttpStatusCode() = info.httpStatusCode
    override fun getHttpStatusText(): String = info.httpStatusText
    override fun wasCached() = info.wasCached()
    override fun getNegotiatedProtocol(): String = info.negotiatedProtocol
    override fun getProxyServer(): String = info.proxyServer
    override fun getReceivedByteCount() = info.receivedByteCount
}
