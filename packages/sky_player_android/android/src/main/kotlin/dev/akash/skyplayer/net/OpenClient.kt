package dev.akash.skyplayer.net

import java.io.IOException
import java.util.concurrent.TimeUnit
import okhttp3.CookieJar
import okhttp3.Dispatcher
import okhttp3.Dns
import okhttp3.EventListener
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Response

/**
 * The client for one open of [source]: [base], whose connections and interceptors it shares, with the
 * [cookies] of the open. Its limits are the engine's own, whoever gives the base. [dns] is null where the
 * base's own will do.
 */
internal fun clientForOpen(
    base: OkHttpClient,
    source: SkySource,
    dns: Dns?,
    cookies: SkyCookies,
    dispatcher: Dispatcher,
): OkHttpClient {
    val builder = base.newBuilder()
    builder.interceptors().add(0, FirstAndLast)
    if (dns != null) builder.dns(dns)
    return builder
        .addNetworkInterceptor(EveryHop(source, cookies))
        .dispatcher(dispatcher)
        // It would put its cookies in place of those an interceptor has added.
        .cookieJar(CookieJar.NO_COOKIES)
        .cache(null)
        // Whoever listens hears addresses and headers, and may write them down.
        .eventListener(EventListener.NONE)
        .followRedirects(true)
        .followSslRedirects(true)
        .connectTimeout(TIMEOUT_MS, TimeUnit.MILLISECONDS)
        .readTimeout(TIMEOUT_MS, TimeUnit.MILLISECONDS)
        // A film may take hours.
        .callTimeout(0, TimeUnit.MILLISECONDS)
        .build()
}

/** To connect, and between two reads. CloudStream's number for Cronet, here for both stacks. */
internal const val TIMEOUT_MS = 15_000L

/** The part of a request's cookies that the source itself gave. */
private class Own(val cookie: String?)

/**
 * The first interceptor to see a request, and the last to see what became of it.
 *
 * When an interceptor throws anything but an [IOException], OkHttp throws it on its own thread, and
 * that ends the app (`RealCall.kt:579-606`). Extensions do throw such things. Here it fails the
 * request, with its type and its place but without its words, which may hold an address.
 */
private object FirstAndLast : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        val own = Own(request.header("Cookie"))
        try {
            return chain.proceed(request.newBuilder().tag(Own::class.java, own).build()).sayingHowItCame()
        } catch (e: IOException) {
            throw e
        } catch (e: Throwable) {
            throw IOException("An interceptor failed: ${e.javaClass.name}").apply { stackTrace = e.stackTrace }
        }
    }
}

/** Sees every request that goes out, each redirect's too, after all other interceptors. */
private class EveryHop(source: SkySource, private val cookies: SkyCookies) : Interceptor {
    private val home = source.uri.toHttpUrlOrNull()
    private val host = source.headers.host

    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        val headers = request.headers.newBuilder()

        val found = request.headers("Cookie")
        val cookie = cookies.header(request.url, found, request.tag(Own::class.java)?.cookie)
        if (cookie != null && found != listOf(cookie)) headers["Cookie"] = cookie

        // OkHttp has put the address's own there. If there is another, an interceptor named it.
        val isUnnamed = request.header("Host") == request.url.hostHeader()
        if (host != null && isUnnamed && request.url.hasOriginOf(home)) headers["Host"] = host

        val response = chain.proceed(request.newBuilder().headers(headers.build()).build())
        cookies.take(request.url, response.headers("Set-Cookie"))
        return response
    }
}

/** Whether both are addresses of one server: of the same scheme, host and port. */
internal fun HttpUrl?.hasOriginOf(other: HttpUrl?) =
    this != null && other != null && scheme == other.scheme && host == other.host && port == other.port

/** The `Host` of a request to this address, unless somebody names another. */
internal fun HttpUrl.hostHeader(): String {
    val name = if (':' in host) "[$host]" else host
    return if (port == HttpUrl.defaultPort(scheme)) name else "$name:$port"
}
