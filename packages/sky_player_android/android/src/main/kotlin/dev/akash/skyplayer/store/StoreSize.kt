package dev.akash.skyplayer.store

import dev.akash.skyplayer.pigeon.BudgetMessage

private const val MIB = 1L shl 20
private const val GIB = 1L shl 30

/** With less than that free on the storage, or for less than that of a film, no file is made. */
internal const val LEAST_FREE_BYTES = 2 * GIB
private const val LEAST_ON_DISK = 32 * MIB

/** The store takes no more than this share of what is free. */
private const val SHARE_OF_FREE = 20

/** One part in so many on the storage is for the film's beginning, and as much for its end. */
private const val EDGE_SHARE = 64

/** By how much Android has to have more free memory than the store takes. */
private const val FREE_TIMES = 4

/** What a device has and is, as far as the store has to know. */
internal class StorePlace(
    val isTv: Boolean,
    val deviceBytes: Long,
    val freeMemoryBytes: Long,
    val freeStorageBytes: Long,
)

/** How much of a film a [FilmStore] has, and where. */
internal data class StoreSize(
    /** In memory outside the Java heap, or else on the storage. */
    val isMemory: Boolean,
    /** All of it, in slots of that size. */
    val roomBytes: Long,
    val slotBytes: Int,
    /** The film's beginning and its end, which stay. */
    val headBytes: Long,
    val tailBytes: Long,
    /** How much of the film is to lie ahead of the picture, and how much of it Media3 holds itself at the most. */
    val aheadMs: Long,
    val media3Bytes: Long,
    /** A smaller film Media3 holds by itself. */
    val leastFilmBytes: Long = 8 * MIB,
) {
    val slots get() = (roomBytes / slotBytes).toInt()

    /** So many bytes, and the film's size, tell whether another address leads to the same film. No two begin alike. */
    val tellingBytes get() = minOf(64 shl 10, slotBytes)

    /** Whoever was in the middle of a film may have left no more of its beginning than came at once. That is enough. */
    val leastTellingBytes get() = minOf(4 shl 10, slotBytes)

    /** So much lies ahead even where Media3 holds enough by itself. */
    val leastBytes get() = 8 * MIB

    /** One part in so many lies behind whoever reads. */
    val behindShare get() = if (isMemory) 8 else 3
}

/**
 * How large the store of a film may be, or null for none. A television's storage is small and wears out, so there it is
 * memory, and so it is where a phone's storage is nearly full. For how long and on how much of the storage the app has
 * said ([asked]).
 */
internal fun storeSizeOf(asked: BudgetMessage, media3Bytes: Long, place: StorePlace): StoreSize? {
    val onDisk = if (place.isTv || place.freeStorageBytes < LEAST_FREE_BYTES) 0
    else minOf(asked.diskCacheBytes, place.freeStorageBytes / SHARE_OF_FREE)
    if (onDisk >= LEAST_ON_DISK) return StoreSize(
        isMemory = false,
        roomBytes = onDisk,
        slotBytes = MIB.toInt(),
        // The index of a long film in MP4 has several of them, and lies at one of the two.
        headBytes = (onDisk / EDGE_SHARE / MIB * MIB).coerceIn(2 * MIB, 16 * MIB),
        tailBytes = (onDisk / EDGE_SHARE / MIB * MIB).coerceIn(4 * MIB, 16 * MIB),
        aheadMs = asked.maxBufferMs,
        media3Bytes = media3Bytes,
    )
    // Android names a little less than what is built in.
    val most = when {
        place.deviceBytes > 3 * GIB -> 128 * MIB
        place.deviceBytes > 3 * GIB / 2 -> 64 * MIB
        else -> 32 * MIB
    }
    val inMemory = listOf(most, 64 * MIB, 32 * MIB).firstOrNull { it <= most && it * FREE_TIMES <= place.freeMemoryBytes }
        ?: return null
    return StoreSize(
        isMemory = true,
        roomBytes = inMemory,
        slotBytes = 2 * MIB.toInt(),
        headBytes = 2 * MIB,
        tailBytes = if (inMemory > 32 * MIB) 4 * MIB else 2 * MIB,
        aheadMs = asked.maxBufferMs,
        media3Bytes = media3Bytes,
    )
}
