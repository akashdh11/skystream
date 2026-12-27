package dev.akash.testplugins

import com.lagradost.cloudstream3.plugins.Plugin

/**
 * A plugin for the crash guard's tests. It lives outside the engine's packages: an error's stack finds it as it finds an
 * extension's (the registry passes over the engine's own frames).
 */
class CrashingPlugin : Plugin() {
    companion object {
        /** An out-of-memory error from its code, as a thread it started would die of. */
        fun outOfMemory(): OutOfMemoryError = OutOfMemoryError("Java heap space")
    }
}
