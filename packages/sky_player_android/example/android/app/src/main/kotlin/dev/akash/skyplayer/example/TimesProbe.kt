package dev.akash.skyplayer.example

import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.SkyPlayerHostApi
import io.flutter.plugin.common.BinaryMessenger
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList

/**
 * The real engine, on a bridge of its own that measures how long a call holds up the main thread. Dart
 * runs there too, and can't measure that itself.
 */
internal class TimesProbe(messenger: BinaryMessenger, private val plugin: SkyPlayerHostApi) :
    SkyPlayerHostApi by plugin {
    /** In microseconds, by the call's name. */
    private val times = ConcurrentHashMap<String, CopyOnWriteArrayList<Long>>()

    init {
        SkyPlayerHostApi.setUp(messenger, this, "timed")
    }

    /** What was measured since the last time. */
    fun take(): Map<String, List<Long>> = times.toMap().also { times.clear() }

    private inline fun timed(call: String, make: () -> Unit) {
        val from = System.nanoTime()
        make()
        times.getOrPut(call, ::CopyOnWriteArrayList) += (System.nanoTime() - from) / 1_000
    }

    override fun open(playerId: Long, request: OpenRequest) = timed("open") { plugin.open(playerId, request) }

    override fun stop(playerId: Long) = timed("stop") { plugin.stop(playerId) }

    override fun dispose(playerId: Long) = timed("dispose") { plugin.dispose(playerId) }
}
