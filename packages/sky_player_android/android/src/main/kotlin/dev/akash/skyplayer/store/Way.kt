package dev.akash.skyplayer.store

import android.net.Uri
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.errors.Outage

/** How a [FilmStore] gets to the film's server. Each ExoPlayer has its own, and those of one open have one [outage]. */
internal class Way(
    private val sources: DataSource.Factory,
    /** Says what is done about an error of [sources]. */
    val outage: Outage,
    /** Ends the request that runs, from any thread. A connection that is silent wouldn't notice otherwise. */
    val hangUp: () -> Unit = {},
    /** Whether the server is known to send the film from its start, whatever is asked for. */
    val sendsWhole: () -> Boolean = { false },
    /** Told when the store has all that it wants for now, and when it goes on. */
    val onRest: (rests: Boolean) -> Unit = {},
    /** The app's interceptor that all goes through, by its handle. */
    val interceptor: String? = null,
    /** Lets go of what the disk cache has from an address: another file lies there now. */
    val forgets: (Uri) -> Unit = {},
) {
    /** Media3's, which hear of all that comes. */
    private val listeners = mutableSetOf<TransferListener>()

    fun tells(listener: TransferListener) {
        synchronized(listeners) { listeners += listener }
    }

    fun source(): DataSource = sources.createDataSource().also {
        synchronized(listeners) { listeners.forEach(it::addTransferListener) }
    }
}
