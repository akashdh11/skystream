package dev.akash.skyplayer.subtitles

import java.io.ByteArrayOutputStream
import java.util.zip.GZIPOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

internal fun gzip(bytes: ByteArray): ByteArray =
    ByteArrayOutputStream().also { out -> GZIPOutputStream(out).use { it.write(bytes) } }.toByteArray()

internal fun zip(vararg files: Pair<String, ByteArray>): ByteArray = ByteArrayOutputStream().also { out ->
    ZipOutputStream(out).use { zip ->
        for ((name, bytes) in files) {
            zip.putNextEntry(ZipEntry(name))
            zip.write(bytes)
        }
    }
}.toByteArray()

class UnpackedTest {
    private val words = "1\n00:00:01,000 --> 00:00:02,000\nHello\n".toByteArray()
    private fun read(bytes: ByteArray, most: Int = 1000) = unpacked(bytes, most)?.decodeToString()

    @Test
    fun `what isn't packed stays as it is`() = assertEquals(words.decodeToString(), read(words))

    @Test
    fun `gzip and zip are unpacked`() {
        assertEquals(words.decodeToString(), read(gzip(words)))
        val notes = "read.me" to "Thank you".toByteArray()
        assertEquals(words.decodeToString(), read(zip(notes, "Film/" to ByteArray(0), "Film/Film.EN.SRT" to words)))
        assertNull(read(zip(notes)))
    }

    @Test
    fun `a few bytes that would become too many are let go of`() {
        val zeros = ByteArray(5_000_000)
        assertNull(read(gzip(zeros)))
        assertNull(read(zip("a.srt" to zeros)))
        // Also where the large one is only in the way.
        assertNull(read(zip("cover.jpg" to zeros, "a.srt" to words)))
        // And where many are, none of which is too large by itself.
        val many = List(20) { "$it.jpg" to ByteArray(900) }.toTypedArray()
        assertNull(read(zip(*many, "a.srt" to words)))
    }

    @Test
    fun `a pack cut off in the middle gives what is there, and a broken one nothing`() {
        val many = List(200) { "$it\n00:00:${it % 60},000 --> 00:01:00,000\nLine ${it * 7919}\n\n" }.joinToString("")
        val half = gzip(many.toByteArray()).let { it.copyOf(it.size / 2) }
        assertTrue(many.startsWith(read(half, 100_000)!!) && read(half, 100_000)!!.length > 1000)
        assertNull(read(byteArrayOf(0x1f, 0x8b.toByte(), 1, 2, 3)))
        assertNull(read(byteArrayOf(0x50, 0x4b, 3, 4, 9, 9, 9)))
    }

    @Test
    fun `films and pictures are told from text by their first bytes`() {
        for (text in listOf(words, ByteArray(0), gzip(words), zip("a" to words), "\uFEFFHi".toByteArray(Charsets.UTF_16LE),
            "1\n00:01".toByteArray(Charsets.UTF_16LE), "1\n00:01".toByteArray(Charsets.UTF_16BE))) {
            assertTrue(mayBeText(text, text.size))
        }
        // The low byte of 一 (U+4E00) is a zero in the other place.
        val chinese = "1\r\n00:00:01,000 --> 00:00:02,000\r\n一个最好的　语言，一言为定\r\n"
        for (charset in listOf(Charsets.UTF_16LE, Charsets.UTF_16BE)) {
            for (text in listOf(chinese, "\uFEFF一一一")) {
                assertTrue("$charset $text", text.toByteArray(charset).let { mayBeText(it, it.size) })
            }
        }
        val vobSub = byteArrayOf(0, 0, 1, 0xba.toByte(), 0x44, 0, 4, 0, 4, 1)
        val mp4 = byteArrayOf(0, 0, 0, 24, 'f'.code.toByte(), 't'.code.toByte(), 'y'.code.toByte(), 'p'.code.toByte())
        for (other in listOf(vobSub, mp4, "PG".toByteArray() + ByteArray(20))) assertFalse(mayBeText(other, other.size))
    }
}
