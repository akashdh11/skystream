package dev.akash.skyplayer.net

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import dev.akash.skyplayer.store.KeptFilm
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

/**
 * What the app asks about the disk cache and the film that was closed last (`SkyPlayerAndroid` in Dart). It is
 * no part of the port: no other engine has these. Flutter calls it on a thread of its own, since both calls are slow.
 */
internal class DiskCacheChannel(
    private val context: Context,
    private val kept: KeptFilm,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, AutoCloseable {
    private val channel =
        MethodChannel(messenger, NAME, StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue())

    init {
        channel.setMethodCallHandler(this)
    }

    @SuppressLint("ThreadConstraint") // Lint takes it for the main thread, and doesn't know of the queue above.
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val stacks = HttpStacks.of(context)
        try {
            when (call.method) {
                "bytes" -> result.success(stacks.diskCacheBytes() + kept.diskBytes)
                "clear" -> {
                    kept.forget()
                    stacks.clearDiskCache()
                    result.success(null)
                }
                // On the main thread, behind a player's end that Dart has asked for before this.
                "forget" -> Handler(Looper.getMainLooper()).post {
                    kept.forget()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            // Its words may hold an address.
            Log.w("SkyPlayer", "The disk cache doesn't answer: ${e.javaClass.name}")
            result.error("disk-cache", e.javaClass.name, null)
        }
    }

    override fun close() = channel.setMethodCallHandler(null)

    private companion object {
        const val NAME = "dev.akash.skyplayer/disk_cache"
    }
}
