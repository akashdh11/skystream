package dev.akash.skyplayer

import android.os.Build
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Label
import androidx.media3.common.Metadata
import androidx.media3.common.Timeline
import androidx.media3.common.TrackGroup
import androidx.media3.common.Tracks
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.extractor.metadata.icy.IcyInfo
import java.io.IOException
import java.net.UnknownHostException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowLog
import org.robolectric.util.ReflectionHelpers

@RunWith(RobolectricTestRunner::class)
class Media3LogTest {
    @Before
    fun install() = Media3Log.install()

    /** What came out: the level, the tag and the text of each line, with what an exception says. */
    private fun lines() = ShadowLog.getLogs().filter { it.tag == "Loader" }
        .map { listOf(it.type, listOfNotNull(it.msg, it.throwable).joinToString()) }

    @Test
    fun `a line without an exception stays as it is, at its level`() {
        androidx.media3.common.util.Log.d("Loader", "one")
        androidx.media3.common.util.Log.i("Loader", "two")
        androidx.media3.common.util.Log.w("Loader", "three")
        androidx.media3.common.util.Log.e("Loader", "four")
        assertEquals(
            listOf(listOf(Log.DEBUG, "one"), listOf(Log.INFO, "two"), listOf(Log.WARN, "three"), listOf(Log.ERROR, "four")),
            lines(),
        )
    }

    @Test
    fun `an exception goes without its words, and its causes too`() {
        // As an extension's interceptor may throw it, and Media3 logs every failed load.
        val cause = UnknownHostException("https://host.test/film.mp4?token=secret")
        val e = IOException("Can't reach https://host.test/film.mp4?token=secret", cause)
        androidx.media3.common.util.Log.d("Loader", "Load failed", e)
        androidx.media3.common.util.Log.i("Loader", "Load failed", e)
        androidx.media3.common.util.Log.w("Loader", "Load failed", e)
        androidx.media3.common.util.Log.e("Loader", "Load failed", e)

        assertEquals(listOf(Log.DEBUG, Log.INFO, Log.WARN, Log.ERROR), lines().map { it.first() })
        for ((_, text) in lines()) {
            text as String
            assertFalse(text, text.contains("secret") || text.contains("host.test"))
            // What is left says what broke, and where.
            assertTrue(text, text.startsWith("Load failed"))
            assertTrue(text, text.contains("java.io.IOException"))
            assertTrue(text, text.contains("java.net.UnknownHostException"))
            assertTrue(text, text.contains("Media3LogTest.kt:"))
        }
    }

    @Test
    fun `a licence that can't be read isn't told`() {
        // Below Android 8.1 Media3 writes the ID and the key anew, and logs all of an answer that is none.
        val adjust = Class.forName("androidx.media3.exoplayer.drm.ClearKeyUtil")
            .getMethod("adjustResponseData", ByteArray::class.java)
            .apply { isAccessible = true }
        val now = Build.VERSION.SDK_INT
        ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", 26)
        try {
            adjust(null, "no JSON, and yet a secret".toByteArray())
        } finally {
            ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", now)
        }
        val line = ShadowLog.getLogs().single { it.tag == "ClearKeyUtil" }
        assertFalse(line.msg.contains("secret"))
        assertTrue(line.msg, line.msg.contains("org.json.JSONException"))
    }

    @Test
    fun `causes that go round in a circle come to an end`() {
        val first = IOException("one")
        val second = IOException("two", first)
        first.initCause(second)
        androidx.media3.common.util.Log.e("Loader", "Load failed", first)
        assertEquals(1, lines().size)
    }

    @Test
    fun `the steps say nothing of titles and tags, and a minified app has them`() {
        val icy = IcyInfo(ByteArray(0), "A secret title", "https://host.test/secret")
        val format = Format.Builder().setSampleMimeType("audio/mpeg").setMetadata(Metadata(icy))
            .setLabels(listOf(Label("en", "[secret.test] English"), Label("de", "secret"))).setLanguage("en")
            .setRoleFlags(C.ROLE_FLAG_DUB).build()
        val group = Tracks.Group(TrackGroup(format), false, intArrayOf(C.FORMAT_HANDLED), booleanArrayOf(true))
        val time = AnalyticsListener.EventTime(0, Timeline.EMPTY, 0, null, 0, Timeline.EMPTY, 0, null, 0, 0)
        val steps = Steps()
        steps.onMetadata(time, Metadata(icy))
        steps.onTracksChanged(time, Tracks(listOf(group)))
        steps.onAudioInputFormatChanged(time, format, null)
        steps.onIsPlayingChanged(time, true)
        val told = ShadowLog.getLogs().filter { it.tag == "SkyPlayer" }
        assertFalse("$told", told.any { "secret" in it.msg })
        assertTrue("$told", told.any { "audio/mpeg" in it.msg } && "isPlaying" in told.last().msg)
        assertTrue("$told", told.any { it.msg.endsWith("language=en, roleFlags=[dub], supported=YES") })
        assertEquals(setOf(Log.INFO), told.map { it.type }.toSet())
    }

    @Test
    fun `an exception without a place is told all the same`() {
        val e = object : IOException("https://host.test/secret") {
            override fun fillInStackTrace(): Throwable = this
        }
        androidx.media3.common.util.Log.e("Loader", "Load failed", e)
        val (_, text) = lines().single()
        assertTrue(text as String, text.contains(e.javaClass.name) && !text.contains("secret"))
    }
}
