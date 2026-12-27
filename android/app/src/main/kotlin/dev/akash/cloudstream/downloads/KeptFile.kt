package dev.akash.skystream.downloads

import android.content.Context
import android.provider.Settings
import java.io.File
import java.io.IOException
import org.json.JSONException
import org.json.JSONObject

/**
 * [Kept] on the disk: one small file in the folder that no backup takes. Without anything to keep
 * there is none.
 *
 * It is written beside its place and then moved there, so a process that is killed leaves the old
 * one or the new one. The disk isn't waited for, because this is the main thread: only a power cut
 * can leave a file that is cut or empty. That one reads as "something is to go on". An engine that
 * finds nothing says so, while downloads that never come back say nothing.
 *
 * @param boots how often the device was started.
 */
class KeptFile(folder: File, private val boots: () -> Int) {
    private val file = File(folder, NAME)
    private val next = File(folder, "$NAME.new")

    fun read(): Kept {
        val form = form() ?: return if (file.exists()) Kept(goesOn = true) else Kept()
        return try {
            Kept(
                goesOn = form.getBoolean("goesOn"),
                notBefore = if (form.has("notBefore")) form.getLong("notBefore") else null,
                forNetwork = form.getBoolean("forNetwork"),
                ends = form.getInt("ends"),
                upSince = if (form.has("upSince")) form.getLong("upSince") else null,
                isPauseDue = form.getBoolean("isPauseDue"),
                isAfterEnd = form.getBoolean("isAfterEnd"),
                needsApp = form.getBoolean("needsApp"),
                endSeen = if (form.has("endSeen")) form.getLong("endSeen") else null,
            )
        } catch (_: JSONException) {
            Kept(goesOn = true)
        }
    }

    /** Answers whether it was written. When it wasn't, what stood there before still stands. */
    fun write(kept: Kept): Boolean {
        if (kept == Kept()) return !file.exists() || file.delete()
        // A value that is null is left out.
        val form = JSONObject()
            .put("goesOn", kept.goesOn)
            .put("notBefore", kept.notBefore)
            .put("forNetwork", kept.forNetwork)
            .put("ends", kept.ends)
            .put("upSince", kept.upSince)
            .put("isPauseDue", kept.isPauseDue)
            .put("isAfterEnd", kept.isAfterEnd)
            .put("needsApp", kept.needsApp)
            .put("endSeen", kept.endSeen)
            .put("boot", boots())
        return try {
            next.writeText(form.toString())
            next.renameTo(file)
        } catch (_: IOException) {
            next.delete()
            false
        }
    }

    /** The engine is at work now. It costs no write of the file. */
    fun touch() {
        file.setLastModified(System.currentTimeMillis())
    }

    /** When it was last written or touched, by the device's clock. Null when there is none. */
    fun touchedAt(): Long? = file.lastModified().takeIf { it > 0 }

    /** Whether the device was started anew since it was written. */
    fun isFromBeforeBoot(): Boolean = form()?.optInt("boot", -1) != boots()

    /** Null when there is none, or none that can be read. */
    private fun form(): JSONObject? = try {
        if (file.exists()) JSONObject(file.readText()) else null
    } catch (_: IOException) {
        null
    } catch (_: JSONException) {
        null
    }

    companion object {
        const val NAME = "downloads_kept.json"

        fun of(app: Context) = KeptFile(app.noBackupFilesDir) {
            Settings.Global.getInt(app.contentResolver, Settings.Global.BOOT_COUNT, 0)
        }
    }
}
