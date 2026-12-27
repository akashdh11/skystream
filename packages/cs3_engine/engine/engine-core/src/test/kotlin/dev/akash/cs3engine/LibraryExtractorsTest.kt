package dev.akash.cs3engine

import com.lagradost.cloudstream3.SubtitleFile
import com.lagradost.cloudstream3.app
import com.lagradost.cloudstream3.extractors.Dailymotion
import com.lagradost.cloudstream3.utils.ExtractorLink
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals

/** What SkyStream's patches change in the extractors of CloudStream's library (tool/patches). */
class LibraryExtractorsTest {
    private val shared = app.baseClient

    @AfterTest
    fun back() {
        app.baseClient = shared
    }

    @Test
    fun `a video without subtitles, an empty list where a map is expected, gives its links`() {
        val (links, subtitles) = asked("""{"enable":false,"data":[]}""")
        assertEquals(listOf(FILM), links.map { it.url })
        assertEquals(emptyList(), subtitles)
    }

    @Test
    fun `one with subtitles gives both`() {
        val (links, subtitles) = asked(
            """{"enable":true,"data":{"en":{"label":"English","urls":["https://media.test/en.srt"]}}}""",
        )
        assertEquals(listOf(FILM), links.map { it.url })
        assertEquals(listOf("https://media.test/en.srt"), subtitles.map { it.url })
    }

    /** What the extractor makes of an answer whose subtitles are [subtitles]. */
    private fun asked(subtitles: String): Pair<List<ExtractorLink>, List<SubtitleFile>> {
        val said =
            """{"qualities":{"auto":[{"type":"application/x-mpegURL","url":"$FILM"}]},"subtitles":$subtitles}"""
        app.baseClient = OkHttpClient.Builder().addInterceptor { chain ->
            Response.Builder().request(chain.request()).protocol(Protocol.HTTP_1_1).code(200).message("OK")
                .body(said.toResponseBody()).build()
        }.build()
        val links = mutableListOf<ExtractorLink>()
        val files = mutableListOf<SubtitleFile>()
        runBlocking {
            Dailymotion().getUrl("https://www.dailymotion.com/embed/video/x1", null, files::add, links::add)
        }
        return links to files
    }

    private companion object {
        const val FILM = "https://media.test/film.m3u8"
    }
}
