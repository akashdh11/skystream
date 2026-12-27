package dev.akash.cs3engine.android

import dev.akash.cs3engine.video.VideoInterceptors
import okhttp3.OkHttpClient

/**
 * What Android's player needs to fetch a link as its extension wants it fetched, as CloudStream's own player does: a client
 * with the extension's interceptor in it. The engine shares the player's process, so it's made where it's asked for; asking
 * starts no engine and loads no extension. From any thread.
 */
object Cs3Video {
    /**
     * The client for the video whose link has [handle] as its `interceptor` ([VideoInterceptors.clientFor]). Null when the
     * handle is gone: the engine hasn't run since the app started, or the extension was unloaded. An interceptor a player
     * adds goes behind those it has. Keep it for as long as the video is open, and ask again for the next one: the engine
     * puts another shared client in place.
     */
    @JvmStatic
    fun clientFor(handle: String): OkHttpClient? = VideoInterceptors.clientFor(handle)
}
