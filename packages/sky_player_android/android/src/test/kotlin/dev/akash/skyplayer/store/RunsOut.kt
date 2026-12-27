package dev.akash.skyplayer.store

import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.from
import java.io.File
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

internal const val OLD = "/old"
internal const val NEW = "/new"

/** A minute of film at two links. The old one gives the first forty seconds, and then nothing more. */
internal class RunsOut(private val net: NetworkBench, private val bench: PlayerBench) {
    val film = longFilm(clusters = 30)
    val end = film["cluster20"].toInt()
    val hasRunOut = AtomicBoolean(true)

    /** Those of all opens. */
    val films = CopyOnWriteArrayList<StoredFilm>()

    /** What they had when the next one came, which takes it from them. */
    private val had = CopyOnWriteArrayList<FilmStore?>()
    val stores: List<FilmStore?> get() = films.lastOrNull()?.let { had + it.store }.orEmpty()

    /** By so many bytes a film is known. */
    val telling get() = films.last().size.tellingBytes

    fun asked(path: String) = net.origin.askedFor(path).map { it.from() ?: 0 }

    fun open(openId: Long, path: String, startMs: Long? = null) {
        net.origin.on(OLD) {
            val from = it.from() ?: 0
            when {
                !hasRunOut.get() || from >= film["cues"].toInt() -> Origin.part(film.bytes, it).build()
                from < end -> ErrorBench.brokenAt(end, film.bytes, it, pace = 100_000)
                else -> ErrorBench.status(403)
            }
        }
        net.origin.serve(NEW, film.bytes)
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.speed = 20
        bench.tools.outageTimes = ErrorBench.TIMES
        val folder = File(bench.context.cacheDir, StoredFilm.FOLDER)
        bench.tools.newStore = { _, _, _, _, last ->
            films.lastOrNull()?.let { had += it.store }
            StoredFilm(smallStore(film), folder, last).also { films += it }
        }
        bench.player.open(bench.request(openId, startMs, isLocal = false, uri = net.origin.at(path)))
    }
}
