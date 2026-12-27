package dev.akash.testplugins

import android.content.Context
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.SubtitleFile
import com.lagradost.cloudstream3.plugins.Plugin
import com.lagradost.cloudstream3.utils.ExtractorLink
import com.lagradost.cloudstream3.utils.newExtractorLink
import kotlinx.coroutines.awaitCancellation
import okhttp3.Interceptor
import java.util.Collections
import java.util.concurrent.CountDownLatch

/** A plugin with one provider, [InterceptorApi]. Two files of it are two extensions with a provider of one name, like forks. */
class InterceptorPlugin : Plugin() {
    override fun load(context: Context) {
        val api = InterceptorApi("Test interceptors")
        loaded += api
        registerMainAPI(api)
    }

    companion object {
        /** Each load's provider, in the order they loaded. */
        @JvmStatic
        val loaded: MutableList<InterceptorApi> = Collections.synchronizedList(mutableListOf())
    }
}

/** Another extension, its provider under a name of its own: the one "other" links of [InterceptorApi] name. */
class OtherInterceptorPlugin : Plugin() {
    override fun load(context: Context) {
        val api = InterceptorApi("Test other interceptors")
        loaded = api
        registerMainAPI(api)
    }

    companion object {
        /** Its last load's provider. */
        @JvmStatic
        var loaded: InterceptorApi? = null
    }
}

/**
 * Its links are the words of a call's data, one each, named by it. The word says what the link is: "plain" goes over
 * http and "magnet" is a magnet, "elsewhere" is from a server no provider is named for, and "other" from
 * [OtherInterceptorPlugin]'s provider; and what comes when the provider is asked for its interceptor: "none" has none,
 * "throws" fails, "oom" runs out of memory, "hangs" blocks its thread until [release], "marks" and "marksnone" set a header
 * on the link, and that last one has none; any other has [interceptor]. Two words are no links: at "stalls" the call goes
 * on for ever, and at "fails" it fails.
 */
class InterceptorApi(override var name: String) : MainAPI() {
    override var mainUrl = "https://skystream.invalid"

    val interceptor = Interceptor { chain -> chain.proceed(chain.request()) }

    /** The links it was asked about, by name, in their order. */
    val asked: MutableList<String> = Collections.synchronizedList(mutableListOf())

    /** Counted when a "hangs" link blocks. */
    val hanging = CountDownLatch(1)

    /** What it blocks on: its thread, which giving up on it doesn't reach. */
    val release = CountDownLatch(1)

    /** Counted as it answers after all. */
    val answered = CountDownLatch(1)

    override suspend fun loadLinks(
        data: String,
        isCasting: Boolean,
        subtitleCallback: (SubtitleFile) -> Unit,
        callback: (ExtractorLink) -> Unit,
    ): Boolean {
        for (word in data.split(' ')) {
            if (word == "stalls") awaitCancellation()
            if (word == "fails") throw IllegalStateException("no more links")
            callback(
                when (word) {
                    "plain" -> newExtractorLink(name, word, "http://skystream.invalid/$word.m3u8")
                    "magnet" -> newExtractorLink(name, word, "magnet:?xt=urn:btih:skystream")
                    "elsewhere" -> newExtractorLink("Some server", word, "$mainUrl/$word.m3u8")
                    "other" -> newExtractorLink("Test other interceptors", word, "$mainUrl/$word.m3u8")
                    else -> newExtractorLink(name, word, "$mainUrl/$word.m3u8")
                },
            )
        }
        return true
    }

    override fun getVideoInterceptor(extractorLink: ExtractorLink): Interceptor? {
        asked += extractorLink.name
        when (extractorLink.name) {
            "none" -> return null
            "throws" -> throw IllegalStateException("nothing for ${extractorLink.url}")
            "oom" -> throw OutOfMemoryError("Java heap space")
            "marks" -> extractorLink.headers = mapOf("X-Asked" to "yes")
            "marksnone" -> {
                extractorLink.headers = mapOf("X-Asked" to "yes")
                return null
            }
            "hangs" -> {
                hanging.countDown()
                release.await()
                answered.countDown()
            }
        }
        return interceptor
    }
}
