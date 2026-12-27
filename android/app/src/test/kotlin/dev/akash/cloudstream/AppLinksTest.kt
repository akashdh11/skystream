package dev.akash.skystream

import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import com.bbflight.background_downloader.NotificationReceiver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class AppLinksTest {
    private fun own(uri: String) = AppLinks.ownLink(Uri.parse(uri))

    @Test fun ourLinkWithALocationPasses() = assertEquals("skystreamapp://open/library", own("skystreamapp://open/library"))
    @Test fun theBareLinkPasses() = assertEquals("skystreamapp://open", own("skystreamapp://open"))
    @Test fun theAuthorityIsComparedWithoutCase() = assertEquals("skystreamapp://OPEN/home", own("skystreamapp://OPEN/home"))
    @Test fun aPortIsNotOurs() = assertNull(own("skystreamapp://open:8080/x"))
    @Test fun userinfoIsNotOurs() = assertNull(own("skystreamapp://user@open/x"))
    @Test fun anAuthorityThatDoesNotParseIsNotOurs() = assertNull(own("skystreamapp://open:abc/x"))
    @Test fun anotherAuthorityIsNotOurs() = assertNull(own("skystreamapp://elsewhere/x"))
    @Test fun anotherSchemeIsNotOurs() = assertNull(own("https://example.com/x"))
    @Test fun noDataIsNoLink() = assertNull(AppLinks.ownLink(null))

    // The edges of the rule (backlog g32): the scheme keeps its case, the authority is the whole
    // of it, and what follows the authority is the link's own.
    @Test fun theSchemeIsComparedWithItsCase() = assertNull(own("SkyStreamApp://open/x"))
    @Test fun noAuthorityIsNotOurs() = assertNull(own("skystreamapp:open"))
    @Test fun anEmptyAuthorityIsNotOurs() = assertNull(own("skystreamapp:///open"))
    @Test fun aLongerHostIsNotOurs() = assertNull(own("skystreamapp://open.evil/x"))
    @Test fun aHostThatStartsWithOursIsNotOurs() = assertNull(own("skystreamapp://openx/x"))
    @Test fun aPercentEncodedAuthorityIsReadDecoded() =
        assertEquals("skystreamapp://%6Fpen/x", own("skystreamapp://%6Fpen/x"))
    @Test fun aTrailingSlashPasses() = assertEquals("skystreamapp://open/", own("skystreamapp://open/"))
    @Test fun aQueryPasses() = assertEquals("skystreamapp://open/search?q=a", own("skystreamapp://open/search?q=a"))
    @Test fun aFragmentPasses() = assertEquals("skystreamapp://open/x#y", own("skystreamapp://open/x#y"))

    @Test fun anIntentWithOurLinkIsLeftAsItIs() {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("skystreamapp://open/library"))
        assertSame(intent, AppLinks.withOwnLinkOnly(intent))
    }

    @Test fun anIntentWithNoDataIsLeftAsItIs() {
        val tap = Intent("dev.akash.skystream.test.TAP").putExtra("task", "{}") // a notification tap carries no data
        assertSame(tap, AppLinks.withOwnLinkOnly(tap))
    }

    @Test fun aForeignIntentLosesItsDataAndKeepsTheRest() {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com/x"))
            .addCategory(Intent.CATEGORY_BROWSABLE)
            .putExtra("k", "v")
        val guarded = AppLinks.withOwnLinkOnly(intent)
        assertNull(guarded.data)
        assertEquals(Intent.ACTION_VIEW, guarded.action)
        assertEquals(setOf(Intent.CATEGORY_BROWSABLE), guarded.categories)
        assertEquals("v", guarded.getStringExtra("k"))
    }

    @Test fun aForeignIntentKeepsItsTypeFlagsAndComponent() {
        val component = ComponentName("dev.akash.skystream.preview", "dev.akash.skystream.MainActivity")
        val flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(Uri.parse("https://example.com/x.mp4"), "video/mp4")
            .setComponent(component)
            .addFlags(flags)
        val guarded = AppLinks.withOwnLinkOnly(intent)
        assertNull(guarded.data)
        assertEquals("video/mp4", guarded.type) // Intent.setData(null) would clear it
        assertEquals(component, guarded.component)
        assertEquals(flags, guarded.flags)
    }

    @Test fun aForeignIntentKeepsItsClipDataPackageAndIdentifier() {
        val shared = Uri.parse("content://dev.akash.skystream.test/x")
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com/x"))
            .setPackage("dev.akash.skystream.preview")
            .setIdentifier("tap-7")
        intent.clipData = ClipData.newRawUri("shared", shared)
        val guarded = AppLinks.withOwnLinkOnly(intent)
        assertNull(guarded.data)
        assertEquals(shared, guarded.clipData?.getItemAt(0)?.uri)
        assertEquals("dev.akash.skystream.preview", guarded.`package`)
        assertEquals("tap-7", guarded.identifier)
    }

    @Test fun guardingTwiceIsGuardingOnce() {
        val guarded = AppLinks.withOwnLinkOnly(Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com/x")))
        assertSame(guarded, AppLinks.withOwnLinkOnly(guarded))
        val own = Intent(Intent.ACTION_VIEW, Uri.parse("skystreamapp://open/x"))
        assertSame(own, AppLinks.withOwnLinkOnly(AppLinks.withOwnLinkOnly(own)))
    }

    @Test fun theForeignIntentItselfIsLeftAsItWas() {
        val foreign = Uri.parse("https://example.com/x")
        val intent = Intent(Intent.ACTION_VIEW, foreign)
        val guarded = AppLinks.withOwnLinkOnly(intent)
        assertNotSame(intent, guarded)
        assertEquals(foreign, intent.data)
    }

    @Test fun aLinkOutOfTheRecentAppsIsNotFollowedAgain() {
        val opened = Intent(Intent.ACTION_VIEW, Uri.parse("skystreamapp://open/library"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY)
            .putExtra("k", "v")
        val again = AppLinks.withoutFollowedLink(opened)
        assertNull(again.data)
        assertEquals(Intent.ACTION_VIEW, again.action)
        assertEquals(opened.flags, again.flags)
        assertEquals("v", again.getStringExtra("k"))
        assertEquals(Uri.parse("skystreamapp://open/library"), opened.data)
    }

    @Test fun aLinkThatComesAnewIsFollowed() {
        val link = Intent(Intent.ACTION_VIEW, Uri.parse("skystreamapp://open/library"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        assertSame(link, AppLinks.withoutFollowedLink(link))
    }

    @Test fun theAppOutOfTheRecentAppsIsLeftAsItIs() {
        val plain = Intent(Intent.ACTION_MAIN).addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY)
        assertSame(plain, AppLinks.withoutFollowedLink(plain))
    }

    // What background_downloader takes for a tap on its notification (plan 5B, R23).
    @Test fun itsNameIsTheOneOfThePackage() =
        assertEquals(NotificationReceiver.actionTap, AppLinks.DOWNLOADER_TAP)

    @Test fun aTapOnTheDownloadersNotificationIsAPlainStart() {
        val component = ComponentName("dev.akash.skystream.preview", "dev.akash.skystream.MainActivity")
        val tap = Intent(NotificationReceiver.actionTap, Uri.parse("https://example.com/x"))
            .setComponent(component)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra(NotificationReceiver.keyTask, "no task at all")
        tap.clipData = ClipData.newRawUri("shared", Uri.parse("content://dev.akash.skystream.test/x"))
        val plain = AppLinks.withoutDownloaderTap(tap)
        assertEquals(Intent.ACTION_MAIN, plain.action)
        assertNull(plain.extras)
        assertNull(plain.data)
        assertNull(plain.clipData)
        assertEquals(component, plain.component)
        assertEquals(Intent.FLAG_ACTIVITY_NEW_TASK, plain.flags)
    }

    @Test fun everyOtherIntentIsNoTap() {
        for (intent in listOf(
            Intent(Intent.ACTION_MAIN),
            Intent(Intent.ACTION_VIEW, Uri.parse("skystreamapp://open/library")),
            Intent().putExtra(NotificationReceiver.keyTask, "{}"),
        )) assertSame(intent, AppLinks.withoutDownloaderTap(intent))
    }
}
