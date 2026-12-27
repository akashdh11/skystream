package dev.akash.skyplayer.net

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.WorkerThread
import dev.akash.skyplayer.SkyPlayerAndroidHooks
import java.io.IOException
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlin.concurrent.thread
import okhttp3.Dispatcher
import okhttp3.Dns
import okhttp3.OkHttpClient
import org.chromium.net.CronetEngine
import org.chromium.net.impl.HttpEngineNativeProvider

private const val TAG = "SkyPlayer"

/** The extension that gave a source its interceptor is gone. In Dart's words: `expired`. */
internal class InterceptorGone : IOException("The extension behind this source is gone")

/**
 * What the players of this process share. Cronet and the disk cache are made when an open first needs
 * them, and let go of a minute after the last open was closed, so that the next episode still finds
 * them. OkHttp's threads and connections end by themselves when idle, and so do those of the viewer's
 * resolver. That one stays: a new one would wait for a dead service again, at every film.
 */
internal class HttpStacks(
    context: Context,
    private val newCronet: (Context) -> CronetEngine? = ::buildCronet,
    private val systemDns: Dns = Dns.SYSTEM,
    /** What carries a source that has no extension behind it: the same one for all. */
    private val ownClient: () -> OkHttpClient = lazy { OkHttpClient() }::value,
    private val newPauses: () -> Pauses = { Pauses() },
    private val later: (delayMs: Long, task: () -> Unit) -> Unit = ::afterwards,
) {
    private val context = context.applicationContext

    /** Cronet speaks on it. It ends when nobody has said anything for a while. */
    private val callbacks = ThreadPoolExecutor(1, 1, 10, TimeUnit.SECONDS, LinkedBlockingQueue()) {
        Thread(it, "SkyPlayer Cronet")
    }.apply { allowCoreThreadTimeOut(true) }

    /**
     * Not the app's. An extension's interceptor may send requests of its own over the app's client,
     * and those would wait for a place that the request they belong to is taking. Nor does it count
     * by host: a stream has one host for all, and a request that hangs there must not hold up the
     * others.
     */
    private val dispatcher = Dispatcher().apply { maxRequestsPerHost = maxRequests }

    /** Guards what is made here. It is held for as long as the making takes: not for the main thread. */
    private val making = Any()
    private val diskCache = DiskCache(this.context)
    private var cronet: CronetEngine? = null
    private var mayHaveCronet = true
    private var resolver: Pair<DohServer, SkyDns>? = null

    private val lastEnds = LastEnds()

    private val opens = AtomicInteger()
    private val stillOpen = AtomicInteger()

    /**
     * Gets ready what [source] needs. That is slow, and most of all the first time. Whoever calls this
     * has to close what comes out, also when nobody wants it any more by then.
     *
     * [doh] is the resolver the viewer has chosen, if any, and [diskCacheBytes] the most the disk cache
     * may take: zero for none. A cache that is there already keeps its size.
     *
     * @throws InterceptorGone when nobody knows the source's interceptor any more
     */
    @WorkerThread
    fun open(source: SkySource, doh: DohServer?, diskCacheBytes: Long): SourceNetwork {
        // Now, and not when the first request is due: the app may take a while.
        val fromApp = source.interceptorHandle?.let(::clientOf)
        synchronized(making) {
            val dns = doh?.let(::resolverFor)
            val stack = chooseStack(source, dns != null) { cronet() != null }
            val cookies = SkyCookies()
            val client = lazy { clientForOpen(fromApp ?: ownClient(), source, dns, cookies, dispatcher) }
            val network = SourceNetwork(
                context = context,
                source = source,
                stack = stack,
                cronet = if (stack == NetworkStack.CRONET) cronet?.let { CronetWithCookies(it, cookies) } else null,
                callbacks = callbacks,
                client = client,
                cache = diskCache.get(if (source.isLocal) 0 else diskCacheBytes),
                pauses = newPauses(),
                // Behind an extension it is the app's client, and its connections are the app's.
                isPoolOurs = fromApp == null,
                lastEnds = lastEnds,
                onClose = ::closed,
            )
            opens.incrementAndGet()
            stillOpen.incrementAndGet()
            return network
        }
    }

    /** How many bytes the disk cache holds. */
    @WorkerThread
    fun diskCacheBytes(): Long = synchronized(making) { diskCache.bytes }

    /** Empties the disk cache, also beside a film that plays from it. */
    @WorkerThread
    fun clearDiskCache() = synchronized(making) {
        // Then the index goes at once, with every address in it. An open cache writes that only when it closes.
        if (stillOpen.get() == 0) diskCache.close()
        diskCache.clear()
    }

    private fun closed() {
        val turn = opens.get()
        if (stillOpen.decrementAndGet() == 0) later(IDLE_MS) { letGo(turn) }
    }

    /** Lets go of everything, unless something was opened after open number [turn]. */
    private fun letGo(turn: Int) {
        synchronized(making) {
            if (stillOpen.get() > 0 || opens.get() != turn) return
            diskCache.close()
            try {
                cronet?.shutdown()
                cronet = null
            } catch (_: IllegalStateException) {
                // It is still ending a request, and stays for the next open.
            }
        }
    }

    private fun cronet(): CronetEngine? {
        if (cronet == null && mayHaveCronet) {
            cronet = newCronet(context)
            // What a device lacks now it lacks for as long as the app runs.
            mayHaveCronet = cronet != null
        }
        return cronet
    }

    /**
     * The same one for as long as the viewer's choice is the same. With it streams share their
     * connections, and the next open knows of a dead service already.
     */
    private fun resolverFor(server: DohServer): SkyDns {
        resolver?.let { (known, dns) -> if (known == server) return dns }
        return SkyDns.over(server, systemDns).also { resolver = server to it }
    }

    private fun clientOf(handle: String): OkHttpClient =
        fromApp("client") { SkyPlayerAndroidHooks.clientFor?.invoke(handle) } ?: throw InterceptorGone()

    /** What a hook gives. It may lead into an extension's code, and anything can come out of that. */
    private fun <T : Any> fromApp(what: String, ask: () -> T?): T? = try {
        ask()
    } catch (e: Exception) {
        without(what, e)
    } catch (e: LinkageError) {
        without(what, e)
    }

    companion object {
        /** How long what is shared stays after the last open is closed. CloudStream's number for Cronet. */
        const val IDLE_MS = 60_000L

        // The context in it is the app's, which lives as long as this does.
        @SuppressLint("StaticFieldLeak")
        @Volatile
        private var only: HttpStacks? = null

        /** The one of this process: a folder holds one disk cache, and a device needs one Cronet. */
        fun of(context: Context): HttpStacks =
            only ?: synchronized(this) { only ?: HttpStacks(context).also { only = it } }
    }
}

/**
 * CloudStream's Cronet (`CS3IPlayer.kt:767-799`) with two differences. It has no cache: the engine has a
 * disk cache of its own. And it is Android's, not that of Google's Play services: when those update
 * themselves they end every app that has loaded a module of theirs, also in the middle of a film.
 *
 * Null where Android has none. It does from version 14 on, and on 12 and 13 with later system updates.
 */
@SuppressLint("NewApi") // `isEnabled` asks for the version, which lint can't see.
internal fun buildCronet(context: Context): CronetEngine? = try {
    HttpEngineNativeProvider(context).takeIf { it.isEnabled }?.createBuilder()
        ?.enableHttp2(true)
        ?.enableQuic(true)
        ?.enableBrotli(true)
        ?.enableHttpCache(CronetEngine.Builder.HTTP_CACHE_DISABLED, 0)
        ?.build()
} catch (e: Exception) {
    without("Cronet", e)
} catch (e: LinkageError) {
    without("Cronet", e)
}

/** Only the name of what went wrong: its words may hold an address. */
private fun without(what: String, e: Throwable): Nothing? {
    Log.i(TAG, "No $what: ${e.javaClass.name}")
    return null
}

/** Not on the main thread, where it only waits: ending Cronet and the disk cache takes a while. */
private fun afterwards(delayMs: Long, task: () -> Unit) {
    Handler(Looper.getMainLooper()).postDelayed({ thread(name = "SkyPlayer idle") { task() } }, delayMs)
}
