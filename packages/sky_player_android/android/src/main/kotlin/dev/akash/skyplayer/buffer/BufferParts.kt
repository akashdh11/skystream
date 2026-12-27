package dev.akash.skyplayer.buffer

import android.content.Context
import androidx.media3.exoplayer.source.MediaSource

/**
 * The two parts of a player that keep it within its budget. They belong together and to one player:
 * whoever builds another, be it for the same film, makes them anew.
 */
internal class BufferParts(val loadControl: SkyLoadControl, private val backBufferUs: Long) {
    /** Goes around the whole source, whatever that is made of. */
    fun around(source: MediaSource): MediaSource =
        BackBufferSource(source, backBufferUs, loadControl)
}

/**
 * What one open buffers with: its budget, and the watch over the device's memory, which stays the same when
 * its player is built anew. It must be closed with the open.
 */
internal class OpenBuffers(
    context: Context,
    private val budget: ByteBudget,
    /** Whether the server gives what it is asked for. */
    private val isCalm: () -> Boolean = { true },
    giveBack: () -> Boolean = { false },
) : AutoCloseable {
    private val memory = MemoryWatch(context, budget, giveBack = giveBack)
    private val stalls = Stalls(budget)
    private var last: SkyLoadControl? = null

    /** The [SkyLoadControl.refusals] of [last] that were counted already. */
    private var refusals = 0

    /** For the next build. */
    fun next(): BufferParts = bufferParts(budget, memory, stalls, isCalm).also {
        last = it.loadControl
        refusals = 0
    }

    /** How much is still held of what was played. A step back by no more than that loads nothing. Null: nobody knows. */
    val keptBehindMs: Long? get() = last?.keptBehindMs

    /** What the buffer holds now, and the most that it may. */
    val bufferedBytes: Long get() = last?.bufferedBytes ?: 0
    val capBytes: Int get() = memory.capBytes

    /** Whether that is less than it was to be, for want of memory. */
    val hasShrunk: Boolean get() = capBytes < budget.capBytes

    /** Whether the player stands because a call or an assistant has the sound. */
    fun hold(isHeld: Boolean) {
        last?.isHeld = isHeld
    }

    /** Whether nothing more may load for now. */
    fun rest(rests: Boolean) {
        last?.rests = rests
    }

    /** Has the server asked at once, though enough lies ahead for a while. */
    fun askNow() {
        last?.asksNow = true
    }

    /** Whether there is as much as may be. */
    val isFull: Boolean get() = last?.hasEnough == true

    /** Whether nothing more may load now, or mightn't for a moment since this was asked last. */
    fun hasRested(): Boolean {
        val count = last?.refusals ?: return false
        return (count != refusals || isFull).also { refusals = count }
    }

    /** A player that hangs keeps what it holds. The next one gets half of that. */
    fun lost() = memory.runsLow()

    override fun close() = memory.close()
}

internal fun bufferParts(
    budget: ByteBudget,
    memory: MemoryWatch,
    stalls: Stalls = Stalls(budget),
    isCalm: () -> Boolean = { true },
): BufferParts = BufferParts(SkyLoadControl(budget, memory, stalls, isCalm), budget.keptBehindMs * 1000L)
