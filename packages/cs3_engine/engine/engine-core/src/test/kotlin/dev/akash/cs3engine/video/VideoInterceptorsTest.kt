package dev.akash.cs3engine.video

import com.lagradost.cloudstream3.app
import dev.akash.cs3engine.host.ClearanceInterceptor
import okhttp3.Cache
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Response
import java.io.File
import java.util.Collections
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** The registry is the process's, as its numbers are: other tests' handles count too. */
class VideoInterceptorsTest {
    private val a = File("/extensions/a.cs3")
    private val b = File("/extensions/b.cs3")

    @BeforeTest
    @AfterTest
    fun clear() = VideoInterceptors.clear()

    /** A new one each time: a lambda that holds nothing would be the same one. */
    private fun interceptor(): Interceptor = object : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response = chain.proceed(chain.request())
    }

    /** The start of the engine [handle] is from, and its number. */
    private fun parts(handle: String): Pair<String, Long> {
        val (run, number) = assertNotNull(Regex("""cs3:([0-9a-f]{8})\.(\d+)""").matchEntire(handle), handle).destructured
        return run to number.toLong()
    }

    @Test
    fun `handles count up, and all carry this start of the engine`() {
        val interceptor = interceptor()
        val handles = List(3) { parts(VideoInterceptors.register(interceptor, a)) }
        val (run, first) = handles.first()
        assertEquals(listOf(run to first, run to first + 1, run to first + 2), handles)
        assertTrue(first >= 1)
    }

    @Test
    fun `a handle names its interceptor and the extension that gave it`() {
        val interceptors = List(2) { interceptor() }
        val handles = listOf(VideoInterceptors.register(interceptors[0], a), VideoInterceptors.register(interceptors[1], null))
        for ((handle, interceptor) in handles.zip(interceptors)) {
            assertSame(interceptor, VideoInterceptors.interceptorFor(handle))
            assertTrue(VideoInterceptors.knows(handle))
        }
        assertEquals(listOf(a, null), handles.map(VideoInterceptors::pluginOf))
    }

    @Test
    fun `an unknown handle has nothing, and neither has one of another start of the engine`() {
        val (run, number) = parts(VideoInterceptors.register(interceptor(), a))
        val anotherRun = if (run == "00000000") "00000001" else "00000000"
        for (unknown in listOf("cs3:$run.${number + 1}", "cs3:$anotherRun.$number", "$number", "")) {
            assertNull(VideoInterceptors.interceptorFor(unknown), unknown)
            assertNull(VideoInterceptors.pluginOf(unknown), unknown)
            assertNull(VideoInterceptors.clientFor(unknown), unknown)
            assertFalse(VideoInterceptors.knows(unknown), unknown)
        }
        assertTrue(VideoInterceptors.knows("cs3:$run.$number"))
    }

    @Test
    fun `a handle's client is CloudStream's as it is now behind the extension's interceptor, for a film of any length`() {
        val shared = app.baseClient
        val theExtensions = interceptor()
        val handle = VideoInterceptors.register(theExtensions, a)
        try {
            for (added in List(2) { interceptor() }) {
                app.baseClient = OkHttpClient.Builder().addInterceptor(ClearanceInterceptor).addInterceptor(added)
                    .cache(Cache(File("/nowhere"), 1)).callTimeout(1, TimeUnit.SECONDS).readTimeout(7, TimeUnit.SECONDS).build()
                val client = assertNotNull(VideoInterceptors.clientFor(handle))
                assertEquals(listOf(ClearanceInterceptor.ForVideo, theExtensions, ClearanceInterceptor, added), client.interceptors)
                assertNull(client.cache)
                assertEquals(0 to 7_000, client.callTimeoutMillis to client.readTimeoutMillis)
            }
        } finally {
            app.baseClient = shared
        }
    }

    @Test
    fun `the 1025th drops the one used longest ago`() {
        val handles = List(1_024) { VideoInterceptors.register(interceptor(), a) }
        assertEquals(emptyList(), handles.filterNot(VideoInterceptors::knows))
        // The first is used again, as by a stream that opens; the second is only asked about.
        assertNotNull(VideoInterceptors.interceptorFor(handles[0]))
        assertTrue(VideoInterceptors.knows(handles[1]))
        val last = VideoInterceptors.register(interceptor(), a)
        assertEquals(listOf(handles[1]), handles.filterNot(VideoInterceptors::knows))
        assertTrue(VideoInterceptors.knows(last))
    }

    @Test
    fun `forget drops the handles of that extension only`() {
        val ofA = List(2) { VideoInterceptors.register(interceptor(), a) }
        val others = listOf(VideoInterceptors.register(interceptor(), b), VideoInterceptors.register(interceptor(), null))
        VideoInterceptors.forget(a)
        for (handle in ofA) {
            assertFalse(VideoInterceptors.knows(handle))
            assertNull(VideoInterceptors.interceptorFor(handle))
            assertNull(VideoInterceptors.pluginOf(handle))
        }
        assertTrue(others.all(VideoInterceptors::knows))
    }

    @Test
    fun `clear drops them all, and no later handle takes the place of one`() {
        val old = VideoInterceptors.register(interceptor(), a)
        VideoInterceptors.clear()
        assertFalse(VideoInterceptors.knows(old))
        assertEquals(parts(old).second + 1, parts(VideoInterceptors.register(interceptor(), a)).second)
        assertFalse(VideoInterceptors.knows(old))
    }

    @Test
    fun `threads side by side each get handles of their own`() {
        val handles = Collections.synchronizedSet(mutableSetOf<String>())
        val threads = List(8) {
            thread {
                repeat(200) {
                    val handle = VideoInterceptors.register(interceptor(), a)
                    handles += handle
                    VideoInterceptors.interceptorFor(handle)
                }
            }
        }
        threads.forEach(Thread::join)
        assertEquals(1_600, handles.size)
        assertEquals(1_024, handles.count(VideoInterceptors::knows))
    }
}
