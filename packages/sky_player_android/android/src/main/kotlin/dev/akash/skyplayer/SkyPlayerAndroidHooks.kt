package dev.akash.skyplayer

import okhttp3.OkHttpClient

/** What the app gives this engine, set once before the first player. */
object SkyPlayerAndroidHooks {
    /**
     * The client that fetches a source as the extension of its link wants it fetched, by the handle in the
     * source: with the extension's interceptor, and whatever the app puts around it. The engine builds its own
     * on it. Null means that the extension is gone. The source then fails as expired: without its interceptor it
     * would send wrong requests.
     *
     * Asked on a worker thread once for each open, and may take its time. A source without a handle doesn't ask.
     */
    @Volatile
    var clientFor: ((handle: String) -> OkHttpClient?)? = null
}
