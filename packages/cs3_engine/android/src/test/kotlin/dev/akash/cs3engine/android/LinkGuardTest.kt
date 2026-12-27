package dev.akash.cs3engine.android

import android.app.Application
import android.app.Dialog
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import androidx.fragment.app.Fragment
import androidx.test.core.app.ApplicationProvider
import org.junit.After
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertNull

@RunWith(RobolectricTestRunner::class)
@Config(application = ExtensionHostApplication::class)
class LinkGuardTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val extension = File("/extensions/Test.cs3")

    /** Each page the app was told of, with the extension that opened it. */
    private val heard = mutableListOf<Pair<File, String>>()

    private fun view(address: String) =
        Intent(Intent.ACTION_VIEW, Uri.parse(address)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun chooser(intent: Intent) =
        Intent.createChooser(intent, "Open with").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    /** [calling]'s code calls from now on; null is the app's own. */
    private fun start(calling: File?) =
        LinkGuard.start(calling = { calling }, opened = { plugin, url -> heard += plugin to url })

    /** What Android was asked to start, in order: Robolectric hands out the last one first. */
    private fun started() = generateSequence { shadowOf(app).nextStartedActivity }.toList().asReversed()

    @After
    fun reset() = LinkGuard.reset()

    @Test
    fun `a web page an extension opens through the application context goes to the app instead`() {
        start(extension)
        app.startActivity(view("https://example.invalid/login?a=1"))
        app.startActivity(view("HTTP://example.invalid/"), null)
        app.startActivity(chooser(view("https://example.invalid/chosen")))
        app.startActivity(view("https://example.invalid/").setDataAndType(Uri.parse("https://example.invalid/typed"), "text/html"))
        assertEquals(
            listOf(
                "https://example.invalid/login?a=1",
                "HTTP://example.invalid/",
                "https://example.invalid/chosen",
                "https://example.invalid/typed",
            ).map { extension to it },
            heard,
        )
        assertNull(shadowOf(app).nextStartedActivity)
    }

    @Test
    fun `so does one opened through the activity, and what an extension makes of it`() {
        val activity = Robolectric.buildActivity(GuardedActivity::class.java).setup().get()
        val fragment = Fragment()
        activity.supportFragmentManager.beginTransaction().add(fragment, "extension").commitNow()
        start(extension)
        val opened = listOf<(Intent) -> Unit>(
            activity::startActivity,
            { activity.startActivity(it, null) },
            fragment::startActivity,
            { fragment.requireContext().applicationContext.startActivity(it) },
            { Dialog(activity).context.startActivity(it) },
            { View(activity).context.startActivity(it) },
        )
        opened.forEachIndexed { index, open -> open(view("https://example.invalid/$index")) }
        assertEquals(opened.indices.map { extension to "https://example.invalid/$it" }, heard)
        assertNull(shadowOf(activity).nextStartedActivity)
        assertNull(shadowOf(app).nextStartedActivity)
    }

    @Test
    fun `an extension's other intents go to Android`() {
        start(extension)
        val film = Uri.parse("https://example.invalid/film.m3u8")
        val others = listOf(
            view("market://details?id=other.app"),
            view("mailto:someone@example.invalid"),
            // Another player, by the film's type or by its name.
            view("https://example.invalid/").setDataAndType(film, "video/*"),
            chooser(view("https://example.invalid/").setDataAndType(film, "application/x-mpegURL")),
            view("$film").setPackage("other.player"),
            view("$film").setComponent(ComponentName("other.player", "Main")),
            Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_TEXT, "https://example.invalid").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        others.forEach { (app as Context).startActivity(it) }
        assertEquals(others.map { it.action to it.data }, started().map { it.action to it.data })
        assertEquals(emptyList(), heard)
    }

    @Test
    fun `the app's own link goes to Android, once an engine runs and before`() {
        app.startActivity(view("https://example.invalid/before"))
        start(null)
        app.startActivity(view("https://example.invalid/after"))
        assertEquals(listOf("/before", "/after"), started().map { it.data?.path })
        assertEquals(emptyList(), heard)
    }
}
