package dev.akash.skyplayer.screen

import android.content.Context
import androidx.media3.common.util.Util
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Tells the app how many pixels the display shows (`SkyPlayerAndroid` in Dart), without a player. It is no part of the
 * port. Media3 goes by the same size where it chooses a quality.
 */
internal class DisplayChannel(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, AutoCloseable {
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "size") return result.notImplemented()
        val size = Util.getCurrentDisplayModeSize(context)
        result.success(mapOf("width" to size.x, "height" to size.y))
    }

    override fun close() = channel.setMethodCallHandler(null)

    private companion object {
        const val NAME = "dev.akash.skyplayer/display"
    }
}
