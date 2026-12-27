package dev.akash.skyplayer.example

import android.os.Handler
import android.os.Looper
import dev.akash.skyplayer.SkyPlayerAndroidPlugin
import java.util.concurrent.FutureTask

/** What Media3 counts of the newest player's pictures. `stats()` has the two of them that an app shows. */
internal class PicturesProbe(private val plugin: SkyPlayerAndroidPlugin) {
    private val main = Handler(Looper.getMainLooper())

    /** By Media3's own names (`DecoderCounters`). Empty while there is no decoder. */
    fun counted(): Map<String, Int> = onMain {
        val player = (plugin.the("players") as Map<*, *>).values.lastOrNull()
        val exo = player?.the("playback")?.the("exo") ?: return@onMain emptyMap()
        val counters = exo.javaClass.getMethod("getVideoDecoderCounters").invoke(exo) ?: return@onMain emptyMap()
        // The playback thread writes them, and this lets the main thread see what it wrote.
        counters.javaClass.getMethod("ensureUpdated").invoke(counters)
        COUNTS.associateWith { counters.javaClass.getField(it).getInt(counters) }
    }

    private fun <T> onMain(what: () -> T): T = FutureTask(what).also { main.post(it) }.get()

    private fun Any.the(name: String): Any? =
        javaClass.getDeclaredField(name).apply { isAccessible = true }.get(this)

    private companion object {
        val COUNTS = listOf(
            "queuedInputBufferCount",
            "skippedInputBufferCount",
            "skippedOutputBufferCount",
            "renderedOutputBufferCount",
        )
    }
}
