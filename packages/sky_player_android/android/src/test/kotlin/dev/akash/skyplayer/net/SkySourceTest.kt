package dev.akash.skyplayer.net

import dev.akash.skyplayer.pigeon.DrmSchemeMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SkySourceTest {
    @Test
    fun `the user agent leaves the headers, whatever its case`() {
        for (name in listOf("User-Agent", "user-agent", "USER-AGENT")) {
            val headers = requestHeaders(mapOf(name to "Player/1", "Referer" to "https://site.example/"))
            assertEquals("Player/1", headers.userAgent)
            assertEquals(mapOf("Referer" to "https://site.example/"), headers.others)
        }
    }

    @Test
    fun `without a user agent it is CloudStream's`() {
        assertEquals(DEFAULT_USER_AGENT, requestHeaders(emptyMap()).userAgent)
        assertEquals(DEFAULT_USER_AGENT, requestHeaders(mapOf("User-Agent" to " ")).userAgent)
    }

    @Test
    fun `what the engine sets itself never comes from a source`() {
        val headers = requestHeaders(
            mapOf(
                "range" to "bytes=0-1",
                "If-Range" to "x",
                "if-match" to "x",
                "IF-NONE-MATCH" to "x",
                "If-Modified-Since" to "x",
                "If-Unmodified-Since" to "x",
                "host" to "other.example",
                "Content-length" to "3",
                "CONNECTION" to "close",
                "Accept-encoding" to "gzip",
                "X-Range" to "kept",
            ),
        )
        assertEquals(mapOf("X-Range" to "kept"), headers.others)
    }

    @Test
    fun `a host stands apart from the headers that go everywhere`() {
        val source = message(
            uri = "http://192.0.2.1:8080/film",
            headers = mapOf("host" to " films.example ", "X-Kept" to "1"),
            licenseHeaders = mapOf("Host" to "licences.example", "X-Licence" to "1"),
            subtitles = listOf(
                SubtitleMessage(uri = "http://192.0.2.1/1.srt", headers = mapOf("Host" to "subs.example")),
            ),
        ).toSource()
        assertEquals(RequestHeaders(DEFAULT_USER_AGENT, mapOf("X-Kept" to "1"), "films.example"), source.headers)
        // Only the source's own counts, and only for its own server.
        assertEquals(RequestHeaders(DEFAULT_USER_AGENT, mapOf("X-Licence" to "1")), source.licenceHeaders)
        assertEquals(RequestHeaders(DEFAULT_USER_AGENT, emptyMap()), source.subtitles.single().headers)
    }

    @Test
    fun `a host that says what the address says is none of the source's own`() {
        fun host(uri: String, given: String) =
            message(uri = uri, headers = mapOf("Host" to given)).toSource().headers.host
        assertNull(host("https://films.example/film", "Films.example"))
        assertNull(host("http://films.example:8080/film", "films.example:8080"))
        assertNull(host("http://[2001:db8::1]:8080/film", "[2001:db8::1]:8080"))
        assertNull(host("https://films.example/film", " "))
        assertNull(host("/storage/film.mkv", "films.example"))
        assertEquals("films.example", host("http://films.example:8080/film", "films.example"))
        // The later of two counts, as with every name.
        val twice = mapOf("Host" to "other.example", "host" to "films.example")
        assertNull(message(uri = "https://films.example/film", headers = twice).toSource().headers.host)
    }

    @Test
    fun `a cookie is a header like any other`() {
        assertEquals(mapOf("Cookie" to "a=1; b=2"), requestHeaders(mapOf("Cookie" to "a=1; b=2")).others)
    }

    @Test
    fun `a name given twice goes once, and never with nothing in place of something`() {
        assertEquals(
            listOf("https://site.example/"),
            requestHeaders(linkedMapOf("Referer" to "https://site.example/", "referer" to "")).others.values.toList(),
        )
        assertEquals(
            listOf("https://site.example/"),
            requestHeaders(linkedMapOf("referer" to "", "Referer" to "https://site.example/")).others.values.toList(),
        )
        assertEquals(mapOf("X-Empty" to ""), requestHeaders(mapOf("X-Empty" to "")).others)
    }

    @Test
    fun `a value can be sent as it is`() {
        fun sent(value: String) = requestHeaders(mapOf("X-Value" to value)).others.getValue("X-Value")
        assertEquals("a b\tc", sent("  a b\tc "))
        assertEquals("a b", sent("a\r\n b"))
        assertEquals("ab", sent("a\u0000b\u007f"))
        // As a browser writes it in an address.
        assertEquals("https://site.example/%D1%84/%C3%BC", sent("https://site.example/\u0444/\u00fc"))
    }

    @Test
    fun `a name that is no header's is left out`() {
        val headers = requestHeaders(
            mapOf(":authority" to "x", "" to "x", "Two Words" to "x", "Caf\u00e9" to "x", "X-Fine_1.0" to "x"),
        )
        assertEquals(mapOf("X-Fine_1.0" to "x"), headers.others)
    }

    @Test
    fun `a licence has headers of its own, and the video's site keeps its cookie`() {
        val source = message(
            headers = mapOf("Cookie" to "of=the-site", "X-Site" to "1", "User-Agent" to "Player/1"),
            licenseHeaders = mapOf("X-Token" to "licence", "user-agent" to "Licence/2"),
        ).toSource()
        assertEquals(RequestHeaders("Licence/2", mapOf("X-Token" to "licence")), source.licenceHeaders)
        assertEquals(RequestHeaders("Player/1", mapOf("Cookie" to "of=the-site", "X-Site" to "1")), source.headers)
    }

    @Test
    fun `a licence server that only the stream names gets nothing that signs in`() {
        val source = message(
            headers = mapOf(
                "Referer" to "https://site.example/",
                "User-Agent" to "Player/1",
                "cookie" to "of=the-site",
                "Authorization" to "hidden",
                "X-Emby-Token" to "hidden",
                "X-API-Key" to "hidden",
            ),
        ).toSource()
        assertEquals(RequestHeaders("Player/1", mapOf("Referer" to "https://site.example/")), source.licenceHeaders)
    }

    @Test
    fun `everything a message says is in the source`() {
        val source = SourceMessage(
            kind = SourceKindMessage.REMOTE,
            uri = "https://films.example/film",
            mediaType = MediaTypeMessage.DASH,
            headers = emptyMap(),
            clearKeys = mapOf("made-up id" to "made-up key"),
            drm = DrmSchemeMessage.CLEAR_KEY,
            licenseHeaders = emptyMap(),
            subtitles = listOf(
                SubtitleMessage(
                    uri = "https://subs.example/1.srt",
                    headers = mapOf("X-Sub" to "1"),
                    language = "de",
                    label = "Deutsch",
                    charset = "windows-1252",
                    mimeType = "application/x-subrip",
                ),
            ),
            licenseUri = "https://licences.example/",
            interceptorHandle = "handle",
            isLiveHint = true,
            isKnownFilm = true,
        ).toSource()
        assertEquals(
            listOf("https://films.example/film", false, "https://licences.example/", "handle", true, true),
            source.run { listOf(uri, isLocal, licenceUri, interceptorHandle, isLiveHint, isKnownFilm) },
        )
        assertEquals(mapOf("made-up id" to "made-up key"), source.clearKeys)
        assertEquals(
            listOf("https://subs.example/1.srt", "de", "Deutsch", "windows-1252", "application/x-subrip"),
            source.subtitles.single().run { listOf(uri, language, label, charset, mimeType) },
        )
        assertEquals(RequestHeaders(DEFAULT_USER_AGENT, mapOf("X-Sub" to "1")), source.subtitles.single().headers)

        assertEquals(
            listOf(StreamKind.HLS, StreamKind.DASH, StreamKind.FILE),
            listOf(MediaTypeMessage.HLS, MediaTypeMessage.DASH, MediaTypeMessage.PROGRESSIVE)
                .map { message(mediaType = it).toSource().kind },
        )
        assertEquals(
            listOf(DrmKind.NONE, DrmKind.CLEAR_KEY, DrmKind.WIDEVINE),
            listOf(DrmSchemeMessage.NONE, DrmSchemeMessage.CLEAR_KEY, DrmSchemeMessage.WIDEVINE)
                .map { message(drm = it).toSource().drm },
        )
    }

    @Test
    fun `a torrent and a file on the device are files`() {
        val torrent = message(kind = SourceKindMessage.TORRENT).toSource()
        assertEquals(StreamKind.FILE, torrent.kind)
        assertFalse(torrent.isLocal)
        val local = message(kind = SourceKindMessage.LOCAL).toSource()
        assertEquals(StreamKind.FILE, local.kind)
        assertTrue(local.isLocal)
    }

    @Test
    fun `their text gives nothing away`() {
        val source = message(
            uri = "https://hidden.example/film",
            headers = mapOf("Cookie" to "hidden"),
            licenseHeaders = mapOf("Authorization" to "hidden"),
            clearKeys = mapOf("hidden" to "hidden"),
            subtitles = listOf(
                SubtitleMessage(uri = "https://hidden.example/1", headers = mapOf("Cookie" to "hidden")),
            ),
        ).toSource()
        for (said in listOf(source, source.headers, source.licenceHeaders, source.subtitles)) {
            assertFalse("$said", "$said".contains("hidden"))
        }
    }

    private fun message(
        kind: SourceKindMessage = SourceKindMessage.REMOTE,
        uri: String = "https://films.example/film",
        mediaType: MediaTypeMessage = MediaTypeMessage.PROGRESSIVE,
        headers: Map<String, String> = emptyMap(),
        clearKeys: Map<String, String> = emptyMap(),
        drm: DrmSchemeMessage = DrmSchemeMessage.NONE,
        licenseHeaders: Map<String, String> = emptyMap(),
        subtitles: List<SubtitleMessage> = emptyList(),
    ) = SourceMessage(kind, uri, mediaType, headers, clearKeys, drm, licenseHeaders, subtitles, isKnownFilm = false)
}
