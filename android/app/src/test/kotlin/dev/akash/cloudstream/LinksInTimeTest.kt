package dev.akash.skystream

import android.content.Intent
import android.net.Uri
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class LinksInTimeTest {
    private val delivered = mutableListOf<Intent>()
    private val links = LinksInTime { delivered += it }

    private fun link(page: String) =
        Intent(Intent.ACTION_VIEW, Uri.parse("skystreamapp://open/$page"))

    @Test fun aLinkBeforeTheFirstFrameWaitsForIt() {
        val library = link("library")
        links.onNewIntent(library)
        assertEquals(emptyList<Intent>(), delivered)
        links.onFlutterUiDisplayed()
        assertEquals(listOf(library), delivered)
        // The app comes forward again: the link was followed.
        links.onFlutterUiDisplayed()
        assertEquals(listOf(library), delivered)
    }

    @Test fun theNewestOfTheLinksThatWaitIsFollowed() {
        val search = link("search")
        links.onNewIntent(link("library"))
        links.onNewIntent(search)
        links.onFlutterUiDisplayed()
        assertEquals(listOf(search), delivered)
    }

    @Test fun aLinkToTheRunningAppGoesOnAtOnce() {
        links.onFlutterUiDisplayed()
        val library = link("library")
        links.onNewIntent(library)
        assertEquals(listOf(library), delivered)
    }

    @Test fun anIntentWithoutALinkNeverWaits() {
        val plain = Intent(Intent.ACTION_MAIN)
        links.onNewIntent(plain)
        assertEquals(listOf(plain), delivered)
        links.onFlutterUiDisplayed()
        assertEquals(listOf(plain), delivered)
    }
}
