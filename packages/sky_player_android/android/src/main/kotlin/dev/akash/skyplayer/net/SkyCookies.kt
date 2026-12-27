package dev.akash.skyplayer.net

import okhttp3.Cookie
import okhttp3.HttpUrl

/**
 * The cookies servers set during one open. They go back where their domain and path fit, whatever
 * the HTTP stack, beside what the source or an extension's interceptor sends and never in place of it.
 */
internal class SkyCookies(private val now: () -> Long = System::currentTimeMillis) {
    private val kept = mutableListOf<Cookie>()

    /** Keeps what the answer from [url] set. */
    @Synchronized
    fun take(url: HttpUrl, setCookies: List<String>) {
        for (line in setCookies) {
            if (line.length > LONGEST) continue
            val cookie = parse(url, line) ?: continue
            kept.removeAll { it.name == cookie.name && it.domain == cookie.domain && it.path == cookie.path }
            // One that has run out already is how a server takes a cookie back.
            if (cookie.expiresAt > now()) kept += cookie
            // A server that names a new one in each answer would make each request longer, until it refuses one.
            if (kept.size > MOST) kept.removeAt(0)
        }
    }

    /**
     * The `Cookie` header of a request to [url]. [found] is what is in the request already, and [own]
     * the part of it that the source itself gave.
     *
     * A server's cookie takes the place of the source's of that name: it is the newer one. One that an
     * interceptor put there stays, and the server's of that name is left out. The interceptor knows
     * better, and in CloudStream nothing else would be sent.
     */
    fun header(url: HttpUrl, found: List<String>, own: String?): String? {
        val servers = fitting(url)
        if (servers.isEmpty() && found.size < 2) return found.firstOrNull()
        val sources = pairs(own.orEmpty())
        val names = servers.map { it.name }.toSet()
        val stays = found.flatMap(::pairs).filterNot { it in sources && nameOf(it) in names }
        val taken = stays.map(::nameOf).toSet()
        val added = servers.filter { it.name !in taken }.map { "${it.name}=${it.value}" }
        return (stays + added).distinct().joinToString("; ").ifEmpty { null }
    }

    /** The closest path first, as browsers send them. */
    @Synchronized
    private fun fitting(url: HttpUrl): List<Cookie> {
        kept.removeAll { it.expiresAt <= now() }
        return kept.filter { it.matches(url) }.sortedByDescending { it.path.length }
    }

    private fun pairs(header: String) = header.split(';').map { it.trim() }.filter { it.isNotEmpty() }

    private fun nameOf(pair: String) = pair.substringBefore('=').trim()

    /**
     * Null for a line that is no cookie, or one for a stranger's domain. OkHttp throws when it can't
     * read its list of the domains that belong to everybody: then a wide cookie doesn't count.
     */
    private fun parse(url: HttpUrl, line: String): Cookie? = try {
        Cookie.parse(url, line)
    } catch (_: RuntimeException) {
        null
    }

    private companion object {
        /** Browsers keep no more of one site, and no longer ones. */
        const val MOST = 100
        const val LONGEST = 4_096
    }
}
