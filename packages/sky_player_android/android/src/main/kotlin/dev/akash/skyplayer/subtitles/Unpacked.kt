package dev.akash.skyplayer.subtitles

import dev.akash.skyplayer.cs3.Zeros
import dev.akash.skyplayer.cs3.byMark
import java.io.ByteArrayInputStream
import java.io.IOException
import java.io.InputStream
import java.util.zip.GZIPInputStream
import java.util.zip.ZipInputStream

private val SUBTITLES = setOf("srt", "vtt", "ass", "ssa", "ttml", "dfxp", "xml", "txt")

/**
 * The file in [bytes]. Many hosts give a subtitle as a zip or gzip file, and don't say so. Null where
 * nothing in it is one, or where more than [most] bytes come out of it on the way there.
 */
internal fun unpacked(bytes: ByteArray, most: Int): ByteArray? = try {
    when {
        bytes.startsWith(0x1f, 0x8b) -> GZIPInputStream(ByteArrayInputStream(bytes)).read(most)?.takeIf { it.isNotEmpty() }
        bytes.startsWith('P'.code, 'K'.code, 3, 4) -> ZipInputStream(ByteArrayInputStream(bytes)).use { firstSubtitle(it, most) }
        else -> bytes
    }
} catch (_: IOException) {
    null
}

private fun firstSubtitle(zip: ZipInputStream, most: Int): ByteArray? {
    var left = most
    val piece = ByteArray(8 * 1024)
    while (true) {
        val entry = zip.nextEntry ?: return null
        if (!entry.isDirectory && entry.name.substringAfterLast('.').lowercase() in SUBTITLES) return zip.read(left)
        // What isn't wanted has to be read, too, to get past it. A small pack may hold thousands of bombs.
        while (true) {
            val count = zip.read(piece)
            if (count < 0) break
            left -= count
            if (left < 0) return null
        }
    }
}

/** All there is, also where the pack is cut off in the middle. Null when it is more than [most] bytes. */
private fun InputStream.read(most: Int): ByteArray? {
    val all = Bytes(most)
    val piece = ByteArray(8 * 1024)
    while (true) {
        val count = try {
            read(piece)
        } catch (e: IOException) {
            if (all.size == 0) throw e
            -1
        }
        if (count < 0) return all.toByteArray()
        if (!all.add(piece, count)) return null
    }
}

/** Bytes that come piece by piece, but no more than [most]. */
internal class Bytes(private val most: Int) {
    private var bytes = ByteArray(32 * 1024)
    var size = 0
        private set

    /** False when it would be too much. */
    fun add(piece: ByteArray, count: Int): Boolean {
        if (count > most - size) return false
        if (size + count > bytes.size) bytes = bytes.copyOf(minOf(maxOf(bytes.size * 2, size + count), maxOf(most, size + count)))
        piece.copyInto(bytes, size, 0, count)
        size += count
        return true
    }

    fun mayBeText() = mayBeText(bytes, size)

    fun toByteArray() = bytes.copyOf(size)
}

private fun ByteArray.startsWith(vararg codes: Int) =
    size >= codes.size && codes.indices.all { this[it] == codes[it].toByte() }

/**
 * Whether the first [size] bytes of a file can be text, or a pack with text in it. Films, pictures and
 * VobSub's subtitles have zeros in all places; in UTF-16 nearly all stand in every second one.
 */
internal fun mayBeText(head: ByteArray, size: Int): Boolean {
    if (head.startsWith(0x1f, 0x8b) || head.startsWith('P'.code, 'K'.code, 3, 4)) return true
    return byMark(head) != null || Zeros(head, size).areInEverySecond
}
