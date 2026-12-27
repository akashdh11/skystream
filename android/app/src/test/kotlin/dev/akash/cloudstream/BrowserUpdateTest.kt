package dev.akash.skystream

import android.content.ComponentName
import android.content.Intent
import android.content.IntentFilter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class BrowserUpdateTest {
    private val packages = RuntimeEnvironment.getApplication().packageManager

    private fun withStore(id: String = "com.android.vending") {
        val page = ComponentName(id, "$id.Page")
        shadowOf(packages).addActivityIfNotPresent(page)
        shadowOf(packages).addIntentFilterForActivity(
            page,
            IntentFilter(Intent.ACTION_VIEW).apply {
                addCategory(Intent.CATEGORY_DEFAULT)
                addDataScheme("market")
            },
        )
    }

    private fun pageOf(engine: String?) = BrowserUpdate.pageOf(engine, packages)

    @Test fun theEngineInUseIsOpenedInTheStore() {
        withStore()
        for (engine in listOf("com.google.android.webview", "com.android.chrome", "com.chrome.beta")) {
            val page = pageOf(engine)!!
            assertEquals("market://details?id=$engine", page.dataString)
            assertEquals("com.android.vending", page.`package`)
        }
    }

    @Test fun anEngineThatComesWithTheSystemHasNoPage() {
        withStore()
        assertNull(pageOf("com.android.webview"))
        assertNull(pageOf("com.amazon.webview.chromium"))
        assertNull(pageOf(null))
    }

    @Test fun withoutGooglesStoreThereIsNoPage() {
        assertNull(pageOf("com.google.android.webview"))
        withStore("com.amazon.venezia")
        assertNull(pageOf("com.google.android.webview"))
    }
}
