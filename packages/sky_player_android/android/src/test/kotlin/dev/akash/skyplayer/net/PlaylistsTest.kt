package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParserFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class PlaylistsTest {
    private val folder = "http://films.example"
    private val main = IndependentSegments().all()

    private fun HlsPlaylistParserFactory.all() = createPlaylistParser().parse(
        Uri.parse("$folder/all.m3u8"),
        ("#EXTM3U\n" + listOf("a", "b", "c").joinToString("") { "#EXT-X-STREAM-INF:BANDWIDTH=1000\n$it.m3u8\n" })
            .byteInputStream(),
    ) as HlsMultivariantPlaylist

    /** The playlist of [quality] with six segments of four seconds, from the number [from]. */
    private fun HlsPlaylistParserFactory.one(
        quality: String,
        from: Int,
        previous: HlsMediaPlaylist? = null,
        more: String = "",
        breakAt: Int = -1,
        target: Int = 4,
        size: Int = 6,
        address: String = "$folder/$quality.m3u8",
    ): HlsMediaPlaylist {
        val lines = (from until from + size).joinToString("") {
            (if (it == breakAt) "#EXT-X-DISCONTINUITY\n" else "") + "#EXTINF:4,\n$quality$it.ts\n"
        }
        val text = "#EXTM3U\n#EXT-X-TARGETDURATION:$target\n#EXT-X-MEDIA-SEQUENCE:$from\n$more$lines"
        return createPlaylistParser(main, previous).parse(Uri.parse(address), text.byteInputStream())
            as HlsMediaPlaylist
    }

    /** Its segments with their places in seconds, from the first one's number on. */
    private fun HlsMediaPlaylist.reads() =
        "$mediaSequence: " + segments.joinToString(" ") { "${it.url.removeSuffix(".ts")}@${it.relativeStartTimeUs / 1_000_000}" }

    // Which segment it begins with.

    @Test
    fun `another quality begins with the segment that the one that plays begins with`() {
        for ((from, reads) in mapOf(
            10 to "10: b10@0 b11@4 b12@8 b13@12 b14@16 b15@20",
            12 to "10: a10@0 a11@4 b12@8 b13@12 b14@16 b15@20 b16@24 b17@28",
            8 to "10: b10@0 b11@4 b12@8 b13@12",
        )) {
            val playlists = SameWindow(IndependentSegments())
            playlists.one("a", 10)
            val next = playlists.one("b", from)
            assertEquals(reads, next.reads())
            assertEquals(next.segments.size * 4_000_000L, next.durationUs)
            assertTrue(next.hasIndependentSegments)
        }
    }

    @Test
    fun `where they have nothing in common, or a break between them, they stay as they are`() {
        fun beside(from: Int, target: Int = 4, breakAt: Int = -1, more: String = ""): Long {
            val playlists = SameWindow(IndependentSegments())
            playlists.one("a", 10, breakAt = breakAt)
            return playlists.one("b", from, more = more, target = target, breakAt = breakAt).mediaSequence
        }
        assertEquals(10L, beside(11))
        assertEquals(16L, beside(16))
        assertEquals(4L, beside(4))
        assertEquals(11L, beside(11, target = 6))
        assertEquals(12L, beside(12, breakAt = 11))
        assertEquals(12L, beside(12, breakAt = 12))
        assertEquals(10L, beside(12, breakAt = 13))
        assertEquals(12L, beside(12, more = "#EXT-X-PROGRAM-DATE-TIME:2026-12-23T05:00:00Z\n"))
    }

    @Test
    fun `the next playlist of a quality is Media3's to place, unless too much is gone in between`() {
        val playlists = SameWindow(IndependentSegments())
        val first = playlists.one("a", 10)
        playlists.one("b", 12)
        assertEquals(12L, playlists.one("a", 12, previous = first).mediaSequence)
        playlists.one("b", 30)
        assertEquals(30L, playlists.one("a", 31, previous = first).mediaSequence)
    }

    @Test
    fun `a new start knows nothing of the last one`() {
        val playlists = SameWindow(IndependentSegments())
        playlists.one("a", 10)
        playlists.all()
        assertEquals(12L, playlists.one("b", 12).mediaSequence)
    }

    // Whether it is a channel's.

    /** Tells how often it was heard that a playlist has let go of its beginning. */
    private class Heard {
        var times = 0
        val playlists = SameWindow(LettingGo(IndependentSegments()) { times++ })
    }

    @Test
    fun `a playlist has let go of its beginning when it comes again with a later one, whatever number it began with`() {
        for (from in listOf(0, 1, 5, 4_000)) {
            val heard = Heard()
            val first = heard.playlists.one("a", from)
            val same = heard.playlists.one("a", from, previous = first, size = 7)
            assertEquals("$from", 0, heard.times)
            heard.playlists.one("a", from + 1, previous = same)
            assertEquals("$from", 1, heard.times)
        }
    }

    @Test
    fun `it is held against its own last copy only, for each quality may count otherwise`() {
        val heard = Heard()
        val a = heard.playlists.one("a", 10)
        val b = heard.playlists.one("b", 12)
        assertEquals("it begins as the other one does", 10L, b.mediaSequence)
        heard.playlists.one("b", 12, previous = b)
        heard.playlists.one("a", 10, previous = a)
        assertEquals(0, heard.times)
        heard.playlists.one("b", 13, previous = b)
        assertEquals(1, heard.times)
    }

    @Test
    fun `also where each copy comes from another address, or it is the only playlist`() {
        val heard = Heard()
        val first = heard.playlists.one("a", 5, address = "$folder/a.m3u8?1")
        val second = heard.playlists.one("a", 5, previous = first, address = "$folder/a.m3u8?2")
        assertEquals(0, heard.times)
        heard.playlists.one("a", 6, previous = second, address = "$folder/a.m3u8?3")
        assertEquals(1, heard.times)

        val text = "#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXT-X-MEDIA-SEQUENCE:5\n#EXTINF:4,\na5.ts\n"
        val alone = Heard()
        val only = alone.playlists.createPlaylistParser().parse(Uri.parse("$folder/a.m3u8"), text.byteInputStream())
        alone.playlists.one("a", 6, previous = only as HlsMediaPlaylist)
        assertEquals(1, alone.times)
    }

    // How far behind its end it plays.

    @Test
    fun `a wish counts before what a live playlist says, and a film says nothing of it`() {
        val playlists = HeldBack(IndependentSegments(), holdBackUs = 8_000_000)
        val more = "#EXT-X-START:TIME-OFFSET=-4\n#EXT-X-SERVER-CONTROL:HOLD-BACK=12,PART-HOLD-BACK=1.5\n"
        val live = playlists.one("a", 10, more = more)
        assertEquals(8_000_000L, live.serverControl.holdBackUs)
        assertEquals(8_000_000L, live.serverControl.partHoldBackUs)
        assertEquals(C.TIME_UNSET, live.startOffsetUs)
        assertEquals("10: a10@0 a11@4 a12@8 a13@12 a14@16 a15@20", live.reads())
        val film = playlists.one("a", 0, more = "$more#EXT-X-ENDLIST\n")
        assertEquals(12_000_000L, film.serverControl.holdBackUs)
    }
}
