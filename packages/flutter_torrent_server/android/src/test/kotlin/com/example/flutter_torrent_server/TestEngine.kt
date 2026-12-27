package com.example.flutter_torrent_server

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.CompletableFuture
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import org.mockito.Mockito.mock
import org.mockito.Mockito.`when`

/** The app's main thread, as these tests name it. */
internal const val MAIN = "main-thread"

/** What Dart got for a call, and on which thread. */
internal data class Reply(val value: Any?, val error: String?, val thread: String)

/** The answer to one call. */
internal class Answer : MethodChannel.Result {
    private val first = CompletableFuture<Reply>()

    /** How many answers came: Flutter allows one. */
    val count = AtomicInteger()

    val isWaiting get() = !first.isDone

    fun within(seconds: Long): Reply = first.get(seconds, TimeUnit.SECONDS)

    override fun success(result: Any?) = reply(result, null)

    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) =
        reply(null, errorCode)

    override fun notImplemented() = reply(null, "not implemented")

    private fun reply(value: Any?, error: String?) {
        count.incrementAndGet()
        first.complete(Reply(value, error, Thread.currentThread().name))
    }
}

/**
 * A Flutter engine with the plugin in it. Several with one [shared] and one
 * [android] are in one process, where [main] is the main thread of them all.
 */
internal class TestEngine(
    cacheDir: File,
    shared: SharedTorrServer,
    private val main: MainThread,
    android: FakeAndroid = FakeAndroid(shared, main),
) {
    private val binding = mock(FlutterPluginBinding::class.java)
    private val plugin =
        FlutterTorrentServerPlugin(shared, android.hold, { android.startService() }, main::post)

    /** The calls Dart got, by their names. */
    val told = CopyOnWriteArrayList<String>()

    init {
        val context = mock(Context::class.java)
        `when`(context.cacheDir).thenReturn(cacheDir)
        `when`(binding.applicationContext).thenReturn(context)
        `when`(binding.binaryMessenger).thenReturn(object : BinaryMessenger {
            override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)

            override fun send(
                channel: String,
                message: ByteBuffer?,
                callback: BinaryMessenger.BinaryReply?,
            ) {
                message!!.flip()
                told += StandardMethodCodec.INSTANCE.decodeMethodCall(message).method
            }

            override fun setMessageHandler(
                channel: String,
                handler: BinaryMessenger.BinaryMessageHandler?,
            ) = Unit
        })
        plugin.onAttachedToEngine(binding)
    }

    /** Calls [method] as Dart does. A call that held up the main thread fails here. */
    fun call(method: String, vararg arguments: Pair<String, Any?>): Answer =
        call(MethodCall(method, mapOf(*arguments)))

    fun call(call: MethodCall): Answer {
        val answer = Answer()
        main.run { plugin.onMethodCall(call, answer) }
        return answer
    }

    /** Ends the engine, as Back on a TV does with its activity. */
    fun detach() = main.run { plugin.onDetachedFromEngine(binding) }
}

/** Stands in for the app's main thread; what it is to do later waits for [passTime]. */
internal class MainThread {
    private val thread = Executors.newSingleThreadExecutor {
        Thread(it, MAIN).apply { isDaemon = true }
    }

    /** What was asked for after a time, with that time in ms. */
    val later = CopyOnWriteArrayList<Pair<Long, () -> Unit>>()

    fun post(delayMs: Long, body: () -> Unit) {
        if (delayMs == 0L) thread.execute(body) else later += delayMs to body
    }

    /** Runs [body] on it; one that takes over a second fails. */
    fun run(body: () -> Unit) {
        thread.submit(body).get(1, TimeUnit.SECONDS)
    }

    /** Lets every wait that was asked for end. */
    fun passTime() = run {
        val due = later.toList()
        later.clear()
        due.forEach { (_, body) -> body() }
    }
}
