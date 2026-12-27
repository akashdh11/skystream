package dev.akash.skyplayer.buffer

import androidx.media3.common.C
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.exoplayer.upstream.DefaultAllocator

/**
 * Media3's `DefaultLoadControl` under a cap that holds whatever the times say, and that may shrink
 * while a film plays ([MemoryWatch.capBytes]).
 *
 * Every player that is built gets a new one. Media3's refuses a second playback thread, and what a
 * player that was given up still holds must not count against the next.
 */
internal class SkyLoadControl(
    private val budget: ByteBudget,
    private val memory: MemoryWatch,
    private val stalls: Stalls = Stalls(budget),
    /** Whether the server gives what it is asked for. */
    private val isCalm: () -> Boolean = { true },
) : LoadControl {
    /** Of our own, so that anybody can ask at any time how much it holds. */
    val allocator = DefaultAllocator(/* trimOnReset= */ true, C.DEFAULT_BUFFER_SEGMENT_SIZE)
    private val media3 = DefaultLoadControl.Builder()
        .setAllocator(allocator)
        .setTargetBufferBytes(budget.capBytes)
        .setPrioritizeTimeOverSizeThresholds(false)
        .setBufferDurationsMs(
            budget.resumeBelowMs,
            budget.maxBufferMs,
            budget.startBufferMs,
            budget.afterRebufferMs,
        )
        // What doesn't begin at a keyframe is of no use to a seek.
        .setBackBuffer(budget.keptBehindMs, /* retainBackBufferFromKeyframe= */ budget.keptBehindMs > 0)
        .build()

    /** How much a segment of the picture has: the largest of late. */
    private var piece = 0L

    /** What [mustGoOn] knows of the last questions since there was room. */
    private var runsDry = false
    private var standsAtUs = C.TIME_UNSET
    private var timesThere = 0
    private var lastAheadUs = 0L

    /** What it let in beside a full buffer since then, with next to nothing ahead, and with enough. */
    private var more = 0
    private var moreAhead = 0

    /** Where the film stood when [moreAhead] began to count, and where the last jump has put it. */
    private var stoodAtUs = C.TIME_UNSET
    private var jumpedToUs = C.TIME_UNSET

    /** Where other tracks were chosen last. The film stands there until these have come, however fast that is. */
    private var chosenAtUs = C.TIME_UNSET

    private val period = Timeline.Period()
    private val window = Timeline.Window()

    /** Whether the player stands because a call or an assistant has the sound. Media3 still says that it plays. */
    @Volatile
    var isHeld = false

    /** Whether nothing more may load for now: a film beside this one needs the link. */
    @Volatile
    var rests = false

    /**
     * Whether something is to load at once, whatever the times say: a MiB of a file, or a segment. The server is asked
     * then while the loaded film plays, and not only when that runs short. It is off again as soon as something may
     * load.
     */
    @Volatile
    var asksNow = false

    /** Whether there is as much as may be, as Media3 heard it last. */
    @Volatile
    var hasEnough = false
        private set

    /** How often nothing more was let in. */
    @Volatile
    var refusals = 0
        private set

    /**
     * How much of what was played is still held in a way that a seek can use. [C.TIME_UNSET]: nobody knows.
     * [BackBufferSource] tells it on the playback thread, for the period that plays.
     */
    @Volatile
    var keptBehindUs = C.TIME_UNSET

    private val backBufferMs = budget.backBufferMs.toLong()

    /**
     * The same for any thread, and never more than the app has asked for: what is kept beyond that is for the moment
     * that a jump back takes to arrive ([ByteBudget.keptBehindMs]).
     */
    val keptBehindMs: Long?
        get() = keptBehindUs.takeIf { it != C.TIME_UNSET }?.let { (it / 1_000).coerceAtMost(backBufferMs) }

    /** The bytes that are held now, for any thread. */
    val bufferedBytes: Long get() = allocator.totalBytesAllocated.toLong()

    /** The most that may be held now, for any thread. */
    val capBytes: Int get() = memory.capBytes

    /**
     * How much may be held when a load begins. A file stops after each MiB, but a segment of HLS or
     * DASH is loaded to its end, and may be larger than what the buffer may go over its budget by.
     * The rest of it must be free before. Half of the cap is left in any case, or it would run dry.
     */
    private val room: Int
        get() {
            val cap = memory.capBytes
            return (cap - (piece - OVER).coerceAtLeast(0)).toInt().coerceAtLeast(cap / 2)
        }

    /**
     * Media3 has this rule, too, but it counts for each player from zero after every stop, and what
     * comes back late makes that too little. It also knows only the cap of the beginning.
     */
    private val isFull: Boolean get() = bufferedBytes >= room

    /** The most that may lie behind the playing position now. For the playback thread. */
    val shareBehind: Int get() = shareBehind(room)

    /**
     * A segment of the picture has come in whole. Only its loader knows how large it was: while it came, the
     * sound asked again and again. A smaller one doesn't make it forget the large ones, but several do.
     */
    fun segmentLoaded(bytes: Long) {
        piece = maxOf(piece * 3 / 4, bytes)
    }

    /** A segment of the picture begins. After one that was let in although enough lies ahead there is no other. */
    fun segmentBegins() {
        if (moreAhead > 0) moreAhead = A_SOUND
    }

    /**
     * A jump has put the film there. How much is held tells nothing yet: Media3 lets go of what lies before that place
     * only after this.
     */
    fun jumpedTo(positionUs: Long) {
        jumpedToUs = positionUs
    }

    override fun shouldContinueLoading(parameters: LoadControl.Parameters): Boolean =
        mayLoad(parameters).also { if (!it) refusals++ }

    private fun mayLoad(parameters: LoadControl.Parameters): Boolean {
        if (rests) return false
        // The allocator keeps what comes back, for later. Over the cap it must go to the system.
        allocator.setTargetBufferSize(memory.capBytes)
        // Media3's is asked in any case: it remembers whether it rests.
        val hasRoom = (media3.shouldContinueLoading(parameters) || asksNow) && !isFull
        if (hasRoom) {
            asksNow = false
            runsDry = false
            more = 0
            moreAhead = 0
        }
        val loads = hasRoom || mustGoOn(parameters)
        if (loads) memory.somethingLoads() else allocator.trim()
        hasEnough = !loads
        return loads
    }

    /**
     * Whether something loads although there is enough: there is little to play, and what is held won't
     * change that. In HLS and DASH the picture may fill the buffer before the sound has any, since its
     * playlist comes later or its segments are shorter. Then one would wait for the other for ever. Media3
     * loads the one that is behind.
     *
     * How much lies ahead is what the playlist says. A segment may have less, so a player that wants to play
     * and stays where it is has nothing either, whatever it says. When something comes, it gets time to begin with
     * that: until it plays, a fast link would fill all that the budget may be exceeded by.
     *
     * The first answer is no all the same. Upon that Media3 may throw away what lies behind, and it asks
     * again. And only so much may come this way, or a file whose sound never comes would fill the memory.
     *
     * Where enough is said to lie ahead, most often no segment helps: the key is wrong, or the decoder gives
     * nothing. A device with a small heap has no room for four large ones then. So one of the picture's is all that
     * may come beyond half of the heap, at each place where the film stands. Where next to nothing lies ahead there
     * is no such limit: a yes for the sound is one for the picture, too, if both have a segment that begins there
     * (`CompositeSequenceableLoader`), and the sound would be out.
     */
    private fun mustGoOn(asked: LoadControl.Parameters): Boolean {
        val stands = asked.playWhenReady && !isHeld && asked.playbackPositionUs == standsAtUs
        timesThere = if (stands && asked.bufferedDurationUs <= lastAheadUs) timesThere + 1 else 0
        standsAtUs = asked.playbackPositionUs
        lastAheadUs = asked.bufferedDurationUs
        val before = runsDry
        runsDry = isFull && (asked.bufferedDurationUs < LITTLE_US || timesThere > A_SECOND)
        // Full by time alone. What a channel goes on without counts there as loaded (`LoadRules`, and `EXT-X-GAP`).
        if (!isFull) return timesThere > A_SECOND
        if (!runsDry || !before) return false
        val most = memory.capBytes + OVER
        // A picture that is on its way can't be stopped. Beside it the sound gets a key, an index and a
        // segment, whatever is held by then.
        if (asked.bufferedDurationUs < LITTLE_US) return bufferedBytes < most || more++ < A_SOUND
        // It went on since. Sound that ends well before its segment does may need the same at the end of each one.
        // But where a jump has put it, it hasn't gone on by itself: with a film that never plays, a viewer who looks
        // for a place where it does would fill the memory.
        val jumped = asked.playbackPositionUs == jumpedToUs
        if (asked.playbackPositionUs != stoodAtUs && (!jumped || bufferedBytes < most)) {
            moreAhead = 0
            stoodAtUs = asked.playbackPositionUs
        }
        return bufferedBytes < minOf(most, budget.heapBytes / 2) - piece || moreAhead++ < A_SOUND
    }

    /**
     * A full buffer starts, however long it is: waiting doesn't make it longer.
     *
     * But where the picture has filled it and the sound has next to nothing, the sound is loaded all the same
     * ([mustGoOn]). A player that began then would stop at once, and begin again, for as long as a server is busy. When
     * nothing loads any more, Media3 starts without a question.
     *
     * After a stall it takes more than Media3's rule each time ([Stalls]).
     */
    override fun shouldStartPlayback(parameters: LoadControl.Parameters): Boolean {
        val isLong = isLongEnough(parameters)
        if (isFull && parameters.bufferedDurationUs < LITTLE_US) return isLong
        return isFull || media3.shouldStartPlayback(parameters) && (isLong || !parameters.rebuffering)
    }

    /** Media3's own rule without the one for the bytes, and with ours for a stall. */
    private fun isLongEnough(asked: LoadControl.Parameters): Boolean {
        val aheadUs = (asked.bufferedDurationUs / asked.playbackSpeed).toLong()
        val leastUs = if (asked.rebuffering) leastAfterStallUs(asked, aheadUs) else budget.startBufferMs * 1_000L
        val isLive = asked.targetLiveOffsetUs != C.TIME_UNSET
        return aheadUs >= if (isLive) minOf(asked.targetLiveOffsetUs / 2, leastUs) else leastUs
    }

    /**
     * A decoder that is late stands with enough ahead, and a viewer who has changed the sound waits for that. While the
     * server gives nothing it takes no more than the first time: there may never be more, and that much can be seen.
     */
    private fun leastAfterStallUs(asked: LoadControl.Parameters, aheadUs: Long): Long {
        val isByChoice = chosenAtUs != C.TIME_UNSET && asked.playbackPositionUs - chosenAtUs in 0..A_MOMENT_US
        val firstUs = budget.afterRebufferMs * 1_000L
        val leastUs = stalls.leastMs(asked.lastRebufferRealtimeMs, isForWant = aheadUs < firstUs && !isByChoice) * 1_000L
        return if (isCalm()) minOf(leastUs, maxOf(firstUs, mostAheadUs(asked) / 2)) else firstUs
    }

    /**
     * How much can lie ahead before more of it is made. A channel comes at the speed of the clock at its edge, and most of
     * them don't say what time it is there. What has no length may be one, too.
     */
    private fun mostAheadUs(asked: LoadControl.Parameters): Long {
        if (asked.timeline.isEmpty) return Long.MAX_VALUE
        asked.timeline.getPeriodByUid(asked.mediaPeriodId.periodUid, period)
        asked.timeline.getWindow(period.windowIndex, window)
        return when {
            window.durationUs == C.TIME_UNSET -> 0
            window.isLive -> window.durationUs - period.positionInWindowUs - asked.playbackPositionUs
            else -> Long.MAX_VALUE
        }
    }

    // The rest is Media3's. A delegate would leave out all of it: these are default methods.

    override fun getAllocator(playerId: PlayerId): Allocator = media3.getAllocator(playerId)

    override fun onPrepared(playerId: PlayerId) = media3.onPrepared(playerId)

    override fun onTracksSelected(
        parameters: LoadControl.Parameters,
        trackGroups: TrackGroupArray,
        trackSelections: Array<out ExoTrackSelection?>,
    ) {
        chosenAtUs = parameters.playbackPositionUs
        media3.onTracksSelected(parameters, trackGroups, trackSelections)
    }

    override fun onStopped(playerId: PlayerId) = media3.onStopped(playerId)

    override fun onReleased(playerId: PlayerId) = media3.onReleased(playerId)

    override fun getBackBufferDurationUs(playerId: PlayerId): Long =
        media3.getBackBufferDurationUs(playerId)

    override fun retainBackBufferFromKeyframe(playerId: PlayerId): Boolean =
        media3.retainBackBufferFromKeyframe(playerId)

    override fun shouldContinuePreloading(
        playerId: PlayerId,
        timeline: Timeline,
        mediaPeriodId: MediaSource.MediaPeriodId,
        bufferedDurationUs: Long,
    ): Boolean =
        media3.shouldContinuePreloading(playerId, timeline, mediaPeriodId, bufferedDurationUs)

    private companion object {
        /** By how much the buffer may go over its budget (A12). */
        const val OVER = 16L shl 20

        /** So many loads bring a key, an index and a segment, and one more. */
        const val A_SOUND = 4

        /** Less than this ahead may be gone before a slow server has sent the next segment of the sound. */
        const val LITTLE_US = 3_000_000L

        /** The sound that is with the device already plays on for so long at the most. */
        const val A_MOMENT_US = 1_000_000L

        /** Media3 asks that often in a second while it waits (`ExoPlayerImplInternal`, every 10 ms). */
        const val A_SECOND = 100
    }
}
