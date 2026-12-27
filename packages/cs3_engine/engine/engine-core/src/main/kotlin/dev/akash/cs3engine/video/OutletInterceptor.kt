package dev.akash.cs3engine.video

import com.fasterxml.jackson.databind.JsonNode
import dev.akash.cs3engine.Json
import dev.akash.cs3engine.host.WebClearanceStore
import okhttp3.Headers
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttp
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.asResponseBody
import okio.ByteString.Companion.decodeBase64
import okio.ByteString.Companion.encodeUtf8
import okio.GzipSource
import okio.buffer
import java.io.IOException

/** Where the app's outlet listens, and the token it lets in. No data class: its text would have the token. */
internal class Outlet(val port: Int, val token: String)

/** On a call: the app's session that it is for. The outlet knows by it which cookies are for some sites only. */
internal class OutletSession(val id: String)

/**
 * The last interceptor of the endpoint's client ([VideoEndpoint]), behind the extension's: requests for a video leave
 * through the app's own proxy, at its [outlet], because the app's TLS costs next to nothing and Java's costs iOS more
 * than one core for a film, where the VM only interprets.
 *
 * A GET or a HEAD goes there over plain http, on this device, as the extension's interceptor left it. The answer is what
 * OkHttp would have brought from the site itself, and has nothing of the outlet's. An answer the outlet gave by itself,
 * and none at all, are a dead site to the extension: an [IOException].
 *
 * Past the outlet, by OkHttp as always, goes what the outlet doesn't take: another method, which may have a body, and a
 * header with a letter outside ASCII, which the app's HTTP refuses to write. So does everything while no outlet is named.
 */
internal class OutletInterceptor(private val outlet: () -> Outlet?) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        val outlet = outlet()
        if (outlet == null || !isTaken(request)) return chain.proceed(request)
        val answer = chain.proceed(wrap(request, outlet, chain.call().tag(OutletSession::class.java)))
        try {
            return unwrap(answer, request)
        } catch (e: IOException) {
            answer.close()
            throw e
        }
    }

    private fun isTaken(request: Request): Boolean =
        (request.method == "GET" || request.method == "HEAD") &&
            request.headers.all { (_, value) -> value.all { it == '\t' || it in ' '..'~' } }

    private fun wrap(request: Request, outlet: Outlet, session: OutletSession?): Request {
        val headers = request.headers.toMutableList()
        // OkHttp would name itself on the way out. This request gets that name; the site's has to bring it.
        if (request.header("User-Agent") == null) headers += "User-Agent" to "okhttp/${OkHttp.VERSION}"
        return Request.Builder()
            .url("http://127.0.0.1:${outlet.port}/out")
            .method(request.method, null)
            .header("X-Sky-Token", outlet.token)
            .header("X-Sky-Url", addressOf(request))
            .header("X-Sky-Headers", pack(headers))
            .apply {
                // The app follows the redirects from here, so it has to know what may not go everywhere.
                val secure = WebClearanceStore.forHttpsAlone(request)
                if (secure.isNotEmpty()) header("X-Sky-Secure", pack(secure.toList()))
                if (session != null) header("X-Sky-Session", session.id)
            }
            .build()
    }

    /**
     * What the site answered [request] with, out of the outlet's [answer]. Built anew: an answer made from the outlet's
     * would lead the extension to our request, and its token (`networkResponse`).
     */
    private fun unwrap(answer: Response, request: Request): Response {
        val address = answer.header("X-Sky-Final-Url") ?: throw IOException("the outlet answered ${answer.code} by itself")
        val last = address.toHttpUrlOrNull()
        val given = answer.header("X-Sky-Headers")?.let(::unpack)
        if (last == null || given == null) throw IOException("the outlet's answer can't be read")
        val headers = Headers.Builder()
        for ((name, value) in given) {
            try {
                headers.addUnsafeNonAscii(name, value)
            } catch (_: IllegalArgumentException) {
                // A name that is none.
            }
        }
        val type = headers["Content-Type"]?.toMediaTypeOrNull()
        val body = if (wouldUnpack(request, answer.code, headers["Content-Encoding"])) {
            headers.removeAll("Content-Encoding").removeAll("Content-Length")
            GzipSource(answer.body.source()).buffer().asResponseBody(type, -1)
        } else {
            answer.body.source().asResponseBody(type, answer.body.contentLength())
        }
        return Response.Builder()
            .request(if (address == addressOf(request)) request else redirected(request, last))
            .protocol(answer.protocol)
            .code(answer.code)
            .message(answer.message)
            .headers(headers.build())
            .body(body)
            .build()
    }

    /** Whether OkHttp would unpack this answer: only one it asked for itself, for a request that says nothing of it. */
    private fun wouldUnpack(request: Request, status: Int, encoding: String?): Boolean =
        request.header("Accept-Encoding") == null && request.header("Range") == null &&
            encoding.equals("gzip", ignoreCase = true) && request.method != "HEAD" && status != 204 && status != 304

    /** [request] as OkHttp's redirects leave it at [last]: what it proves itself with stays with the site it was for. */
    private fun redirected(request: Request, last: HttpUrl): Request {
        val first = request.url
        val there = request.newBuilder().url(last)
        if (first.scheme != last.scheme || first.host != last.host || first.port != last.port) there.removeHeader("Authorization")
        return there.build()
    }

    /** Without the fragment, which no site is sent: OkHttp keeps letters there that no header takes. */
    private fun addressOf(request: Request): String = "${request.url}".substringBefore('#')
}

/**
 * [headers] as `X-Sky-Headers` and the endpoint's `h` carry them: a JSON list of `[name, value]` pairs in base64url. Their
 * spelling, their order and repeats stay.
 */
internal fun pack(headers: List<Pair<String, String>>): String =
    Json.mapper.writeValueAsString(headers.map { (name, value) -> listOf(name, value) }).encodeUtf8().base64Url()

/** Reads what [pack] writes, with padding or without; null when [packed] isn't that. */
internal fun unpack(packed: String): List<Pair<String, String>>? {
    val list = try {
        Json.mapper.readTree(packed.decodeBase64()?.utf8() ?: return null)
    } catch (_: IOException) {
        return null
    }
    if (!list.isArray) return null
    return list.map { pair ->
        if (!pair.isArray || pair.size() != 2 || !pair.all(JsonNode::isTextual)) return null
        pair[0].asText() to pair[1].asText()
    }
}
