package dev.akash.skystream

import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi
import androidx.work.WorkManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Takes away what v2's downloader, the package background_downloader, has left with the system
 * (lib/common/downloads/v2_tasks.dart): its jobs, and its entries in the app's preferences. Both
 * hold links with their logins. And its notification channel, which is called the same as ours.
 */
object V2Downloader {
    const val CHANNEL = "skystream/v2_downloader"

    /** What the package marks each of its jobs with. */
    const val JOB_MARK = "BackgroundDownloader"

    /** What the name of each of its entries begins with. */
    const val ENTRY_MARK = "com.bbflight.background_downloader."

    /** The channel of the package's notifications. */
    const val NOTICES = "background_downloader"

    /** How often the channel is tried, and how long after each time, in milliseconds. */
    private const val TRIES = 20
    private const val PAUSE = 100L

    fun register(messenger: BinaryMessenger, context: Context) {
        val main = Handler(Looper.getMainLooper())
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "cleanUp" -> Thread {
                    val isGone = try {
                        cleanUp(context)
                    } catch (_: Exception) {
                        false
                    }
                    main.post { result.success(isGone) }
                }.start()
                else -> result.notImplemented()
            }
        }
    }

    /** Answers whether all of it is gone. It waits for the disk. */
    fun cleanUp(context: Context): Boolean {
        val work = WorkManager.getInstance(context)
        work.cancelAllWorkByTag(JOB_MARK).result.get()
        // The system's list keeps a job that has ended for days, with all it was told. Nobody else
        // in the app has jobs there.
        work.pruneWork().result.get()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) dropChannel(context)

        val preferences = context.getSharedPreferences("${context.packageName}_preferences", Context.MODE_PRIVATE)
        val left = preferences.all.keys.filter { it.startsWith(ENTRY_MARK) }
        if (left.isEmpty()) return true
        return preferences.edit().apply { left.forEach(::remove) }.commit()
    }

    /**
     * Only once nothing of the package can start any more: it makes its channel once in a process,
     * and a service that shows itself in one that is gone ends the app.
     *
     * Android refuses it while a service still shows itself there, and that one goes a moment after
     * its job. If it doesn't, the channel stays: it is no more than a line in the system's settings.
     */
    @RequiresApi(Build.VERSION_CODES.O)
    private fun dropChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        repeat(TRIES) {
            try {
                return manager.deleteNotificationChannel(NOTICES)
            } catch (_: RuntimeException) {
                Thread.sleep(PAUSE)
            }
        }
    }
}
