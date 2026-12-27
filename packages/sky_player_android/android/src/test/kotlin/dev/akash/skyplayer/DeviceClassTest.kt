package dev.akash.skyplayer

import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class DeviceClassTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    private fun setUiMode(type: Int) {
        // The setter by name: Kotlin would take the public field, which nobody reads.
        shadowOf(context.getSystemService(UiModeManager::class.java)).setCurrentModeType(type)
    }

    @Test
    fun `a phone is no TV, nor is a car`() {
        assertFalse(isTv(context))
        setUiMode(Configuration.UI_MODE_TYPE_CAR)
        assertFalse(isTv(context))
    }

    @Test
    fun `the UI mode of a television is enough`() {
        setUiMode(Configuration.UI_MODE_TYPE_TELEVISION)
        assertTrue(isTv(context))
    }

    @Test
    fun `the TV interface is enough`() {
        shadowOf(context.packageManager).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
        assertTrue(isTv(context))
    }
}
