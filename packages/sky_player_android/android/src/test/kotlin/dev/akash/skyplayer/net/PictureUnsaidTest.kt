package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.exoplayer.hls.playlist.DefaultHlsPlaylistParserFactory
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class PictureUnsaidTest {
    /** What is left of what each quality says of its formats. */
    private fun codecs(vararg qualities: String): List<String?> {
        val text = "#EXTM3U\n#EXT-X-DEFINE:NAME=\"name\",VALUE=\"seven\"\n" +
            qualities.withIndex().joinToString("") { (i, it) -> "#EXT-X-STREAM-INF:BANDWIDTH=${i + 1}000,$it\n$i.m3u8\n" }
        val parser = PictureUnsaid(DefaultHlsPlaylistParserFactory()).createPlaylistParser()
        val all = parser.parse(Uri.parse("http://films.example/a.m3u8"), text.byteInputStream()) as HlsMultivariantPlaylist
        assertEquals("nothing else gets lost", mapOf("name" to "seven"), all.variableDefinitions)
        assertEquals(qualities.indices.map { (it + 1) * 1_000 }, all.variants.map { it.format.bitrate })
        return all.variants.map { it.format.codecs }
    }

    @Test
    fun `a quality with a size that names only its sound says nothing of its formats`() {
        assertEquals(
            listOf(null, "avc1.64001f,mp4a.40.2", null),
            codecs(
                "RESOLUTION=640x360,CODECS=\"mp4a.40.2\"",
                "RESOLUTION=1280x720,CODECS=\"avc1.64001f,mp4a.40.2\"",
                "RESOLUTION=1280x720,CODECS=\"nobody.knows,ac-3\"",
            ),
        )
    }

    /** Radio has nothing more to say, and loses nothing. */
    @Test
    fun `where no quality has a size or names a picture, all say nothing`() {
        assertEquals(listOf(null, null, null), codecs("CODECS=\"mp4a.40.2\"", "CODECS=\"ac-3\"", "AVERAGE-BANDWIDTH=900"))
        assertEquals(listOf("mp4a.40.2", "avc1.64001f"), codecs("CODECS=\"mp4a.40.2\"", "CODECS=\"avc1.64001f\""))
    }

    /** The bit rates in their order, for a player that has found no picture in the first one. */
    private fun order(vararg qualities: String): List<Int> {
        val text = "#EXTM3U\n" + qualities.joinToString("") { "#EXT-X-STREAM-INF:BANDWIDTH=$it\n${it.take(3)}.m3u8\n" }
        val parser = PictureUnsaid(DefaultHlsPlaylistParserFactory(), always = true).createPlaylistParser()
        val all = parser.parse(Uri.parse("http://films.example/a.m3u8"), text.byteInputStream()) as HlsMultivariantPlaylist
        return all.variants.map { it.format.bitrate }
    }

    @Test
    fun `whoever waits for a picture doesn't begin with the smallest quality again, where nobody says what is in it`() {
        assertEquals(listOf(400, 900, 100), order("100", "400", "900"))
        assertEquals(listOf(400, 100), order("100,CODECS=\"mp4a.40.2\"", "400"))
        assertEquals("the best comes first", listOf(900, 400, 100), order("900", "400", "100"))
        assertEquals("one has a size", listOf(100, 400), order("100", "400,RESOLUTION=640x360"))
        assertEquals(listOf(100), order("100"))
    }

    @Test
    fun `what names a picture, has no size or says nothing stays as it is`() {
        assertEquals(
            listOf("avc1.64001f", "mp4a.40.2", null, "hvc1.1.6.L93.B0"),
            codecs("RESOLUTION=640x360,CODECS=\"avc1.64001f\"", "CODECS=\"mp4a.40.2\"", "RESOLUTION=640x360", "CODECS=\"hvc1.1.6.L93.B0\""),
        )
    }
}
