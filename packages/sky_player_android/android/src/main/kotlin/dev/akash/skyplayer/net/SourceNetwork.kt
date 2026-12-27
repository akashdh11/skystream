package dev.akash.skyplayer.net

import android.content.Context
import android.net.Uri
import androidx.annotation.WorkerThread
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cronet.CronetDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import dev.akash.skyplayer.previews.Tap
import dev.akash.skyplayer.store.StoredFilm
import dev.akash.skyplayer.store.StoredFirst
import java.io.Closeable
import java.io.IOException
import java.net.InetAddress
import java.util.concurrent.Executor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread
import okhttp3.Call
import okhttp3.ConnectionPool
import okhttp3.EventListener
import okhttp3.OkHttpClient
import org.chromium.net.CronetEngine

/** A file that begins with nothing is a connection that broke. Every other end is the file's. */
private val UNLESS_EMPTY = AnswerEnds { position, _ -> if (position > 0) null else brokenConnection() }

/** For so long a server may still count a connection that is over. */
private const val MAY_COUNT_MS = 3_000L

/** Of a host that only sends the whole file nobody reads that much for a picture. */
private const val PREVIEW_READS_THROUGH = 1L shl 20

/** A segment is small. Its rest is asked for where the pictures need more of it ([Tap]), and many a host sends all again. */
private const val PREVIEW_READS_THROUGH_SEGMENT = 16L shl 20

/**
 * The way to the server for one open: its headers and cookies on every request, its interceptor, and
 * the disk cache where that is allowed. [HttpStacks.open] makes it, off the main thread. Everything
 * here is quick, and what the factories give is used on Media3's loading threads.
 */
internal class SourceNetwork(
    private val context: Context,
    private val source: SkySource,
    val stack: NetworkStack,
    private val cronet: CronetEngine?,
    private val callbacks: Executor,
    private val client: Lazy<OkHttpClient>,
    private val cache: Cache?,
    /** Where all of it goes through that is read for the pictures on the seek bar: see [beside]. */
    private val tap: Tap? = null,
    /** What the film's server has needed so far before it went on. */
    private val pauses: Pauses = Pauses(),
    /** Whether the [client]'s connections are the engine's own, for nobody else in the app. */
    private val isPoolOurs: Boolean = false,
    private val silent: SilentHosts = SilentHosts(),
    /** When the connections of all opens were over. */
    val lastEnds: LastEnds = LastEnds(),
    /** In which form the film's server gives its bytes. */
    private val forms: RangeForms = RangeForms(),
    private val onClose: () -> Unit,
) : Closeable {
    private val isClosed = AtomicBoolean()
    private val login = Login.of(source)

    /** How fast it comes in. Null where it doesn't come over the web. */
    val line = if (!source.isLocal && source.transport == Transport.WEB) LineSpeed() else null

    /** The requests for the [film] alone. A jump there ends them, and leaves all others. */
    val filmCalls = RunningCalls()

    /** Where more of the film is kept than Media3 holds. Whoever opens the film says it here, and closes it. */
    @Volatile
    var film: StoredFilm? = null

    /** All web requests of this open that run over OkHttp, the [filmCalls] too. Cronet's aren't among them. */
    val calls = RunningCalls()

    /** Guards the three below. */
    private val clients = Any()

    /** Where the connections wait since the last [startAfresh]. Null before that: where the [client]'s do. */
    private var pool: ConnectionPool? = null

    /** The [client] over [calls] and with the [pool]. Null until the first request. */
    private var current: OkHttpClient? = null

    /** The way for the pictures on the seek bar that was made last. */
    private var pictures: SourceNetwork? = null

    /** Whether a silent request of the film's was ended over Cronet: its session stays, and the next one would go over it. */
    @Volatile
    private var leavesCronet = false

    @Volatile
    private var kind = source.kind

    @Volatile
    private var timelineIsLive: Boolean? = null

    /** What the disk cache holds. It may have to wait for a file to be written: not for the main thread. */
    val cachedBytes: Long
        get() = try {
            cache?.cacheSpace ?: 0
        } catch (_: IllegalStateException) {
            // Closed by now, and the cache with it.
            0
        }

    /**
     * The same way for the pictures on the seek bar, with the headers, the cookies and the DNS of this one. All that is
     * read goes through [tap]. It takes from the disk cache what is there, and puts nothing in: that is the film's. It
     * needs no closing, and ends with this one.
     */
    fun beside(tap: Tap, kind: StreamKind) = SourceNetwork(
        context,
        source,
        stack,
        cronet,
        callbacks,
        // Not over the film's [calls]: to end one of the pictures' ends them all.
        client = lazy { tap.over(client.value) },
        cache,
        tap,
        silent = silent,
        lastEnds = lastEnds,
        forms = forms,
        onClose = {},
    ).also {
        it.readAs(kind)
        // Only a film with an end has such pictures.
        it.timeline(isLive = false)
        it.film = film
        synchronized(clients) {
            it.pool = pool
            pictures = it
        }
    }

    /**
     * Nobody knows whether the connections that there are still live, so nothing goes over them any more: what the film
     * has asked for ends as [HungUp], and is asked for again. The next requests get new connections, also those for the
     * pictures on the seek bar. What these are reading goes on.
     *
     * It moves to a pool of its own. A client may be shared with the app, and then its pool isn't ours to empty. And
     * that wouldn't be enough: over HTTP/2 a request that has ended keeps its connection until its reader notices, and
     * a loader that rests doesn't. `ConnectionPool.evictAll` leaves such a connection there, and the next request would
     * take it.
     *
     * On any thread. Whatever is asked for after its return is asked anew. The old connections are closed on a thread
     * of its own: over TLS that writes to the network, and a dead one may take its time.
     */
    fun startAfresh(isOtherNetwork: Boolean = false) {
        // First, for that is where the next request looks.
        if (isOtherNetwork) silent.forget()
        val old = moveOn()
        val running = calls.take()
        thread(name = "SkyPlayer hangs up") {
            // First, for a load that wakes asks for its host's name.
            if (old != null) (client.value.dns as? SkyDns)?.startAfresh()
            running.forEach(Call::cancel)
            old?.let(::empty)
        }
    }

    /**
     * One of the connections in [oldPool] has fallen silent, or its server is asked at another address now. The next
     * requests get new ones, and what runs goes on: over HTTP/2 other answers may still come over the same one.
     */
    private fun leave(oldPool: ConnectionPool?) {
        val old = synchronized(clients) {
            // Whoever else has waited for it finds that all have moved on already.
            if (pool === oldPool) moveOn() else null
        } ?: return
        thread(name = "SkyPlayer hangs up") { empty(old) }
    }

    /**
     * All takes its connections from a new pool from now on. Gives the client that was asked before, if there was one.
     */
    private fun moveOn(): OkHttpClient? {
        val fresh = ConnectionPool()
        val old = moveTo(fresh)
        synchronized(clients) { pictures }?.moveTo(fresh)
        return old
    }

    private fun moveTo(fresh: ConnectionPool): OkHttpClient? = synchronized(clients) {
        pool = fresh
        current.also { current = null }
    }

    /**
     * Closes the connections of [old] that nobody uses: some hosts count them. The app's stay, for it may be asking over
     * the very same ones.
     */
    private fun empty(old: OkHttpClient) {
        if (isPoolOurs || old.connectionPool !== client.value.connectionPool) old.connectionPool.evictAll()
    }

    private fun currentClient(): OkHttpClient = synchronized(clients) {
        current ?: newClient(pool).also { current = it }
    }

    private fun newClient(pool: ConnectionPool?): OkHttpClient {
        val base = client.value
        // As long as nothing has happened it shares its connections with others, which takes the same DNS as theirs.
        val own = if (pool == null) base else base.newBuilder().connectionPool(pool).dns(silent.over(base.dns)).build()
        return calls.over(silent.over(own) { leave(pool) }).alsoTelling { Leaving(own, pool) }
    }

    /**
     * Over HTTP/2 a request that ends, or is ended, gives its connection back to the [pool] that it came from. There it
     * would wait for five minutes, beside the new one and maybe dead, though nobody asks from there any more.
     */
    private inner class Leaving(private val own: OkHttpClient, private val pool: ConnectionPool?) : EventListener() {
        override fun callEnd(call: Call) = hasEnded()

        override fun callFailed(call: Call, ioe: IOException) = hasEnded()

        private fun hasEnded() {
            val isLeft = isClosed.get() || synchronized(clients) { this@SourceNetwork.pool !== pool }
            if (isLeft && (pool != null || isPoolOurs)) thread(name = "SkyPlayer hangs up") { empty(own) }
        }
    }

    /** For what a playlist or a manifest leads to, and for these themselves. */
    fun source(role: Role): DataSource.Factory = sourceOf(role).tapped()

    private fun DataSource.Factory.tapped() = tap?.over(this) ?: this

    /** The pictures on the seek bar ask the server only for what isn't here. */
    private fun DataSource.Factory.storedFirst(): DataSource.Factory {
        val film = film?.takeIf { tap != null } ?: return this
        return DataSource.Factory { StoredFirst(film, createDataSource()) }
    }

    private fun sourceOf(role: Role): DataSource.Factory = when {
        // Media3 fails one that Cronet sees redirected with 307 or 308 (`CronetDataSource.java:
        // 603-607`, `DrmUtil.java:201`), so it takes OkHttp, whatever carries the video.
        role == Role.LICENCE -> overOkHttp(source.licenceHeaders)
        source.isLocal -> onDevice()
        // A segment ends where its answer does. Media3 knows by itself when a part of it is missing.
        role == Role.MEDIA -> media({ _, _ -> null }, forPreviews = PREVIEW_READS_THROUGH_SEGMENT)
        else -> {
            val servers = http()
            DataSource.Factory {
                if (role == Role.PLAYLIST && login != null) login.learnsFrom(servers()) else servers()
            }
        }
    }

    /**
     * For a file. [ends] says what it means that an answer without a length has ended, or an empty one.
     * A server that sends all of the file for a place further into it than [readsThroughBytes] is refused. What a store of
     * its own keeps ([isStored]) the disk cache doesn't get as well, though it gives what it has. Where it falls silent the
     * same may be asked for on a second connection, if [mayAskTwice] says so then.
     */
    fun file(
        readsThroughBytes: () -> Long = { Long.MAX_VALUE },
        isStored: Boolean = false,
        mayAskTwice: (() -> Boolean)? = null,
        ends: AnswerEnds = UNLESS_EMPTY,
    ): DataSource.Factory {
        if (source.isLocal) return onDevice().tapped()
        // A channel has no parts, and its server may count who asks.
        val forms = forms.takeUnless { source.isLiveHint == true }
        return media(ends, readsThroughBytes, isStored = isStored, mayAskTwice = mayAskTwice, forms = forms).storedFirst().tapped()
    }

    /**
     * For a subtitle file, with its own headers and through the source's interceptor. That takes OkHttp,
     * whatever carries the video. The file may also be on this device.
     */
    fun subtitle(subtitle: SkySubtitle) = DataSource.Factory {
        OnDevice(context, overOkHttp(subtitle.headers).createDataSource())
    }

    /** As in Media3's own factory: a playlist on the device may lead to the web. */
    private fun onDevice() = DataSource.Factory { OnDevice(context, DefaultHttpDataSource.Factory().createDataSource()) }

    /** For the app's own link only, when that is one ([Transport.UDP]). */
    fun udp() = DataSource.Factory { UdpSource(context, ::addresses) }

    /** Where a server is, by the DNS that the viewer has chosen. What is no name isn't asked for. */
    @WorkerThread
    fun addresses(host: String): List<InetAddress> {
        val isName = ':' !in host && host.any(Char::isLetter)
        return if (isName) client.value.dns.lookup(host) else InetAddress.getAllByName(host).toList()
    }

    /**
     * What came from [address] was no media: some hosts send an error page with status 200. The disk
     * cache would give it out as the film or the segment until the app is started again, so it lets go
     * of it, and the server is asked the next time. The address is the one that was asked for, and not
     * where a redirect led.
     *
     * What the pictures on the seek bar get instead of the film never was in there, and the film's own stays.
     */
    @WorkerThread
    fun forget(address: Uri) {
        if (tap == null) cache?.removeResource(nameInCache(address))
    }

    /** To be told of every timeline that is more than a placeholder. */
    fun timeline(isLive: Boolean) {
        timelineIsLive = isLive
    }

    /** The source isn't what it was said to be, and starts again as [kind], with the cookies it has. */
    fun readAs(kind: StreamKind) {
        this.kind = kind
        timelineIsLive = null
    }

    /** Lets go of what this open needed. What others share goes a while after the last of them. */
    override fun close() {
        if (!isClosed.compareAndSet(false, true)) return
        onClose()
        // Nobody else takes a connection from here, and some hosts count them. One that is still read goes when that is
        // over ([Leaving]). For the thread see [startAfresh].
        val own = synchronized(clients) { pool } ?: return
        thread(name = "SkyPlayer hangs up") { own.evictAll() }
    }

    private fun media(
        ends: AnswerEnds,
        readsThroughBytes: () -> Long = { Long.MAX_VALUE },
        forPreviews: Long = PREVIEW_READS_THROUGH,
        isStored: Boolean = false,
        mayAskTwice: (() -> Boolean)? = null,
        forms: RangeForms? = null,
    ): DataSource.Factory {
        val servers = http(if (tap == null) readsThroughBytes else { { forPreviews } }, isStored, mayAskTwice)
        val isWritten = tap == null && !isStored
        // The pictures on the seek bar are asked for beside the film.
        val mayCount = { address: Uri -> tap != null || mayStillCount(address) }
        return DataSource.Factory {
            val server = ServerDataSource(servers(), ends, forms, mayCount, isBesideFilm = tap != null)
            MediaDataSource(server, cache?.let { throughCache(it, server, isWritten) }, ::mayCache, ends)
        }
    }

    /** Whether the server at [address] may still count a connection of ours that is over. */
    private fun mayStillCount(address: Uri) = lastEnds.agoMs(address)?.let { it < MAY_COUNT_MS } == true

    private fun throughCache(cache: Cache, server: DataSource, isWritten: Boolean): DataSource = CacheDataSource.Factory()
        .setCache(cache)
        .setUpstreamDataSourceFactory { server }
        .setCacheKeyFactory { nameInCache(it.uri) }
        .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
        .apply { if (!isWritten) setCacheWriteDataSinkFactory(null) }
        .createDataSource()

    /** An interceptor may change what comes from an address, so its bytes are nobody else's. */
    private fun nameInCache(address: Uri) = "${source.interceptorHandle.orEmpty()} $address"

    /** As far as is known: a playlist counts as live until there is one. */
    val mayBeLive get() = mayBeLive(kind, source.isLiveHint, timelineIsLive)

    private fun mayCache() = !mayBeLive

    /** With the source's own headers. Its login each request gets by itself, or doesn't. */
    private fun http(
        readsThroughBytes: () -> Long = { Long.MAX_VALUE },
        isStored: Boolean = false,
        mayAskTwice: (() -> Boolean)? = null,
    ): () -> HttpDataSource {
        val headers = source.headers.copy(others = Login.without(source.headers.others))
        // Cronet ends none of its requests here, so what breaks there is never our doing.
        fun web(factory: HttpDataSource.Factory, calls: RunningCalls? = this.calls) =
            WebSource(factory.createDataSource(), readsThroughBytes, login = login, line = line, calls = calls, lastEnds = lastEnds)
        val overCronet = cronet?.let { overCronet(it, headers) }
        val client = if (isStored) made(::currentClient, filmCalls::over) else ::currentClient
        if (mayAskTwice == null) {
            if (overCronet != null) return { web(overCronet, calls = null) }
            val overOkHttp = overOkHttp(headers, client)
            return { web(overOkHttp) }
        }
        val asker = { over: () -> OkHttpClient ->
            val own = RunningCalls()
            // Over HTTP/2 a silent connection stays, and the next request would go over it.
            val onCut = { leave(synchronized(clients) { pool }) }
            Asker(web(overOkHttp(headers, made(over, own::over))), hangUp = { own.cancel() }, onCut = onCut)
        }
        val first = {
            if (overCronet == null || leavesCronet) asker(client)
            else Asker(web(overCronet, calls = null), onCut = { leavesCronet = pauses.takesOkHttp })
        }
        val beside = { asker(made(client) { it.newBuilder().connectionPool(ConnectionPool(1, 1, TimeUnit.MINUTES)).build() }) }
        return { SecondAsk(pauses, mayAskTwice, ::mayStillCount, first, beside) }
    }

    /** What [how] makes of a [client], and makes anew when that is another one by now. */
    private fun made(client: () -> OkHttpClient, how: (OkHttpClient) -> OkHttpClient): () -> OkHttpClient {
        var last: Pair<OkHttpClient, OkHttpClient>? = null
        return {
            val now = client()
            (last?.takeIf { it.first === now } ?: Pair(now, how(now)).also { last = it }).second
        }
    }

    /** A loader keeps what it gets here for all its tries, so each request asks which client it is by now. */
    private fun overOkHttp(headers: RequestHeaders, client: () -> OkHttpClient = ::currentClient) =
        OkHttpDataSource.Factory { client().newCall(it) }
        .setUserAgent(headers.userAgent)
        .setDefaultRequestProperties(headers.others)

    private fun overCronet(cronet: CronetEngine, headers: RequestHeaders) = CronetDataSource.Factory(cronet, callbacks)
        .setUserAgent(headers.userAgent)
        .setDefaultRequestProperties(headers.others)
        .setConnectionTimeoutMs(TIMEOUT_MS.toInt())
        .setReadTimeoutMs(TIMEOUT_MS.toInt())
        .setResetTimeoutOnRedirects(true)
}
