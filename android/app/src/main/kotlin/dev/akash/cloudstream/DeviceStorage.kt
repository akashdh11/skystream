package dev.akash.skystream

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * What only the system can say of the device's storage, for the downloads
 * (lib/common/downloads/free_space.dart).
 *
 * - `room`, with a folder's path: the bytes this app may still write on the folder's drive, as
 *   `free`. Android doesn't tell how large one file may be there.
 * - `ownFolder`: the shared storage of the Android user who runs the app.
 * - `hasFolderWindow`: whether the system has a window for choosing a folder.
 */
object DeviceStorage {
    const val CHANNEL = "skystream/storage"

    /** How the package is called that stands in for what a TV or a car doesn't have. */
    internal const val STAND_INS = "frameworkpackagestubs"

    fun register(messenger: BinaryMessenger, packages: PackageManager) {
        val main = Handler(Looper.getMainLooper())
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "room" -> {
                    val folder = call.arguments as? String
                    // A thread of its own for each: a stick that has gone can hold one up for minutes.
                    Thread {
                        val free = folder?.let(::freeBytes)
                        main.post { result.success(mapOf("free" to free)) }
                    }.start()
                }
                "ownFolder" -> result.success(ownFolder())
                "hasFolderWindow" -> result.success(hasFolderWindow(packages))
                else -> result.notImplemented()
            }
        }
    }

    /**
     * The bytes this app may still write on the drive of [folder], or null when nobody knows.
     * A test says with [ask] what the system does.
     */
    fun freeBytes(folder: String, ask: (String) -> Long = { StatFs(it).availableBytes }): Long? =
        try {
            ask(folder)
        } catch (_: IllegalArgumentException) {
            // It isn't there, or it can't be read.
            null
        }

    /**
     * Whether the system has a window for choosing a folder. A TV's stand-in for it shows a toast
     * and ends as if the person had pressed Cancel. Where nobody answers, whoever opens the window
     * hears that.
     */
    fun hasFolderWindow(packages: PackageManager): Boolean =
        Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).resolveActivity(packages)?.packageName?.endsWith(STAND_INS) != true

    /** The user's shared storage, which `Download` is in. */
    @Suppress("DEPRECATION")
    fun ownFolder(): String = Environment.getExternalStorageDirectory().absolutePath
}
