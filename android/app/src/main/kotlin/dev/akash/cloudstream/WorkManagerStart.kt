package dev.akash.skystream

import android.content.Context
import android.database.sqlite.SQLiteException
import android.os.Looper
import android.util.Log
import androidx.startup.Initializer
import androidx.work.Configuration
import androidx.work.WorkManager

/**
 * Starts WorkManager in the place of its own starter (AndroidManifest.xml), so that a device without
 * room doesn't end the app before it can say so (plan 7A). Two of them would:
 *
 * - WorkManager tidies its database at every start. When it can't, after three tries within a second,
 *   it throws, unless it was given somebody to tell ([configuration]).
 * - background_downloader asks it for v2's jobs at every start, on a thread of its own, and catches
 *   nothing ([uncaught]).
 *
 * v3 itself needs WorkManager only to take v2's jobs away, which it tries again at another start
 * ([V2Downloader]).
 */
class WorkManagerStart : Initializer<WorkManager> {
    override fun create(context: Context): WorkManager {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            uncaught(thread, error, Looper.getMainLooper().thread, previous)
        }
        WorkManager.initialize(context, configuration())
        return WorkManager.getInstance(context)
    }

    override fun dependencies(): List<Class<out Initializer<*>>> = emptyList()

    companion object {
        private const val TAG = "WorkManagerStart"

        /** Whose code asks WorkManager's database. The release build keeps these names (proguard-rules.pro). */
        private val ASKERS = listOf("androidx.work.", "com.bbflight.background_downloader.")

        internal fun configuration(): Configuration =
            Configuration.Builder().setInitializationExceptionHandler(::tell).build()

        /**
         * Leaves alone what WorkManager's database couldn't do on a thread in the background. All else,
         * and all on [mainThread], goes to [previous]: the app ends, as before.
         */
        internal fun uncaught(
            thread: Thread,
            error: Throwable,
            mainThread: Thread,
            previous: Thread.UncaughtExceptionHandler?,
        ) {
            if (thread !== mainThread && isOfItsDatabase(error)) tell(error) else previous?.uncaughtException(thread, error)
        }

        private fun isOfItsDatabase(error: Throwable): Boolean {
            val chain = generateSequence(error) { it.cause }.take(8).toList()
            return chain.any { it is SQLiteException } &&
                chain.any { one -> one.stackTrace.any { place -> ASKERS.any(place.className::startsWith) } }
        }

        /** The class alone: a message may hold a link of a download. */
        private fun tell(error: Throwable) {
            Log.w(TAG, "WorkManager's database can't be used: ${(error.cause ?: error).javaClass.name}")
        }
    }
}
