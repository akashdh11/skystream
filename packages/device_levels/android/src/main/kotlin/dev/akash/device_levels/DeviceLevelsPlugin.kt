package dev.akash.device_levels

import android.app.Activity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The device's media volume and the app's screen brightness, for the player's
 * swipes. The brightness is the activity window's, so it waits for an activity.
 *
 * Answers here are courtesies: with no engine or activity to act on, a call
 * does nothing rather than fail.
 */
class DeviceLevelsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private var channel: MethodChannel? = null
    private var volumeEvents: EventChannel? = null
    private var volume: DeviceVolume? = null
    private val brightness = ScreenBrightness()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val messenger = binding.binaryMessenger
        channel = MethodChannel(messenger, CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
        val volume = DeviceVolume(binding.applicationContext)
        this.volume = volume
        volumeEvents = EventChannel(messenger, VOLUME_CHANNEL).also {
            it.setStreamHandler(volume)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val volume = volume
        when (call.method) {
            "getSystemVolume" -> if (volume != null) volume.get(result) else result.success(null)
            "setSystemVolume" -> {
                val level = call.argument<Number>("level")?.toDouble()
                if (level == null || level.isNaN()) {
                    result.error("invalid_args", "A level is required.", null)
                } else if (volume != null) {
                    volume.set(level, result)
                } else {
                    result.success(null)
                }
            }
            "setPlayerShown" -> {
                volume?.setPlayerShown(call.argument<Boolean>("shown") == true)
                result.success(null)
            }
            "isSystemVolumeFixed" -> if (volume != null) volume.isFixed(result) else result.success(false)
            "getScreenBrightness" -> result.success(brightness.level())
            "setScreenBrightness" -> {
                val level = call.argument<Number>("level")?.toDouble()
                if (level == null || level.isNaN()) {
                    result.error("invalid_args", "A level is required.", null)
                } else {
                    brightness.set(level)
                    result.success(null)
                }
            }
            "resetScreenBrightness" -> {
                brightness.reset()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        volumeEvents?.setStreamHandler(null)
        volumeEvents = null
        volume?.dispose()
        volume = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) = attach(binding.activity)

    override fun onDetachedFromActivityForConfigChanges() = attach(null)

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = attach(binding.activity)

    override fun onDetachedFromActivity() = attach(null)

    private fun attach(activity: Activity?) {
        brightness.activity = activity
        volume?.attach(activity)
    }

    private companion object {
        const val CHANNEL_NAME = "device_levels"
        const val VOLUME_CHANNEL = "device_levels/volume"
    }
}
