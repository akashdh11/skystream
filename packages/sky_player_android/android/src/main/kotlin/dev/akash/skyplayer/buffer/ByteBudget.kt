package dev.akash.skyplayer.buffer

import android.content.Context
import android.os.Build
import dev.akash.skyplayer.pigeon.BudgetMessage

private const val MIB = 1 shl 20

/** Servers hang up on a connection that rests for about a minute, and links run out by then. */
private const val LONGEST_REST_MS = 20_000

private const val LATE_MS = 2_000

/** What holds of the app's buffer budget on this device. The bytes win over every time in it. */
internal data class ByteBudget(
    /** The most the buffer may hold, as long as the device doesn't run short of memory. */
    val capBytes: Int,
    /** With [maxBufferMs] ahead the loader rests, and with less than this it goes on. */
    val resumeBelowMs: Int,
    val maxBufferMs: Int,
    val startBufferMs: Int,
    val afterRebufferMs: Int,
    val backBufferMs: Int,
    /** All that the buffer shares with the rest of the app. */
    val heapBytes: Long = Long.MAX_VALUE,
) {
    /**
     * How much to keep behind the position: a little more than was asked for. A jump back by just that
     * much arrives a moment later, when the film has gone on, and then the sound of its target is gone.
     */
    val keptBehindMs: Int
        get() = if (backBufferMs > 0) backBufferMs.coerceAtMost(Int.MAX_VALUE - LATE_MS) + LATE_MS else 0
}

/**
 * Media3 keeps what it loads on the Java heap, and shares that with the rest of the app: a third of
 * [heapBytes] is what the buffer gets at the most. Cheap boxes come with the heap limits of larger
 * devices, so it's never more than an eighth of [deviceBytes] either, where that is known.
 *
 * Whatever the app asks for comes out in an order that Media3 accepts. The most that may lie ahead
 * wins over the least, as `BufferBudget` says, and over what the start waits for.
 */
internal fun byteBudgetOf(asked: BudgetMessage, heapBytes: Long, deviceBytes: Long): ByteBudget {
    val device = if (deviceBytes > 0) deviceBytes / 8 else Long.MAX_VALUE
    val most = minOf(heapBytes / 3, device, 1L shl 30)
    val maxBuffer = asked.maxBufferMs.milliseconds()
    val resumeBelow = asked.minBufferMs.milliseconds()
        .coerceIn((maxBuffer - LONGEST_REST_MS).coerceAtLeast(0), maxBuffer)
    return ByteBudget(
        // The loader asks after every MiB whether it may go on, so less can't be held to.
        capBytes = asked.maxBytes.coerceAtMost(most).coerceAtLeast(MIB.toLong()).toInt(),
        resumeBelowMs = resumeBelow,
        maxBufferMs = maxBuffer,
        startBufferMs = asked.startBufferMs.milliseconds().coerceAtMost(resumeBelow),
        afterRebufferMs = asked.afterRebufferMs.milliseconds().coerceAtMost(resumeBelow),
        backBufferMs = asked.backBufferMs.milliseconds(),
        heapBytes = heapBytes,
    )
}

/**
 * How much of a heap of [heapBytes] there is to share. Up to Android 7.1 a bitmap's pixels lie in it, too, and there
 * Flutter keeps two of the size of the screen as long as a film shows: the page, and what lies over the picture.
 */
internal fun heapToShare(heapBytes: Long, screenPixels: Long, level: Int = Build.VERSION.SDK_INT): Long =
    if (level < Build.VERSION_CODES.O) heapBytes - 2 * screenPixels * BYTES_PER_PIXEL else heapBytes

/** The same for the heap of this app. */
internal fun heapToShare(context: Context): Long {
    val screen = context.resources.displayMetrics
    return heapToShare(Runtime.getRuntime().maxMemory(), screen.widthPixels.toLong() * screen.heightPixels)
}

private const val BYTES_PER_PIXEL = 4

private fun Long.milliseconds() = coerceIn(0, Int.MAX_VALUE.toLong()).toInt()

/**
 * Whether one of Android's trim levels means that memory runs low: 10 and 15 while the app is in
 * use, 60 and 80 while it isn't. 20 comes with every trip to Home, and at 40 the player lets go of
 * everything. Android may put other levels between these.
 */
internal fun saysMemoryIsLow(trimLevel: Int): Boolean = trimLevel in 10..19 || trimLevel >= 60

/** What is left of a cap when the device runs short of memory. Below 16 MiB a film won't play. */
internal fun halved(capBytes: Int): Int = minOf(capBytes, maxOf(capBytes / 2, 16 * MIB))

/** How much of a cap may lie behind the playing position. */
internal fun shareBehind(capBytes: Int): Int = capBytes / 3
