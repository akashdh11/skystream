package dev.akash.skyplayer.tracks

/**
 * The pictures that automatic quality may take, by the port's `maxVideoHeight`: those that are no
 * taller than [maxHeight], or the lowest where all are taller. One that doesn't tell its height
 * fits: a limit that isn't known to be broken must not take away the picture.
 *
 * Media3 has a limit of its own, `setMaxVideoSize`. It isn't used, because it isn't kept: a picture
 * with a known frame rate wins over one without before the size is looked at
 * (`DefaultTrackSelector.java:4001`), and some manifests name it for a few rungs only.
 *
 * What no decoder is sure of is left out while there is another. "Lowest" is said for each group of
 * the source: they differ in their codecs, and which of them to take is for Media3 to say.
 */
internal fun underLimit(pictures: List<SourceTrack>, maxHeight: Long?): List<SourceTrack> {
    val playable = pictures.filter { it.isSure }.ifEmpty { pictures }
    if (maxHeight == null) return playable
    val fitting = playable.filter { it.height <= maxHeight }
    if (fitting.isNotEmpty() || playable.isEmpty()) return fitting
    val lowest = playable.minOf { it.height }
    return playable.filter { it.height == lowest }
        .groupBy { it.group }
        .map { (_, same) -> same.minBy { it.told.bitrate ?: 0L } }
}

private val SourceTrack.height get() = told.height ?: 0L
