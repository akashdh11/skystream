package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylist
import androidx.media3.exoplayer.upstream.ParsingLoadable
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class IndependentSegmentsTest {
    private val playlists = IndependentSegments()

    private fun <T : HlsPlaylist> ParsingLoadable.Parser<HlsPlaylist>.read(text: String): T {
        @Suppress("UNCHECKED_CAST")
        return parse(Uri.parse("http://films.example/a.m3u8"), text.byteInputStream()) as T
    }

    private fun all(vararg qualities: Int, more: String = "") = playlists.createPlaylistParser().read<HlsMultivariantPlaylist>(
        "#EXTM3U\n$more" + qualities.joinToString("") { "#EXT-X-STREAM-INF:BANDWIDTH=${it}000\n$it.m3u8\n" },
    )

    private fun one(all: HlsMultivariantPlaylist) =
        playlists.createPlaylistParser(all, null).read<HlsMediaPlaylist>(
            "#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\n0.ts\n#EXT-X-ENDLIST\n",
        )

    @Test
    fun `segments count as whole where there is another quality to go to`() {
        assertEquals(true, one(all(1, 2)).hasIndependentSegments)
        assertEquals(false, one(all(1)).hasIndependentSegments)
        assertEquals(true, one(all(1, more = "#EXT-X-INDEPENDENT-SEGMENTS\n")).hasIndependentSegments)
    }

    @Test
    fun `nothing else of the playlist with all qualities gets lost`() {
        val all = all(1, 2, more = "#EXT-X-DEFINE:NAME=\"name\",VALUE=\"seven\"\n")
        val one = playlists.createPlaylistParser(all, null).read<HlsMediaPlaylist>(
            "#EXTM3U\n#EXT-X-DEFINE:IMPORT=\"name\"\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\n{\$name}.ts\n#EXT-X-ENDLIST\n",
        )
        assertEquals("seven.ts", one.segments.single().url)
    }
}
