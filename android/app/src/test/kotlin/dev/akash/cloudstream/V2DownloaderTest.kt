package dev.akash.skystream

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.ContextWrapper
import android.content.res.Resources
import androidx.work.Configuration
import androidx.work.Data
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowNotificationManager

@RunWith(RobolectricTestRunner::class)
class V2DownloaderTest {
    private val context: Context = WithoutResources(RuntimeEnvironment.getApplication())

    /** The JVM tests have no resources, and WorkManager asks for one: whether this is its own test. */
    private class WithoutResources(app: Context) : ContextWrapper(app) {
        private val none = object : Resources(app.assets, app.resources.displayMetrics, app.resources.configuration) {
            override fun getBoolean(id: Int) = false
        }

        override fun getApplicationContext(): Context = this

        override fun getResources(): Resources = none
    }

    class Idle(context: Context, parameters: WorkerParameters) : Worker(context, parameters) {
        override fun doWork(): Result = Result.success()
    }

    /** As Android 12 and later: no channel goes while a service shows itself in it. */
    @Implements(NotificationManager::class)
    class Guarded : ShadowNotificationManager() {
        var refusals = 0

        @Implementation
        override fun deleteNotificationChannel(channelId: String) {
            if (refusals-- > 0) throw SecurityException("in use")
            super.deleteNotificationChannel(channelId)
        }
    }

    private val notices = context.getSystemService(NotificationManager::class.java)

    private fun makeChannels() = listOf(V2Downloader.NOTICES, "downloads").forEach {
        notices.createNotificationChannel(NotificationChannel(it, "Downloads", NotificationManager.IMPORTANCE_LOW))
    }

    private fun channels() = notices.notificationChannels.map { it.id }

    @Before fun start() {
        if (!WorkManager.isInitialized()) {
            WorkManager.initialize(context, Configuration.Builder().build())
        }
    }

    private fun enqueue(mark: String) {
        val request = OneTimeWorkRequest.Builder(Idle::class.java)
            .addTag(mark)
            .setInitialDelay(1, TimeUnit.DAYS)
            .setInputData(Data.Builder().putString("task", "made up").build())
            .build()
        WorkManager.getInstance(context).enqueue(request).result.get()
    }

    private fun jobs(mark: String): Int =
        WorkManager.getInstance(context).getWorkInfosByTag(mark).get().size

    @Test fun itsJobsGoWithWhatTheyWereTold() {
        enqueue(V2Downloader.JOB_MARK)
        enqueue("somebody else")
        assertEquals(1, jobs(V2Downloader.JOB_MARK))
        assertTrue(V2Downloader.cleanUp(context))
        assertEquals(0, jobs(V2Downloader.JOB_MARK))
        assertEquals(1, jobs("somebody else"))
    }

    @Test fun itsEntriesGoAndNoOthers() {
        val preferences = context.getSharedPreferences("${context.packageName}_preferences", Context.MODE_PRIVATE)
        preferences.edit()
            .putString("com.bbflight.background_downloader.taskMap.v2", "{}")
            .putInt("com.bbflight.background_downloader.requireWiFi", 1)
            .putString("com.bbflight.other", "stays")
            .putString("volume", "stays")
            .commit()
        assertTrue(V2Downloader.cleanUp(context))
        assertEquals(setOf("com.bbflight.other", "volume"), preferences.all.keys)
        assertTrue("again, with nothing left", V2Downloader.cleanUp(context))
    }

    /** It is called the same as ours in the system's settings. */
    @Test fun itsNotificationChannelGoesAndOursStays() {
        makeChannels()
        assertTrue(V2Downloader.cleanUp(context))
        assertEquals(listOf("downloads"), channels())
        assertTrue("again, with none", V2Downloader.cleanUp(context))
    }

    /** Its service goes a moment after its job, and Android ends whoever asks too early. */
    @Config(shadows = [Guarded::class])
    @Test fun aChannelThatIsStillInUseIsTriedAgainAndIsNoFault() {
        makeChannels()
        val guard = Shadow.extract<Guarded>(notices)
        guard.refusals = 3
        assertTrue(V2Downloader.cleanUp(context))
        assertEquals(listOf("downloads"), channels())
        makeChannels()
        guard.refusals = 1000
        assertTrue(V2Downloader.cleanUp(context))
        assertEquals(2, channels().size)
    }

    @Test fun theChannelIsTheOneDartAsks() = assertEquals("skystream/v2_downloader", V2Downloader.CHANNEL)
}
