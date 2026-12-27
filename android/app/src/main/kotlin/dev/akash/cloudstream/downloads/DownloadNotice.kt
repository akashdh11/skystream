package dev.akash.skystream.downloads

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import androidx.annotation.MainThread
import androidx.annotation.RequiresApi
import dev.akash.skystream.MainActivity
import dev.akash.skystream.R
import java.io.File
import java.io.IOException
import org.json.JSONException
import org.json.JSONObject

/**
 * The notifications of the downloads (plan 5C, R9). What they say comes from the engine, in the
 * app's language ([hear]). Without an engine Kotlin has what that one said last, and three sentences
 * that the app has left in its `app.json` (Dart's `AppBrief`).
 *
 * - [NOW] is the host's while something loads or waits. After "Pause" it is nobody's: it stays when
 *   the host has gone, and can be swiped away.
 * - [FINISHED] and [STOPPED] stand by themselves. A notice that has none of them changes nothing
 *   there, because an engine doesn't know what one before it has told.
 *
 * With SkyStream before the person nothing stands by itself: the app says it.
 *
 * @param isAppInFocus whether a screen of the app has the keys and the touches. It hasn't while the
 *   shade is open over it.
 */
@MainThread
class DownloadNotice(private val app: Context, private val isAppInFocus: () -> Boolean) {
    /** Without a [title] it is the channel's name: Android says itself whose notification it is. */
    private data class Words(
        val title: String? = null,
        val text: String? = null,
        val share: Int? = null,
        val button: String? = null,
        val isPaused: Boolean = false,
        val isLoading: Boolean = false,
    )

    private val manager = managerIn(app)
    private var now = Words()
        set(now) {
            if (!isOver) field = now
        }
    private var isOver = false
    private var channelName: String? = null

    /** Whether [NOW] outlives its host. It says that all is paused, and the app doesn't. */
    val staysAlone get() = now.isPaused && !isAppInFocus()

    /** [NOW] as it is to be. */
    fun ofNow(): Notification = build(now) {
        setShowWhen(false)
        setOngoing(!now.isPaused)
        setAutoCancel(now.isPaused)
        setCategory(Notification.CATEGORY_PROGRESS)
        now.share?.let { setProgress(100, it, false) }
        now.button?.let { word ->
            addAction(Notification.Action.Builder(Icon.createWithResource(app, icon), word, pause()).build())
        }
    }

    /** All waits until the device has more memory free. */
    fun sayNoMemory() = sayWithoutEngine("noMemory")

    /** All waits, and the engine that said how far it was has gone. */
    fun sayWaiting() = sayWithoutEngine("waiting")

    /**
     * A host begins. Until an engine has said something the app's own sentence stands there: what
     * one said that has gone is no longer so. While [isPauseDue] an engine is only started to hear
     * of the pause, and not to go on.
     */
    fun hostComes(hasEngine: Boolean, isPauseDue: Boolean) {
        if (isPauseDue) sayPaused() else if (!hasEngine || now.text == null) sayWaiting()
    }

    /** Answers whether [NOW] has said that something loads. Nothing does without an engine. */
    fun engineIsGone(): Boolean = now.isLoading.also { if (it) sayWaiting() }

    private fun sayWithoutEngine(name: String) {
        if (!now.isPaused) now = waiting(now, name)
    }

    private fun waiting(words: Words, name: String = "waiting") =
        words.copy(text = left(name), share = null, isLoading = false)

    /** "Pause" was pressed. The finger is answered at once, whether an engine is there or not. */
    fun sayPaused() {
        now = Words(title = now.title, text = left("paused"), isPaused = true)
    }

    /** Whose films they are is still right when the next host comes. How far they are isn't. */
    fun hostIsGone() {
        if (now.isPaused) showAlone() else now = now.copy(text = null, share = null, isLoading = false)
    }

    /**
     * All that an engine has to say (Dart's `HeadlessChannel.notice`). Answers whether [NOW] is to be
     * shown anew: the same once more would bring back what a person has swiped away.
     *
     * - With nothing to say of [NOW] it says next that its host may go. One that is there ([hasHost])
     *   isn't shown empty before that. But one that says "Paused" would stay after its host: then
     *   the app's own sentence comes in its place.
     * - While [isPauseDue] it hasn't heard of the pause, and what it says of the films that go on is
     *   from before.
     * - One that [isLeaving] loads nothing any more, whatever it says of that.
     * - With [isAppThere] the app itself says what has ended. The engine may not know that yet.
     */
    fun hear(
        form: Map<*, *>,
        hasHost: Boolean,
        isPauseDue: Boolean,
        isLeaving: Boolean,
        isAppThere: Boolean,
    ): Boolean {
        val before = now
        val said = wordsOf(form["now"])
        when {
            said == null -> now = if (hasHost && now.isPaused) waiting(Words()) else Words()
            isPauseDue && !said.isPaused -> {}
            isLeaving && said.isLoading -> now = waiting(said)
            else -> now = said
        }
        if (!isOver && !isAppThere) {
            for ((name, id) in listOf("finished" to FINISHED, "stopped" to STOPPED)) {
                val ended = wordsOf(form[name]) ?: continue
                manager.notify(id, build(ended) {
                    setShowWhen(true)
                    setAutoCancel(true)
                    setCategory(Notification.CATEGORY_STATUS)
                })
            }
        }
        return now != before && (now.text != null || !hasHost)
    }

    /** [NOW] while no host shows it: only a pause may stand there. */
    fun showAlone() {
        if (staysAlone) return manager.notify(NOW, ofNow())
        if (now.isPaused) now = Words()
        manager.cancel(NOW)
    }

    /** The app is before the person and says all of it. A host still has to say something itself. */
    fun appIsThere(hasHost: Boolean) {
        if (now.isPaused && !hasHost) now = Words()
        manager.cancel(FINISHED)
        manager.cancel(STOPPED)
    }

    /** Factory Reset: no name of a film stands there any more, whatever an engine still says. */
    fun end() {
        now = Words()
        isOver = true
        manager.cancel(FINISHED)
        manager.cancel(STOPPED)
    }

    private fun wordsOf(form: Any?): Words? = (form as? Map<*, *>)?.let {
        Words(
            title = it["title"] as? String,
            text = it["text"] as? String,
            share = (it["share"] as? Number)?.toInt(),
            button = it["button"] as? String,
            isPaused = it["kind"] == "paused",
            isLoading = it["kind"] == "loading",
        )
    }

    private fun build(words: Words, more: Notification.Builder.() -> Unit): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            makeChannel()
            Notification.Builder(app, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(app).setPriority(Notification.PRIORITY_LOW)
        }
        // Three names, or a sentence in Hindi or Kannada, are longer than one line.
        if (words.text != null) builder.setStyle(Notification.BigTextStyle().bigText(words.text))
        return builder
            .setSmallIcon(icon)
            .setContentTitle(words.title ?: channelNameIn(app))
            .setContentText(words.text)
            .setContentIntent(tap())
            .setOnlyAlertOnce(true)
            .apply(more)
            .build()
    }

    /**
     * Opens Library at Downloads, in the screen that there is. Android finds that one by its class,
     * and `singleTop` gives it the link.
     */
    private fun tap(): PendingIntent = PendingIntent.getActivity(
        app,
        0,
        Intent(Intent.ACTION_VIEW, Uri.parse(DOWNLOADS), app, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        FLAGS,
    )

    /** Somebody waits for it. Else it could stand behind all that the system does by itself. */
    private fun pause(): PendingIntent = PendingIntent.getBroadcast(
        app,
        0,
        Intent(app, PausePressed::class.java).addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
        FLAGS,
    )

    /** Android shows its name in the settings, in the system's language. */
    @RequiresApi(Build.VERSION_CODES.O)
    private fun makeChannel() {
        val name = channelNameIn(app)
        if (name == channelName) return
        channelName = name
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_LOW).apply {
                setShowBadge(false)
            }
        )
    }

    /** What the app has left under [name]. Null when it hasn't. */
    private fun left(name: String): String? = try {
        JSONObject(File(HeadlessEngine.folderIn(app), "app.json").readText()).getString(name)
    } catch (_: IOException) {
        null
    } catch (_: JSONException) {
        null
    }

    private val icon: Int by lazy {
        // Without the flag Android leaves the meta-data out.
        val info = app.packageManager.getApplicationInfo(app.packageName, PackageManager.GET_META_DATA)
        val own = info.metaData?.getInt(ICON) ?: 0
        if (own != 0) own else android.R.drawable.stat_sys_download
    }

    companion object {
        const val CHANNEL = "downloads"

        /** 5100 to 5109 are ours. */
        const val NOW = 5100
        const val FINISHED = 5101
        const val STOPPED = 5102

        const val ICON = "dev.akash.skystream.notification_icon"

        /** A test has none of the app's resources, and gives a name of its own. */
        var channelNameIn: (Context) -> String = { it.getString(R.string.downloads_channel) }

        /** A tab of Library, by its name in Dart's `LibraryTab`. */
        const val DOWNLOADS = "skystreamapp://open/library?tab=downloads"

        /** They tell nothing of a film, and whoever gets hold of one can't turn it to anything else. */
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

        /**
         * The app is on the screen, and nothing of the downloads runs in this process. So no host
         * stands behind any of them.
         */
        fun appIsThere(app: Context) =
            listOf(NOW, FINISHED, STOPPED).forEach(managerIn(app)::cancel)

        private fun managerIn(app: Context) = app.getSystemService(NotificationManager::class.java)
    }
}

/** "Pause" in the notification. Only our own intent reaches it. */
class PausePressed : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = AndroidSystem.of(context).pausePressed()
}
