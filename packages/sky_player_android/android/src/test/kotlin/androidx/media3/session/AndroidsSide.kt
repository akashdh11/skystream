package androidx.media3.session

import android.content.Context
import android.content.Intent
import android.media.session.MediaSession as AndroidSession
import android.media.session.MediaSessionManager.RemoteUserInfo
import android.view.KeyEvent
import androidx.media3.session.legacy.MediaMetadataCompat
import androidx.media3.session.legacy.MediaSessionCompat
import androidx.media3.session.legacy.PlaybackStateCompat
import androidx.test.core.app.ApplicationProvider
import org.robolectric.util.ReflectionHelpers
import org.robolectric.util.ReflectionHelpers.ClassParameter

/** Whether the system has forgotten it. */
internal val MediaSession.isGone: Boolean get() = isReleased

/**
 * A session as Android sees it: what the lock screen reads, and the way that a headset's button, the lock
 * screen's and `cmd media_session dispatch` take to it. It is in Media3's package because Media3 lets nobody
 * else in.
 */
internal class AndroidsSide(session: MediaSession) {
    private val compat: MediaSessionCompat =
        ReflectionHelpers.getField<MediaSessionLegacyStub>(session.impl, "sessionLegacyStub").sessionCompat
    private val framework = compat.mediaSession as AndroidSession

    /** The system. Media3 does nothing for others that have no right to it. */
    private val who = RemoteUserInfo(ApplicationProvider.getApplicationContext<Context>().packageName, 1, 1_000)

    private val state: PlaybackStateCompat? get() = compat.controller.playbackState
    private val metadata: MediaMetadataCompat?
        get() = ReflectionHelpers.getField(ReflectionHelpers.getField(compat, "impl"), "metadata")

    /** In the words of `dumpsys media_session`. */
    val reads: String
        get() = when (val now = state?.state) {
            PlaybackStateCompat.STATE_NONE -> "NONE"
            PlaybackStateCompat.STATE_STOPPED -> "STOPPED"
            PlaybackStateCompat.STATE_PAUSED -> "PAUSED"
            PlaybackStateCompat.STATE_PLAYING -> "PLAYING"
            PlaybackStateCompat.STATE_BUFFERING -> "BUFFERING"
            PlaybackStateCompat.STATE_ERROR -> "ERROR"
            else -> "$now"
        }
    val positionMs: Long get() = state!!.position
    val speed: Float get() = state!!.playbackSpeed

    /** Below zero: none, and then there is no bar. */
    val lengthMs: Long get() = metadata!!.getLong(MediaMetadataCompat.METADATA_KEY_DURATION)
    val title: String? get() = metadata?.getString(MediaMetadataCompat.METADATA_KEY_TITLE)
    val line: String? get() = metadata?.getString(MediaMetadataCompat.METADATA_KEY_ARTIST)

    /** Everything there is to read, as text. */
    val all: String
        get() = "$state ${state?.extras?.also { it.keySet() }} ${metadata?.bundle?.also { it.keySet() }}"

    /** The buttons that Android offers. */
    val buttons: Set<String>
        get() = BUTTONS.filterValues { it and state!!.actions != 0L }.keys

    /** A key of a headset or a remote, down and up. */
    fun press(keyCode: Int) {
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
            val key = Intent(Intent.ACTION_MEDIA_BUTTON).putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(action, keyCode))
            call("dispatchMediaButton", ClassParameter.from(Intent::class.java, key))
        }
    }

    fun play() = call("dispatchPlay")
    fun pause() = call("dispatchPause")
    fun stop() = call("dispatchStop")
    fun next() = call("dispatchNext")
    fun previous() = call("dispatchPrevious")
    fun forward() = call("dispatchFastForward")
    fun back() = call("dispatchRewind")
    fun seekTo(positionMs: Long) = call("dispatchSeekTo", ClassParameter.from(Long::class.java, positionMs))

    private fun call(name: String, vararg what: ClassParameter<*>) {
        ReflectionHelpers.callInstanceMethod<Any?>(
            framework, name, ClassParameter.from(RemoteUserInfo::class.java, who), *what,
        )
    }

    private companion object {
        val BUTTONS = mapOf(
            "play" to PlaybackStateCompat.ACTION_PLAY,
            "pause" to PlaybackStateCompat.ACTION_PAUSE,
            "stop" to PlaybackStateCompat.ACTION_STOP,
            "bar" to PlaybackStateCompat.ACTION_SEEK_TO,
            "forward" to PlaybackStateCompat.ACTION_FAST_FORWARD,
            "back" to PlaybackStateCompat.ACTION_REWIND,
            "next" to PlaybackStateCompat.ACTION_SKIP_TO_NEXT,
            "previous" to PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS,
        )
    }
}
