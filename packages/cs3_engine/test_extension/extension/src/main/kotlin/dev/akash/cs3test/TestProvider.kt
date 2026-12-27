package dev.akash.cs3test

import com.lagradost.cloudstream3.HomePageResponse
import com.lagradost.cloudstream3.LoadResponse
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.MainPageRequest
import com.lagradost.cloudstream3.SearchResponse
import com.lagradost.cloudstream3.SubtitleFile
import com.lagradost.cloudstream3.TvType
import com.lagradost.cloudstream3.app
import com.lagradost.cloudstream3.mainPageOf
import com.lagradost.cloudstream3.newHomePageResponse
import com.lagradost.cloudstream3.newMovieLoadResponse
import com.lagradost.cloudstream3.newMovieSearchResponse
import com.lagradost.cloudstream3.utils.ExtractorLink
import com.lagradost.cloudstream3.utils.ExtractorLinkType
import com.lagradost.cloudstream3.utils.newExtractorLink
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor

/**
 * A provider with one film: the tests count providers, and its calls show the extension's own windows as real
 * ones do: a support pop-up from the home page, a bot check of its own from search, a choice from its links; and
 * pages: a promotion from Home's second page, and a check the person waits on as a title opens (a URL ending
 * `#verify`); a game, Play opening it full screen (Phase 7c): `/game/stuck` swallows Back, `/game/dialogs` takes its
 * page's dialogs, `/game/appdialogs` leaves them to the app; Home's fourth page, what the game's page saw;
 * `/anime/rich`, a title with everything CloudStream's details page shows (CloudStream details, Part 1); and searches
 * that take the engine to its limits ([Limits]: "oom", "oom-thread" and "big"). For the player's tests on devices (plan
 * NP-05): links whose data is an http address ending `#fetch`, which is fetched and, when it answers 200, is the one
 * link, or ending `#lookup`, whose one link says in its name how long looking up 100 names under its host took; and a
 * video interceptor for links under a folder `signed`, which signs each request.
 */
class TestProvider(private val title: String) : MainAPI() {
    override var name = title
    override var mainUrl = "https://skystream.invalid"
    override val supportedTypes = setOf(TvType.Movie)
    override val hasMainPage = true
    override val mainPage = mainPageOf("$mainUrl/featured" to "Featured")

    override suspend fun getMainPage(page: Int, request: MainPageRequest): HomePageResponse {
        // The game's state, for the tests (Phase 7c): no window of its own.
        if (page == 3) return newHomePageResponse("Game", listOf(newMovieSearchResponse("Game: ${Game.state()}", "$mainUrl/game/1", TvType.Movie)), false)
        // What the last game's page saw (Phase 7c part 2): its file, its answers, its dialogs.
        if (page == 4) return newHomePageResponse("Report", listOf(newMovieSearchResponse("Report: ${Game.report()}", "$mainUrl/game/1", TvType.Movie)), false)
        if (page == 2) Pages.promo() else Popups.support()
        return newHomePageResponse(request.name, listOf(newMovieSearchResponse("Test Movie", "$mainUrl/movie/1", TvType.Movie)), false)
    }

    override suspend fun search(query: String): List<SearchResponse>? {
        Limits.search(this, query)?.let { return it }
        if (query.contains("game", ignoreCase = true)) return listOf(newMovieSearchResponse("Test Game", "$mainUrl/game/1", TvType.Movie))
        Popups.check()
        return emptyList()
    }

    override suspend fun load(url: String): LoadResponse {
        if (url.endsWith("/anime/rich")) return Rich.title(this, url)
        if (url.contains("/game/")) return newMovieLoadResponse("Test Game", url, TvType.Movie, url)
        if (url.endsWith("#verify")) Pages.verify()
        return newMovieLoadResponse("Test Movie", url, TvType.Movie, "$mainUrl/play/1")
    }

    override suspend fun loadLinks(
        data: String,
        isCasting: Boolean,
        subtitleCallback: (SubtitleFile) -> Unit,
        callback: (ExtractorLink) -> Unit,
    ): Boolean {
        if (data.contains("/game/")) {
            val dialogs = when {
                data.endsWith("/appdialogs") -> Game.Dialogs.LEFT
                data.endsWith("/dialogs") -> Game.Dialogs.TAKEN
                else -> Game.Dialogs.NONE
            }
            Game.play(stuck = data.endsWith("/stuck"), dialogs = dialogs)
            return false
        }
        if (data.startsWith("http") && data.endsWith("#fetch")) {
            // Through CloudStream's client, as an extension reads its site: with the engine's bot checks and its DNS.
            val address = data.removeSuffix("#fetch")
            if (app.get(address).okhttpResponse.use { it.code } != 200) return false
            callback(newExtractorLink(name, "Fetched", address))
            return true
        }
        if (data.startsWith("http") && data.endsWith("#lookup")) {
            val address = data.removeSuffix("#lookup")
            callback(newExtractorLink(name, lookups(address.toHttpUrl().host), address))
            return true
        }
        val server = Popups.chooseServer() ?: return false
        callback(newExtractorLink(name, "Server $server", "$mainUrl/video/server-$server.m3u8", ExtractorLinkType.M3U8))
        return true
    }

    /**
     * How long CloudStream's client takes to find a host it hasn't asked for yet: the median and the worst of 100 names
     * under [host], one after the other. Each run has names of its own, because the engine remembers one for a minute.
     * A name nobody finds fails the link: a time with the system's DNS in it would say nothing.
     */
    private fun lookups(host: String): String {
        val run = System.nanoTime()
        val took = List(100) { n ->
            val start = System.nanoTime()
            app.baseClient.dns.lookup("$n-$run.$host")
            System.nanoTime() - start
        }.sorted()
        return "100 lookups: median ${took[50] / 1000} us, worst ${took.last() / 1000} us"
    }

    override fun getVideoInterceptor(extractorLink: ExtractorLink): Interceptor? {
        val folders = extractorLink.url.toHttpUrlOrNull()?.pathSegments.orEmpty().dropLast(1)
        if ("signed" !in folders) return null
        return Interceptor { it.proceed(it.request().newBuilder().header("X-Sky-Signature", "signed").build()) }
    }
}
