package dev.akash.skyplayer.screen

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.FakeDart
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class DisplayChannelTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    private fun answerTo(method: String): Any? {
        var answer: Any? = null
        val result = object : MethodChannel.Result {
            override fun success(value: Any?) {
                answer = value
            }

            override fun error(code: String, message: String?, details: Any?) = error("$code: $message")

            override fun notImplemented() {
                answer = "not implemented"
            }
        }
        DisplayChannel(context, FakeDart().engine.dartExecutor.binaryMessenger).use { it.onMethodCall(MethodCall(method, null), result) }
        return answer
    }

    @Test
    fun `the size is that of the display's mode, not the one that menus are drawn in`() {
        val tv = FakeTv(60f)
        val metrics = context.resources.displayMetrics
        val menus = metrics.widthPixels to metrics.heightPixels
        tv.switchToOtherSize()
        assertEquals("The menus stay", menus, metrics.widthPixels to metrics.heightPixels)
        assertNotEquals(720 to 576, menus)
        assertEquals(mapOf("width" to 720, "height" to 576), answerTo("size"))
        assertEquals("not implemented", answerTo("rate"))
    }
}
