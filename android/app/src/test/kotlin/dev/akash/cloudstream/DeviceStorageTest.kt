package dev.akash.skystream

import android.content.ComponentName
import android.content.Intent
import android.content.IntentFilter
import android.os.Environment
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowStatFs

@RunWith(RobolectricTestRunner::class)
class DeviceStorageTest {
    @Test fun theRoomIsWhatThisAppMayWrite() {
        val folder = Environment.getExternalStorageDirectory().absolutePath
        // 100 blocks of 4,096 bytes: 60 are free, and an app may write into 50 of them.
        ShadowStatFs.registerStats(folder, 100, 60, 50)
        assertEquals(50L * ShadowStatFs.BLOCK_SIZE, DeviceStorage.freeBytes(folder))
    }

    @Test fun aFolderNobodyCanReadHasNoAnswer() {
        // What StatFs throws then. Robolectric's knows no such folder.
        assertNull(DeviceStorage.freeBytes("/gone") { throw IllegalArgumentException("Invalid path: $it") })
    }

    @Test fun theOwnFolderIsTheUsersSharedStorage() {
        assertEquals(Environment.getExternalStorageDirectory().absolutePath, DeviceStorage.ownFolder())
    }

    @Test fun aTvsStandInIsNoWindowForAFolder() {
        val packages = RuntimeEnvironment.getApplication().packageManager
        // Whoever opens the window hears that there is none.
        assertEquals(true, DeviceStorage.hasFolderWindow(packages))
        for ((name, isWindow) in listOf(
            "com.android.tv.frameworkpackagestubs" to false,
            "com.android.car.frameworkpackagestubs" to false,
            "com.google.android.documentsui" to true,
        )) {
            val window = ComponentName(name, "$name.Window")
            shadowOf(packages).addActivityIfNotPresent(window)
            shadowOf(packages).addIntentFilterForActivity(
                window,
                IntentFilter(Intent.ACTION_OPEN_DOCUMENT_TREE).apply { addCategory(Intent.CATEGORY_DEFAULT) },
            )
            assertEquals(name, isWindow, DeviceStorage.hasFolderWindow(packages))
            shadowOf(packages).removeActivity(window)
        }
    }

    @Test fun theChannelIsTheOneDartAsks() = assertEquals("skystream/storage", DeviceStorage.CHANNEL)
}
