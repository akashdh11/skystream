package dev.akash.skystream.downloads

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The channel's name in both of the process's engines (Dart's `downloadsChannel`). */
internal const val DOWNLOADS_CHANNEL = "dev.akash.skystream/downloads"

/** What an engine without a screen says. */
interface HeadlessWords {
    fun ready()

    fun noBrief()

    fun needs(need: Need)

    /** All that is to stand in the notifications, in the form of Dart's `HeadlessChannel.notice`. */
    fun notice(form: Map<*, *>)

    /** It has closed its files, and writes nothing any more. It can come twice. */
    fun left()
}

/**
 * Kotlin's end of the channel to one engine without a screen, written from
 * `lib/common/downloads/headless/engine_channel.dart`. After [close] neither side is heard: a late
 * word of an engine that was destroyed would else be taken for one of the next.
 */
class HeadlessChannel(messenger: BinaryMessenger, private val words: HeadlessWords) {
    private val channel = MethodChannel(messenger, DOWNLOADS_CHANNEL)
    private var isClosed = false

    init {
        channel.setMethodCallHandler { call, result ->
            // First the answer: what comes of the word may destroy the engine.
            when (call.method) {
                "ready", "noBrief", "need", "notice", "left" -> result.success(null)
                else -> result.notImplemented()
            }
            if (!isClosed) hear(call.method, call.arguments as? Map<*, *>)
        }
    }

    private fun hear(method: String, form: Map<*, *>?) {
        when (method) {
            "ready" -> words.ready()
            "noBrief" -> words.noBrief()
            "need" -> needIn(form)?.let(words::needs)
            "notice" -> form?.let(words::notice)
            "left" -> words.left()
        }
    }

    /**
     * Its answer is [HeadlessWords.left]. One that never listened doesn't answer, and an error isn't
     * one either: the loader had to be ended, and may still be at a write.
     */
    fun leave() = say("leave") { if (it) words.left() }

    fun network(isThere: Boolean) = say("network", mapOf("isThere" to isThere))

    fun looks(look: Look) = say("looks", mapOf("at" to look.name))

    fun pauseAll(done: (Boolean) -> Unit) = say("pauseAll", then = done)

    /** Hears nothing when the loader is silent, and nothing when it can't be asked. */
    fun answers(answered: () -> Unit) = say("answers") { if (it) answered() }

    fun close() {
        isClosed = true
        channel.setMethodCallHandler(null)
    }

    /** [then] hears whether it was done. It is never called when no answer comes. */
    private fun say(what: String, form: Any? = null, then: (Boolean) -> Unit = {}) {
        if (isClosed) return
        channel.invokeMethod(
            what,
            form,
            object : MethodChannel.Result {
                override fun success(result: Any?) = tell(true)

                override fun error(code: String, message: String?, details: Any?) = tell(false)

                override fun notImplemented() = tell(false)

                private fun tell(isDone: Boolean) {
                    if (!isClosed) then(isDone)
                }
            },
        )
    }

    companion object {
        /** Dart's `EngineNeed.toPlain`. Null for a word that this version doesn't know. */
        fun needIn(form: Map<*, *>?): Need? = when (form?.get("need")) {
            "atWork" -> Need.AtWork
            "nothingLeft" -> Need.NothingLeft
            // A number comes as an Int when it is small enough for one.
            "allWait" -> Need.AllWait(
                until = (form["until"] as? Number)?.toLong(),
                forNetwork = form["forNetwork"] == true,
            )
            else -> null
        }
    }
}
