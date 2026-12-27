package dev.akash.skyplayer.net

import mockwebserver3.RecordedRequest
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Protocol
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A `Host` of a source's own: for the server behind its address, which may need it, and for no other. */
@RunWith(RobolectricTestRunner::class)
internal class HostTest {
    @get:Rule
    val bench = NetworkBench()

    /** A source that is addressed by number, on a device that has Cronet. */
    private fun open(origin: Origin, handle: String? = null): SourceNetwork {
        bench.cronet = { FakeCronet() }
        val source = sourceOf(origin.at("/list", NUMBER), StreamKind.HLS, mapOf("host" to NAME), handle = handle)
        return bench.open(source).also { assertEquals(NetworkStack.OKHTTP, it.stack) }
    }

    /** HTTP/2 has a name of its own for it. */
    private fun RecordedRequest.host() = one("Host") ?: one(":authority")

    @Test
    fun `its server hears it with every request, and after a redirect within it`() {
        for (protocol in listOf(Protocol.HTTP_1_1, Protocol.H2_PRIOR_KNOWLEDGE)) {
            bench.appClient = OkHttpClient.Builder().protocols(listOf(protocol)).build()
            val origin = Origin(protocols = listOf(protocol))
            origin.redirect("/1.ts", "/moved.ts")
            for (path in listOf("/list", "/moved.ts", "/secret")) origin.serve(path, path.toByteArray())

            val network = open(origin)
            network.source(Role.PLAYLIST).read(origin.at("/list", NUMBER))
            network.source(Role.MEDIA).read(origin.at("/1.ts", NUMBER))
            network.source(Role.KEY).read(origin.at("/secret", NUMBER))
            assertEquals("$protocol", List(4) { NAME }, origin.asked.map { it.host() })
            origin.close()
        }
    }

    @Test
    fun `no other server hears it, on the way there or asked directly`() {
        val origin = bench.origin
        val otherPort = Origin()
        origin.redirect("/list", origin.at("/second", host = "cdn.example"))
        origin.redirect("/second", otherPort.at("/third", NUMBER))
        otherPort.redirect("/third", origin.at("/fourth", NUMBER))
        origin.serve("/fourth", "list".toByteArray())
        origin.serve("/1.ts", "segment".toByteArray())

        val network = open(origin)
        assertEquals("list", network.source(Role.PLAYLIST).read(origin.at("/list", NUMBER)))
        assertEquals("segment", network.source(Role.MEDIA).read(origin.at("/1.ts", host = "cdn.example")))
        assertEquals(
            listOf(NAME, "cdn.example:${origin.port}", NAME, "cdn.example:${origin.port}"),
            origin.asked.map { it.host() },
        )
        assertEquals("$NUMBER:${otherPort.port}", otherPort.asked.single().host())
        otherPort.close()
    }

    @Test
    fun `one that an interceptor names stays`() {
        bench.interceptBy {
            Interceptor { it.proceed(it.request().newBuilder().header("Host", "signed.example").build()) }
        }
        val origin = bench.origin
        origin.serve("/list", "list".toByteArray())
        open(origin, handle = "x:1").source(Role.PLAYLIST).read(origin.at("/list", NUMBER))
        assertEquals("signed.example", origin.asked.single().host())
    }

    private companion object {
        const val NUMBER = "127.0.0.1"
        const val NAME = "films.example"
    }
}
