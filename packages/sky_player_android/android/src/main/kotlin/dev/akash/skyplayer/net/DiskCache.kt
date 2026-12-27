package dev.akash.skyplayer.net

import android.content.Context
import android.util.Log
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import java.io.File

/**
 * The engine's one cache on disk, for the media of finished streams. Whatever goes wrong with it, a
 * stream plays without.
 *
 * All of it is slow, and for one thread at a time. [HttpStacks] sees to both.
 */
internal class DiskCache(private val context: Context) {
    private val folder by lazy { File(context.cacheDir, FOLDER) }
    private var isWiped = false
    private var made: Made? = null

    private class Made(val cache: SimpleCache, val database: StandaloneDatabaseProvider) {
        fun close() {
            cache.release()
            database.close()
        }
    }

    /**
     * The cache, made for [bytes] if there is none yet, and for no more than [MOST_BYTES]: who allows more has a film
     * in mind that a store of its own keeps, while this one outlives the film. Null for zero bytes, and where none can
     * be made.
     */
    fun get(bytes: Long): Cache? {
        if (!isWiped) wipe()
        if (bytes <= 0) return null
        return (made ?: make(bytes).also { made = it })?.cache
    }

    /** How many bytes it holds on the disk. What the last run of the app left there counts too. */
    val bytes: Long get() = made?.cache?.cacheSpace ?: folder.walk().filter(File::isFile).sumOf(File::length)

    /** Empties it. A film that plays from it goes on, and fetches again what it still needs. */
    fun clear() {
        val cache = made?.cache ?: return wipe()
        for (film in cache.keys) cache.removeResource(film)
    }

    /** Lets go of it. What is on the disk stays there for the next one of this run. */
    fun close() {
        made?.close()
        made = null
    }

    /**
     * Clears what lies there while there is no cache. An app's first open does it with what its last run left,
     * also when it makes none. The index holds every address in full, and stays when Android clears the folder
     * by itself.
     */
    private fun wipe() {
        isWiped = true
        folder.deleteRecursively()
        context.deleteDatabase(StandaloneDatabaseProvider.DATABASE_NAME)
    }

    private fun make(bytes: Long): Made? {
        val database = StandaloneDatabaseProvider(context)
        var cache: SimpleCache? = null
        try {
            cache = SimpleCache(folder, LeastRecentlyUsedCacheEvictor(minOf(bytes, MOST_BYTES)), database)
            // It reads its folder on a thread of its own, and keeps what went wrong there to itself.
            cache.checkInitialization()
            return Made(cache, database)
        } catch (e: Exception) {
            Log.w(TAG, "No disk cache: ${e.javaClass.name}")
            cache?.release()
            database.close()
            return null
        }
    }

    companion object {
        const val FOLDER = "sky_player_media"
        const val MOST_BYTES = 256L * 1024 * 1024
        private const val TAG = "SkyPlayer"
    }
}
