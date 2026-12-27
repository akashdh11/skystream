package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import java.io.ByteArrayOutputStream
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

private const val NAME = "Authorization"

/**
 * An address with a server in it, as far as the server goes, in what a playlist or a manifest says. Only where an
 * address begins: one that another has in its query isn't named.
 */
private val WITH_SERVER = Regex("""(?<![^\s"'>\[])(https?:)?//[^/\s"'<>?#]+""", RegexOption.IGNORE_CASE).toPattern()

private data class Server(val scheme: String, val host: String, val port: Int)

private fun HttpUrl.server() = Server(scheme, host, port)

/** One host, and only its plain address was sent on to its secure one. */
private fun Server.isSecureOneOf(asked: Server) =
    host == asked.host && port == 443 && scheme == "https" && asked.port == 80 && asked.scheme == "http"

/**
 * The `Authorization` of a source, [value], for one open, and who gets it: the source's own server at [home], and
 * those that a playlist or a manifest names. Where a playlist was sent on to another server, that one doesn't, nor does
 * any that the playlist from there names.
 *
 * Within one request both HTTP stacks drop it at such a redirect. But each part that a playlist names is a request of
 * its own, and would take it to the strange server after all.
 *
 * What a playlist names in a way that isn't seen here (a pathway's `HOST`, a variable) goes without it from the first
 * strange server on. The price of all this: a key server behind such a redirect that wants the login refuses.
 */
internal class Login private constructor(private val value: String, home: String) {
    /** Null is one whose address Cronet can read and OkHttp can't. It is never known. */
    private val known = mutableSetOf<Server?>()
    private val strange = mutableSetOf<Server?>()

    init {
        home.toHttpUrlOrNull()?.let { known += it.server() }
    }

    /** Gives it to [http], or takes it away again, before that asks for [address]. Whether it has it now. */
    fun addTo(http: HttpDataSource, address: Uri): Boolean {
        val goesAlong = isKnown(address.toString().toHttpUrlOrNull()?.server())
        if (goesAlong) http.setRequestProperty(NAME, value) else http.clearRequestProperty(NAME)
        return goesAlong
    }

    /** As long as no redirect has led to a stranger, every server is one that the source has led to. */
    @Synchronized
    private fun isKnown(server: Server?) = server in known || strange.isEmpty()

    /** For what brings playlists and manifests. They have to be read through it, and closed. */
    fun learnsFrom(playlists: DataSource): DataSource = Playlist(playlists)

    @Synchronized
    private fun learn(asked: Uri, answered: Uri, text: String) {
        val address = answered.toString().toHttpUrlOrNull()
        val from = address?.server()
        val before = asked.toString().toHttpUrlOrNull()?.server()
        if (address == null || from == null) {
            // Its names can't be read either, so none is known by them.
            if (answered != asked) strange.add(null)
            return
        }
        when {
            from == before || before != null && from.isSecureOneOf(before) -> if (isKnown(before)) known += from
            from !in known -> strange += from
        }
        val alike = if (isKnown(from)) known else strange
        // One matcher, and each name once: a long playlist has thousands of addresses, and Android copies the whole
        // text for each new matcher.
        val names = HashSet<String>()
        val matcher = WITH_SERVER.matcher(text)
        while (matcher.find()) names += matcher.group()
        names.mapNotNullTo(alike) { address.resolve(it)?.server() }
    }

    /** A Kotlin delegate leaves out [getResponseHeaders] by itself. */
    private inner class Playlist(private val http: DataSource) : DataSource by http {
        private var text = ByteArrayOutputStream()
        private var asked: Uri? = null

        override fun getResponseHeaders(): Map<String, List<String>> = http.responseHeaders

        override fun open(dataSpec: DataSpec): Long {
            asked = dataSpec.uri
            return http.open(dataSpec)
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            val count = http.read(buffer, offset, length)
            if (count > 0) text.write(buffer, offset, count)
            return count
        }

        /** Media3 asks for nothing that a playlist names before it has closed it (`ParsingLoadable.load`). */
        override fun close() {
            val from = asked
            val answered = http.uri
            // A name of a server has only ASCII, and what else there is doesn't matter.
            if (from != null && answered != null) learn(from, answered, text.toString("ISO-8859-1"))
            asked = null
            // Media3 keeps the data source for the next time.
            text = ByteArrayOutputStream()
            http.close()
        }
    }

    companion object {
        /** Null for a source without one. */
        fun of(source: SkySource): Login? = source.headers.others[NAME]?.let { Login(it, source.uri) }

        /** What goes with every request to whatever server. */
        fun without(headers: Map<String, String>) = headers.filterKeys { !it.equals(NAME, ignoreCase = true) }
    }
}
