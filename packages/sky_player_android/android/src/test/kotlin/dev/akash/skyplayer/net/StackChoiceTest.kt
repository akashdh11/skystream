package dev.akash.skyplayer.net

import androidx.media3.common.C
import okhttp3.HttpUrl.Companion.toHttpUrl
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class StackChoiceTest {
    private fun stack(source: SkySource, doh: Boolean = false, cronet: Boolean = true) =
        chooseStack(source, doh) { cronet }

    @Test
    fun `Cronet carries a plain source where the device has it, else OkHttp`() {
        for (kind in StreamKind.entries) {
            assertEquals(NetworkStack.CRONET, stack(sourceOf(REMOTE, kind)))
            assertEquals(NetworkStack.OKHTTP, stack(sourceOf(REMOTE, kind), cronet = false))
        }
    }

    @Test
    fun `an interceptor or a resolver needs OkHttp, and Cronet isn't even asked for`() {
        fun mustNotAsk(): Boolean {
            fail("Cronet was asked for")
            return false
        }
        assertEquals(NetworkStack.OKHTTP, chooseStack(sourceOf(REMOTE, handle = "x:1"), false, ::mustNotAsk))
        assertEquals(NetworkStack.OKHTTP, chooseStack(sourceOf(LOOPBACK, handle = "x:1"), true, ::mustNotAsk))
        assertEquals(NetworkStack.OKHTTP, chooseStack(sourceOf(REMOTE), true, ::mustNotAsk))
    }

    @Test
    fun `a file on the device uses neither`() {
        assertEquals(NetworkStack.NONE, stack(sourceOf("/storage/film.mkv", isLocal = true)))
        assertEquals(NetworkStack.NONE, stack(sourceOf("/storage/film.mkv", isLocal = true), doh = true))
    }

    @Test
    fun `a file at a loopback address has no name to ask for`() {
        assertEquals(NetworkStack.CRONET, stack(sourceOf(LOOPBACK), doh = true))
        // The app's proxy hands out an extension's playlist as it is: its segments are elsewhere.
        assertEquals(NetworkStack.OKHTTP, stack(sourceOf(LOOPBACK, StreamKind.HLS), doh = true))
        assertEquals(NetworkStack.OKHTTP, stack(sourceOf(LOOPBACK, StreamKind.DASH), doh = true))
    }

    @Test
    fun `a referer that Cronet would leave out goes over OkHttp`() {
        fun with(referer: String) = stack(sourceOf(REMOTE, headers = mapOf("referer" to referer)))
        assertEquals(NetworkStack.CRONET, with("https://site.example"))
        assertEquals(NetworkStack.CRONET, with("http://site.example/a?b=c"))
        assertEquals(NetworkStack.CRONET, with(""))
        assertEquals(NetworkStack.OKHTTP, with("site.example"))
        assertEquals(NetworkStack.OKHTTP, with("app://site.example/"))
    }

    @Test
    fun `a host of the source's own goes over OkHttp`() {
        fun with(host: String) = stack(sourceOf(REMOTE, headers = mapOf("Host" to host)))
        assertEquals(NetworkStack.OKHTTP, with("other.example"))
        // This is what the address says already.
        assertEquals(NetworkStack.CRONET, with("films.example"))
    }

    @Test
    fun `an origin is a scheme, a host and a port`() {
        fun same(one: String, other: String) = one.toHttpUrl().hasOriginOf(other.toHttpUrl())
        assertTrue(same("https://films.example/film?a=1", "https://FILMS.example:443/other"))
        assertFalse(same("https://films.example:8443/", "http://films.example:8443/"))
        assertFalse(same("https://films.example/", "https://cdn.films.example/"))
        assertFalse(same("https://films.example/", "https://films.example:8443/"))
    }

    @Test
    fun `loopback is this device, by number and by name`() {
        for (host in listOf("127.0.0.1", "127.8.9.1", "localhost", "LOCALHOST", "films.localhost", "[::1]")) {
            assertTrue(host, isLoopback("http://$host:8090/stream?x=1"))
        }
        for (host in listOf("films.example", "127.films.example", "10.0.0.1", "192.168.1.2", "[2001:db8::1]")) {
            assertFalse(host, isLoopback("http://$host/stream"))
        }
        assertFalse(isLoopback("not an address"))
        assertFalse(isLoopbackHost(null))
    }

    @Test
    fun `a playlist counts as live until its timeline says otherwise`() {
        for (kind in listOf(StreamKind.HLS, StreamKind.DASH)) {
            assertTrue(mayBeLive(kind, hint = null, timelineIsLive = null))
            assertTrue(mayBeLive(kind, hint = false, timelineIsLive = null))
            assertTrue(mayBeLive(kind, hint = null, timelineIsLive = true))
            assertFalse(mayBeLive(kind, hint = null, timelineIsLive = false))
        }
        assertFalse(mayBeLive(StreamKind.FILE, hint = null, timelineIsLive = null))
        assertTrue(mayBeLive(StreamKind.FILE, hint = null, timelineIsLive = true))
    }

    @Test
    fun `what is said to be live stays live`() {
        for (kind in StreamKind.entries) {
            for (timeline in listOf(null, true, false)) {
                assertTrue(mayBeLive(kind, hint = true, timelineIsLive = timeline))
            }
        }
    }

    @Test
    fun `HLS asks by role`() {
        assertEquals(Role.MEDIA, hlsRole(C.DATA_TYPE_MEDIA))
        assertEquals(Role.MEDIA, hlsRole(C.DATA_TYPE_MEDIA_INITIALIZATION))
        assertEquals(Role.KEY, hlsRole(C.DATA_TYPE_DRM))
        assertEquals(Role.PLAYLIST, hlsRole(C.DATA_TYPE_MANIFEST))
        assertEquals(Role.PLAYLIST, hlsRole(C.DATA_TYPE_STEERING_MANIFEST))
        assertEquals(Role.PLAYLIST, hlsRole(C.DATA_TYPE_UNKNOWN))
    }

    private companion object {
        const val REMOTE = "https://films.example/film"
        const val LOOPBACK = "http://127.0.0.1:8090/stream"
    }
}
