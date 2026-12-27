package dev.akash.skyplayer.store

import android.net.Uri
import android.util.Log
import dev.akash.skyplayer.errors.Outage
import java.io.Closeable
import java.io.File
import java.io.IOException
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

private const val TAG = "SkyPlayer"

/**
 * The store of one open's film. There is none until the film's server has said how large the film is, and then it is the same
 * for every ExoPlayer of the open. It must be closed with the open, or be the [last] one's for the next: the app may only have
 * another link to the same film.
 */
internal class StoredFilm(
    val size: StoreSize,
    private val folder: File,
    last: StoredFilm? = null,
) : Closeable {
    @Volatile
    var store: FilmStore? = null
        private set

    private var isClosed = false

    /** What the last open has left, as long as nobody knows whether this is the same film. */
    @Volatile
    private var last: FilmStore? = last?.giveAway()

    /** How long the film is, as soon as somebody knows. */
    @Volatile
    var lengthMs = 0L
        set(value) {
            field = value
            store?.lengthMs = value
        }

    /** Null where the device has no room for it after all. Not for the main thread. */
    @Synchronized
    fun make(): FilmStore? {
        forgetLast()
        if (isClosed) return null
        val room = try {
            if (size.isMemory) MemoryRoom(size.slotBytes, size.slots) else FileRoom(folder, size.slotBytes, size.slots)
        } catch (e: IOException) {
            Log.w(TAG, "No store for the film: ${e.javaClass.name}")
            return null
        }
        Log.d(TAG, "The film has a store of ${size.roomBytes shr 20} MiB ${if (size.isMemory) "in memory" else "on the storage"}")
        return FilmStore(room, size).also {
            it.lengthMs = lengthMs
            store = it
        }
    }

    /** What the last open has left, if that was the film that [way] finds at [address]. */
    @Synchronized
    fun ofLast(address: Uri, way: Way): FilmStore? = last?.takeIf { !it.isDoubted && it.isAt(address, way) }?.also(::goOnWith)

    /** Whether the film of the last open was at this [address], and nobody knows whether it still is. */
    @Synchronized
    fun doubtsLast(address: Uri, way: Way): Boolean = last?.run { isDoubted && isAt(address, way) } ?: false

    /** Whether the server says by its [headers] that another file lies at that address by now. */
    @Synchronized
    fun hasLastChanged(headers: Map<String, List<String>>): Boolean = last?.hasChanged(headers) ?: false

    /** Whether it may have been the film that another address has now, and which has so many [bytes]. */
    @Synchronized
    fun mayBeLast(bytes: Long): Boolean = last?.filmBytes == bytes

    /** What the last open has left, if that film was as large and has these [first] bytes. */
    @Synchronized
    fun ofLast(first: ByteArray): FilmStore? {
        val had = ByteArray(first.size)
        return last?.takeIf {
            val count = it.peek(0, had, 0, had.size)
            count >= size.leastTellingBytes && first.copyOf(count).contentEquals(had.copyOf(count))
        }?.also(::goOnWith)
    }

    private fun goOnWith(store: FilmStore) {
        Log.d(TAG, "It is the film of the last open")
        store.wants(size)
        store.isDoubted = false
        last = null
        this.store = store
    }

    /** It is another film. */
    @Synchronized
    fun forgetLast() {
        last?.close()
        last = null
    }

    /** What another link has to show: see [FilmStore.piece]. */
    fun piece(): FilmStore.Piece? = store?.piece(size.tellingBytes, size.leastTellingBytes)

    /** How much of the film is here that Media3 hasn't read. */
    val aheadMs: Long get() = store?.aheadMs ?: 0

    /** Whether there is any such. For any thread, and whoever asks may hold a lock. */
    val hasMore: Boolean get() = store?.hasMore ?: false

    /** How much memory it has now, with what the last open has left. */
    val heldBytes: Long get() = (store?.heldBytes ?: 0) + (last?.heldBytes ?: 0)

    // From here on for any thread, also the main one: whatever may have to wait goes to another, one after the other.

    /** Somebody presses play, or is back. */
    fun goOn() = aside.execute { store?.goOn() }

    /** See [FilmStore.askAnew]. */
    fun askAnew() = aside.execute { store?.askAnew() }

    /** Nobody may come back for hours. What lies on the storage stays, and memory goes. */
    fun rest() {
        val store = store
        // When it comes to that, somebody may be back already.
        val who = store?.reader ?: 0
        aside.execute {
            if (last?.isMemory == true) forgetLast()
            if (store == null) return@execute
            if (!store.isMemory) return@execute store.sleep(who)
            if (store.closeFor(who)) synchronized(this) { if (this.store === store) this.store = null }
        }
    }

    /** The next one has what is here from now on. Whoever still loads for this one comes late: they find nothing, and make nothing. */
    @Synchronized
    private fun giveAway(): FilmStore? = (store ?: last).also {
        isClosed = true
        store = null
        last = null
    }

    /**
     * The film was closed, and what is here goes into another one of these for a later open. Null: there is nothing, or it
     * takes memory, and then it is to go.
     */
    @Synchronized
    fun handOver(): StoredFilm? {
        val film = (store ?: last)?.takeIf { !it.isMemory } ?: return null
        film.isDoubted = true
        aside.execute { film.leave(null) }
        return StoredFilm(size, folder, last = this)
    }

    /** How much of the storage it takes. */
    val diskBytes: Long get() = (store ?: last)?.diskBytes ?: 0

    /** The open with this [outage] is over, and the next one may be of the same film. */
    fun leave(outage: Outage) {
        // The next one may have it by then.
        val had = store
        aside.execute { (had ?: store)?.leave(outage) }
    }

    /** Memory is short. Tells whether there was any to give back. */
    fun giveBack(): Boolean {
        if (last?.isMemory != true) return store?.run { isMemory && halve() } ?: false
        aside.execute(::forgetLast)
        return true
    }

    @Synchronized
    override fun close() {
        isClosed = true
        forgetLast()
        store?.close()
    }

    companion object {
        /** One thread for all films, which ends when there was nothing to do for a while. */
        private val aside = ThreadPoolExecutor(1, 1, 15, TimeUnit.SECONDS, LinkedBlockingQueue()) {
            Thread(it, "SkyPlayer:store")
        }.apply { allowCoreThreadTimeOut(true) }

        /** In the app's cache folder. */
        const val FOLDER = "sky_player_film"
    }
}
