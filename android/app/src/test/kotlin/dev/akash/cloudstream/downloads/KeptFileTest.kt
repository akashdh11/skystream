package dev.akash.skystream.downloads

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.content.pm.PackageInfo
import android.os.Build
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowActivityManager.ApplicationExitInfoBuilder

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 36])
class KeptFileTest {
    private val app: Context = RuntimeEnvironment.getApplication()
    private var boots = 4
    private val kept = KeptFile(app.noBackupFilesDir) { boots }
    private val file = File(app.noBackupFilesDir, KeptFile.NAME)

    @Test fun whatIsWrittenIsRead() {
        for (each in listOf(
            Kept(goesOn = true),
            Kept(goesOn = true, notBefore = 1_800_000_000_000, ends = 3, upSince = 1_799_999_999_999),
            Kept(forNetwork = true, isPauseDue = true),
            Kept(isAfterEnd = true, needsApp = true, endSeen = 1_799_999_999_998),
        )) {
            assertTrue(kept.write(each))
            assertEquals(each, kept.read())
        }
    }

    @Test fun nothingToKeepIsNoFile() {
        assertEquals(Kept(), kept.read())
        assertTrue(kept.write(Kept()))
        kept.write(Kept(goesOn = true))
        assertTrue(kept.write(Kept()))
        assertEquals(emptyList<String>(), app.noBackupFilesDir.list()!!.toList())
    }

    /** What a power cut leaves. "Nothing" would be a download that never comes back. */
    @Test fun aFileThatIsCutSaysThatSomethingGoesOn() {
        kept.write(Kept(ends = 2))
        val whole = file.readText()
        for (length in 0 until whole.length) {
            file.writeText(whole.take(length))
            assertEquals(Kept(goesOn = true), kept.read())
        }
        file.writeBytes(ByteArray(whole.length))
        assertEquals(Kept(goesOn = true), kept.read())
        file.writeText("{}")
        assertEquals(Kept(goesOn = true), kept.read())
    }

    /** A full disk is what downloads end with. */
    @Test fun whatCannotBeWrittenLeavesTheOldOne() {
        kept.write(Kept(goesOn = true))
        val inTheWay = File(app.noBackupFilesDir, "${KeptFile.NAME}.new")
        File(inTheWay, "x").mkdirs()
        assertFalse(kept.write(Kept(ends = 1)))
        assertEquals(Kept(goesOn = true), kept.read())
    }

    // -- How the last process ended

    private fun ended(reason: Int, says: String?, at: Long, process: String = app.packageName) =
        shadowOf(app.getSystemService(ActivityManager::class.java)).addApplicationExitInfo(
            ApplicationExitInfoBuilder.newBuilder()
                .setProcessName(process).setReason(reason).setDescription(says).setTimestamp(at).build()
        )

    /**
     * Android has one reason for four things, and only one of them is "Stop". Before 13 there was none.
     * Later Android takes a job away with it, but only one that runs.
     */
    @Config(sdk = [31, 33, 34, 36])
    @Test fun onlyStopIsThePersonsEnd() {
        kept.write(Kept(goesOn = true))
        file.setLastModified(10_000)
        val user = ApplicationExitInfo.REASON_USER_REQUESTED
        val name = app.packageName
        for ((says, by) in listOf(
            "fully stop $name/0 by user request" to
                if (Build.VERSION.SDK_INT >= 33) ProcessEnd.By.person else ProcessEnd.By.other,
            "remove task" to ProcessEnd.By.other,
            "stop $name due to installPackageLI" to ProcessEnd.By.other,
            null to ProcessEnd.By.other,
        )) {
            ended(user, says, at = 20_000)
            assertEquals(says, ProcessEnd(20_000, by), LastEnd.read(app, kept))
            assertEquals("The same end each time.", LastEnd.read(app, kept), LastEnd.read(app, kept))
        }
    }

    @Test fun whoEndedItIsReadFromTheReason() {
        kept.write(Kept(goesOn = true))
        file.setLastModified(10_000)
        for ((reason, by) in listOf(
            ApplicationExitInfo.REASON_LOW_MEMORY to ProcessEnd.By.system,
            ApplicationExitInfo.REASON_SIGNALED to ProcessEnd.By.system,
            ApplicationExitInfo.REASON_CRASH_NATIVE to ProcessEnd.By.system,
            ApplicationExitInfo.REASON_PERMISSION_CHANGE to ProcessEnd.By.other,
            ApplicationExitInfo.REASON_EXIT_SELF to ProcessEnd.By.other,
        )) {
            ended(reason, null, at = 20_000)
            // Another process of the app is no run of it.
            ended(ApplicationExitInfo.REASON_EXIT_SELF, null, at = 30_000, process = "x:y")
            assertEquals("$reason", ProcessEnd(20_000, by), LastEnd.read(app, kept))
        }
    }

    /** A device that is switched off records nothing, and what it has is of a day before. */
    @Test fun anEndFromBeforeTheLastRunIsNotTheLast() {
        kept.write(Kept(goesOn = true))
        file.setLastModified(30_000)
        ended(ApplicationExitInfo.REASON_USER_REQUESTED, "fully stop x by user request", at = 20_000)
        assertNull(LastEnd.read(app, kept))
    }

    @Test fun withNothingKeptNobodyIsAsked() {
        ended(ApplicationExitInfo.REASON_LOW_MEMORY, null, at = 20_000)
        assertNull(LastEnd.read(app, kept))
    }

    /** Below 11 nobody says why, and the file is all there is. */
    @Config(sdk = [28])
    @Test fun belowElevenItIsReckoned() {
        kept.write(Kept(goesOn = true, upSince = 5_000))
        file.setLastModified(20_000)
        assertEquals(ProcessEnd(20_000, ProcessEnd.By.system), LastEnd.read(app, kept))
        shadowOf(app.packageManager).installPackage(
            PackageInfo().apply {
                packageName = app.packageName
                applicationInfo = app.applicationInfo
                lastUpdateTime = 20_001
            }
        )
        assertEquals("An update.", ProcessEnd.By.other, LastEnd.read(app, kept)!!.by)
        shadowOf(app.packageManager).getInternalMutablePackageInfo(app.packageName).lastUpdateTime = 0
        boots++
        assertEquals("A restart.", ProcessEnd.By.other, LastEnd.read(app, kept)!!.by)
    }
}
