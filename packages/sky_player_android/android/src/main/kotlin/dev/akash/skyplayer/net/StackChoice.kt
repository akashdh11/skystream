package dev.akash.skyplayer.net

import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

/** What carries the requests of an open. [label] is what `stats` says. */
internal enum class NetworkStack(val label: String) { CRONET("cronet"), OKHTTP("okhttp"), NONE("none") }

/**
 * The stack for [source]: CloudStream's rule (`CS3IPlayer.kt:801-830`), and OkHttp for what only that
 * can do. [hasCronet] is asked last, and only where it matters: the answer may mean building it.
 */
internal fun chooseStack(
    source: SkySource,
    dnsOverHttps: Boolean,
    hasCronet: () -> Boolean,
): NetworkStack = when {
    source.isLocal -> NetworkStack.NONE
    source.interceptorHandle != null -> NetworkStack.OKHTTP
    dnsOverHttps && asksForNames(source) -> NetworkStack.OKHTTP
    // Over HTTP/2 Cronet takes the host from the address, whatever the header says.
    source.headers.host != null -> NetworkStack.OKHTTP
    !cronetSendsReferer(source.headers) -> NetworkStack.OKHTTP
    hasCronet() -> NetworkStack.CRONET
    else -> NetworkStack.OKHTTP
}

/**
 * A file at a loopback address needs no DNS. A playlist there may: the app's proxy hands out an
 * extension's as it is, and its segments are elsewhere.
 */
private fun asksForNames(source: SkySource) = source.kind != StreamKind.FILE || !isLoopback(source.uri)

/** Cronet leaves a `Referer` out that isn't an address of the web, and says nothing. */
private fun cronetSendsReferer(headers: RequestHeaders): Boolean {
    val referer = headers.others["Referer"]
    return referer.isNullOrEmpty() || referer.toHttpUrlOrNull() != null
}

/** Whether [address] is on this device: the torrent server's, or the app's own proxy's. */
internal fun isLoopback(address: String): Boolean = isLoopbackHost(address.toHttpUrlOrNull()?.host)

internal fun isLoopbackHost(host: String?): Boolean =
    host != null && (LOOPBACK.matches(host) || host == "localhost" || host.endsWith(".localhost") || host == "::1")

private val LOOPBACK = Regex("""127(\.\d{1,3}){3}""")
