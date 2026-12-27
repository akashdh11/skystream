package dev.akash.cs3engine.stubs

import android.webkit.CookieManager
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class WebCookiesTest {
    @AfterTest
    fun clear() = WebCookies.clear()

    @Test
    fun `a cookie set for a domain reaches that domain and its subdomains, not other hosts`() {
        WebCookies.setFor(".fernbox.test", "ui", "token", false)
        WebCookies.set("https://www.fernbox.test/login", "lang=en; Path=/")
        val cookies = CookieManager.getInstance()
        assertEquals("ui=token", cookies.getCookie("https://fernbox.test/"))
        assertEquals("ui=token; lang=en", cookies.getCookie("https://www.fernbox.test/console"))
        assertNull(cookies.getCookie("https://notfernbox.test/"))
        assertNull(cookies.getCookie("https://example.com/"))
    }

    @Test
    fun `a Set-Cookie line's Domain attribute is kept, if it covers the page's host`() {
        WebCookies.set("https://www.site.test/", "session=ok; Domain=.site.test; Path=/")
        WebCookies.set("https://www.site.test/", "evil=1; Domain=other.test")
        assertEquals("session=ok", CookieManager.getInstance().getCookie("https://api.site.test/"))
        assertEquals("session=ok; evil=1", CookieManager.getInstance().getCookie("https://www.site.test/"))
        assertNull(CookieManager.getInstance().getCookie("https://other.test/"))
    }

    @Test
    fun `a line whose time is over takes that cookie away, from the domain it names alone`() {
        fun held() = CookieManager.getInstance().getCookie("https://www.site.test/")
        WebCookies.set("https://www.site.test/", "a=1")
        WebCookies.set("https://www.site.test/", "b=2; Domain=site.test")
        WebCookies.set("https://www.site.test/", "a=; Max-Age=0")
        assertEquals("b=2", held())
        // The host's own b isn't the one the parent domain keeps.
        WebCookies.set("https://www.site.test/", "b=; max-age=-1")
        assertEquals("b=2", held())
        WebCookies.set("https://www.site.test/", "b=; Domain=.site.test; Expires=Thu, 01-Jan-1970 00:00:00 GMT")
        assertNull(held())
    }

    @Test
    fun `a line whose time is still to come, or can't be read, sets the cookie`() {
        fun set(line: String): String? {
            WebCookies.clear()
            WebCookies.set("https://www.site.test/", line)
            return CookieManager.getInstance().getCookie("https://www.site.test/")
        }
        assertEquals("a=1", set("a=1; Max-Age=3600"))
        assertEquals("a=1", set("a=1; Expires=Fri, 01 Jan 2100 00:00:00 GMT"))
        assertEquals("a=1", set("a=1; Expires=soon; Max-Age=later"))
        // Max-Age counts before Expires, whichever comes first.
        assertEquals("a=1", set("a=1; Max-Age=60; Expires=Thu, 01 Jan 1970 00:00:00 GMT"))
        assertNull(set("a=1; Expires=Fri, 01 Jan 2100 00:00:00 GMT; Max-Age=0"))
    }
}
