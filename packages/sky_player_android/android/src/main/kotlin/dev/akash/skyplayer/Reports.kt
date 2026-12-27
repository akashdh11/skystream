package dev.akash.skyplayer

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.screen.pictureSize
import dev.akash.skyplayer.screen.pixelRatio
import kotlin.math.abs

/** The time, and what the main thread is to do later. */
internal interface MainClock : Alarms {
    /** Goes on while the device sleeps, as `SystemClock.elapsedRealtime` does. */
    val nowMs: Long
}

internal class LooperClock : MainClock {
    private val main = Handler(Looper.getMainLooper())

    override val nowMs: Long get() = SystemClock.elapsedRealtime()

    override fun later(delayMs: Long, what: Runnable) {
        main.postDelayed(what, delayMs)
    }

    override fun cancel(what: Runnable) = main.removeCallbacks(what)
}

/** What the player knows and its ExoPlayer doesn't. After a change that no ExoPlayer hears of, [Reports.tell]. */
internal interface Around {
    /** What the viewer wants, for as long as there is no ExoPlayer to ask. */
    val plays: Boolean

    /** As they are heard, which may be less than what was asked for. */
    val rate: Double
    val volume: Double

    /** Whether there is a view for the picture, also before it has something to draw on. */
    val hasView: Boolean
    val isInBackground: Boolean

    /** Whether it plays for nobody ([Wishes.isHeld]). */
    val isHeld: Boolean
}

/** What is known of a source before anything of it is read. */
internal class Opened(val isLocal: Boolean, val isLiveHint: Boolean?, val isKnownFilm: Boolean = false)

/**
 * Tells Dart how one open stands: what is new, and nothing twice.
 *
 * Each open has one of its own, which [end] silences for good. So nothing of an old open can come behind a
 * new one. Its ExoPlayer may go and another take its place: [leave], [follow].
 *
 * **When.** State, pause, playing, speed, volume, the answer to a seek, and that it is put down or taken up again
 * at once, everything else at most four times a second. Where nothing changes nothing is told, and nobody looks.
 *
 * **Positions.** Between two snapshots Dart runs its clock on. So while it plays, a snapshot comes with each
 * new second of the film, for those who keep the place, and earlier only when Dart's clock is wrong. After
 * an open, a seek or a new `prepare()` the position is the target until the picture is there.
 *
 * **The picture.** Media3 draws one after each start in another place, tells of it, and is ready only then.
 * It is ready without one when the seek led to where it stood already, which counts as drawn here, and in
 * tunnel mode, where the news comes later. Whatever else keeps the news away: [waitsForPicture] has a limit.
 */
internal class Reports(
    val openId: Long,
    /** Null: nothing is open. Then there is only the volume and the speed to tell. */
    private val opened: Opened?,
    startMs: Long?,
    seekId: Long,
    private val sink: SkyPlayerSink,
    private val around: Around,
    private val time: MainClock,
) {
    val clock = LiveClock(opened?.isLiveHint, opened?.isKnownFilm == true)
    private val length = Length(isOnline = opened?.isLocal == false)

    /** When [nextLook] is due. */
    private var dueAtMs = NEVER

    /** Whether [nextLook] lies behind all messages that were there when it was put off. It isn't put off again. */
    private var isPutOff = false

    /**
     * A look that comes late, since the main thread was busy, first lets the messages behind it have their turn. Where
     * Media3 has something new to say it is among them, and until it is heard the place is as old as that.
     */
    private val nextLook = object : Runnable {
        override fun run() = if (isPutOff || time.nowMs - dueAtMs <= LATE_MS) look(isLast = false) else putOff()
    }

    private fun putOff() {
        if (isPutOff) return
        time.cancel(nextLook)
        isPutOff = true
        time.later(0, nextLook)
    }

    private fun cancelLook() {
        time.cancel(nextLook)
        isPutOff = false
    }

    /** The last seek that Dart has made, whatever was open then. */
    var seekId = seekId
        private set

    /** The last snapshot. */
    var told: SnapshotMessage? = null
        private set
    private var toldAtMs = 0L

    /**
     * Whether this is the end, by who knows better than Media3: false for a connection that broke off, true
     * for an end that came as an error. Null: Media3 is right. A seek sets it back to that.
     */
    var isEnd: Boolean? = null

    private var exo: ExoPlayer? = null

    /** How much [exo] still holds of what it has played. Null: nobody knows. */
    private var keptBehindMs: () -> Long? = { null }

    /** What tells a channel from a film. Null: nobody knows more than Media3. */
    private var signs: LiveSigns? = null
    private var timeline: Timeline = Timeline.EMPTY
    private var isOver = false

    /** Whether this open has been given up. */
    var hasFailed = false
        private set
    private var hasBeenReady = false

    // How it stands now.
    private var state = PlaybackStateMessage.IDLE
    private var paused = false
    private var playing = false
    private var rate = 1.0
    private var positionMs: Long = startMs ?: 0
    private var bufferedMs = 0L

    /** Where that begins which is still held. Null: nobody knows. */
    private var heldFromMs: Long? = null
    private var durationMs = 0L
    private var liveOffsetMs: Long? = null
    private var width: Long? = null
    private var height: Long? = null

    // On its way: it opens, was sought, or is prepared again. Until it is there the position is the target.
    private var isOnItsWay = true
    private var leftAtMs = time.nowMs
    private var isDrawn = false
    private var drawnAtMs = 0L

    /** The place whose picture that was. */
    private var drawnMs = 0L

    /** Since when Media3 is ready, and only the picture is missing. */
    private var readyAtMs: Long? = null

    /** The place whose picture is on the screen. */
    private var pictureMs: Long? = null

    /** From then on Media3 has told of all that it has loaded. */
    private var allToldAtMs = 0L

    /** Whether Media3's clock moves. Where it was when that was seen last, and when: null while it isn't to. */
    private var hasMoved = false
    private var movedToMs = 0L
    private var movedAtMs: Long? = null

    /** Until then Dart's clock is looked after: something about it has just changed. */
    private var settlesAtMs = 0L

    /** From now on this tells how [exo] stands. [keptBehindMs] knows how much it still holds of what it has played. */
    fun follow(exo: ExoPlayer, signs: LiveSigns? = null, keptBehindMs: () -> Long? = { null }) {
        if (isOver) return
        this.exo = exo
        this.signs = signs
        this.keptBehindMs = keptBehindMs
        exo.addListener(news)
        exo.addAnalyticsListener(news)
    }

    /** The ExoPlayer goes. Its place stays, for the one that comes next. */
    fun leave() {
        val old = exo ?: return
        lose(old)
        // First of all: taking a listener off may call it once more.
        exo = null
        old.removeListener(news)
        old.removeAnalyticsListener(news)
        cancelLook()
        timeline = Timeline.EMPTY
    }

    /**
     * Answers the seek [seekId], which goes to [targetMs], or nowhere when there is nothing to seek in. To be
     * called after `ExoPlayer.seekTo`, or it would answer with the state from before.
     */
    fun seeking(seekId: Long, targetMs: Long?) {
        this.seekId = seekId
        if (targetMs != null && opened != null && !hasFailed) {
            depart()
            isEnd = null
            // Behind a target that isn't held nothing is held either. Dart takes it to be so, too. Behind one further on
            // no more is held than Media3 keeps behind any place: it throws the rest away at once.
            heldFromMs = heldFromMs?.let {
                when {
                    targetMs !in it..bufferedMs -> targetMs
                    targetMs <= positionMs -> it
                    else -> maxOf(it, targetMs - (keptBehindMs() ?: 0))
                }
            }
            positionMs = targetMs
        }
        tell()
    }

    /**
     * It goes to the live edge: a seek whose target nobody knows until it is there. To be called after
     * `ExoPlayer.seekToDefaultPosition`.
     */
    fun goingLive() {
        clock.goesLive()
        depart()
        isEnd = null
        heldFromMs = null
        tell()
    }

    /** Whether this is the end, as it stands this moment. */
    val hasEnded: Boolean get() = isEnd ?: (exo?.playbackState == Player.STATE_ENDED)

    /** Where it is this moment, or is on its way to. Null while Media3 has read nothing. */
    val placeMs: Long?
        get() {
            val exo = exo?.takeIf { it.knowsSource } ?: return null
            seeTimeline(exo, time.nowMs)
            return clock.toPort(exo.currentPosition)
        }

    /**
     * Whether another ExoPlayer would go on where this one is, and at once. One that [lacksIndex] might be read through
     * once more to where it was.
     */
    val canGoOnAnew: Boolean get() = !isWellBegun || !wouldBeginAgain && !lacksIndex()

    /**
     * Whether another ExoPlayer would begin the film at its start, far from where it is. Some only ever do: those in
     * which nothing can be sought, and those of which only the part is known that has come.
     */
    val wouldBeginAgain: Boolean
        get() = isWellBegun && (exo?.isCurrentMediaItemSeekable == false || length.grows)

    /** One that has hardly begun may as well begin again, and a channel goes on at its edge. */
    private val isWellBegun: Boolean
        get() = exo?.let { it.knowsSource && !clock.playsAsLive && it.currentPosition >= HARDLY_BEGUN_MS } ?: false

    /** Whether nobody knows where in the film something is but by what has been read of it. */
    var lacksIndex: () -> Boolean = { false }

    /**
     * The length that this ExoPlayer isn't told, since its place lies behind that. What it finds out by itself, once all
     * is loaded, counts for nothing then: it isn't a length that grows.
     */
    var hiddenLengthMs: Long? = null

    /** The [clock], once it knows what Media3 knows this moment. */
    val clockByNow: LiveClock
        get() {
            exo?.takeIf { it.knowsSource }?.let { seeTimeline(it, time.nowMs) }
            return clock
        }

    /** Tells what is new. */
    fun tell() = look(isLast = false)

    /** Sends [message], behind a snapshot with all that is new. */
    fun event(message: EventMessage) {
        if (isOver) return
        look(isLast = true)
        sink.event(message)
    }

    /** Gives this open up. [message] says why. */
    fun failed(message: EventMessage) {
        leave()
        hasFailed = true
        event(message)
    }

    /** Falls silent for good. */
    fun end() {
        leave()
        isOver = true
        cancelLook()
    }

    /** What Media3 calls. Everything that changed in one turn of the main thread ends in one [onEvents]. */
    private val news = object : Player.Listener, AnalyticsListener {
        override fun onEvents(player: Player, events: Player.Events) {
            if (player === exo) look(isLast = false, isNews = true)
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_IDLE) exo?.let(::lose)
        }

        override fun onPositionDiscontinuity(old: Player.PositionInfo, new: Player.PositionInfo, reason: Int) {
            if (exo == null || reason != Player.DISCONTINUITY_REASON_SEEK) return
            if (!isOnItsWay) positionMs = clock.toPort(old.positionMs)
            depart()
            isEnd = null
        }

        /** While it is paused Media3 looks once a second how much has come, so also after the last of it. */
        override fun onIsLoadingChanged(isLoading: Boolean) {
            allToldAtMs = time.nowMs + TELLS_MS
        }

        /** Comes right before the other one, and alone when the picture went to a view that is gone. */
        override fun onRenderedFirstFrame(eventTime: AnalyticsListener.EventTime, output: Any, renderTimeMs: Long) {
            drawnAtMs = renderTimeMs
        }

        override fun onRenderedFirstFrame() {
            if (drawnAtMs < leftAtMs) return
            isDrawn = true
            exo?.let { drawnMs = clock.toPort(it.currentPosition) }
        }
    }

    /** What was prepared in [old] is gone. It has to be prepared again, and to draw again. */
    private fun lose(old: ExoPlayer) {
        if (!isOnItsWay) positionMs = clock.toPort(old.currentPosition)
        heldFromMs = heldFromMs?.let { positionMs }
        // An end stays one, or the app would hear of a second.
        if (state == PlaybackStateMessage.ENDED) isEnd = true
        depart()
        pictureMs = null
        clock.preparedAnew()
    }

    private fun depart() {
        if (!isOnItsWay) {
            pictureMs = positionMs
        } else if (isDrawn) {
            // A seek to the same keyframe finds this one there, and brings no other.
            pictureMs = drawnMs
        }
        isOnItsWay = true
        leftAtMs = time.nowMs
        isDrawn = false
        readyAtMs = null
    }

    /**
     * Sees how it stands, says what is new, and finds out when to look again. Where [isNews] has the film behind Dart's
     * clock, Media3 may have changed more than this while the main thread was busy. What it says of this change is as old
     * as the next one then, whose message lies further on. So that has its turn first.
     */
    private fun look(isLast: Boolean, isNews: Boolean = false) {
        if (isOver) return
        val nowMs = time.nowMs
        see(nowMs)
        if (isNews && isBehind(nowMs)) return putOff()
        cancelLook()
        var untilMs = tellableInMs(nowMs)
        if (untilMs == 0L || isLast && untilMs != NEVER) {
            say(nowMs)
            untilMs = NEVER
        }
        untilMs = minOf(untilMs, worthALookInMs(nowMs))
        if (untilMs == NEVER) return
        dueAtMs = nowMs + untilMs
        time.later(untilMs, nextLook)
    }

    private fun see(nowMs: Long) {
        rate = around.rate
        val exo = exo
        if (exo == null) {
            paused = opened != null && !around.plays
            playing = false
            bufferedMs = positionMs
            state = if (opened == null) PlaybackStateMessage.IDLE else stateNow(media3 = null, waits = false)
            return
        }

        seeTimeline(exo, nowMs)
        signs?.let {
            clock.look(it, exo.bufferedPosition, nowMs)
            if (clock.isLive) it.isLive()
        }
        val media3 = exo.playbackState
        val placeMs = exo.currentPosition
        if (media3 == Player.STATE_READY || media3 == Player.STATE_ENDED) clock.started(positionMs, placeMs, nowMs)

        if (media3 != Player.STATE_READY) readyAtMs = null
        state = stateNow(media3, isOnItsWay && media3 == Player.STATE_READY && waits(exo, clock.toPort(placeMs), nowMs))
        val isThere = isOnItsWay && (state == PlaybackStateMessage.READY || state == PlaybackStateMessage.ENDED)
        if (isThere) {
            hasBeenReady = true
            isOnItsWay = false
        }
        if (!isOnItsWay) {
            positionMs = clock.toPort(placeMs)
            // Media3 may have looked a moment ago. Then this is a little late, and never too early.
            heldFromMs = keptBehindMs()?.let { positionMs - it }
        }

        val media3Plays = exo.isPlaying
        val hasPicture = hasPictureTrack(exo)
        followClock(isToMove = state == PlaybackStateMessage.READY && media3Plays, hasPicture, nowMs)
        playing = isPlaying(state, media3Plays, hasMoved)
        if (state == PlaybackStateMessage.READY && !hasPicture) trustDart(nowMs)
        paused = isPaused(exo.playWhenReady, exo.playbackSuppressionReason)
        if (paused) holdStill()
        // Sound that isn't decoded can't be sped up. Media3 keeps to its speed then.
        val speed = exo.playbackParameters.speed
        if (speed != rate.toFloat()) rate = speed.toDouble()

        // On the way to another place the store may still be at the last one.
        val storedMs = if (isOnItsWay) 0 else signs?.storedMs ?: 0
        bufferedMs = clock.toPort(exo.bufferedPosition + storedMs).coerceAtLeast(positionMs)
        clock.lengthMs?.let { bufferedMs = bufferedMs.coerceAtMost(maxOf(it, positionMs)) }
        // A target says nothing about the length: it may lie beyond it.
        durationMs = length.of(hiddenLengthMs ?: clock.lengthMs, if (isOnItsWay) 0 else positionMs)
        // While it opens nobody knows where it will stand.
        liveOffsetMs = if (hasBeenReady) clock.behindMs(positionMs, nowMs) else null
        val size = exo.videoSize
        pictureSize(size.width, size.height, exo.pixelRatio(size))?.let {
            width = it.width
            height = it.height
        }
    }

    private fun seeTimeline(exo: ExoPlayer, nowMs: Long) {
        if (exo.currentTimeline === timeline) return
        timeline = exo.currentTimeline
        clock.timeline(timeline, exo.currentPeriodIndex, nowMs)
    }

    private fun stateNow(media3: Int?, waits: Boolean) = stateOf(hasFailed, isEnd, media3, waits, hasBeenReady)

    private fun hasPictureTrack(exo: ExoPlayer) = exo.currentTracks.isTypeSelected(C.TRACK_TYPE_VIDEO)

    /**
     * Finds out whether the clock moves. A small step is none: Media3 tells late where a pause caught it. A
     * jump back says nothing either, but from there it has to move on.
     */
    private fun followClock(isToMove: Boolean, hasPicture: Boolean, nowMs: Long) {
        val sinceMs = movedAtMs
        if (!isToMove) {
            hasMoved = false
            movedAtMs = null
        } else if (sinceMs == null || abs(positionMs - movedToMs) >= STEP_MS) {
            hasMoved = sinceMs != null && (hasMoved || positionMs > movedToMs)
            movedToMs = positionMs
            movedAtMs = nowMs
        } else if (nowMs - sinceMs >= if (hasPicture) STANDS_MS else SELDOM_MS) {
            hasMoved = false
        }
    }

    /**
     * Without a picture Media3 looks at its clock only when the sound needs more data, a few times a second,
     * or once where it plays slowly or there is no sound either (`MediaCodecAudioRenderer.
     * getDurationToProgressUs`, `ExoPlayerImplInternal.getDynamicSchedulingWakeUpIntervalMs`). What it says
     * until then is old, and Dart's clock is the better one.
     */
    private fun trustDart(nowMs: Long) {
        val told = told ?: return
        val oldMs = (SELDOM_MS * told.rate).toLong()
        if (told.playing && dartMs(told, nowMs) - positionMs in 0..oldMs) positionMs = dartMs(told, nowMs)
    }

    /**
     * A pause freezes Dart's clock where it was told of. Media3 answers a pause with the last place that it had
     * looked at, and a moment later, without a word, with the one where it stopped.
     */
    private fun holdStill() {
        val told = told ?: return
        val hasStood = told.paused && told.state == PlaybackStateMessage.READY && told.seekId == seekId
        if (hasStood && !isOnItsWay && abs(positionMs - told.positionMs) <= WRONG_MS) positionMs = told.positionMs
    }

    /** Where Dart takes it to be, by what it was [told] last. */
    private fun dartMs(told: SnapshotMessage, nowMs: Long) =
        if (told.playing) told.positionMs + ((nowMs - toldAtMs) * told.rate).toLong() else told.positionMs

    private fun isBehind(nowMs: Long): Boolean {
        val told = told?.takeIf { it.playing } ?: return false
        return state == PlaybackStateMessage.READY && exo?.isPlaying == true && dartMs(told, nowMs) - positionMs > WRONG_MS
    }

    /** Media3 is ready at [placeMs]. Whether the picture of that place is still missing. */
    private fun waits(exo: ExoPlayer, placeMs: Long, nowMs: Long): Boolean {
        val since = readyAtMs ?: nowMs.also { readyAtMs = it }
        val picture = pictureMs
        return waitsForPicture(
            isDrawn = isDrawn || picture != null && abs(placeMs - picture) <= SAME_PLACE_MS,
            hasPictureTrack = hasPictureTrack(exo),
            hasView = around.hasView,
            isInBackground = around.isInBackground,
            waitedMs = nowMs - since,
        )
    }

    /** In how long Dart may hear of what is new: 0 at once, [NEVER] when nothing is. */
    private fun tellableInMs(nowMs: Long): Long {
        val told = told ?: return 0
        if (told.state != state || told.paused != paused || told.playing != playing || told.rate != rate ||
            told.volume != around.volume || told.seekId != seekId || told.isDormant != isDormant
        ) {
            settlesAtMs = nowMs + SETTLES_MS
            return 0
        }
        val isWrong = abs(positionMs - dartMs(told, nowMs)) > if (playing) WRONG_MS else 0L
        if (isWrong) settlesAtMs = nowMs + SETTLES_MS
        val spaceMs = when {
            isWrong || isOtherwise(told) -> SPACE_MS
            playing -> if (positionMs / 1_000 != told.positionMs / 1_000) SPACE_MS else return NEVER
            told.bufferedMs != bufferedMs -> if (exo?.isLoading == true) loadingMs else SPACE_MS
            told.liveOffsetMs != liveOffsetMs -> behindMs
            else -> return NEVER
        }
        return (toldAtMs + spaceMs - nowMs).coerceAtLeast(0)
    }

    private fun isOtherwise(told: SnapshotMessage) = told.durationMs != durationMs ||
        told.isSeekable != isSeekable || told.isLive != clock.isLive || told.atLiveEdge != atLiveEdge ||
        told.seekableStartMs != clock.seekableStartMs || told.seekableEndMs != clock.seekableEndMs ||
        told.videoWidth != width || told.videoHeight != height

    private val loadingMs get() = if (paused) PAUSED_MS else WAITS_MS

    /** A channel that stands falls back second by second. That it has left the live edge is told soon. */
    private val behindMs get() = if (atLiveEdge) PAUSED_MS else BEHIND_MS

    private val isSeekable get() = clock.isSeekable && !hasFailed

    /** Whether what is open is put down until somebody is back: then an ExoPlayer comes for it. */
    private val isDormant get() = opened != null && !hasFailed && exo == null && around.isHeld

    private val atLiveEdge get() = liveOffsetMs.let { it != null && it <= EDGE_MS }

    /** When something may have changed of which Media3 doesn't tell. */
    private fun worthALookInMs(nowMs: Long): Long {
        val exo = exo ?: return NEVER
        val pictureInMs = readyAtMs?.takeIf { isOnItsWay }?.let { it + PICTURE_LIMIT_MS - nowMs } ?: NEVER
        val restInMs = when {
            playing && nowMs < settlesAtMs -> SPACE_MS
            // The next second of the film, and a little: Media3's position is a moment old.
            playing -> ((1_000 - positionMs % 1_000) / rate).toLong() + 20
            state == PlaybackStateMessage.READY && exo.isPlaying -> STARTS_MS
            exo.isLoading || nowMs < allToldAtMs -> loadingMs
            liveOffsetMs != null -> behindMs
            else -> NEVER
        }
        return minOf(pictureInMs, restInMs, if (clock.isToWatch) WATCHES_MS else NEVER)
    }

    private fun say(nowMs: Long) {
        val before = told
        val message = SnapshotMessage(
            openId = openId,
            seekId = seekId,
            state = state,
            paused = paused,
            positionMs = positionMs,
            playing = playing,
            rate = rate,
            durationMs = durationMs,
            bufferedMs = bufferedMs,
            isSeekable = isSeekable,
            isLive = clock.isLive,
            atLiveEdge = atLiveEdge,
            volume = around.volume,
            route = ENGINE_NAME,
            seekableStartMs = clock.seekableStartMs,
            seekableEndMs = clock.seekableEndMs,
            liveOffsetMs = liveOffsetMs,
            videoWidth = width,
            videoHeight = height,
            bufferedFromMs = heldFromMs?.coerceIn(0, positionMs),
            isDormant = isDormant,
        )
        told = message
        toldAtMs = nowMs
        sink.snapshot(message)
        if (width != null && (width != before?.videoWidth || height != before?.videoHeight)) {
            sink.event(
                EventMessage(openId, EventKindMessage.VIDEO_SIZE_CHANGED, width = width, height = height),
            )
        }
    }

    private companion object {
        const val NEVER = Long.MAX_VALUE

        /** How often it is looked whether a playlist grows. */
        const val WATCHES_MS = 1_000L

        /** Between two messages that could wait. */
        const val SPACE_MS = 250L

        /** Between two that only tell how much has come, or how far a channel has fallen behind. */
        const val WAITS_MS = 500L
        const val PAUSED_MS = 1_000L
        const val BEHIND_MS = 10_000L

        /** How often it is looked whether a clock moves that ought to, and by how much it has to. */
        const val STARTS_MS = 100L
        const val STEP_MS = 30L

        /** One that hasn't moved for so long stands. */
        const val STANDS_MS = 600L

        /** Without a picture Media3 may look only once a second (`READY_MAXIMUM_INTERVAL_MS`), and be late. */
        const val SELDOM_MS = 1_250L

        /** So long after the end of a load it may still tell how much has come: a look of its own, and twice as late. */
        const val TELLS_MS = 3_000L

        /** A look that comes so long after its time is late. */
        const val LATE_MS = 50L

        /** So far Dart's clock may be from Media3's. */
        const val WRONG_MS = 100L

        /** So long after a start or a new speed the sound may still play as before. */
        const val SETTLES_MS = 1_500L

        /** No farther from a picture than this, it is the picture of that place. */
        const val SAME_PLACE_MS = 300L

        const val EDGE_MS = 10_000L
        const val HARDLY_BEGUN_MS = 1_000L
    }
}
