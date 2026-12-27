package dev.akash.skyplayer.net

import androidx.test.core.app.ApplicationProvider
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Android is here for OkHttp's list of domains that belong to nobody. */
@RunWith(RobolectricTestRunner::class)
class SkyCookiesTest {
    /** The real time at first, since OkHttp counts a `Max-Age` from that. */
    private var now = System.currentTimeMillis()
    private val cookies = SkyCookies { now }

    @Before
    fun giveOkHttpItsList() = OkHttp.initialize(ApplicationProvider.getApplicationContext())

    private fun set(address: String, vararg lines: String) = cookies.take(address.toHttpUrl(), lines.toList())

    /** The header of a request that carries [own] from the source. */
    private fun sent(address: String, own: String? = null) =
        cookies.header(address.toHttpUrl(), listOfNotNull(own), own)

    @Test
    fun `a cookie goes back to its host, and to no other`() {
        set("https://films.example/list.m3u8", "sid=1; HttpOnly")
        assertEquals("sid=1", sent("https://films.example/1.ts"))
        assertEquals("sid=1", sent("https://films.example/other/2.ts"))
        assertNull(sent("https://cdn.films.example/1.ts"))
        assertNull(sent("https://cdn.example/1.ts"))
    }

    @Test
    fun `a domain takes its hosts in, a stranger's or everybody's doesn't count`() {
        set("https://www.films.example/a", "wide=1; Domain=films.example", "foreign=1; Domain=cdn.example")
        assertEquals("wide=1", sent("https://cdn.films.example/1.ts"))
        assertNull(sent("https://cdn.example/1.ts"))
        set("https://films.co.uk/a", "all=1; Domain=co.uk")
        assertNull(sent("https://other.co.uk/a"))
    }

    @Test
    fun `a path keeps a cookie to itself, and the closest goes first`() {
        set("https://films.example/hd/list", "sid=root; Path=/", "sid=hd; Path=/hd", "sd=1; Path=/sd")
        assertEquals("sid=hd; sid=root", sent("https://films.example/hd/1.ts"))
        assertEquals("sid=root", sent("https://films.example/hdr/1.ts"))
        assertEquals("sid=root; sd=1".split("; ").toSet(), sent("https://films.example/sd/1.ts")!!.split("; ").toSet())
    }

    @Test
    fun `a secure cookie stays off plain HTTP`() {
        set("https://films.example/a", "sid=1; Secure")
        assertEquals("sid=1", sent("https://films.example/1.ts"))
        assertNull(sent("http://films.example/1.ts"))
    }

    @Test
    fun `a cookie is renewed, runs out, and is taken back`() {
        set("https://films.example/a", "sid=1", "short=1; Max-Age=60")
        set("https://films.example/a", "sid=2")
        assertEquals(setOf("sid=2", "short=1"), sent("https://films.example/a")!!.split("; ").toSet())
        now += 3_600_000
        assertEquals("sid=2", sent("https://films.example/a"))
        set("https://films.example/a", "sid=; Max-Age=0")
        assertNull(sent("https://films.example/a"))
    }

    @Test
    fun `a line that is no cookie is passed over`() {
        set("https://films.example/a", "", "no equals sign", "bad=\u0444", "good=1")
        assertEquals("good=1", sent("https://films.example/a"))
    }

    @Test
    fun `the source's own cookie goes everywhere, beside the server's`() {
        set("https://films.example/a", "sid=1")
        assertEquals("token=t; sid=1", sent("https://films.example/1.ts", own = "token=t"))
        assertEquals("token=t", sent("https://cdn.example/1.ts", own = "token=t"))
    }

    @Test
    fun `a server's cookie wins over the source's of that name, only there`() {
        set("https://films.example/a", "sid=new")
        assertEquals("token=t; sid=new", sent("https://films.example/1.ts", own = "sid=old; token=t"))
        assertEquals("sid=old; token=t", sent("https://cdn.example/1.ts", own = "sid=old; token=t"))
    }

    @Test
    fun `a cookie an interceptor adds stays as it is`() {
        val address = "https://films.example/1.ts".toHttpUrl()
        set("https://films.example/a", "clearance=server", "sid=1")
        // In a header of its own, in the source's, and in place of it.
        assertEquals(
            "token=t; clearance=mine; sid=1",
            cookies.header(address, listOf("token=t", "clearance=mine"), own = "token=t"),
        )
        assertEquals(
            "token=t; clearance=mine; sid=1",
            cookies.header(address, listOf("token=t; clearance=mine"), own = "token=t"),
        )
        assertEquals("clearance=mine; sid=1", cookies.header(address, listOf("clearance=mine"), own = "token=t"))
    }

    @Test
    fun `the same cookie from two sides goes once`() {
        val address = "https://films.example/1.ts".toHttpUrl()
        assertEquals("a=1; b=2", cookies.header(address, listOf("a=1", "a=1; b=2"), own = "a=1"))
        set("https://films.example/a", "a=1")
        assertEquals("a=1", cookies.header(address, listOf("a=1"), own = "a=1"))
    }

    @Test
    fun `a server that names a new one in each answer doesn't fill the requests`() {
        repeat(1_000) { set("https://films.example/a", "c$it=1") }
        set("https://films.example/a", "large=" + "x".repeat(5_000))
        val names = sent("https://films.example/1.ts")!!.split("; ").map { it.substringBefore('=') }
        assertEquals((900 until 1_000).map { "c$it" }.toSet(), names.toSet())
    }

    @Test
    fun `without a server's cookie the header stays as it was`() {
        assertEquals("a=1;b=2 ;; odd", sent("https://films.example/", own = "a=1;b=2 ;; odd"))
        assertNull(sent("https://films.example/"))
    }
}
