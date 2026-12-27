package dev.akash.skyplayer

import android.util.Log
import androidx.media3.common.Metadata
import androidx.media3.common.util.Log as Media3
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.util.EventLogger

/** How many causes of an exception are told. They may go round in a circle. */
private const val CAUSES = 8

/** It has one line, and that says a whole licence, with its keys (`ClearKeyUtil.java:84`, below Android 8.1). */
private const val SAYS_KEYS = "ClearKeyUtil"

/**
 * Media3's own lines in the log, with what broke and where, but without an exception's words. Media3 logs
 * every load that fails, and an extension's interceptor may have put an address into the reason.
 */
internal object Media3Log : Media3.Logger {
    /** For the whole process. Before the first ExoPlayer. */
    fun install() = Media3.setLogger(this)

    override fun d(tag: String, message: String, throwable: Throwable?) {
        Log.d(tag, line(tag, message, throwable))
    }

    override fun i(tag: String, message: String, throwable: Throwable?) {
        Log.i(tag, line(tag, message, throwable))
    }

    override fun w(tag: String, message: String, throwable: Throwable?) {
        Log.w(tag, line(tag, message, throwable))
    }

    override fun e(tag: String, message: String, throwable: Throwable?) {
        Log.e(tag, line(tag, message, throwable))
    }

    private fun line(tag: String, message: String, throwable: Throwable?): String {
        val said = if (tag == SAYS_KEYS) "A licence can't be read" else message
        return generateSequence(throwable) { it.cause }.take(CAUSES).fold(said) { line, e ->
            "$line\n  ${e.javaClass.name} at ${e.stackTrace.firstOrNull() ?: "an unknown place"}"
        }
    }
}

private const val TAG = "SkyPlayer"

/**
 * Has this player tell every step of it, for a box that shows what no other does. Somebody has to ask for it there,
 * before the film is opened: `adb shell setprop log.tag.SkyPlayer VERBOSE`.
 */
internal fun ExoPlayer.tellSteps() {
    if (Log.isLoggable(TAG, Log.VERBOSE)) addAnalyticsListener(Steps())
}

/**
 * An exception's words, a radio's titles, a file's tags and its tracks' names may hold an address. The words come after
 * the first line.
 */
internal class Steps : EventLogger(TAG) {
    private var isInTags = false

    /** A minified app has no line below this level: its rules take them out. */
    override fun logd(msg: String) {
        val line = msg.substringBefore('\n')
        if (line == "  Metadata [") isInTags = true
        if (!isInTags) Log.i(TAG, line.replace(names, "$1"))
        if (line == "  ]") isInTags = false
    }

    override fun onMetadata(eventTime: AnalyticsListener.EventTime, metadata: Metadata) = Unit

    override fun loge(msg: String) = super.loge(msg.substringBefore('\n'))

    private companion object {
        /** A track's names, up to what `Format.toLogString` or its caller says next. A name may have brackets of its own. */
        val names = Regex(""", labels=\[.*?(, (?:selectionFlags|roleFlags|customData|supported)=|$)""")
    }
}
