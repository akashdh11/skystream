package dev.akash.skystream

import android.content.Intent
import android.net.Uri

/**
 * The app's own link, `skystreamapp://open…`, and the guard that keeps every other link away from
 * Flutter's router.
 *
 * The manifest's one link filter admits that link, but an explicit intent skips the filters:
 * `am start -n …/dev.akash.skystream.MainActivity -d <any URI>`, from any app. The engine pushes an
 * intent's data to the router as a route (the fragment handles deep links), and go_router replaces
 * its stack with it and, over a playing video, closes the player. So MainActivity hands the engine
 * only [ownLink]s, on both paths: the cold start's initial route, and the running app's
 * `onNewIntent`, through [withOwnLinkOnly].
 *
 * Only what the engine is handed is guarded. `Activity.getIntent()` still holds the intent that
 * launched it as it came, a foreign link included, for whatever reads it there.
 * background_downloader's plugin does, on attach (`BDPlugin.onAttachedToActivity` reads
 * `binding.activity.intent`, BDPlugin.kt:1703 in background_downloader 9.6.6). So one that says it
 * is a tap on that plugin's notification is replaced there too ([withoutDownloaderTap]), before
 * any plugin can look.
 */
object AppLinks {
    /**
     * The link as text, when [data] is ours: `skystreamapp://open…`, with that scheme and that
     * authority exactly. Null for any other data: a cold start is then on "/", and a running app
     * is left where it is ([withOwnLinkOnly]).
     *
     * The authority, not the host, so that a port or userinfo makes it no link of ours. The
     * manifest's filter admits `skystreamapp://open:8080/x` and `skystreamapp://user@open/x`, and an
     * explicit intent can carry any URI at all, a foreign one or one that does not parse
     * (`skystreamapp://open:abc/x`). Dart's `Uri.parse` throws on the last, in go_router's
     * constructor, which would leave the app with no router (1E Ruling 55).
     *
     * The scheme is compared with its case and the authority without, as the filter compares them:
     * `SkyStreamApp://open` is no link of ours, and `skystreamapp://OPEN` is. The authority is read
     * decoded (`Uri.getAuthority`), so `skystreamapp://%6Fpen/x` is ours too, and passes as it came.
     */
    fun ownLink(data: Uri?): String? =
        data
            ?.takeIf {
                it.scheme == "skystreamapp" && it.authority.equals("open", ignoreCase = true)
            }
            ?.toString()

    /**
     * [intent] itself when it carries no data or carries our link. Otherwise a copy without its
     * data, with everything else kept: the action, categories, extras, flags, type and component.
     *
     * So the engine, which hands the intent to every plugin's new-intent listener before it
     * pushes the data to the router, finds nothing to push, and the plugins still read the action
     * and extras they act on.
     */
    fun withOwnLinkOnly(intent: Intent): Intent {
        val data = intent.data ?: return intent
        if (ownLink(data) != null) return intent
        // setDataAndType, not `data = null`: setData also clears the type.
        return Intent(intent).setDataAndType(null, intent.type)
    }

    /**
     * [intent] itself, or a plain start of the app when it says that somebody has tapped a
     * notification of background_downloader's.
     *
     * Any app can send such an intent, since this activity is exported. The plugin believes it
     * (`BDPlugin.handleIntent`, BDPlugin.kt:1636): it parses the task that the extras name, where a
     * text that is no task ends the app, and opens the file that the task names. Nothing here needs
     * a real tap: v3 shows no such notification, and one that v2 left still opens the app.
     */
    fun withoutDownloaderTap(intent: Intent): Intent {
        if (intent.action != DOWNLOADER_TAP) return intent
        return Intent(Intent.ACTION_MAIN).setComponent(intent.component).setFlags(intent.flags)
    }

    /**
     * [intent] itself, or a copy without its data when the system hands it over again because
     * somebody has opened the app from the recent apps.
     *
     * The system keeps the intent that began a task and starts the app with it anew once its
     * process is gone. The link in it was followed when it came: a day later it would lead to a page
     * nobody asked for, or join with a sync code that has run out.
     */
    fun withoutFollowedLink(intent: Intent): Intent {
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) return intent
        if (intent.data == null) return intent
        return Intent(intent).setDataAndType(null, intent.type)
    }

    /** `NotificationReceiver.actionTap` of background_downloader 9.6.6. A test compares the two. */
    const val DOWNLOADER_TAP = "com.bbflight.background_downloader.tap"
}
