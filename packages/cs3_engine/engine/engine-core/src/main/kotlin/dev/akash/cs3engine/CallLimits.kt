package dev.akash.cs3engine

import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.APIHolder.unixTimeMS
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.Collections
import java.util.WeakHashMap

/** How long an extension's code may take over a call: the engine's own limit, or the one the extension names. */
internal object CallLimits {
    /** The least and the most an extension's own limit counts for: the app itself waits no longer in the background. */
    const val LEAST_MS = 5_000L
    const val MOST_MS = 90_000L

    /** [own], an extension's `...TimeoutMs`, within reason; null when it names none, or can't say. */
    fun own(own: () -> Long?): Long? = runCatching(own).getOrNull()?.coerceIn(LEAST_MS, MOST_MS)
}

/**
 * The turns of the providers whose site bears no more than one home request at a time (CloudStream's
 * `sequentialMainPage`), and the pauses a provider wants between them (`sequentialMainPageDelay`; between later pages,
 * `sequentialMainPageScrollDelay`). The app asks for a home's sections apart, and side by side: here they queue.
 */
internal class HomeTurns(private val now: () -> Long = { System.nanoTime() / 1_000_000 }) {
    private class Turn {
        val lock = Mutex()

        /** When its last request ended; null before the first. */
        var last: Long? = null
    }

    // By provider, weakly: an unloaded extension leaves the memory.
    private val turns = Collections.synchronizedMap(WeakHashMap<MainAPI, Turn>())

    /** Runs [call], a request for page [page] of [api]'s home, once it's its turn. */
    suspend fun <T> take(api: MainAPI, page: Int, call: suspend () -> T): T {
        val pause = if (page > 1) api.sequentialMainPageScrollDelay else api.sequentialMainPageDelay
        if (!api.sequentialMainPage && (page == 1 || pause <= 0)) return asked(api, call)
        // Not getOrPut: a home's first requests come at once, and would each make a turn of their own.
        val turn = turns.computeIfAbsent(api) { Turn() }
        return turn.lock.withLock {
            turn.last?.let { last -> delay((last + pause.coerceIn(0, MOST_PAUSE_MS) - now()).coerceAtLeast(0)) }
            try {
                asked(api, call)
            } finally {
                turn.last = now()
            }
        }
    }

    /** As CloudStream notes each home request, where an extension can read it. */
    private suspend fun <T> asked(api: MainAPI, call: suspend () -> T): T {
        api.lastHomepageRequest = unixTimeMS
        return call()
    }

    private companion object {
        /** The longest pause a provider gets: a home is waited for. */
        const val MOST_PAUSE_MS = 10_000L
    }
}
