package dev.akash.cs3engine.host

import com.lagradost.cloudstream3.extractors.Chillx
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals

class HostHooksTest {
    @Test
    fun `the log may name an address's site, and nothing else of it`() {
        assertEquals("cdn.example", HostHooks.siteOf("https://person:secret@cdn.example:8443/film/live.m3u8?token=abc#t=9"))
        assertEquals("an unreadable address", HostHooks.siteOf("a film somebody looked for"))
        assertEquals("an unreadable address", HostHooks.siteOf("data:text/plain,secret"))
    }

    @Test
    fun `an extractor CloudStream no longer has says so without the link's address`() = runBlocking {
        val lines = mutableListOf<String>()
        val log = HostHooks.log
        HostHooks.log = { lines += it }
        try {
            Chillx().getUrl("https://chillx.example/v/film?token=abc", null, {}, {})
        } finally {
            HostHooks.log = log
        }
        assertEquals(listOf("Chillx: CloudStream no longer has the Chillx extractor, so chillx.example gives no links"), lines)
    }
}
