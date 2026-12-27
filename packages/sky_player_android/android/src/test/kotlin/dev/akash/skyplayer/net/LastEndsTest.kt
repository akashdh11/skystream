package dev.akash.skyplayer.net

import android.net.Uri
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
internal class LastEndsTest {
    private var nowMs = 5_000L
    private val ends = LastEnds { nowMs * 1_000_000 }

    private fun ago(address: String) = ends.agoMs(Uri.parse(address))

    @Test
    fun `it knows for each server when its last connection was over, whatever was asked for there`() {
        assertNull(ago("https://films.example/one.mkv"))
        ends.ended(Uri.parse("https://films.example/one.mkv?word=1"))
        nowMs += 700
        assertEquals(700L, ago("https://Films.example/two.mkv"))
        assertNull("another server", ago("https://films.example:8443/one.mkv"))
        ends.ended(Uri.parse("https://films.example/two.mkv"))
        nowMs += 100
        assertEquals(100L, ago("https://films.example/one.mkv"))
    }

    @Test
    fun `behind the app's own proxy each address is a server of its own`() {
        ends.ended(Uri.parse("http://127.0.0.1:4000/p?url=one"))
        assertEquals(0L, ago("http://127.0.0.1:4000/p?url=one"))
        assertNull(ago("http://127.0.0.1:4000/p?url=two"))
    }

    @Test
    fun `it forgets the one that was asked for longest ago`() {
        for (number in 0..16) ends.ended(Uri.parse("https://s$number.example/film"))
        assertNull(ago("https://s0.example/film"))
        assertEquals(List(16) { 0L }, (1..16).map { ago("https://s$it.example/film") })
    }
}
