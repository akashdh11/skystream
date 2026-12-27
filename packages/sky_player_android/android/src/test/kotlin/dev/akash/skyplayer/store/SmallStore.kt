package dev.akash.skyplayer.store

import dev.akash.skyplayer.extract.MatroskaFile

/** For a [film] of a few kilobytes: its beginning, all of its index, and the rest between them, as in a large one. */
internal fun smallStore(film: MatroskaFile) = StoreSize(
    isMemory = false,
    roomBytes = 1L shl 20,
    slotBytes = 256,
    headBytes = 512,
    tailBytes = film.bytes.size - film["cues"],
    aheadMs = 120_000,
    media3Bytes = 0,
    leastFilmBytes = 0,
)
