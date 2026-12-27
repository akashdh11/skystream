package dev.akash.cs3engine.video

import com.lagradost.cloudstream3.app
import dev.akash.cs3engine.host.ClearanceInterceptor
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import java.io.File
import java.util.concurrent.TimeUnit
import kotlin.random.Random

/**
 * The interceptors extensions gave for their videos' requests (CloudStream's `MainAPI.getVideoInterceptor`), each under a
 * handle the app carries with the link: `cs3:<run>.<n>`. The run is new at each start of the engine, so a handle from
 * before a restart names nothing, rather than another link's interceptor.
 *
 * Safe from any thread and never waits on an extension: Android's player asks on the main thread.
 */
object VideoInterceptors {
    /**
     * The most that are kept: past it, the one used longest ago goes. Several answers' worth, since a film played from
     * one long request may not use its handle again for an hour.
     */
    const val MAX = 1024

    /** An interceptor, and the path of the extension whose provider gave it: what tells extensions apart in the engine. */
    private class Held(val interceptor: Interceptor, val plugin: String?)

    private val run = Random.nextInt().toHexString()
    private var last = 0L

    /** By handle, the one used longest ago first. */
    private val held = LinkedHashMap<String, Held>(16, 0.75f, true)

    /** Keeps [interceptor], which a provider of [plugin]'s gave, and answers its handle: a new one each time. */
    @Synchronized
    fun register(interceptor: Interceptor, plugin: File?): String {
        val handle = "cs3:$run.${++last}"
        held[handle] = Held(interceptor, plugin?.absolutePath)
        if (held.size > MAX) held.remove(held.keys.first())
        return handle
    }

    /** The interceptor [handle] names, or null when nobody knows it (any more). */
    @Synchronized
    fun interceptorFor(handle: String): Interceptor? = held[handle]?.interceptor

    /**
     * The client that fetches [handle]'s video as its extension wants it fetched, or null when nobody knows the handle (any
     * more). It's CloudStream's shared client as it is now, so ask again for each video, with the extension's interceptor
     * in front of all that one has: the extension sees each request once, as in CloudStream, whatever a site's check takes
     * behind it. In front of both, [ClearanceInterceptor.ForVideo] only marks the call.
     *
     * Every player needs these two, whatever an extension gave the shared client: no cache, where a film's segments would
     * push out all else and fill the disk; and no limit on a whole call, for a film may take its time. The other timeouts are
     * the shared client's. [VideoEndpoint] reads with its own, and adds the way out through the app's outlet: Android's
     * player has no outlet to wait for.
     */
    fun clientFor(handle: String): OkHttpClient? = builderFor(handle)?.build()

    /** [clientFor], for one who adds to it. */
    internal fun builderFor(handle: String): OkHttpClient.Builder? {
        val interceptor = interceptorFor(handle) ?: return null
        val client = app.baseClient.newBuilder().cache(null).callTimeout(0, TimeUnit.MILLISECONDS)
        client.interceptors().addAll(0, listOf(ClearanceInterceptor.ForVideo, interceptor))
        return client
    }

    /** The extension whose provider gave [handle]'s interceptor. */
    @Synchronized
    fun pluginOf(handle: String): File? = held[handle]?.plugin?.let(::File)

    /** Whether [handle] still names an interceptor. Asking isn't using it. */
    @Synchronized
    fun knows(handle: String): Boolean = handle in held

    /** Drops every handle of [plugin]'s, an extension that goes: they would keep its code in memory. */
    @Synchronized
    fun forget(plugin: File) {
        val path = plugin.absolutePath
        held.values.removeAll { it.plugin == path }
    }

    /** Drops them all. The numbers go on: no handle ever names a second interceptor. */
    @Synchronized
    fun clear() = held.clear()
}
