package dev.akash.skyplayer.errors

import dev.akash.skyplayer.extract.CUES
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.extract.Part
import dev.akash.skyplayer.extract.at
import dev.akash.skyplayer.extract.cluster
import dev.akash.skyplayer.extract.cuePoint
import dev.akash.skyplayer.extract.element
import dev.akash.skyplayer.extract.info
import dev.akash.skyplayer.extract.seekHead
import dev.akash.skyplayer.extract.tracks
import kotlin.random.Random

private const val FRAME = 64

/** Some seconds of AAC sound, frame after frame: what HLS and a radio station send. It has no duration. */
internal fun sound(seconds: Int, frame: Int = FRAME): ByteArray {
    val header = byteArrayOf(
        0xFF.toByte(), 0xF1.toByte(), 0x4C, (0x80 or (frame shr 11)).toByte(),
        (frame shr 3).toByte(), ((frame and 7 shl 5) or 0x1F).toByte(), 0xFC.toByte(),
    )
    val frames = seconds * 48_000 / 1_024 + 1
    return ByteArray(frames * frame) { if (it % frame < header.size) header[it % frame] else 0 }
}

/**
 * The head of a ZIP with one file in it, and noise. In that stand six frames of E-AC-3, by which a reader takes it for
 * sound without a length. The owner's case was one like it.
 */
internal fun pack(): ByteArray {
    val name = "A.Made.Up.Film.mkv".encodeToByteArray()
    val head = byteArrayOf(0x50, 0x4B, 3, 4, 45, 0, 8, 8, 8, 0) + ByteArray(8) + ByteArray(8) { -1 } +
        byteArrayOf(name.size.toByte(), 0, 0, 0) + name
    val bytes = Random(1).nextBytes(1 shl 20)
    // Nowhere else the mark of a frame.
    for (at in 1 until bytes.size) if (bytes[at - 1] == 0x0B.toByte() && bytes[at] == 0x77.toByte()) bytes[at] = 0
    head.copyInto(bytes)
    for (number in 0 until 6) byteArrayOf(0x0B, 0x77, 0, 127, 0x34, 0x87.toByte()).copyInto(bytes, 3_048 + number * 256)
    return bytes
}

internal const val SEGMENT_S = 10

internal fun playlist(segments: Int, isLive: Boolean = false, path: (Int) -> String = { "$it.aac" }) = buildString {
    append("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:$SEGMENT_S\n#EXT-X-MEDIA-SEQUENCE:0\n")
    for (number in 0 until segments) append("#EXTINF:$SEGMENT_S,\n${path(number)}\n")
    if (!isLive) append("#EXT-X-ENDLIST\n")
}.encodeToByteArray()

/**
 * A Matroska film of so many [clusters], two seconds each, with its index at the end, and a [gap] behind [gapAfter] of
 * them. The first [lines] of them have a line of text each. So many bytes of [padding] behind each of them make it as large
 * as a film: whoever loads it can stop between any two.
 */
internal fun longFilm(
    clusters: Int,
    gap: Int = 0,
    seconds: Int = clusters * 2,
    gapAfter: Int = clusters,
    lines: Int = 0,
    padding: Int = 0,
) = MatroskaFile(
    seekHead("front", CUES at "cues"),
    info(durationMs = seconds * 1_000.0),
    tracks(subtitles = lines > 0),
    *clusters(0..<gapAfter, lines, padding),
    Part("gap") { if (gap > 0) element(0xEC, ByteArray(gap)) else byteArrayOf() },
    *clusters(gapAfter..<clusters, lines, padding),
    Part("cues") { places -> element(CUES, *Array(clusters) { cuePoint(it, places) }) },
)

private fun clusters(which: IntRange, lines: Int, padding: Int) = which.flatMap {
    listOf(
        cluster(it, subtitles = it < lines),
        Part("padding$it") { if (padding > 0) element(0xEC, ByteArray(padding)) else byteArrayOf() },
    )
}.toTypedArray()
