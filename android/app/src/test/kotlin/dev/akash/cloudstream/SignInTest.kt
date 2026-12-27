package dev.akash.skystream

import android.app.Activity
import android.content.ComponentName
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.provider.Settings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowNetworkCapabilities

@RunWith(RobolectricTestRunner::class)
class SignInTest {
    private val connectivity =
        RuntimeEnvironment.getApplication().getSystemService(ConnectivityManager::class.java)
    private val activity = Robolectric.buildActivity(Activity::class.java).get()

    /** Android says [capabilities] of the network in use. */
    private fun say(vararg capabilities: Int) {
        val said = ShadowNetworkCapabilities.newInstance()
        capabilities.forEach { shadowOf(said).addCapability(it) }
        shadowOf(connectivity).setNetworkCapabilities(connectivity.activeNetwork, said)
    }

    @Test fun onlyAPageInFrontOfTheNetworkWantsASignIn() {
        say(NetworkCapabilities.NET_CAPABILITY_INTERNET, NetworkCapabilities.NET_CAPABILITY_CAPTIVE_PORTAL)
        assertEquals(true, SignIn.isWanted(connectivity))
        say(NetworkCapabilities.NET_CAPABILITY_INTERNET, NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        assertEquals(false, SignIn.isWanted(connectivity))
        say(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        assertEquals(false, SignIn.isWanted(connectivity))
    }

    @Test fun withoutANetworkNothingIsWanted() {
        shadowOf(connectivity).setDefaultNetworkActive(false)
        shadowOf(connectivity).setActiveNetworkInfo(null)
        assertEquals(false, SignIn.isWanted(connectivity))
        assertEquals(false, SignIn.isWanted(null))
    }

    @Test fun theWiFiSettingsOpen() {
        assertEquals(true, SignIn.open(activity))
        assertEquals(Settings.ACTION_WIFI_SETTINGS, shadowOf(activity).nextStartedActivity.action)
    }

    @Test fun aTvsStandInIsNotOpened() {
        val packages = shadowOf(activity.packageManager)
        val standIn = ComponentName("com.android.tv.frameworkpackagestubs", "Stub")
        packages.addActivityIfNotPresent(standIn)
        packages.addIntentFilterForActivity(
            standIn,
            IntentFilter(Settings.ACTION_WIFI_SETTINGS).apply { addCategory("android.intent.category.DEFAULT") },
        )
        assertEquals(false, SignIn.open(activity))
        assertNull(shadowOf(activity).nextStartedActivity)
    }

    @Test fun whereNobodyHasThemNothingOpens() {
        shadowOf(RuntimeEnvironment.getApplication()).checkActivities(true)
        assertEquals(false, SignIn.open(activity))
    }

    @Test fun theChannelIsTheOneDartAsks() = assertEquals("skystream/sign_in", SignIn.CHANNEL)
}
