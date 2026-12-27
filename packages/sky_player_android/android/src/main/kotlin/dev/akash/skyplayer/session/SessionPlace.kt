package dev.akash.skyplayer.session

import android.app.Activity
import android.media.session.MediaController
import androidx.media3.session.MediaSession

/** Something that can have the system's buttons. */
internal interface SessionHolder {
    /** It has them, until [yields]. */
    fun holds()
    fun yields()
}

/**
 * Who has the system's buttons. There is one headset, and one lock screen: with two players the one that was
 * started last has them. When it is through, the one before it gets them back.
 *
 * A key of a remote, and of a headset on a wire, comes to the app on the screen first. Flutter takes each, and hands
 * back what the app has no use for in a way that goes past Android's own search for a session
 * (`KeyboardManager.onUnhandled`). Only the one that the activity names still gets it then.
 */
internal class SessionPlace {
    /** Who wants them. The last one has them. */
    private val all = ArrayList<SessionHolder>()

    private var activity: Activity? = null
    private var media: MediaSession? = null

    fun attach(activity: Activity) {
        this.activity = activity
        nameIt()
    }

    fun detach() {
        activity?.mediaController = null
        activity = null
    }

    /** [media] is the session of whoever has the buttons, or nobody has them. */
    fun has(media: MediaSession?) {
        this.media = media
        nameIt()
    }

    private fun nameIt() {
        val activity = activity ?: return
        activity.mediaController = media?.let { MediaController(activity, it.platformToken) }
    }

    /** [who] wants them, and gets them if it [starts] now or nobody has them. */
    fun enter(who: SessionHolder, starts: Boolean) {
        val before = all.lastOrNull()
        if (before === who || !starts && who in all) return
        all.remove(who)
        if (before != null && !starts) {
            all.add(0, who)
            return
        }
        all += who
        before?.yields()
        who.holds()
    }

    fun leave(who: SessionHolder) {
        val had = all.lastOrNull() === who
        if (!all.remove(who) || !had) return
        who.yields()
        all.lastOrNull()?.holds()
    }
}
