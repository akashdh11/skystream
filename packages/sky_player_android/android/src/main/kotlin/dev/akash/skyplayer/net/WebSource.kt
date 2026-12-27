package dev.akash.skyplayer.net

import android.os.Build
import android.util.Log
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.errors.causes
import dev.akash.skyplayer.errors.isCancelled
import java.io.IOException
import javax.net.ssl.SSLException

/**
 * `rtmp:`, `mms:`, `rtp:` and the like: there is no way to such a server in the engine. And to `udp:` and `rtsp:` only
 * the app's own link leads (see [Transport]), not what the web names.
 */
internal class UnsupportedAddress : IOException("No way leads there")

/** The server sends the whole file from its start, where a place far into it was asked for. */
internal class WholeFileInstead : IOException("The server only sends the file from its start")

/** What a request has with it ([DataSpec.customData]) for which the whole file is of no use, however near the place is. */
internal data object PartOnly

/**
 * The same for what the film can do without. It is asked for once and in one form, nobody waits for it for long, and that it
 * can't be had is no trouble of the film's. But that the server has turned it away counts.
 */
internal data object Spare

/** It asks whether the server still has the same file. The disk cache may have those bytes, and knows nothing of that. */
internal data object Fresh

/** A web page came in place of media, with a status that says all is well. */
internal class PageInstead : IOException("A web page came instead of media")

/** The address leads to another file by now, a smaller one: some hosts say in a short film that a link has run out. */
internal class AnotherFile : IOException("Another file came in the middle of the film")

/** What came in place of a film is a pack of files. */
internal class PackInstead : IOException("A pack of files came instead of a film")

/** The server takes only a TLS that this Android doesn't have. The app has one of its own, and a way over it. */
internal class NoCommonTls : IOException("This device and the server have no TLS in common")

/**
 * What Android says when a server has refused its TLS: before version 8 in the first spelling, then in the second. For
 * a line that breaks in mid-handshake, and for a certificate, it has the same exception with other words.
 */
private val TLS_REFUSED = Regex(
    "alert[ _](protocol[ _]version|handshake[ _]failure|insufficient[ _]security)|unsupported[ _]protocol",
    RegexOption.IGNORE_CASE,
)

private val WEB = Regex("""\s*https?:""", RegexOption.IGNORE_CASE)
private val SCHEME = Regex("""\s*[a-z][a-z0-9+.-]*:""", RegexOption.IGNORE_CASE)

internal fun isWebAddress(address: String) = WEB.matchesAt(address, 0)

/** Whether a redirect to [target] leads out of the web. One without a scheme stays on its server. */
private fun leadsAway(target: String) = SCHEME.matchesAt(target, 0) && !isWebAddress(target)

/**
 * The way to a server, for web addresses only. Media3 would take any other for a broken connection, and
 * try again. OkHttp ends at a redirect to one with the status of that. For Cronet see [CronetWithCookies].
 *
 * It also ends a request where the server sends the whole file, and the place that was asked for lies further
 * into it than [readsThroughBytes]. Media3 reads through all of it to that place, inside `open`, and tells its
 * listeners just before (`OkHttpDataSource.java`, `CronetDataSource.java`).
 *
 * Android has TLS 1.3 from version 10 on ([level] 29). OkHttp uses Android's, Cronet has its own.
 *
 * What goes with every request [http] knows already. The [login] goes only to some servers.
 */
internal class WebSource(
    private val http: HttpDataSource,
    private val readsThroughBytes: () -> Long = { Long.MAX_VALUE },
    private val level: Int = Build.VERSION.SDK_INT,
    private val login: Login? = null,
    /** Is told of all that comes. */
    private val line: LineSpeed? = null,
    /** Those that [http] makes its requests over, where we may end them ourselves. */
    private val calls: RunningCalls? = null,
    /** Is told when a connection is over that the server hasn't refused. */
    private val lastEnds: LastEnds? = null,
) : HttpDataSource by http {
    private val listeners = mutableListOf<TransferListener>()

    /** What [RunningCalls.hangUps] was when the last request began. */
    private var hangUps = 0

    /** Whether nothing came of the last request, or it broke off. Not where nobody wants it any more. */
    private var hasFailed = false

    /** What the server may count a connection for. Also one that is ended before it has answered. */
    private var counted: DataSpec? = null

    init {
        http.addTransferListener(Transfers())
    }

    override fun addTransferListener(transferListener: TransferListener) {
        if (transferListener !in listeners) listeners += transferListener
    }

    override fun open(dataSpec: DataSpec): Long {
        if (!isWebAddress(dataSpec.uri.toString())) throw UnsupportedAddress()
        val hasLogin = login?.addTo(http, dataSpec.uri) ?: true
        line?.asks(this)
        hasFailed = true
        counted = dataSpec
        hangUps = calls?.hangUps ?: 0
        try {
            return http.open(dataSpec).also { hasFailed = false }
        } catch (e: InvalidResponseCodeException) {
            counted = null
            val target = e.headerFields.entries.firstOrNull { it.key.equals("Location", ignoreCase = true) }
            if (e.responseCode in 300..399 && target?.value?.firstOrNull()?.let(::leadsAway) == true) {
                throw UnsupportedAddress()
            }
            // Without this line nobody would find out why such a stream doesn't play.
            if (!hasLogin && e.responseCode in 401..403) Log.i("SkyPlayer", "Refused without the source's login")
            throw e
        } catch (e: HttpDataSourceException) {
            if (isCancelled(e)) hasFailed = false
            if (isOurDoing(e)) throw HungUp()
            throw if (level < Build.VERSION_CODES.Q && isTlsRefused(e)) NoCommonTls() else e
        }
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int = try {
        http.read(buffer, offset, length)
    } catch (e: IOException) {
        hasFailed = !isCancelled(e)
        throw if (isOurDoing(e)) HungUp() else e
    }

    /** OkHttp has many words for a request that was ended, and some of them it has for a connection that broke, too. */
    private fun isOurDoing(e: IOException) = calls != null && calls.hangUps != hangUps && !isCancelled(e)

    override fun close() {
        if (hasFailed) line?.asksAgain(this) else line?.hasEnough(this)
        http.close()
        counted?.let { lastEnds?.ended(it.uri) }
        counted = null
    }

    /** OkHttp throws the error of the first address that it tried, and hangs those of the others on. */
    private fun isTlsRefused(error: IOException) = error.causes()
        .flatMap { cause -> sequenceOf(cause) + cause.suppressed.asSequence().flatMap { it.causes() } }
        .any { it is SSLException && TLS_REFUSED.containsMatchIn(it.message.orEmpty()) }

    /**
     * The only listener that [http] has. The others hear of a start before it is refused: they will hear of
     * its end, and Media3's bandwidth meter throws when it knows of no start.
     */
    private inner class Transfers : TransferListener {
        override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) =
            listeners.forEach { it.onTransferInitializing(source, dataSpec, isNetwork) }

        override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {
            listeners.forEach { it.onTransferStart(source, dataSpec, isNetwork) }
            val isPartOnly = dataSpec.customData.let { it == PartOnly || it == Spare }
            val mostBytes = if (isPartOnly) 0 else readsThroughBytes()
            if (http.responseCode == 200 && dataSpec.position > mostBytes) throw WholeFileInstead()
        }

        override fun onBytesTransferred(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean, bytes: Int) {
            line?.came(bytes)
            listeners.forEach { it.onBytesTransferred(source, dataSpec, isNetwork, bytes) }
        }

        override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) =
            listeners.forEach { it.onTransferEnd(source, dataSpec, isNetwork) }
    }
}
