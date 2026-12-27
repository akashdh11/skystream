package dev.akash.skyplayer

import dev.akash.skyplayer.pigeon.FlutterError

/** How much of a stack trace goes along. Enough to find the place. */
private const val FRAMES = 12

/**
 * Does [work] for Dart. An exception goes on as a [FlutterError] with its type and the place it
 * comes from. Its words stay here, since they may hold an address or a header, and so does its
 * cause.
 */
internal inline fun <T> withoutWords(work: () -> T): T = try {
    work()
} catch (ours: FlutterError) {
    throw ours
} catch (e: Throwable) {
    throw withoutWords(e)
}

internal fun withoutWords(e: Throwable) =
    FlutterError("engine-fault", e.javaClass.name, e.stackTrace.take(FRAMES).joinToString("\n"))
