package dev.akash.skyplayer.previews

import dev.akash.skyplayer.net.DrmKind
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.sourceOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Which films have pictures on the seek bar, and of which quality they are made. */
class PreviewRulesTest {
    private val film = sourceOf("https://films.example/film.mp4")

    @Test
    fun `files and HLS that nobody has to unlock may have them`() {
        for ((name, it) in mapOf(
            "a file" to film,
            "a film of HLS" to film.copy(kind = StreamKind.HLS),
            "one that says that it isn't live" to film.copy(isLiveHint = false),
            "a file on the device" to film.copy(uri = "/storage/film.mp4", isLocal = true),
        )) assertTrue(name, mayHavePreviews(it, isTorrent = false))
        assertFalse("a torrent", mayHavePreviews(film, isTorrent = true))
        for ((name, it) in mapOf(
            "DASH" to film.copy(kind = StreamKind.DASH),
            "live" to film.copy(isLiveHint = true),
            "an interceptor" to film.copy(interceptorHandle = "a"),
            "Widevine" to film.copy(drm = DrmKind.WIDEVINE),
            "keys" to film.copy(clearKeys = mapOf("a" to "b")),
            "udp" to film.copy(uri = "udp://@239.1.1.1:5000"),
            "rtsp" to film.copy(uri = "rtsp://films.example/film"),
            "the torrent server on this device" to film.copy(uri = "http://127.0.0.1:8090/film.mkv"),
        )) assertFalse(name, mayHavePreviews(it, isTorrent = false))
    }

    private val plays = Playing(
        StreamKind.HLS, 600_000, canSeek = true, isEncrypted = false, "video/avc", "avc1.640028",
        width = 1920, height = 1080, isHdr = false, isInHardware = true, beginsAnywhere = true,
    )

    @Test
    fun `none of a file whose host only sends it from its start`() {
        assertTrue(hasPreviews(plays.copy(kind = StreamKind.FILE)))
        assertFalse(hasPreviews(plays.copy(kind = StreamKind.FILE, beginsAnywhere = false)))
        assertTrue("a playlist's parts are files of their own", hasPreviews(plays.copy(beginsAnywhere = false)))
    }

    @Test
    fun `none beside a film that is decoded in software, and none for HDR`() {
        assertFalse("the processor has enough to do", hasPreviews(plays.copy(isInHardware = false)))
        assertFalse("nobody knows yet", hasPreviews(plays.copy(isInHardware = null)))
        assertFalse(hasPreviews(plays.copy(mimeType = "video/hevc", codecs = "hvc1.2.4.L153", isHdr = true)))
    }

    @Test
    fun `none of a picture that is larger than 1080p`() {
        for ((width, height) in listOf(1920 to 1088, 1088 to 1920, 640 to 360)) {
            assertTrue("$width x $height", hasPreviews(plays.copy(width = width, height = height)))
        }
        val others = listOf(3840 to 2160, 2160 to 3840, 2560 to 1440, 1920 to 1200, 1 to 1_000_000, -1 to -1)
        for ((width, height) in others) {
            assertFalse("$width x $height", hasPreviews(plays.copy(width = width, height = height)))
        }
    }

    @Test
    fun `what plays has to have an end, a picture and no lock`() {
        assertTrue(hasPreviews(plays))
        assertTrue("no codec named", hasPreviews(plays.copy(codecs = null)))
        for ((name, it) in mapOf(
            "it turned out to be DASH" to plays.copy(kind = StreamKind.DASH),
            "no end" to plays.copy(lengthMs = null),
            "half a minute" to plays.copy(lengthMs = 30_000),
            "no seeking" to plays.copy(canSeek = false),
            "encrypted segments" to plays.copy(isEncrypted = true),
            "radio" to plays.copy(mimeType = null, codecs = null),
            "a cover" to plays.copy(mimeType = "image/jpeg", codecs = null),
        )) assertFalse(name, hasPreviews(it))
    }

    @Test
    fun `Dolby Vision has them only with an ordinary picture at its base`() {
        val dolby = "video/dolby-vision"
        for (codecs in listOf("dvhe.08.06", "dvh1.08.09", "dvhe.04.06", "dvav.09.05")) {
            assertTrue(codecs, showsTrueColours(dolby, codecs))
        }
        for (codecs in listOf("dvhe.05.06", "dvh1.05.06", "dvhe.07.06", "dav1.10.09", null)) {
            assertFalse("$codecs", showsTrueColours(dolby, codecs))
        }
        assertFalse("named beside another type", showsTrueColours("video/hevc", "dvh1.05.06"))
        // A playlist may say anything.
        assertFalse("a number that nobody can read", showsTrueColours(dolby, "dvhe.99999999999.01"))
        assertTrue(lacksBase("dvhe.99999999999.01"))
        assertTrue(showsTrueColours("video/hevc", "hvc1.2.4.L153"))
    }

    @Test
    fun `the smallest quality that is wide enough is taken`() {
        fun of(vararg all: Pair<Int, Int>) = smallestOf(all.map { Quality(it.first, it.second, canBeShown = true) })
        assertEquals(2, of(1920 to 6_000, 1280 to 3_000, 640 to 900, 256 to 200))
        assertEquals("two as wide", 1, of(640 to 900, 640 to 600))
        assertEquals("none is wide enough", 1, of(160 to 90, 256 to 200))
        assertEquals("no width is known", 1, of(-1 to 900, -1 to 300, -1 to 600))
        assertNull(smallestOf(listOf(Quality(640, 900, canBeShown = false))))
        val soundOnly = Quality(-1, 64, canBeShown = false)
        assertEquals(1, smallestOf(listOf(soundOnly, Quality(640, 900, canBeShown = true))))
    }
}
