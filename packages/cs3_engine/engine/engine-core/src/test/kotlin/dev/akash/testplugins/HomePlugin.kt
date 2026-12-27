package dev.akash.testplugins

import android.content.Context
import com.lagradost.cloudstream3.HomePageList
import com.lagradost.cloudstream3.HomePageResponse
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.MainPageRequest
import com.lagradost.cloudstream3.mainPage
import com.lagradost.cloudstream3.newHomePageResponse
import com.lagradost.cloudstream3.newMovieSearchResponse
import com.lagradost.cloudstream3.plugins.Plugin
import kotlinx.coroutines.delay
import java.util.Collections
import java.util.concurrent.atomic.AtomicInteger

/** A plugin with three providers, [HomeApi], [PagedHomeApi] and [SequentialHomeApi]. */
class HomePlugin : Plugin() {
    override fun load(context: Context) {
        registerMainAPI(HomeApi())
        registerMainAPI(PagedHomeApi())
        registerMainAPI(SequentialHomeApi())
    }
}

/**
 * Its home has two pages, one the app asks for with wide pictures and one without. Both answer with the same two lists,
 * one of wide pictures and one of ordinary ones: what a page is asked for with doesn't say what comes.
 */
class HomeApi : MainAPI() {
    override var name = "Test home"
    override var mainUrl = "https://skystream.invalid"
    override val hasMainPage = true
    override val mainPage = listOf(
        mainPage("$mainUrl/posters", "Asked for ordinary ones"),
        mainPage("$mainUrl/stills", "Asked for wide ones", horizontalImages = true),
    )

    override suspend fun getMainPage(page: Int, request: MainPageRequest): HomePageResponse {
        val films = listOf(newMovieSearchResponse("A film", "$mainUrl/film"))
        return newHomePageResponse(
            listOf(HomePageList("Wide", films, isHorizontalImages = true), HomePageList("Ordinary", films)),
        )
    }
}

/** Its home goes on past the first page: "Latest" has three pages, "Popular" two. A title carries its page's number. */
class PagedHomeApi : MainAPI() {
    override var name = "Test paged home"
    override var mainUrl = "https://skystream.invalid"
    override val hasMainPage = true
    override val mainPage = listOf(mainPage("latest", "Latest"), mainPage("popular", "Popular"))

    override suspend fun getMainPage(page: Int, request: MainPageRequest): HomePageResponse {
        val films = listOf(newMovieSearchResponse("${request.name} $page", "$mainUrl/${request.data}/$page"))
        return newHomePageResponse(request.name, films, hasNext = page < if (request.name == "Latest") 3 else 2)
    }
}

/** Its site bears one home request at a time. It counts how many ran at once at most, and takes another name when told to. */
class SequentialHomeApi : MainAPI() {
    override var name = "Test sequential home"
    override var mainUrl = "https://skystream.invalid"
    override val hasMainPage = true
    override var sequentialMainPage = true
    override var sequentialMainPageDelay = 60L
    override val mainPage = listOf(mainPage("a", "A"), mainPage("b", "B"), mainPage("c", "C"))

    override suspend fun getMainPage(page: Int, request: MainPageRequest): HomePageResponse {
        most.accumulateAndGet(running.incrementAndGet(), ::maxOf)
        starts += System.nanoTime() / 1_000_000
        delay(30)
        running.decrementAndGet()
        if (request.name == "C") name = "Another name"
        return newHomePageResponse(request.name, listOf(newMovieSearchResponse("A film", "$mainUrl/film")))
    }

    companion object {
        val running = AtomicInteger()
        val most = AtomicInteger()
        val starts: MutableList<Long> = Collections.synchronizedList(mutableListOf())
    }
}
