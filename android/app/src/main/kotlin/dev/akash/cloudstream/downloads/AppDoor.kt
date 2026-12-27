package dev.akash.skystream.downloads

import androidx.annotation.MainThread
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The app's end of the channel (Dart's `AppChannel`): it asks for an engine, has all ended for a
 * Factory Reset, hears of each engine that gets ready and of each that has gone, and of a pause that
 * no engine hears.
 *
 * An activity that Android makes anew has an engine of its own for a moment beside the old one's,
 * so each messenger is told, until it is let go.
 */
@MainThread
class AppDoor(
    private val open: ((Boolean) -> Unit) -> Unit,
    private val stopAll: ((Boolean) -> Unit) -> Unit,
) {
    private val channels = mutableMapOf<BinaryMessenger, MethodChannel>()

    fun bind(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, DOWNLOADS_CHANNEL)
        channels[messenger] = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> open { isReady ->
                    if (isReady) result.success(null) else result.error("notNow", null, null)
                }
                "stopAll" -> stopAll(result::success)
                else -> result.notImplemented()
            }
        }
    }

    fun letGo(messenger: BinaryMessenger) {
        channels.remove(messenger)?.setMethodCallHandler(null)
    }

    fun tell(isThere: Boolean) = channels.values.toList().forEach {
        it.invokeMethod("engine", mapOf("isThere" to isThere))
    }

    /** [done] hears of each app whether it has paused all. */
    fun pauseAll(done: (Boolean) -> Unit) = channels.values.toList().forEach {
        it.invokeMethod(
            "pauseAll",
            null,
            object : MethodChannel.Result {
                override fun success(result: Any?) = done(true)

                override fun error(code: String, message: String?, details: Any?) = done(false)

                override fun notImplemented() = done(false)
            },
        )
    }
}
