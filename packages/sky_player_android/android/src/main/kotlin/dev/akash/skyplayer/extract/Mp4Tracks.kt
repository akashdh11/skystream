package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.util.Util

/** Sees each box of an MP4 that Media3 reads: see [BoxInput]. */
internal interface BoxReader {
    /** A box begins, with this [header]. */
    fun begins(header: ByteArray)

    /** A box without others in it has been read: [box], header and all, which ends at [end]. */
    fun read(box: ByteArray, end: Int)
}

/** A box within [bytes]: its [name], where its content begins, and where it ends. */
internal class Mp4Box(val name: String?, val from: Int, val to: Int)

/** The boxes that lie side by side from [from] to [to]. The last one may lie about its size, and isn't among them then. */
internal fun boxesIn(bytes: ByteArray, from: Int, to: Int): Sequence<Mp4Box> = sequence {
    var at = from
    while (true) {
        var content = at + 8
        val size = when (val said = bytes.long(at, 4, to)) {
            null -> return@sequence
            0L -> (to - at).toLong()
            1L -> bytes.long(at + 8, 8, to).also { content = at + 16 } ?: return@sequence
            else -> said
        }
        if (size < content - at || size > to - at) return@sequence
        yield(Mp4Box(bytes.letters(at + 4, to), content, at + size.toInt()))
        at += size.toInt()
    }
}

internal fun ByteArray.letters(at: Int, end: Int): String? =
    if (at < 0 || at + 4 > minOf(end, size)) null else String(this, at, 4, Charsets.ISO_8859_1).takeIf { all -> all.all { it in ' '..'~' } }

internal fun ByteArray.number(at: Int, bytes: Int, end: Int): Int? = long(at, bytes, end)?.toInt()

internal fun ByteArray.long(at: Int, bytes: Int, end: Int): Long? =
    if (at < 0 || at > minOf(end, size) - bytes) null
    else (at..<at + bytes).fold(0L) { value, i -> value shl 8 or (this[i].toLong() and 0xff) }

/**
 * What the front of a fragmented MP4 ("moov") says of its tracks, as far as the table of its fragments needs it. Media3 reads
 * the same, and tells nobody.
 */
internal class Mp4Tracks : BoxReader {
    /** A second of the track has so many [ticks]. Null where the front doesn't say it. */
    private class Track(val id: Long) {
        var ticks: Long? = null
        var kind: String? = null
    }

    private val tracks = mutableListOf<Track>()

    /** The one by whose fragments the film is sought in: the first picture, or the first sound. */
    private val leading: Track? get() = tracks.find { it.kind == "vide" } ?: tracks.find { it.kind == "soun" }

    override fun begins(header: ByteArray) = Unit

    override fun read(box: ByteArray, end: Int) {
        // The times in front take four bytes each, or eight.
        val isLong = box.number(8, 1, end) == 1
        when (box.letters(4, end)) {
            "tkhd" -> box.long(if (isLong) 28 else 20, 4, end)?.let { tracks += Track(it) }
            "mdhd" -> tracks.lastOrNull()?.ticks = box.long(if (isLong) 28 else 20, 4, end)?.takeIf { it > 0 }
            // QuickTime has a second one of these in a track, for another thing.
            "hdlr" -> tracks.lastOrNull()?.let { if (it.kind == null) it.kind = box.letters(16, end) }
        }
    }

    fun forget() = tracks.clear()

    /** Where the fragments of the track that leads lie, by the table ("mfra") at [from] in [bytes]. Null where that is broken. */
    fun fragments(bytes: ByteArray, from: Int): Fragments? {
        val table = boxesIn(bytes, from, bytes.size).firstOrNull()?.takeIf { it.name == "mfra" } ?: return null
        val track = leading ?: return null
        val ticks = track.ticks ?: return null
        val list = boxesIn(bytes, table.from, table.to)
            .find { it.name == "tfra" && bytes.long(it.from + 4, 4, it.to) == track.id } ?: return null
        // Time and place take four bytes each, or eight. Three numbers follow them, of one to four bytes.
        val width = if (bytes.number(list.from, 1, list.to) == 1) 8 else 4
        val widths = bytes.number(list.from + 8, 4, list.to) ?: return null
        val step = 2 * width + (widths ushr 4 and 3) + (widths ushr 2 and 3) + (widths and 3) + 3
        val first = list.from + 16
        val count = bytes.long(list.from + 12, 4, list.to)?.takeIf { it in 1..(list.to - first) / step } ?: return null
        val times = LongArray(count.toInt()) { bytes.long(first + it * step, width, list.to) ?: return null }
        val places = LongArray(times.size) { bytes.long(first + it * step + width, width, list.to) ?: return null }
        val goesForward = (1..<times.size).all { times[it - 1] <= times[it] && places[it - 1] < places[it] }
        if (!goesForward || times[0] < 0 || places[0] < 0 || times.last() / ticks > LONGEST_FILM_US / C.MICROS_PER_SECOND) return null
        return Fragments(LongArray(times.size) { Util.scaleLargeTimestamp(times[it], C.MICROS_PER_SECOND, ticks) }, places)
    }
}
