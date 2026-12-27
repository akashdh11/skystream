package dev.akash.skyplayer.store

import dev.akash.skyplayer.MainClock

/** Whoever has left a film for a look at something else is back by then. */
internal const val KEEPS_CLOSED_MS = 600_000L
private const val LOOK_MS = 60_000L

/**
 * What is loaded of the film that was closed last, at rest, for whoever opens that film again. There is one for all players:
 * the app lets go of a player with its page, and the next page has another. Nothing here takes memory, so a TV keeps nothing.
 */
internal class KeptFilm(private val time: MainClock, private val freeStorageBytes: () -> Long) {
    private var film: StoredFilm? = null
    private var sinceMs = 0L

    /** Whoever has opened a film last, until they are closed. */
    private var opener: Any? = null
    private val look = Runnable(::looks)

    /** How much of the storage it takes. */
    val diskBytes: Long @Synchronized get() = film?.diskBytes ?: 0

    /** The [opener] opens a film. It may be this one, and if it isn't they close this one. */
    @Synchronized
    fun take(opener: Any): StoredFilm? {
        this.opener = opener
        looks()
        time.cancel(look)
        return film.also { film = null }
    }

    /** The [closer] is closed, and leaves [film]. That goes if somebody else has opened one since. */
    @Synchronized
    fun keep(film: StoredFilm?, closer: Any) {
        val isLast = opener === closer
        if (isLast) opener = null
        if (film == null) return
        val rests = (if (isLast) film.handOver() else null) ?: return film.close()
        forget()
        this.film = rests
        sinceMs = time.nowMs
        looks()
    }

    /** The clock of [MainClock.later] stands still while the device sleeps. And Android can't clear a file that has no name any more. */
    @Synchronized
    private fun looks() {
        time.cancel(look)
        if (film == null) return
        if (time.nowMs - sinceMs >= KEEPS_CLOSED_MS || freeStorageBytes() < LEAST_FREE_BYTES) forget() else time.later(LOOK_MS, look)
    }

    /** For any thread. */
    @Synchronized
    fun forget() {
        time.cancel(look)
        film?.close()
        film = null
    }
}
