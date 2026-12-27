package dev.akash.device_levels

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.mockito.Mockito
import kotlin.test.Test

internal class DeviceLevelsPluginTest {
    @Test
    fun onMethodCall_deviceCalls_answerWithNothingAttached() {
        // With no engine or activity to act on, a call does nothing rather than fail.
        val plugin = DeviceLevelsPlugin()

        val brightness: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("getScreenBrightness", null), brightness)
        Mockito.verify(brightness).success(null)

        val fixed: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("isSystemVolumeFixed", null), fixed)
        Mockito.verify(fixed).success(false)

        val shown: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("setPlayerShown", mapOf("shown" to true)), shown)
        Mockito.verify(shown).success(null)
    }

    @Test
    fun onMethodCall_setSystemVolume_withoutALevel_returnsInvalidArgs() {
        val plugin = DeviceLevelsPlugin()

        val result: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("setSystemVolume", emptyMap<String, Any>()), result)

        Mockito.verify(result).error("invalid_args", "A level is required.", null)
    }
}
