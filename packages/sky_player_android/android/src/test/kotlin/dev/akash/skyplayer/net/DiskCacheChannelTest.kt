package dev.akash.skyplayer.net

import android.os.Handler
import android.os.Looper
import dev.akash.skyplayer.FakeDart
import dev.akash.skyplayer.MainClock
import dev.akash.skyplayer.store.KeptFilm
import dev.akash.skyplayer.store.isGone
import dev.akash.skyplayer.store.playedFilm
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** The film that was closed last. The disk cache is [HttpStacksTest]'s. */
@RunWith(RobolectricTestRunner::class)
internal class DiskCacheChannelTest {
    @get:Rule
    val net = NetworkBench()

    @get:Rule
    val folder = TemporaryFolder()

    private val clock = object : MainClock {
        override val nowMs = 0L
        override fun later(delayMs: Long, what: Runnable) = Unit
        override fun cancel(what: Runnable) = Unit
    }
    private val kept = KeptFilm(clock) { Long.MAX_VALUE }
    private val film by lazy { playedFilm(folder.root) }
    private val store by lazy { film.store!! }

    /** The answers so far. */
    private val said = mutableListOf<Any?>()

    private fun ask(method: String) {
        val result = object : MethodChannel.Result {
            override fun success(value: Any?) {
                said += value
            }

            override fun error(code: String, message: String?, details: Any?) = error("$code: $message")

            override fun notImplemented() = error(method)
        }
        DiskCacheChannel(net.context, kept, FakeDart().engine.dartExecutor.binaryMessenger).use {
            it.onMethodCall(MethodCall(method, null), result)
        }
    }

    private fun close() {
        assertFalse(store.isGone)
        kept.take(this)
        kept.keep(film, closer = this)
    }

    @Test
    fun `the settings count it, and empty it with the rest`() {
        close()
        ask("bytes")
        assertTrue("$said", said.single() as Long > 0)
        ask("clear")
        assertTrue(store.isGone)
        ask("bytes")
        assertEquals(listOf(null, 0L), said.drop(1))
    }

    @Test
    fun `it is forgotten, also where its player was only just asked to close`() {
        Handler(Looper.getMainLooper()).post(::close)
        ask("forget")
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(store.isGone)
        assertEquals(listOf(null), said)
    }
}
