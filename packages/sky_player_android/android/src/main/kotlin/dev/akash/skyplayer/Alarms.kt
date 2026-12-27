package dev.akash.skyplayer

/**
 * What the main thread is to do later. Each of [later] runs once, unless [cancel] comes first. Both may be asked
 * on any thread.
 */
internal interface Alarms {
    fun later(delayMs: Long, what: Runnable)
    fun cancel(what: Runnable)
}
