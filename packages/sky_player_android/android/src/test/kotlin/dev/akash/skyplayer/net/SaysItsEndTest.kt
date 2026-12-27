package dev.akash.skyplayer.net

import androidx.media3.common.C
import androidx.media3.datasource.DataSpec
import mockwebserver3.MockResponse
import okhttp3.Protocol
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Whether the end of an answer without a length is the end of the file, over both stacks. */
@RunWith(RobolectricTestRunner::class)
internal class SaysItsEndTest {
    @get:Rule
    val bench = NetworkBench()

    private val film = "0123456789".toByteArray()

    private val chunks = MockResponse.Builder().chunkedBody(Buffer().write(film), 4).build()

    /** Reads the film to its end, and gives what its server has said of that. */
    private fun saysItsEnd(origin: Origin): Boolean {
        val said = mutableListOf<Boolean>()
        val ends = object : AnswerEnds {
            override fun answered(position: Long, headers: Map<String, List<String>>) {
                said += saysItsEnd(headers)
            }

            override fun at(position: Long, received: Long) = null
        }
        val source = bench.open(sourceOf(origin.at("/film"))).file(ends = ends).createDataSource()
        assertEquals(C.LENGTH_UNSET.toLong(), source.open(DataSpec.Builder().setUri(origin.at("/film")).build()))
        val buffer = ByteArray(100)
        var size = 0
        while (true) size += source.read(buffer, size, buffer.size - size).takeIf { it >= 0 } ?: break
        source.close()
        assertEquals("0123456789", String(buffer, 0, size))
        return said.single()
    }

    @Test
    fun `over HTTP 1 it does so in chunks, and not where only the connection closes`() {
        bench.origin.on("/film") { chunks }
        assertTrue(saysItsEnd(bench.origin))
        bench.origin.on("/film") { Origin.withoutLength(film, it) }
        assertFalse(saysItsEnd(bench.origin))
    }

    @Test
    fun `over HTTP 2 it always does`() {
        val protocols = listOf(Protocol.H2_PRIOR_KNOWLEDGE)
        bench.appClient = bench.appClient.newBuilder().protocols(protocols).build()
        Origin(protocols = protocols).use { origin ->
            origin.on("/film") { MockResponse.Builder().body(Buffer().write(film)).removeHeader("Content-Length").build() }
            assertTrue(saysItsEnd(origin))
        }
    }

    @Test
    fun `and so it does over Cronet, which has names of its own for that`() {
        val cronet = FakeCronet()
        bench.cronet = { cronet }
        bench.origin.on("/film") { chunks }
        assertTrue("in chunks", saysItsEnd(bench.origin))
        bench.origin.on("/film") { Origin.withoutLength(film, it) }
        for ((protocol, isInFrames) in listOf("h2" to true, "h3" to true, "quic/1+spdy/3" to true, "" to false, "http/1.1" to false)) {
            cronet.protocol = protocol
            assertEquals(protocol, isInFrames, saysItsEnd(bench.origin))
        }
        assertEquals("all of it came over Cronet", 6, cronet.requests.size)
    }
}
