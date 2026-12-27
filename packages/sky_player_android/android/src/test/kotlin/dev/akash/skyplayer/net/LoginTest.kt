package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What needs an address that only Cronet can read. The rest is in `RequestsTest`, with real requests. */
@RunWith(RobolectricTestRunner::class)
class LoginTest {
    /** Cronet, as far as a login goes. It is led to [leadsTo], where nothing comes. */
    private class Web : HttpDataSource by DefaultHttpDataSource.Factory().createDataSource() {
        var leadsTo: Uri? = null
        var login: String? = null

        override fun setRequestProperty(name: String, value: String) {
            login = value
        }

        override fun clearRequestProperty(name: String) {
            login = null
        }

        override fun open(dataSpec: DataSpec) = 0L
        override fun getUri() = leadsTo
        override fun close() = Unit
    }

    private val web = Web()
    private val headers = mapOf("Authorization" to "Basic x")
    private val login = Login.of(sourceOf("https://films.example/list", headers = headers))!!

    private fun loginAt(address: String): String? {
        login.addTo(web, Uri.parse(address))
        return web.login
    }

    private fun readsList(address: String, leadsTo: String = address) {
        web.leadsTo = Uri.parse(leadsTo)
        val list = login.learnsFrom(web)
        list.open(DataSpec(Uri.parse(address)))
        list.close()
    }

    @Test
    fun `a server whose address OkHttp can't read is a stranger like any other`() {
        val odd = "https://far%20away.example/list"
        assertNull(odd.toHttpUrlOrNull())
        // Nobody has been led away yet, and the source may name it itself.
        readsList("https://films.example/list")
        assertEquals("Basic x", loginAt(odd))
        readsList(odd)
        assertEquals("Basic x", loginAt(odd))

        readsList("https://films.example/list", leadsTo = odd)
        val asked = listOf(odd, "https://c.example/1", "https://films.example/1")
        assertEquals(listOf(null, null, "Basic x"), asked.map(::loginAt))
    }

    @Test
    fun `nor does such a one get it behind a stranger that can be read`() {
        readsList("https://films.example/list", leadsTo = "https://moved.example/list")
        assertNull(loginAt("https://far%20away.example/1"))
    }
}
