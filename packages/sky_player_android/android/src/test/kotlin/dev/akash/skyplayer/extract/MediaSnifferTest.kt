package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import androidx.media3.test.utils.FakeDataSet
import androidx.media3.test.utils.FakeDataSource
import java.io.IOException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private val PLAYLIST = "#EXTM3U\n#EXT-X-VERSION:3\n".padEnd(3000, '#').toByteArray()
private val PAGE = "<!DOCTYPE html><html>".padEnd(3000).toByteArray()

@RunWith(RobolectricTestRunner::class)
class MediaSnifferTest {
    private val address = Uri.parse("https://host.test/film")
    private val other = Uri.parse("https://host.test/other")
    private val sniffer = MediaSniffer()

    private fun source(vararg answers: Pair<Uri, ByteArray>): DataSource {
        val set = FakeDataSet()
        for ((uri, bytes) in answers) set.setData(uri, bytes)
        return sniffer.over { FakeDataSource(set) }.createDataSource()
    }

    /** Opens the source at [position], reads up to [count] bytes in pieces, and closes it. */
    private fun DataSource.take(
        uri: Uri = address,
        position: Long = 0,
        count: Int = Int.MAX_VALUE,
        piece: Int = 700,
    ): ByteArray {
        var taken = byteArrayOf()
        // Not at the front of the buffer, as a reader that fills one up.
        val buffer = ByteArray(piece + 5)
        open(DataSpec(uri, position, C.LENGTH_UNSET.toLong()))
        while (taken.size < count) {
            val length = read(buffer, 5, minOf(piece, count - taken.size))
            if (length == C.RESULT_END_OF_INPUT) break
            taken += buffer.copyOfRange(5, 5 + length)
        }
        close()
        return taken
    }

    @Test
    fun `it says what a source is, and passes all of it on`() {
        for (piece in listOf(1, 7, 1023, 1024, 1025, 5000)) {
            assertArrayEquals(PLAYLIST, source(address to PLAYLIST).take(piece = piece))
            assertEquals("$piece", MediaKind.PLAYLIST, sniffer.kind)
        }
    }

    @Test
    fun `it knows as much as has come`() {
        assertEquals(MediaKind.UNKNOWN, sniffer.kind)
        val source = source(address to PLAYLIST)
        source.take(count = 6)
        assertEquals(MediaKind.UNKNOWN, sniffer.kind)
        source.take(count = 7)
        assertEquals(MediaKind.PLAYLIST, sniffer.kind)
    }

    @Test
    fun `it keeps a kilobyte, no more`() {
        fun manifestAt(place: Int) = "<!--".padEnd(place - 3) + "--><MPD>" + " ".repeat(2000)
        source(address to manifestAt(1020).toByteArray()).take()
        assertEquals(MediaKind.MANIFEST, sniffer.kind)
        source(address to manifestAt(1021).toByteArray()).take()
        assertEquals(MediaKind.UNKNOWN, sniffer.kind)
    }

    @Test
    fun `what comes from the middle of a source says nothing`() {
        val source = source(address to ByteArray(500) + PLAYLIST)
        source.take(position = 500)
        assertEquals(MediaKind.UNKNOWN, sniffer.kind)
    }

    @Test
    fun `a jump within the source changes nothing`() {
        val source = source(address to PLAYLIST.copyOf(500) + PAGE)
        source.take()
        source.take(position = 500)
        assertEquals(MediaKind.PLAYLIST, sniffer.kind)
    }

    @Test
    fun `a new try from the start counts, once something comes of it`() {
        val set = FakeDataSet()
        set.setData(address, PAGE)
        val source = sniffer.over { FakeDataSource(set) }.createDataSource()
        source.take()
        assertEquals(MediaKind.PAGE, sniffer.kind)

        set.newData(address).appendReadError(IOException()).endData()
        assertThrows(IOException::class.java) { source.take() }
        assertEquals(MediaKind.PAGE, sniffer.kind)

        set.setData(address, "#EXTM3U".toByteArray())
        source.close()
        source.take()
        assertEquals(MediaKind.PLAYLIST, sniffer.kind)
        // The old bytes behind the new ones don't count.
        source.take(count = 4)
        assertEquals(MediaKind.UNKNOWN, sniffer.kind)
    }

    @Test
    fun `other addresses that the source leads to change nothing`() {
        source(address to PLAYLIST, other to PAGE).take()
        source(address to PLAYLIST, other to PAGE).take(uri = other)
        assertEquals(MediaKind.PLAYLIST, sniffer.kind)
    }

    @Test
    fun `everything else goes to the source and comes from it as it is`() {
        val told = mutableListOf<Any?>()
        val headers = mapOf("Content-Type" to listOf("text/plain"))
        val broken = IOException()
        val source = object : DataSource {
            override fun addTransferListener(transferListener: TransferListener) {
                told += transferListener
            }

            override fun open(dataSpec: DataSpec): Long {
                told += dataSpec
                return 42
            }

            override fun read(buffer: ByteArray, offset: Int, length: Int): Int = throw broken
            override fun getUri() = other
            override fun getResponseHeaders() = headers
            override fun close() = throw broken
        }
        val listener = object : TransferListener {
            override fun onTransferInitializing(s: DataSource, d: DataSpec, network: Boolean) = Unit
            override fun onTransferStart(s: DataSource, d: DataSpec, network: Boolean) = Unit
            override fun onBytesTransferred(s: DataSource, d: DataSpec, n: Boolean, b: Int) = Unit
            override fun onTransferEnd(s: DataSource, d: DataSpec, network: Boolean) = Unit
        }
        val request = DataSpec(address)

        val sniffed = sniffer.over { source }.createDataSource()
        sniffed.addTransferListener(listener)
        assertEquals(42, sniffed.open(request))
        assertEquals(listOf(listener, request), told)
        assertSame(other, sniffed.uri)
        assertSame(headers, sniffed.responseHeaders)
        val bytes = ByteArray(9)
        assertSame(broken, assertThrows(IOException::class.java) { sniffed.read(bytes, 0, 9) })
        assertSame(broken, assertThrows(IOException::class.java) { sniffed.close() })
    }
}
