package dev.akash.skystream

import android.app.Application
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

/** The calls here are those of `test/common/playback/external_start_test.dart`, by the same names. */
@RunWith(RobolectricTestRunner::class)
class PlayerIntentTest {
    @get:Rule val folder = TemporaryFolder()

    private val app: Application = RuntimeEnvironment.getApplication()
    private val link = "https://cdn.test/a%2Fb.m3u8?t=1&n=2#x"

    private fun call(address: String?, extras: Map<String, Any?>? = null) = MethodCall(
        "start",
        mapOf("package" to "org.videolan.vlc", "address" to address, "extras" to extras),
    )

    /** The intent for [address], where a file's path becomes the address of its name. */
    private fun intent(address: String?, extras: Map<String, Any?>? = null): Intent =
        PlayerIntent.of(app, call(address, extras)) { Uri.parse("content://files/${it.name}") }

    @Test fun aLinkIsViewedAsAVideoByThePlayerAlone() {
        val intent = intent(link)
        assertEquals(Intent.ACTION_VIEW, intent.action)
        assertEquals(link, intent.dataString)
        assertEquals("video/*", intent.type)
        assertEquals("org.videolan.vlc", intent.`package`)
        assertEquals(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION, intent.flags)
        assertNull(intent.extras)
    }

    /** What a player asks for by one type it doesn't find under another. */
    @Test fun eachExtraHasTheTypeThatPlayersAskFor() {
        val extras = intent(
            link,
            mapOf(
                "title" to "Glass Harbor · S1 E4",
                "position" to 5400000,
                "headers" to listOf("User-Agent", "Mozilla/5.0", "Cookie", "a=1; b=2"),
                "android.media.intent.extra.HTTP_HEADERS" to mapOf("Cookie" to "a=1; b=2"),
            ),
        ).extras!!
        assertEquals("Glass Harbor · S1 E4", extras.getString("title"))
        assertEquals(5400000, extras.getInt("position", -1))
        assertArrayEquals(
            arrayOf("User-Agent", "Mozilla/5.0", "Cookie", "a=1; b=2"),
            extras.getStringArray("headers"),
        )
        val headers: Bundle = extras.getBundle("android.media.intent.extra.HTTP_HEADERS")!!
        assertEquals(setOf("Cookie"), headers.keySet())
        assertEquals("a=1; b=2", headers.getString("Cookie"))
        assertEquals(4, extras.size())
    }

    @Test fun aFileGetsAnAddressThatThePlayerMayRead() {
        val film = folder.newFile("Glass Harbor #1 100%.mkv")
        assertEquals("content://files/Glass Harbor #1 100%.mkv", intent(film.path).dataString)
    }

    @Test fun aFileThatIsNotThereIsRefused() {
        assertThrows(IllegalArgumentException::class.java) { intent("${folder.root}/none.mkv") }
    }

    @Test fun contentPassesAsItIs() {
        val address = "content://media/external/video/media/42"
        assertEquals(address, intent(address).dataString)
    }

    /** An extension names the address: a player must not be let into what only this app may read. */
    @Test fun whatIsPrivateToThisAppIsRefused() {
        val own = File(app.filesDir.apply { mkdirs() }, "app.sqlite").apply { writeText("x") }
        // Around it: a path that doesn't begin with our folder's, and ends in it.
        File(app.dataDir.parentFile, "detour").mkdirs()
        val detour = "${app.dataDir.parent}/detour/../${own.relativeTo(app.dataDir.parentFile!!)}"
        assertTrue(File(detour).exists())
        for (address in listOf(
            own.path,
            detour,
            "content://${app.packageName}.fileProvider/internal_files/app.sqlite",
            "content://0@${app.packageName}.fileProvider/internal_files/app.sqlite",
            "content://${app.packageName}/x",
        )) {
            assertThrows(address, IllegalArgumentException::class.java) { intent(address) }
        }
        val neighbour = "content://${app.packageName}x.provider/x"
        assertEquals(neighbour, intent(neighbour).dataString)
    }

    @Test fun aCallWithoutAnAddressIsRefused() {
        assertThrows(IllegalArgumentException::class.java) { intent(null) }
    }

    /** What the channel is answered with. */
    private class Answer : MethodChannel.Result {
        var value: Any? = "nothing"
        override fun success(result: Any?) { value = result }
        override fun error(code: String, message: String?, details: Any?) { value = "$code $message $details" }
        override fun notImplemented() { value = "notImplemented" }
    }

    private fun answerTo(call: MethodCall, context: Context = app) =
        Answer().also { PlayerIntent.start(context, call, it) }.value

    @Test fun thePlayerIsStartedAndTheAnswerIsTrue() {
        assertEquals(true, answerTo(call(link, mapOf("position" to 1000))))
        val started = shadowOf(app).nextStartedActivity
        assertEquals("org.videolan.vlc", started.`package`)
        assertEquals(1000, started.getIntExtra("position", -1))
    }

    @Test fun aPlayerThatIsNotThereIsAnsweredWithFalse() {
        shadowOf(app).checkActivities(true)
        assertEquals(false, answerTo(call(link)))
    }

    /** Its text would hold the address, which the log must not. */
    @Test fun anyOtherEndIsAnErrorThatNamesItsKindAlone() {
        assertEquals("FAILED IllegalArgumentException null", answerTo(call("/none/Glass Harbor.mkv")))
        val refusing = object : android.content.ContextWrapper(app) {
            override fun startActivity(intent: Intent) = throw SecurityException("no right to ${intent.data}")
        }
        assertEquals("FAILED SecurityException null", answerTo(call(link), refusing))
        assertNull(shadowOf(app).nextStartedActivity)
    }
}
