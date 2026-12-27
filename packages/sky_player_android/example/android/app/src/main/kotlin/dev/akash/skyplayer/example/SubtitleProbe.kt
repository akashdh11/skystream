package dev.akash.skyplayer.example

import android.graphics.Bitmap
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.util.Printer
import dev.akash.skyplayer.SkyPlayerAndroidPlugin
import java.util.concurrent.FutureTask

/** What the newest player shows as subtitles, and what that costs the main thread. An app has no way to either. */
internal class SubtitleProbe(private val plugin: SkyPlayerAndroidPlugin) {
    private val main = Handler(Looper.getMainLooper())
    private val work = Work()

    /** The text of each cue that shows now, or the size of its picture. */
    fun shown(): List<String> = onMain {
        val player = (plugin.the("players") as Map<*, *>).values.lastOrNull() ?: return@onMain emptyList()
        val cues = player.the("screen")!!.the("subtitles")!!.the("cues") as List<*>
        cues.map { cue ->
            val picture = cue!!.the("bitmap") as Bitmap?
            if (picture == null) cue.the("text").toString() else "picture ${picture.width} x ${picture.height}"
        }
    }

    /**
     * The processor time of the main thread since the last time this was asked, in microseconds: for each time
     * what shows has changed, and for the frame that was drawn after each.
     */
    fun costs(): Map<String, List<Long>> = onMain {
        Looper.getMainLooper().setMessageLogging(work)
        mapOf("changes" to work.changes.toList(), "frames" to work.frames.toList()).also {
            work.changes.clear()
            work.frames.clear()
        }
    }

    private fun <T> onMain(what: () -> T): T = FutureTask(what).also { main.post(it) }.get()

    private fun Any.the(name: String): Any? =
        javaClass.getDeclaredField(name).apply { isAccessible = true }.get(this)

    /** Android tells of each thing the main thread does, before and after. */
    private class Work : Printer {
        val changes = mutableListOf<Long>()
        val frames = mutableListOf<Long>()
        private var list: MutableList<Long>? = null
        private var isDrawingDue = false
        private var fromNs = 0L

        override fun println(line: String) {
            val nowNs = Debug.threadCpuTimeNanos()
            if (!line.startsWith(">")) {
                list?.add((nowNs - fromNs) / 1_000)
                list = null
                return
            }
            if ("SubtitleClock" in line || "OpenSubtitles" in line) {
                list = changes
                isDrawingDue = true
            } else if (isDrawingDue && "Choreographer" in line) {
                list = frames
                isDrawingDue = false
            }
            fromNs = Debug.threadCpuTimeNanos()
        }
    }
}
