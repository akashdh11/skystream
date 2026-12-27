package dev.akash.skyplayer

import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.media3.common.C
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.net.NewWay
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.store.StoredFilm
import java.io.InterruptedIOException
import kotlin.concurrent.thread

private const val TAG = "SkyPlayer"

/** The contract allows ten seconds. */
private const val MOST_MS = 9_500L

/**
 * Another link to the [film] that is open. It has to show that it leads to the same: its server names the same size, and a
 * piece in front of what is missing is alike. Then the film goes on behind that piece, over the very connection that has
 * shown it. The player hears of nothing, and neither does the viewer.
 *
 * Whatever goes wrong ends it without a word, and the film has the link it had. All of it is for the main thread but what
 * it does on its own.
 */
internal class NewLink(
    private val source: SkySource,
    private val film: StoredFilm,
    private val outage: Outage,
    /** Not for the main thread. */
    private val openNetwork: () -> SourceNetwork,
    private val newWay: (SourceNetwork) -> NewWay,
    /** The film goes on from here. */
    private val onTaken: (SourceNetwork) -> Unit,
    private val answer: (Boolean) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private val tooLate = Runnable(::end)

    @Volatile
    private var isOver = false

    @Volatile
    private var network: SourceNetwork? = null
    private var worker: Thread? = null

    /** What has shown that it leads to the same film, and up to where it has given that. */
    private class Same(val new: NewWay, val place: Long)

    fun begin() {
        outage.holds(true)
        main.postDelayed(tooLate, MOST_MS)
        worker = thread(name = "SkyPlayer link") {
            val same = runCatching(::tries).onFailure { Log.d(TAG, "Another link has failed: ${it.javaClass.name}") }
            main.post { concluded(same.getOrNull()) }
        }
    }

    /** Null: it leads to something else. */
    private fun tries(): Same? {
        val network = openNetwork().also { network = it }
        // Whoever ends this has found nothing to hang up on.
        if (isOver) throw InterruptedIOException()
        val piece = film.piece() ?: return null
        val filmBytes = film.store?.filmBytes ?: return null
        val new = newWay(network)
        var isSame = false
        try {
            val spec = DataSpec(Uri.parse(source.uri), piece.place, C.LENGTH_UNSET.toLong())
            val (bytes, length) = new.first.tries(spec, piece.bytes.size)
            isSame = piece.place + length == filmBytes && bytes.contentEquals(piece.bytes)
        } finally {
            if (!isSame) DataSourceUtil.closeQuietly(new.first)
        }
        return if (isSame) Same(new, piece.end) else null
    }

    private fun concluded(same: Same?) {
        val network = network
        val isTaken = !isOver && same != null && takes(same)
        if (!isTaken) {
            // Its connection is closed elsewhere: that may take a moment.
            if (same != null) thread(name = "SkyPlayer link") { DataSourceUtil.closeQuietly(same.new.first) }
            network?.close()
        } else {
            onTaken(network!!)
        }
        if (!isOver) concludes(isTaken)
    }

    private fun takes(same: Same): Boolean {
        val store = film.store ?: return false
        same.new.isTaken = true
        if (!store.goOnFrom(Uri.parse(source.uri), same.new.way, same.new.first, same.place)) return false
        outage.goesOnFrom(source.uri, same.place)
        return true
    }

    private fun concludes(isTaken: Boolean) {
        isOver = true
        main.removeCallbacks(tooLate)
        outage.holds(false)
        answer(isTaken)
    }

    /** It took too long, or something else is wanted by now. */
    fun end() {
        if (isOver) return
        concludes(false)
        worker?.interrupt()
        network?.filmCalls?.cancel()
    }
}
