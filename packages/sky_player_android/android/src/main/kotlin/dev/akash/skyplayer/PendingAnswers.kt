package dev.akash.skyplayer

/**
 * The answers Dart still waits for. Each is given exactly once: by the work it waits for, or by
 * [giveUp] when that work ends first. For the main thread only.
 */
internal class PendingAnswers {
    private val waiting = LinkedHashMap<Any, () -> Unit>()

    /** [callback] for one answer: the first. That is [otherwise] if [giveUp] comes before any. */
    fun <T> once(otherwise: T, callback: (Result<T>) -> Unit): (Result<T>) -> Unit {
        val key = Any()
        waiting[key] = { callback(Result.success(otherwise)) }
        return { answer -> if (waiting.remove(key) != null) callback(answer) }
    }

    fun giveUp() {
        // An answer may lead to another question, which isn't part of this end.
        val now = waiting.values.toList()
        waiting.clear()
        now.forEach { it() }
    }
}
