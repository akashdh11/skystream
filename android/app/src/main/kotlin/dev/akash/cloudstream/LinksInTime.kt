package dev.akash.skystream

import android.content.Intent

/**
 * Hands the intents that reach the activity to Flutter with [deliver], and keeps a link until Dart
 * has shown its first frame.
 *
 * When Android has ended the app's process and kept its task, a new link brings the activity back
 * as it was and gives the link right after, while Dart is only starting. Nobody there listens for
 * links yet, neither the router nor the page of a long start, so the link was lost and the app stood
 * where it had been left. On iOS Flutter waits for the first frame by itself.
 *
 * The newest link wins. An intent without one goes on at once, for the plugins.
 */
class LinksInTime(private val deliver: (Intent) -> Unit) {
    private var hasShown = false
    private var kept: Intent? = null

    fun onNewIntent(intent: Intent) {
        if (hasShown || intent.data == null) deliver(intent) else kept = intent
    }

    /** Flutter has shown a frame: the fragment says so again each time the app comes forward. */
    fun onFlutterUiDisplayed() {
        hasShown = true
        val link = kept ?: return
        kept = null
        deliver(link)
    }
}
