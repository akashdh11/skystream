package dev.akash.skyplayer.session

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import dev.akash.skyplayer.net.waitUntil
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okio.Buffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
internal class ArtworkTest {
    private val web = MockWebServer().apply { start() }

    @After
    fun close() = web.close()

    @get:Rule
    val folder = TemporaryFolder()

    /** What is to run on the main thread: this test's. */
    private val posted = ConcurrentLinkedQueue<Runnable>()
    private var news = 0
    private val artwork = Artwork(post = { posted += it }, timeoutMs = 1_000) { news++ }

    private fun poster(width: Int, height: Int): ByteArray {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.RED) }
        return ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }

    private fun serve(bytes: ByteArray) = web.enqueue(MockResponse.Builder().body(Buffer().write(bytes)).build())

    private fun waitForNews() {
        waitUntil("the picture is there") { posted.isNotEmpty() }
        while (true) (posted.poll() ?: break).run()
    }

    private fun waitForTheEnd() =
        waitUntil("nobody fetches any more") { Thread.getAllStackTraces().keys.none { it.name == "SkyPlayer artwork" } }

    @Test
    fun `a poster is fetched once, and made small`() {
        serve(poster(1_000, 1_500))
        val address = web.url("/poster.png").toString()
        artwork.show(address, doh = null)
        artwork.show(address, doh = null)
        assertNull(artwork.picture)
        waitForNews()
        val picture = artwork.picture!!
        BitmapFactory.decodeByteArray(picture, 0, picture.size).run { assertEquals(341 to 512, width to height) }
        assertEquals(1, news)
        artwork.show(address, doh = null)
        assertEquals(1, web.requestCount)
    }

    @Test
    fun `one that the app has already is read from its file`() {
        val file = File(folder.root, "poster.png").apply { writeBytes(poster(200, 300)) }
        artwork.show(file.toURI().toString(), doh = null)
        waitForNews()
        val picture = artwork.picture!!
        BitmapFactory.decodeByteArray(picture, 0, picture.size).run { assertEquals(200 to 300, width to height) }
    }

    /** It is held in memory while it is read, and a poster has a few hundred kB. */
    @Test
    fun `one of more than eight megabytes is left alone`() {
        val file = File(folder.root, "poster.png").apply { writeBytes(poster(200, 300) + ByteArray(8 * 1024 * 1024)) }
        artwork.show(file.toURI().toString(), doh = null)
        waitForTheEnd()
        assertTrue(posted.isEmpty())
        assertNull(artwork.picture)
    }

    @Test
    fun `the next episode doesn't show the last one's`() {
        serve(poster(100, 100))
        artwork.show(web.url("/1.png").toString(), doh = null)
        waitForNews()
        web.enqueue(MockResponse.Builder().body(Buffer().write(poster(50, 50))).headersDelay(300, TimeUnit.MILLISECONDS).build())
        artwork.show(web.url("/2.png").toString(), doh = null)
        assertNull(artwork.picture)
        // It is left before it is there.
        artwork.end()
        waitForTheEnd()
        while (true) (posted.poll() ?: break).run()
        assertNull(artwork.picture)
        assertEquals(1, news)
    }

    @Test
    fun `a dead one costs nothing but the picture`() {
        for (answer in listOf(
            MockResponse.Builder().code(404).body("no").build(),
            MockResponse.Builder().body("this is no picture").build(),
            // It never comes.
            MockResponse.Builder().headersDelay(1, TimeUnit.MINUTES).build(),
        )) {
            web.enqueue(answer)
            artwork.show(web.url("/${web.requestCount}.png").toString(), doh = null)
            waitForTheEnd()
        }
        for (address in listOf("", "nonsense", "http://", "content://some.app/secret", "file:///no/such.png")) {
            artwork.show(address, doh = null)
            waitForTheEnd()
        }
        assertTrue(posted.isEmpty())
        assertNull(artwork.picture)
    }
}
