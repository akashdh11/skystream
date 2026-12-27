package dev.akash.cs3engine.android

import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.akash.cs3engine.Engine
import dev.akash.cs3engine.Json
import dev.akash.cs3engine.PluginLoader
import dev.akash.cs3engine.PreparedPlugin
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.test.assertEquals
import kotlin.test.assertNotSame
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue
import kotlin.test.fail

// Robolectric runs the test on the main looper's thread, and runs that looper only when asked: an answer posted to it
// never comes here.
@RunWith(RobolectricTestRunner::class)
class Cs3EnginePluginTest {
    /** As the plugin's own: the main thread's dispatcher. */
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    @After
    fun cancel() = scope.cancel()

    private object NoPlugins : PluginLoader {
        override fun prepare(file: File) = PreparedPlugin(Cs3EnginePluginTest::class.java.classLoader!!)
    }

    /** What a call's [MethodChannel.Result] heard, and on which thread. */
    private class Answer : MethodChannel.Result {
        val heard = CountDownLatch(1)
        val response = AtomicReference<Any?>()
        val thread = AtomicReference<Thread>()

        override fun success(result: Any?) {
            response.set(result)
            thread.set(Thread.currentThread())
            heard.countDown()
        }

        override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) =
            fail("error $errorCode: $errorMessage")

        override fun notImplemented() = fail("not implemented")

        fun await(): Answer {
            assertTrue(heard.await(10, TimeUnit.SECONDS), "no answer while the main looper doesn't run")
            return this
        }
    }

    @Test
    fun `a call is answered on the engine's thread, not the main looper`() {
        val engine = Engine(NoPlugins, { ApplicationProvider.getApplicationContext() }, "android")
        val respondedOn = AtomicReference<Thread>()
        val answer = Answer()
        Cs3EnginePlugin.answer(scope, """{"id":7,"method":"hello"}""", answer) { request ->
            engine.respond(request).also { respondedOn.set(Thread.currentThread()) }
        }
        answer.await()
        assertNotSame(Looper.getMainLooper().thread, answer.thread.get())
        assertSame(respondedOn.get(), answer.thread.get())
        val response = Json.mapper.readTree(answer.response.get() as String)
        assertEquals(7, response["id"].asInt())
        assertEquals("android", response["result"]["platform"].asText())
    }

    @Test
    fun `an engine that can't start still answers, with the request's id, off the main looper`() {
        val answer = Answer()
        Cs3EnginePlugin.answer(scope, """{"id":8,"method":"hello"}""", answer) {
            throw IllegalStateException("no engine")
        }
        answer.await()
        assertNotSame(Looper.getMainLooper().thread, answer.thread.get())
        val response = Json.mapper.readTree(answer.response.get() as String)
        assertEquals(8, response["id"].asInt())
        assertEquals("java.lang.IllegalStateException", response["error"]["type"].asText())
    }

    @Test
    fun `a call the plugin's detaching cancels is never answered`() {
        val started = CountDownLatch(1)
        val answer = Answer()
        val call = Cs3EnginePlugin.answer(scope, """{"id":9,"method":"search"}""", answer) {
            started.countDown()
            awaitCancellation()
        }
        assertTrue(started.await(10, TimeUnit.SECONDS))
        // As onDetachedFromEngine does.
        scope.cancel()
        runBlocking { withTimeout(10_000) { call.join() } }
        assertNull(answer.response.get())
    }
}
