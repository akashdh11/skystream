package dev.akash.skyplayer.net

import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import java.nio.ByteBuffer
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import org.chromium.net.CronetException
import org.chromium.net.UrlRequest
import org.chromium.net.UrlResponseInfo
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Our layer over Cronet by itself: what happens between two hosts. */
@RunWith(RobolectricTestRunner::class)
internal class CronetWithCookiesTest {
    @get:Rule
    val bench = NetworkBench()

    private val origin get() = bench.origin
    private val engine = FakeCronet()
    private val callbacks = Executors.newSingleThreadExecutor()

    @After
    fun end() {
        callbacks.shutdownNow()
    }

    /** Notes what it is told, in order, and follows redirects when [follows] says so. */
    private class Told(val follows: (UrlRequest) -> Unit = { it.followRedirect() }) : UrlRequest.Callback() {
        val words = LinkedBlockingQueue<String>()

        fun next(): String? = words.poll(10, TimeUnit.SECONDS)

        override fun onRedirectReceived(request: UrlRequest, info: UrlResponseInfo, newLocationUrl: String) {
            words += "redirect"
            follows(request)
        }

        override fun onResponseStarted(request: UrlRequest, info: UrlResponseInfo) {
            words += "started ${info.httpStatusCode}"
        }

        override fun onReadCompleted(request: UrlRequest, info: UrlResponseInfo, buffer: ByteBuffer) {
            words += "read"
        }

        override fun onSucceeded(request: UrlRequest, info: UrlResponseInfo) {
            words += "succeeded"
        }

        override fun onFailed(request: UrlRequest, info: UrlResponseInfo?, error: CronetException) {
            words += "failed"
        }

        override fun onCanceled(request: UrlRequest, info: UrlResponseInfo?) {
            words += "cancelled"
        }
    }

    private fun request(told: Told, address: String, executor: Executor = callbacks) =
        CronetWithCookies(engine, SkyCookies()).newUrlRequestBuilder(address, told, executor).build()

    @Test
    fun `every hop is a request of its own, and the one before it is let go of`() {
        origin.redirect("/a", "/b")
        origin.redirect("/b", "/c")
        origin.serve("/c", "c".toByteArray())
        val told = Told()
        val request = request(told, origin.at("/a"))
        request.start()
        assertEquals(listOf("redirect", "redirect", "started 200"), List(3) { told.next() })
        assertEquals(listOf("/a", "/b", "/c").map(origin::at), engine.requests.map { it.url })
        assertEquals(listOf(true, true, false), engine.requests.map { it.isDone })
        assertFalse(request.isDone)
        request.cancel()
        // Only the last word of the whole: the two before it end in silence.
        assertEquals("cancelled", told.next())
        assertTrue(request.isDone)
        assertEquals(0, told.words.size)
    }

    @Test
    fun `cancelled between two hosts, nothing goes on`() {
        origin.redirect("/a", "/b")
        origin.serve("/b", "b".toByteArray())
        val told = Told {}
        val request = request(told, origin.at("/a"))
        request.start()
        assertEquals("redirect", told.next())
        request.cancel()
        assertEquals("cancelled", told.next())
        request.followRedirect()
        assertTrue(request.isDone)
        assertEquals(1, engine.requests.size)
    }

    @Test
    fun `cancelled while the next hop is made, that one ends too`() {
        origin.redirect("/a", "/b")
        origin.serve("/b", "b".toByteArray())
        val making = CountDownLatch(1)
        val cancelling = CountDownLatch(1)
        engine.beforeBuild = { address ->
            if (address.endsWith("/b")) {
                making.countDown()
                // Until the other thread stands at the door, or is through already.
                cancelling.await(10, TimeUnit.SECONDS)
            }
        }
        val told = Told()
        val request = request(told, origin.at("/a"))
        request.start()
        assertTrue(making.await(10, TimeUnit.SECONDS))
        val cancel = Thread { request.cancel() }
        cancel.start()
        waitUntil("it is there") { cancel.state in setOf(Thread.State.BLOCKED, Thread.State.TERMINATED) }
        cancelling.countDown()
        cancel.join()
        assertEquals("redirect", told.next())
        assertEquals("cancelled", told.next())
        assertTrue(engine.requests.all { it.isDone })
    }

    @Test
    fun `its state is that of the request that runs`() {
        origin.redirect("/a", "/b")
        origin.serve("/b", "b".toByteArray())
        val told = Told()
        val request = request(told, origin.at("/a"))
        val states = LinkedBlockingQueue<Int>()
        val listener = object : UrlRequest.StatusListener() {
            override fun onStatus(status: Int) {
                states += status
            }
        }
        // Media3 waits for the answer without an end, so there has to be one at any time.
        request.getStatus(listener)
        assertEquals(UrlRequest.Status.INVALID, states.poll(10, TimeUnit.SECONDS))
        request.start()
        assertEquals(listOf("redirect", "started 200"), List(2) { told.next() })
        request.getStatus(listener)
        assertEquals(UrlRequest.Status.WAITING_FOR_RESPONSE, states.poll(10, TimeUnit.SECONDS))
        request.cancel()
        assertEquals("cancelled", told.next())
        request.getStatus(listener)
        assertEquals(UrlRequest.Status.INVALID, states.poll(10, TimeUnit.SECONDS))
    }

    @Test
    fun `a request that can't be made fails, wherever on the way`() {
        engine.beforeStart = { throw IllegalArgumentException("hidden") }
        bench.cronet = { engine }
        fun failure() = assertThrows(HttpDataSource.HttpDataSourceException::class.java) {
            bench.open(sourceOf(origin.at("/a"))).file().read(origin.at("/a"))
        }
        assertFalse(failure().stackTraceToString().contains("hidden"))

        engine.beforeStart = { if (it.url.endsWith("/b")) throw IllegalArgumentException("hidden") }
        origin.redirect("/a", "/b")
        assertFalse(failure().stackTraceToString().contains("hidden"))
        assertEquals(1, origin.asked.size)
    }

    @Test
    fun `anything but a GET is refused, and not sent as one`() {
        val builder = CronetWithCookies(engine, SkyCookies()).newUrlRequestBuilder(origin.at("/a"), Told(), callbacks)
        assertThrows(IllegalArgumentException::class.java) { builder.setHttpMethod("POST") }
    }

    @Test
    fun `a loader that gives up leaves nothing running`() {
        origin.redirect("/a", "/b")
        origin.serve("/b", "0123456789".toByteArray())
        bench.cronet = { engine }
        val source = bench.open(sourceOf(origin.at("/a"))).file().createDataSource()
        source.open(DataSpec.Builder().setUri(origin.at("/a")).build())
        source.close()
        assertTrue(engine.requests.all { it.isDone })
    }
}
