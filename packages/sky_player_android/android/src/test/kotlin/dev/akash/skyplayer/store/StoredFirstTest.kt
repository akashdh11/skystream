package dev.akash.skyplayer.store

import androidx.media3.common.C
import androidx.media3.datasource.DataSpec
import dev.akash.skyplayer.errors.Outage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val MIB = 1L shl 20

@RunWith(RobolectricTestRunner::class)
internal class StoredFirstTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val host = FakeHost(20 * MIB)
    private val outage = Outage(isTorrent = false, { 0 }).apply { pictures(areThere = true) }
    private val size = StoreSize(
        isMemory = false, roomBytes = 8 * MIB, slotBytes = MIB.toInt() / 4, headBytes = MIB, tailBytes = MIB,
        aheadMs = 60_000, media3Bytes = 0,
    )

    /** The folder is there with the first test. */
    private val film by lazy { StoredFilm(size, folder.root) }

    @After
    fun closes() = film.close()

    private fun reads(from: Long, count: Int): List<Long> {
        val other = FakeHost(20 * MIB)
        val source = StoredFirst(film, other.createDataSource())
        assertEquals(count.toLong(), source.open(DataSpec(FakeHost.FILM, from, count.toLong())))
        val bytes = ByteArray(count)
        var got = 0
        while (got < count) got += source.read(bytes, got, count - got)
        FakeHost.assertIsFilm(from, bytes)
        source.close()
        assertEquals(0, other.openNow)
        return other.asked
    }

    @Test
    fun `what the film's store has is asked of nobody, and the rest of the server`() {
        assertEquals("there is no store yet", listOf(100L), reads(100, 1_000))
        StoreSource(film, Way(host, outage)).open(DataSpec(FakeHost.FILM, 0, C.LENGTH_UNSET.toLong()))
        await("it rests") { film.store!!.rests }
        val has = host.sentTo
        assertEquals(emptyList<Long>(), reads(MIB - 100, 100_000))
        assertEquals("only from where it isn't here", listOf(has), reads(has - 1_000, 100_000))
        assertEquals(listOf(15 * MIB), reads(15 * MIB, 100_000))
    }
}
