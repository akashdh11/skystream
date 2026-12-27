package dev.akash.cs3test

import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.SearchResponse
import com.lagradost.cloudstream3.TvType
import com.lagradost.cloudstream3.newMovieSearchResponse

/**
 * Searches that take the engine to its limits (CloudStream under the scheduler, plan 2F): "oom" runs out of memory in
 * the call, "oom-thread" on a thread of its own while the call answers at once, and "big" answers 3,000 items with
 * 200-character names.
 */
internal object Limits {
    /** The answer to [query] when it's one of these, else null. */
    fun search(api: MainAPI, query: String): List<SearchResponse>? = when (query) {
        "oom" -> exhaust()
        "oom-thread" -> {
            Thread({ exhaust() }, "SkyStreamTest heap").start()
            emptyList()
        }
        "big" -> List(BIG) { i -> api.newMovieSearchResponse(name(i + 1), "${api.mainUrl}/big/${i + 1}", TvType.Movie) }
        else -> null
    }

    /** Allocates until the heap runs out, never catching the error: an extension that holds on to too much. */
    private fun exhaust(): Nothing {
        val held = ArrayList<ByteArray>()
        while (true) held += ByteArray(1 shl 20)
    }

    /** A numbered name of [NAME_LENGTH] characters, as some sites title theirs. */
    private fun name(n: Int) = ("Big title $n: " + "a long name, as some sites give their titles. ".repeat(5)).take(NAME_LENGTH)

    private const val BIG = 3_000
    private const val NAME_LENGTH = 200
}
