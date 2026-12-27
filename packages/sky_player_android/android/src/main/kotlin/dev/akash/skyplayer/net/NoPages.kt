package dev.akash.skyplayer.net

import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import dev.akash.skyplayer.extract.MediaKind
import dev.akash.skyplayer.extract.PACK_MARKS
import dev.akash.skyplayer.extract.mediaKindOf

/** Enough to tell a web page by, and a pack. */
private const val HEAD_BYTES = 512

/** What may stand in front of a page's first tag: spaces, and the three bytes that say it is UTF-8. */
private val IN_FRONT = byteArrayOf(9, 10, 12, 13, 32, 0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte())

/**
 * Stops at a web page that some hosts send for an error, with status 200. Media3 would show nothing for the time of
 * such a segment, or say that the film is broken. Nobody gets a byte of the page: Media3 goes on with a segment behind
 * what its reader has taken, and an MP4 that begins with a page's first word is lost.
 *
 * Where the source [isFile] it stops at a pack of files, too. Its noise may look like the beginning of a sound to one of
 * the readers, and then it would play in silence, as a stream without a length.
 */
internal class NoPages(private val source: DataSource, private val isFile: Boolean) : DataSource by source {
    /** The first bytes of an answer, held back while they may be a page's: so many, and so many given. */
    private val head = ByteArray(HEAD_BYTES)
    private var headSize = 0
    private var headGiven = 0
    private var isKnown = true

    override fun open(dataSpec: DataSpec): Long {
        // In the middle of a film anything may lie, also what looks like a page.
        isKnown = isFile && dataSpec.position != 0L
        headSize = 0
        headGiven = 0
        return source.open(dataSpec)
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (!isKnown) look(length)
        return if (headGiven < headSize) give(buffer, offset, length) else source.read(buffer, offset, length)
    }

    /** Reads no more than was asked for, unless it looks like a page or a pack. */
    private fun look(length: Int) {
        var most = length
        while (headSize < HEAD_BYTES && (mayBePage() || mayBecomePack())) {
            val count = source.read(head, headSize, minOf(most, HEAD_BYTES - headSize))
            if (count == C.RESULT_END_OF_INPUT) break
            headSize += count
            most = HEAD_BYTES
        }
        when (mediaKindOf(head, headSize)) {
            MediaKind.PAGE -> throw PageInstead()
            MediaKind.PACK -> if (isFile) throw PackInstead()
            else -> Unit
        }
        isKnown = true
    }

    private fun mayBePage(): Boolean {
        val first = (0 until headSize).firstOrNull { head[it] !in IN_FRONT } ?: return true
        return head[first] == '<'.code.toByte()
    }

    /** Whether more bytes could make a pack of these. */
    private fun mayBecomePack() = isFile && PACK_MARKS.any { mark ->
        headSize < mark.length && (0 until headSize).all { head[it] == mark[it].code.toByte() }
    }

    private fun give(buffer: ByteArray, offset: Int, length: Int): Int {
        val count = minOf(length, headSize - headGiven)
        head.copyInto(buffer, offset, headGiven, headGiven + count)
        headGiven += count
        return count
    }

    /** Kotlin hands on nothing that has a body in Java. */
    override fun getResponseHeaders(): Map<String, List<String>> = source.responseHeaders
}

/** The next [most] bytes, or less where it ends before that. */
internal fun DataSource.reads(most: Int): ByteArray {
    val bytes = ByteArray(most)
    var got = 0
    while (got < most) {
        val count = read(bytes, got, most - got)
        if (count == C.RESULT_END_OF_INPUT) break
        got += count
    }
    return bytes.copyOf(got)
}
