package dev.akash.skyplayer.extract

import androidx.media3.extractor.SeekMap
import java.nio.ByteBuffer

internal const val SEEK_HEAD = 0x114D9B74
internal const val INFO = 0x1549A966
internal const val TRACKS = 0x1654AE6B
internal const val CUES = 0x1C53BB6B
private const val CLUSTER = 0x1F43B675

/** The id and the size in front of a part's content. */
internal const val PART_HEADER = 8

private const val VIDEO = 1
private const val AUDIO = 2
private const val SUBTITLES = 3

/** How long a cluster is, and how many of them [film] has. */
internal const val CLUSTER_MS = 2000L
private const val CLUSTERS = 3
internal const val FILM_US = CLUSTERS * CLUSTER_MS * 1000

/**
 * One part of a Segment. What it says may depend on where the others lie, which [write] is told
 * the way the format counts: from the start of the Segment's content.
 */
internal class Part(val name: String, val write: (places: Map<String, Long>) -> ByteArray)

/** A small Matroska file, put together part by part, so that a test can say what is wrong in it. */
internal class MatroskaFile(vararg parts: Part) {
    val bytes: ByteArray
    private val segmentStart: Long
    private val places: Map<String, Long>

    init {
        // Nothing in a file is shorter for a smaller number, so the first round tells the places.
        val unplaced = parts.associate { it.name to 0L }
        val lengths = parts.map { it.write(unplaced).size }
        places = parts.indices.associate { parts[it].name to lengths.take(it).sum().toLong() }
        val header = element(
            0x1A45DFA3,
            element(0x42F7, number(1)),
            element(0x4282, "matroska".toByteArray()),
            element(0x4285, number(2)),
        )
        val segment = element(0x18538067, *parts.map { it.write(places) }.toTypedArray())
        bytes = header + segment
        segmentStart = header.size + PART_HEADER.toLong()
    }

    /** Where a part begins in the file. */
    operator fun get(part: String): Long = segmentStart + places.getValue(part)
}

/** What a SeekHead says: an element of this id lies there. */
internal class Entry(val id: Int, val place: (places: Map<String, Long>) -> Long)

internal infix fun Int.at(part: String) = Entry(this) { it.getValue(part) }

internal infix fun Int.at(place: Long) = Entry(this) { place }

internal fun seekHead(name: String, vararg entries: Entry) = Part(name) { places ->
    element(
        SEEK_HEAD,
        *entries.map {
            element(
                0x4DBB,
                element(0x53AB, ByteBuffer.allocate(4).putInt(it.id).array()),
                element(0x53AC, number(it.place(places))),
            )
        }.toTypedArray(),
    )
}

/** Whether these places come from the film's own index, and not from what ours has read of it: both can be sought in. */
internal val SeekMap.isOfTheFilm get() = isSeekable && this !is ReadIndex

internal fun info(durationMs: Double? = FILM_US / 1000.0) = Part("info") {
    val duration = durationMs?.let { element(0x4489, number(it.toRawBits())) } ?: byteArrayOf()
    element(INFO, element(0x2AD7B1, number(1_000_000)), duration)
}

/** Two tracks, or three. [pictureNs] is how long a picture lasts, where the file says it. Without [pictures] nobody has said that there are any. */
internal fun tracks(pictureNs: Long? = null, subtitles: Boolean = false, pictures: Boolean = true) = Part("tracks") {
    val video = track(
        VIDEO,
        type = 1,
        codec = "V_VP8",
        frameNs = pictureNs,
        element(0xE0, element(0xB0, number(640)), element(0xBA, number(360))),
    )
    val audio = track(
        AUDIO,
        type = 2,
        codec = "A_AC3",
        frameNs = 32_000_000,
        element(0xE1, element(0x9F, number(2)), element(0xB5, number(48_000.0.toRawBits()))),
    )
    val text = track(SUBTITLES, type = 17, codec = "S_TEXT/UTF8", frameNs = null)
    element(TRACKS, if (pictures) video else byteArrayOf(), audio, if (subtitles) text else byteArrayOf())
}

private fun track(number: Int, type: Long, codec: String, frameNs: Long?, vararg more: ByteArray) =
    element(
        0xAE,
        element(0xD7, number(number.toLong())),
        element(0x83, number(type)),
        element(0x86, codec.toByteArray()),
        frameNs?.let { element(0x23E383, number(it)) } ?: byteArrayOf(),
        *more,
    )

/** Two seconds of the film: two pictures, two sounds, and a line of text where one is wanted. */
internal fun cluster(index: Int, subtitles: Boolean = false) = Part("cluster$index") {
    val line = element(
        0xA0,
        element(0xA1, block(SUBTITLES, 500, 0, "line $index".toByteArray())),
        element(0x9B, number(1000)),
    )
    element(
        CLUSTER,
        element(0xE7, number(index * CLUSTER_MS)),
        element(0xA3, block(VIDEO, 0, 0x80, byteArrayOf(index.toByte(), 1, 2, 3))),
        element(0xA3, block(AUDIO, 0, 0x80, byteArrayOf(index.toByte(), 4, 5))),
        if (subtitles) line else byteArrayOf(),
        element(0xA3, block(VIDEO, 1000, 0, byteArrayOf(index.toByte(), 6, 7, 8))),
        element(0xA3, block(AUDIO, 1000, 0x80, byteArrayOf(index.toByte(), 9, 10))),
    )
}

/** Two seconds of sound, with a picture at each of these places in them: a cover comes once, a film's come all the time. */
internal fun cluster(index: Int, picturesMs: List<Int>, inGroups: Boolean = false) = Part("cluster$index") {
    val pictures = picturesMs.map {
        val picture = block(VIDEO, it, 0x80, ByteArray(300) { 0x55 })
        if (inGroups) element(0xA0, element(0xA1, picture)) else element(0xA3, picture)
    }
    element(
        CLUSTER,
        element(0xE7, number(index * CLUSTER_MS)),
        *pictures.toTypedArray(),
        element(0xA3, block(AUDIO, 0, 0x80, byteArrayOf(index.toByte(), 4, 5))),
        element(0xA3, block(AUDIO, 1000, 0x80, byteArrayOf(index.toByte(), 9, 10))),
    )
}

private fun block(track: Int, afterMs: Int, flags: Int, sample: ByteArray) =
    ByteBuffer.allocate(4 + sample.size)
        .put((0x80 or track).toByte())
        .putShort(afterMs.toShort())
        .put(flags.toByte())
        .put(sample)
        .array()

/** The index: a point at the start of each cluster, for one track. */
internal fun cues(track: Int = VIDEO) = Part("cues") { places ->
    element(CUES, *(0 until CLUSTERS).map { cuePoint(it, places, track) }.toTypedArray())
}

internal fun cuePoint(index: Int, places: Map<String, Long>, track: Int = VIDEO) = element(
    0xBB,
    element(0xB3, number(index * CLUSTER_MS)),
    element(
        0xB7,
        element(0xF7, number(track.toLong())),
        element(0xF1, number(places.getValue("cluster$index"))),
    ),
)

/** The clusters of a whole film. */
internal fun film(subtitles: Boolean = false) =
    Array(CLUSTERS) { cluster(it, subtitles) }

/** A film whose SeekHead in front names only another one, at the end, and that one the index. */
internal fun filmWithTwoSeekHeads() = MatroskaFile(
    seekHead("front", SEEK_HEAD at "second"),
    info(),
    tracks(),
    *film(),
    cues(),
    seekHead("second", INFO at "info", TRACKS at "tracks", CUES at "cues"),
)

/** Bytes as they are, in place of a part. */
internal fun raw(name: String, vararg bytes: Int) =
    Part(name) { ByteArray(bytes.size) { bytes[it].toByte() } }

/** How an element says its size. Whoever writes a film as it comes doesn't know that of a cluster, and says so with ones. */
internal enum class Size(val of: (bytes: Int) -> ByteArray) {
    ONE({ byteArrayOf((0x80 or it.also { check(it < 0x7F) }).toByte()) }),
    FOUR({ ByteBuffer.allocate(4).putInt(0x10000000 or it).array() }),
    EIGHT({ ByteBuffer.allocate(8).putLong((1L shl 56) or it.toLong()).array() }),
    UNKNOWN({ ByteBuffer.allocate(8).putLong((1L shl 57) - 1).array() }),
}

/** An element of [id] around [content]. Its size takes four bytes, whatever it is. */
internal fun element(id: Int, vararg content: ByteArray): ByteArray = element(id, Size.FOUR, *content)

internal fun element(id: Int, size: Size, vararg content: ByteArray): ByteArray {
    val inside = content.fold(byteArrayOf()) { all, one -> all + one }
    val name = ByteBuffer.allocate(4).putInt(id).array().dropWhile { it == 0.toByte() }
    return name.toByteArray() + size.of(inside.size) + inside
}

/**
 * So many seconds of a film, two to a cluster, with a picture and a sound in each. [isKey] says which of the pictures need
 * no other. In [groups] each picture comes as those of HDR10+ do, with something beside it, and only the group's end tells
 * whether it needs another. A [gap] of so many bytes lies in front of each cluster.
 */
internal fun seconds(
    which: IntRange,
    size: Size = Size.FOUR,
    groups: Boolean = false,
    gap: Int = 0,
    pictureBytes: Int = 4,
    isKey: (second: Int) -> Boolean,
): Array<Part> = which.step(2).flatMap { first ->
    listOf(
        Part("gap$first") { if (gap > 0) element(0xEC, ByteArray(gap)) else byteArrayOf() },
        Part("second$first") {
            val media = listOf(first, first + 1).flatMap { second ->
                listOf(
                    picture((second - first) * 1_000, second, isKey(second), groups, pictureBytes),
                    element(0xA3, block(AUDIO, (second - first) * 1_000, 0x80, byteArrayOf(second.toByte(), 5))),
                )
            }
            element(CLUSTER, size, element(0xE7, number(first * 1_000L)), *media.toTypedArray())
        },
    )
}.toTypedArray()

private fun picture(afterMs: Int, second: Int, isKey: Boolean, inGroup: Boolean, bytes: Int): ByteArray {
    val picture = ByteArray(bytes) { if (it == 0) second.toByte() else 7 }
    if (!inGroup) return element(0xA3, block(VIDEO, afterMs, if (isKey) 0x80 else 0, picture))
    return element(
        0xA0,
        element(0xA1, block(VIDEO, afterMs, 0, picture)),
        // Whoever reads on in the middle of it finds a sound there.
        element(0x75A1, element(0xA6, element(0xEE, number(4)), element(0xA5, element(0xA3, block(AUDIO, 0, 0x80, byteArrayOf(66)))))),
        if (isKey) byteArrayOf() else element(0xFB, number(-1_000)),
    )
}

/** The index of such a film. */
internal fun cuesOf(which: IntRange, isKey: (second: Int) -> Boolean) = Part("cues") { places ->
    val points = which.filter(isKey).map {
        element(
            0xBB,
            element(0xB3, number(it * 1_000L)),
            element(
                0xB7,
                element(0xF7, number(VIDEO.toLong())),
                element(0xF1, number(places.getValue("second${it - it % 2}"))),
            ),
        )
    }
    element(CUES, *points.toTypedArray())
}

private fun number(value: Long): ByteArray = ByteBuffer.allocate(8).putLong(value).array()
