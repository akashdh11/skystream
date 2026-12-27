package dev.akash.skystream

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Hands each `onTrimMemory` level to Dart, where the app's memory-pressure bus maps it to how much
 * it asks of its handlers (lib/common/lifecycle/memory_pressure.dart, backlog g14).
 *
 * The embedding's own message for a trim is bare: from `TRIM_MEMORY_RUNNING_LOW` (10) up, once the
 * first frame is on screen, it sends the same `memoryPressure` for the UI going out of sight (20)
 * as for the process being next to be killed (80). So [MainActivity] sends the level as well, as
 * `trim` with the level on [CHANNEL], after the fragment has had the call. It is a channel of its
 * own, not the player's `device_memory` one, and no answer is asked for.
 */
object MemoryTrim {
    /** The channel the bus listens to on Android. */
    const val CHANNEL = "skystream/memory_trim"

    /**
     * Sends [level] on [CHANNEL] through [messenger], or does nothing when there is no messenger:
     * no engine is attached, as while the activity is torn down.
     */
    fun send(messenger: BinaryMessenger?, level: Int) {
        if (messenger == null) return
        MethodChannel(messenger, CHANNEL).invokeMethod("trim", level)
    }
}
