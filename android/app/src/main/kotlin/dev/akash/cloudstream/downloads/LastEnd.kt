package dev.akash.skystream.downloads

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi

/** How the process before this one ended (plan 5C, R5 and R8). */
object LastEnd {
    /**
     * Null when it isn't known, or when nothing is kept: then nobody has to know, and the system
     * isn't asked. The same end has the same time each time.
     *
     * [kept] was written by that process, or by one before it. An end that Android has on record
     * from before that is an older one: a device that is switched off records nothing.
     */
    fun read(app: Context, kept: KeptFile): ProcessEnd? {
        val at = kept.touchedAt() ?: return null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return newest(app)?.takeIf { it.timestamp >= at }?.let { ProcessEnd(it.timestamp, by(it)) }
        }
        // Below 11 nobody says why. What was neither a restart nor an update was the system, a
        // crash, or a swipe on a device that ends the process with it.
        val updatedAt = app.packageManager.getPackageInfo(app.packageName, 0).lastUpdateTime
        val isSystem = !kept.isFromBeforeBoot() && updatedAt <= at
        return ProcessEnd(at, if (isSystem) ProcessEnd.By.system else ProcessEnd.By.other)
    }

    /** The app's own process has the package's name. Others may have ended since. */
    @RequiresApi(Build.VERSION_CODES.R)
    private fun newest(app: Context): ApplicationExitInfo? =
        app.getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(app.packageName, 0, 5)
            .firstOrNull { it.processName == app.packageName }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun by(end: ApplicationExitInfo): ProcessEnd.By = when (end.reason) {
        // Android gives this one reason to four things: "Stop" in its list of running apps
        // (from 13 on), "Force stop", a swipe out of the recent apps, and up to 13 an update of the
        // app. Only its description tells them apart (ActivityManagerService: "fully stop <package>
        // by user request", "stop <package> due to ...", "remove task"). A swipe isn't a stop, and
        // after "Force stop" Android itself lets nothing begin before the person opens the app. From
        // 14 on "Stop" also takes a job of the person's away, but only one that runs.
        ApplicationExitInfo.REASON_USER_REQUESTED ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                end.description?.startsWith(STOP) == true
            ) ProcessEnd.By.person
            else ProcessEnd.By.other
        // A crash too: the film that brings the process down is not to do it again at once.
        ApplicationExitInfo.REASON_LOW_MEMORY,
        // Also the lack of memory, on a device that can't tell.
        ApplicationExitInfo.REASON_SIGNALED,
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE,
        ApplicationExitInfo.REASON_FREEZER,
        ApplicationExitInfo.REASON_DEPENDENCY_DIED,
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE,
        ApplicationExitInfo.REASON_OTHER,
        ApplicationExitInfo.REASON_CRASH,
        ApplicationExitInfo.REASON_CRASH_NATIVE,
        ApplicationExitInfo.REASON_ANR -> ProcessEnd.By.system
        else -> ProcessEnd.By.other
    }

    private const val STOP = "fully stop"
}
