package dev.akash.cs3engine.android

import com.lagradost.cloudstream3.app
import dev.akash.cs3engine.video.VideoInterceptors
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Response
import org.junit.After
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

// No engine runs in these: the player may ask before one does.
@RunWith(RobolectricTestRunner::class)
class Cs3VideoTest {
    @After
    fun clear() = VideoInterceptors.clear()

    private val extension = File("/extensions/a.cs3")

    /** A new one each time: a lambda that holds nothing would be the same one. */
    private fun interceptor(): Interceptor = object : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response = chain.proceed(chain.request())
    }

    @Test
    fun `a handle has a client for as long as the registry holds it`() {
        val handle = VideoInterceptors.register(interceptor(), extension)
        assertNotNull(Cs3Video.clientFor(handle))
        VideoInterceptors.forget(extension)
        assertNull(Cs3Video.clientFor(handle))
        assertNull(Cs3Video.clientFor("cs3:another start's.1"))
    }

    @Test
    fun `the client has the extension's interceptor in front of CloudStream's shared client as it is now, not as it was`() {
        val theExtensions = interceptor()
        val handle = VideoInterceptors.register(theExtensions, extension)
        val shared = app.baseClient
        try {
            for (added in List(2) { interceptor() }) {
                app.baseClient = OkHttpClient.Builder().addInterceptor(added).build()
                assertEquals(listOf(theExtensions, added), assertNotNull(Cs3Video.clientFor(handle)).interceptors.takeLast(2))
            }
        } finally {
            app.baseClient = shared
        }
    }
}
