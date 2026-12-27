package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DrmInitData
import androidx.media3.common.DrmInitData.SchemeData
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.hls.playlist.DefaultHlsPlaylistParserFactory
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class LeavingOutTest {
    private val clear = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H264).build()
    private val locked = clear.buildUpon()
        .setDrmInitData(DrmInitData(SchemeData(C.WIDEVINE_UUID, MimeTypes.VIDEO_MP4, ByteArray(1)))).build()

    private fun list(vararg sounds: String): HlsMultivariantPlaylist {
        val media = sounds.withIndex()
            .joinToString("") { (i, more) -> "#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"a\",NAME=\"$i\"$more\n" }
        val text = "#EXTM3U\n$media#EXT-X-STREAM-INF:BANDWIDTH=9000\n0.m3u8\n"
        return DefaultHlsPlaylistParserFactory().createPlaylistParser()
            .parse(Uri.parse("http://films.example/a.m3u8"), text.byteInputStream()) as HlsMultivariantPlaylist
    }

    @Test
    fun `the sound goes on without a picture whose segments it shares`() {
        assertEquals(true, canLeaveOut(clear, list()))
        assertEquals("one that is only named", true, canLeaveOut(clear, list("")))
        assertEquals(false, canLeaveOut(clear, list("", ",URI=\"b.m3u8\"")))
    }

    /** Its licence may take half a minute. */
    @Test
    fun `not without one that may be waiting for its key`() = assertEquals(false, canLeaveOut(locked, list()))
}
