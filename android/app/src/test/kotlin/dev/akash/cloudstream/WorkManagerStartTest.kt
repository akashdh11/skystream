package dev.akash.skystream

import android.database.sqlite.SQLiteFullException
import java.util.concurrent.ExecutionException
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A device without room must not end the app through WorkManager (plan 7A). */
@RunWith(RobolectricTestRunner::class)
class WorkManagerStartTest {
    private val main = Thread()
    private val other = Thread()

    private fun <T : Throwable> T.at(vararg classes: String): T = apply {
        stackTrace = classes.map { StackTraceElement(it, "x", null, 0) }.toTypedArray()
    }

    /** How often the app would end for [error] on [thread]. */
    private fun ends(thread: Thread, error: Throwable): Int {
        var ends = 0
        WorkManagerStart.uncaught(thread, error, main) { _, _ -> ends++ }
        return ends
    }

    @Test fun whatWorkManagerCannotTidyIsNoCrash() {
        WorkManagerStart.configuration().initializationExceptionHandler!!
            .accept(IllegalStateException("made up", SQLiteFullException()))
    }

    @Test fun aQuestionOfTheOldDownloaderWithoutAnAnswerIsNoCrash() {
        val full = SQLiteFullException().at("android.database.sqlite.SQLiteConnection", "androidx.work.impl.model.WorkSpecDao_Impl")
        val asked = ExecutionException(full).at("java.util.concurrent.FutureTask", "com.bbflight.background_downloader.BDPlugin\$x")
        assertEquals(0, ends(other, asked))
        assertEquals(0, ends(other, full))
    }

    @Test fun everyOtherErrorEndsTheAppAsBefore() {
        val database = SQLiteFullException().at("dev.akash.skystream.MainActivity")
        val downloader = IllegalStateException().at("com.bbflight.background_downloader.BDPlugin")
        val onMain = SQLiteFullException().at("androidx.work.impl.model.WorkSpecDao_Impl")
        assertEquals(1, ends(other, database))
        assertEquals(1, ends(other, downloader))
        assertEquals(1, ends(main, onMain))
    }
}
