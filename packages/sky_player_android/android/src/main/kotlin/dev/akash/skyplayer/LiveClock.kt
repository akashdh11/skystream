package dev.akash.skyplayer

import androidx.media3.common.C
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.dash.manifest.DashManifest
import androidx.media3.exoplayer.hls.HlsManifest
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import kotlin.math.abs

/**
 * The port's positions for Media3's, and back, for one open.
 *
 * Media3 counts from where the window starts now, and a live window moves on. The port counts from where the
 * first one started. So each time a window comes, this finds out how far it has moved:
 *
 * - While a source stays prepared, by a period that both windows have.
 * - When it was prepared again, Media3 starts to count anew, and calls other periods by the same names. Then
 *   by the times that the windows say they started at.
 * - Where a playlist still begins with the same segment it hasn't moved.
 * - Where neither says it, or can't be right, by the time that has passed: that is how far the end of a live
 *   window moves, until it is over.
 *
 * A stream without a window begins at zero whenever it is prepared, and goes on here where it was.
 *
 * Whatever isn't live counts as in Media3.
 *
 * **What is live.** Media3 plays all as a channel that doesn't say where it ends ([playsAsLive]). Positions go by that.
 * But Dart hears that it [isLive] only when that is sure, by a [LiveProof], and until then nothing of a length either.
 * It is told what there is by now, as a film in the making has such a stretch as well.
 */
internal class LiveClock(private val isLiveHint: Boolean?, isKnownFilm: Boolean = false) {
    /** The last timeline that told of the source, its window, and when it came. */
    private var timeline = Timeline.EMPTY
    private var window = Timeline.Window().apply { durationUs = C.TIME_UNSET }
    private var cameAtMs = 0L
    private var isPreparedAnew = false

    private var nextWindow = Timeline.Window()
    private val period = Timeline.Period()

    /** Whether Media3 has said so. It stays: a channel that is over still counts as it did. */
    private var wasLive = false
    private val proof = LiveProof(isKnownFilm)

    /** Whether it is a film for sure, whatever Media3 says. */
    private var isFilm = false

    /** Whether the place where its data ends may not be its end. */
    private var isEndUnsure = false

    /** Whether its window has ever been one that changes. Some DASH channels never have such a one. */
    private var wasDynamic = false

    /** From Media3's window to the port. */
    private var offsetMs = 0L

    /** How far Media3 has moved the window away from what plays, because it believes false times. */
    private var jumpMs = 0L

    /** When and where it last began to play. */
    private var isToStart = true
    private var startedAtMs: Long? = null
    private var startedFromMs = 0L

    /** Who opens a source may know better than Media3, and so may its server. What is proven stays. */
    private val said: Boolean? get() = isLiveHint ?: if (isFilm && !proof.isLive) false else null

    /** Whether Media3 plays it as a channel. That may be a film, too. */
    val playsAsLive: Boolean get() = said ?: (wasLive && !isRecording)

    /** Whether it has no end, and that is sure. */
    val isLive: Boolean get() = said ?: (playsAsLive && proof.isLive)

    /** Whether only its pace has shown that. Then all of it may still be there. */
    val isLiveByPace: Boolean get() = proof.isByPace

    /** Whether nobody knows yet if it has an end. Then only what there is by now can be sought in. */
    val isInDoubt: Boolean get() = playsAsLive && !isLive && lengthMs == null

    /** Whether only the time tells what it is, and no change of which anybody hears. */
    val isToWatch: Boolean get() = window.isDynamic && !isLive && !proof.isLive && lengthMs == null

    /**
     * An event that is over, all of which is still there. That is a film, with a length and a place to go on
     * from, and its bar stays as it is. Where the beginning is gone it stays live, or the bar would jump. A file without
     * a size that has come to its end is one too, unless it is known to be a channel's.
     */
    private val isRecording
        get() = !window.isDynamic && isBounded(window) && offsetMs == 0L && (wasDynamic || !proof.isLive)

    val isSeekable: Boolean get() = window.isSeekable && (!isInDoubt || isBounded(window))

    /** Null where there is none, or none yet. */
    val lengthMs: Long?
        get() = when {
            isLive -> null
            // A playlist without its last line.
            window.isDynamic -> proof.lengthMs
            // Media3 takes the end of the data for that of the film.
            isBounded(window) && !isEndUnsure -> offsetMs + window.durationMs
            else -> null
        }

    /**
     * The part that can be sought in of a live stream, or of what is in doubt. Null where there is none. The one in doubt
     * ends where its last segment begins: at its very end there would be nothing to play.
     */
    val seekableStartMs: Long? get() = if (hasLiveWindow || hasStretch) offsetMs.coerceAtLeast(0) else null
    val seekableEndMs: Long?
        get() = when {
            hasLiveWindow -> offsetMs + window.durationMs
            hasStretch -> (offsetMs + window.durationMs - lastSegmentMs).coerceAtLeast(offsetMs.coerceAtLeast(0))
            else -> null
        }

    private val hasLiveWindow get() = isLive && window.isSeekable && isBounded(window)
    private val hasStretch get() = isInDoubt && isSeekable
    private val lastSegmentMs get() = (window.playlist?.segments?.lastOrNull()?.durationUs ?: 0) / 1_000

    private fun isBounded(window: Timeline.Window) = window.durationUs != C.TIME_UNSET

    private val Timeline.Window.playlist: HlsMediaPlaylist? get() = (manifest as? HlsManifest)?.mediaPlaylist

    /** Whether it says by itself that it is a channel's. A manifest has a word for that, and a playlist hasn't. */
    private val Timeline.Window.isChannel: Boolean get() = (manifest as? DashManifest)?.dynamic == true

    /** Media3 has [next] now, and plays its period number [playing]. */
    fun timeline(next: Timeline, playing: Int, nowMs: Long) {
        // What only holds the place says nothing: before a source is read, and when it was stopped.
        if (next.isEmpty || next.getPeriod(0, period).isPlaceholder) return
        next.getWindow(0, nextWindow)
        if (isPreparedAnew) jumpMs = 0
        if (wasLive && isBounded(window) && isBounded(nextWindow)) follow(next, playing, nowMs)

        timeline = next
        window = nextWindow.also { nextWindow = window }
        cameAtMs = nowMs
        isPreparedAnew = false
        wasLive = wasLive || window.isLive || window.isDynamic
        wasDynamic = wasDynamic || window.isDynamic
        if (window.isChannel) proof.isCertain()
    }

    /**
     * To be asked at each look, for as long as it is in doubt what the stream is. All that there is of it has been loaded
     * up to [loadedMs], as Media3 counts.
     */
    fun look(signs: LiveSigns, loadedMs: Long, nowMs: Long) {
        // It is about the time since it was asked last.
        val hasRested = signs.hasRested()
        // While it is read anew its server has said nothing yet.
        isFilm = signs.isFilm || isFilm && signs.isFile
        isEndUnsure = signs.isEndUnsure
        when {
            isLive || !playsAsLive && !window.isDynamic -> Unit
            signs.isChannel -> proof.isCertain()
            // Of what is prepared again nothing has come yet.
            isPreparedAnew -> Unit
            isBounded(window) -> {
                val segmentMs = window.playlist?.run { targetDurationUs / 1_000 }
                proof.look(offsetMs + window.durationMs, segmentMs, nowMs, signs.listReadAtMs ?: nowMs)
            }
            hasRested || isToStart -> proof.look(null, segmentMs = null, nowMs)
            else -> proof.look(toPort(loadedMs) - signs.jumpedMs(loadedMs), segmentMs = null, nowMs)
        }
    }

    /** What is open is prepared again, or by another ExoPlayer. */
    fun preparedAnew() {
        isPreparedAnew = true
        isToStart = true
        proof.loadBegan()
    }

    /** It is sought to the live edge. A stream without a window is asked for anew there. */
    fun goesLive() {
        if (!isBounded(window)) preparedAnew()
    }

    private fun follow(next: Timeline, playing: Int, nowMs: Long) {
        // The end of what is over stands.
        val passedMs = if (window.isDynamic) nowMs - cameAtMs else 0L
        val byTime = window.durationMs + passedMs - nextWindow.durationMs
        val byPeriod = if (isPreparedAnew) null else movedByPeriod(next, playing)
        val said = byPeriod ?: movedByStartTime()
        // A channel that had nothing to send for a while has moved by less than the time.
        val hasStalled = byPeriod != null && byPeriod in 0..byTime
        val begins = nextWindow.playlist?.mediaSequence
        val movedMs = when {
            begins != null && begins == window.playlist?.mediaSequence -> 0L
            said != null && (hasStalled || abs(said - byTime) <= BELIEVED_MS) -> said
            else -> byTime
        }
        offsetMs += movedMs
        // In HLS Media3 takes even the period's place from the times. What plays stays where it is.
        if (byPeriod != null) jumpMs += byPeriod - movedMs
    }

    private fun movedByPeriod(next: Timeline, playing: Int): Long? {
        val count = next.periodCount
        for (i in 0 until count) {
            // First the one that plays: its position may not jump, whatever is said of others.
            val uid = next.getUidOfPeriod((playing + i) % count)
            if (timeline.getIndexOfPeriod(uid) == C.INDEX_UNSET) continue
            val before = timeline.getPeriodByUid(uid, period).positionInWindowMs
            return before - next.getPeriodByUid(uid, period).positionInWindowMs
        }
        return null
    }

    private fun movedByStartTime(): Long? {
        val from = window.windowStartTimeMs
        val to = nextWindow.windowStartTimeMs
        return if (from == C.TIME_UNSET || to == C.TIME_UNSET) null else to - from
    }

    /**
     * Media3 is ready, at [media3Ms], and Dart takes it to be at [portMs]. Only the first time counts after
     * something was prepared.
     */
    fun started(portMs: Long, media3Ms: Long, nowMs: Long) {
        if (!isToStart) return
        isToStart = false
        if (wasLive && !isBounded(window) && startedAtMs != null) offsetMs = portMs - media3Ms
        startedAtMs = nowMs
        startedFromMs = toPort(media3Ms)
    }

    fun toPort(media3Ms: Long): Long {
        val isAway = jumpMs != 0L && media3Ms !in 0..window.durationMs
        return media3Ms + offsetMs + if (isAway) jumpMs else 0L
    }

    /**
     * Where Media3 has to go for [portMs]. A place outside of a live window is its nearest end. Without a
     * window there is only the beginning: from anywhere else Media3 asks the server twice.
     *
     * [nowMs] is for a window that hasn't been heard of for a while: it has moved on by about that time.
     */
    fun toMedia3(portMs: Long, nowMs: Long? = null): Long = when {
        !wasLive -> portMs
        isBounded(window) -> (portMs - startMs(nowMs)).coerceIn(0, window.durationMs)
        else -> 0
    }

    /** The nearest to [portMs] that there is by now of what is in doubt. For all behind that Media3 would wait. */
    fun nearest(portMs: Long): Long = if (hasStretch) minOf(portMs, seekableEndMs ?: portMs) else portMs

    /** Whether the live window has moved on behind [portMs] by now. */
    fun hasLeft(portMs: Long, nowMs: Long?): Boolean = wasLive && isBounded(window) && portMs < startMs(nowMs)

    /** Whether [portMs] lies behind all that there is of a stream so far. Its beginning never does. */
    fun hasYetToCome(portMs: Long): Boolean =
        wasLive && isBounded(window) && portMs > offsetMs && portMs >= offsetMs + window.durationMs

    /** Where the window begins. One that has never moved, as that of an event, is taken to stay. */
    private fun startMs(nowMs: Long?): Long {
        val hasMovedMs = if (nowMs == null || !window.isDynamic || offsetMs == 0L) 0 else nowMs - cameAtMs
        return offsetMs + hasMovedMs
    }

    /**
     * How far the place [portMs] is behind the one that going live leads to, or null while nobody knows. That
     * one moves on with the time, also until the next window comes. Without a window it is where the stream
     * would be if it had played ever since it began.
     */
    fun behindMs(portMs: Long, nowMs: Long): Long? {
        val startedAtMs = startedAtMs
        val edgeMs = when {
            hasLiveWindow -> {
                val movedMs = if (window.isDynamic) nowMs - cameAtMs else 0L
                offsetMs + (window.defaultPositionMs + movedMs).coerceAtMost(window.durationMs)
            }
            isLive && startedAtMs != null -> startedFromMs + nowMs - startedAtMs
            else -> return null
        }
        return (edgeMs - portMs).coerceAtLeast(0)
    }

    private companion object {
        /** Farther than this from what the time says, a window's own word isn't believed. */
        const val BELIEVED_MS = 60_000L
    }
}
