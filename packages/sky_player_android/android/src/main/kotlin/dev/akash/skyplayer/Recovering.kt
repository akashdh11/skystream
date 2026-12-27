package dev.akash.skyplayer

import android.content.Context
import android.os.Handler
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.analytics.AnalyticsListener.EventTime
import androidx.media3.exoplayer.hls.HlsManifest
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import dev.akash.skyplayer.cs3.LiveManager
import dev.akash.skyplayer.decode.PictureLook
import dev.akash.skyplayer.decode.WatchedPicture
import dev.akash.skyplayer.decode.undecoded
import dev.akash.skyplayer.errors.Connectivity
import dev.akash.skyplayer.errors.End
import dev.akash.skyplayer.errors.Failure
import dev.akash.skyplayer.errors.KnownOfOpen
import dev.akash.skyplayer.errors.Once
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.errors.OutageTimer
import dev.akash.skyplayer.errors.OutageTimes
import dev.akash.skyplayer.errors.Patience
import dev.akash.skyplayer.errors.Recovery
import dev.akash.skyplayer.errors.areThrough
import dev.akash.skyplayer.errors.canLeaveOut
import dev.akash.skyplayer.errors.endOf
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.errors.hasPictureToDecode
import dev.akash.skyplayer.errors.isPictureDue
import dev.akash.skyplayer.errors.isPictureMissing
import dev.akash.skyplayer.errors.isPictureThrough
import dev.akash.skyplayer.errors.isSoundDue
import dev.akash.skyplayer.errors.recoveryAtEnd
import dev.akash.skyplayer.errors.recoveryFrom
import dev.akash.skyplayer.extract.FirstPicture
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.brokenConnection
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.io.EOFException

/** What Dart hears of a failure. Where it [isRecoverable], the engine goes on by itself. */
internal fun Failure.toEvent(openId: Long, isRecoverable: Boolean) = EventMessage(
    openId = openId,
    kind = EventKindMessage.FAILED,
    failureKind = kind,
    httpStatus = httpStatus?.toLong(),
    message = message,
    recoverable = isRecoverable,
)

/**
 * What one open does about errors, and about the end of its data. It watches each ExoPlayer that the open
 * builds, one after the other. The decisions are made in `errors/`, and carried out here: Media3's loads ask
 * the [outage] themselves, and what stops the player comes to [after]. What is about decoding never gets that
 * far: [Decoding] takes it before.
 *
 * It lets go of nothing itself, and builds nothing: that is [Playback]'s, by [rebuild]. An ExoPlayer that is
 * only prepared again stays the same.
 *
 * **One thing at a time.** At most one [step] waits to be taken, for the ExoPlayer that is there. Whatever
 * else happens first takes its place: another ExoPlayer, a seek, the end of the open. It is always taken in a
 * turn of the main thread of its own, when everybody has heard of the error.
 *
 * All of it is for the main thread.
 */
internal class Recovering(
    private val openId: Long,
    private val isTorrent: Boolean,
    private val isLocal: Boolean,
    private val times: OutageTimes,
    private val wishes: Wishes,
    private val reports: Reports,
    /** The picture has had nothing to show for another second. */
    private val pictureIsDue: (hasMore: Boolean) -> Unit,
    /** Where the picture is after another second. */
    private val pictureIsAt: (PictureLook) -> Unit,
    /** There is no more of the picture, while the film may go on. Comes once a second from then on. */
    private val pictureIsThrough: () -> Unit,
    /** The sound hasn't been ready for another second, though there is some. */
    private val soundIsDue: () -> Unit,
    /** Whether the buffer has as much as it may, so that nothing more comes as long as the film stands. */
    private val isFull: () -> Boolean,
    /** Has the server asked at once, though enough may lie ahead. */
    private val askNow: () -> Unit,
    private val rebuild: () -> Unit,
    private val onFailed: (Failure) -> Unit,
) : Player.Listener {
    private val time = LooperClock()
    val outage = Outage(isTorrent, time::nowMs, times)
    private val timer = OutageTimer(outage, time, ::aheadMs, ::tellsOf, ::giveUp)
    private val patience = Patience(if (isTorrent) times.torrentPatienceMs else times.patienceMs, time::nowMs)
    private val tooLate = Runnable {
        giveUp(Failure(FailureKindMessage.UNKNOWN, "It takes too long to get ready for this source"))
    }

    /** Null until the way to the source is ready. */
    private var sources: SourceFactory? = null
    private var connectivity: Connectivity? = null

    /** Told on a thread of Android's. */
    @Volatile
    private var isOnline = true

    /** Null while there is no ExoPlayer. */
    private var exo: ExoPlayer? = null
    private var live: LiveManager? = null
    private var watch: Watch? = null
    private val done = mutableSetOf<Once>()

    /** Whether the open has shown a picture. */
    private var hasShownPicture = false

    /** When the sound went on without the picture, since the last jump. */
    private var leftOutAtMs: Long? = null

    /** What is to be done next. */
    private var step: Step? = null
    private val go = Runnable(::take)

    /** To prepare it again. [aim] takes it to another place first; without one it goes on where it stands. */
    private class Step(val aim: ((ExoPlayer) -> Unit)?)

    /**
     * Whether it plays for somebody: it is on the screen, or plays on behind it because the viewer wants that.
     * While it doesn't, it asks for hardly anything, and nothing that breaks is a failure.
     */
    var isSeen = true
        set(value) {
            if (value && !field) {
                // Also where it stays paused: its picture has to come, perhaps from another ExoPlayer.
                isBack()
                forget()
            }
            field = value
            tellWanted()
            waitForReady()
        }

    /** Whether somebody waits for the stream. */
    private var isWanted = true

    /**
     * Since when nobody has waited for it, or since the connections were given up after that. Null while somebody does.
     */
    private var quietSinceMs: Long? = null

    /** Whether the way to the source is being got ready. */
    private var isGettingReady = false

    /** How much of the film is loaded ahead, here or in its store. */
    private fun aheadMs(): Long? = exo?.let { it.totalBufferedDuration + (sources?.film?.aheadMs ?: 0) }

    /** The way to the source is being got ready. If that takes too long while somebody waits, it is a failure. */
    fun begin() {
        tellWanted()
        isGettingReady = true
        waitForReady()
    }

    private fun waitForReady() {
        time.cancel(tooLate)
        if (isGettingReady && isSeen) time.later(READY_MS, tooLate)
    }

    /** Somebody is back. What broke while nobody was there, or before, is tried as if it were the first time. */
    private fun forget() {
        outage.forget()
        patience.begin()
        done.clear()
    }

    /** The way to the source is ready. */
    fun connected(context: Context, sources: SourceFactory) {
        isGettingReady = false
        time.cancel(tooLate)
        this.sources = sources
        if (isLocal) return
        connectivity = Connectivity(context, onOther = { startAfresh(sources, isOtherNetwork = true) }) {
            isOnline = it
            outage.network(it)
        }
    }

    /** From now on this looks after [exo]. */
    fun follow(exo: ExoPlayer) {
        this.exo = exo
        live = LiveManager(exo)
        watch = Watch(exo).also(Watch::begin)
        exo.addListener(this)
        exo.addAnalyticsListener(arrivals)
        tellWanted()
    }

    private val arrivals = object : AnalyticsListener {
        override fun onLoadCompleted(eventTime: EventTime, loadEventInfo: LoadEventInfo, mediaLoadData: MediaLoadData) {
            // One that was left out (`LoadRules`) is through as well, and nothing has come.
            val hasCome = mediaLoadData.dataType == C.DATA_TYPE_MEDIA && loadEventInfo.bytesLoaded > 0
            if (hasCome) outage.arrived(mediaLoadData.trackType)
        }
    }

    /** The ExoPlayer goes, and with it what was still to be done about it. */
    fun leave() {
        val old = exo ?: return
        exo = null
        old.removeListener(this)
        old.removeAnalyticsListener(arrivals)
        live = null
        watch?.end()
        watch = null
        step = null
        time.cancel(go)
        pictures(false)
    }

    fun end() {
        leave()
        isGettingReady = false
        time.cancel(tooLate)
        timer.end()
        // Whoever waits for the server on a loading thread wakes up.
        outage.close()
        connectivity?.close()
        connectivity = null
    }

    /** Somebody may wait for the stream now who didn't, or no longer: after each change of the wish to play. */
    fun tellWanted() {
        val suppression = exo?.playbackSuppressionReason ?: Player.PLAYBACK_SUPPRESSION_REASON_NONE
        // An outage that is still on when the film is over must not end what has ended.
        val isWanted = isSeen && !isPaused(wishes.plays, suppression) && !reports.hasEnded
        if (isWanted == this.isWanted) return
        this.isWanted = isWanted
        // Before the outage wakes whoever waits for the server.
        if (isWanted) isBack()
        quietSinceMs = if (isWanted) null else time.nowMs
        outage.wanted(isWanted)
        patience.begin()
        if (!isWanted) time.cancel(go) else if (step != null) time.later(0, go)
    }

    /**
     * The viewer has sought, and Media3 knows. That is where it goes on, and not where an error has led. An
     * ExoPlayer that an error or an early end has stopped doesn't go anywhere by itself.
     */
    fun sought() {
        tellWanted()
        if (!isWanted) isBack()
        // From another place on, a picture may come late once more, or stop.
        done -= Once.AWAITED
        leftOutAtMs = null
        val isStopped = exo?.playbackState == Player.STATE_IDLE
        if (step == null && !isStopped) return
        val isDue = step == null || !isWanted
        step = Step(aim = null)
        // Somebody who seeks while it is paused wants to see the picture there, so this is tried once.
        if (isDue) take()
    }

    /**
     * Somebody wants something of it again. Many servers have hung up by then, and a router between may have forgotten
     * the connection, which nobody would notice before 15 s of silence. But one over which something has come until now
     * lives. That a load is on its way says nothing: a phone that sleeps stops its loads too, and the clock that ends
     * them.
     */
    private fun isBack() {
        val sinceMs = quietSinceMs ?: return
        val sources = sources ?: return
        if (time.nowMs - sinceMs < LONG_MS) return
        // With a store it is that which asks the server. Media3 has long had enough of it.
        val isLoading = sources.film?.store?.let { !it.rests } ?: (exo?.isLoading == true)
        if (isLoading && (sources.network.line?.bytesPerSecond ?: 0) > 0) return
        quietSinceMs = time.nowMs
        startAfresh(sources, isOtherNetwork = false)
    }

    /** Has what comes next asked for over new connections, at once, while the loaded film plays. On any thread. */
    private fun startAfresh(sources: SourceFactory, isOtherNetwork: Boolean) {
        // Its server is on this device.
        if (isTorrent || !sources.mayHangUp(isOtherNetwork)) return
        Log.i(TAG, "Open $openId: new connections, ${if (isOtherNetwork) "for another network" else "after a while"}")
        sources.network.startAfresh(isOtherNetwork)
        time.later(0, askNow)
        // That is asked in Media3's place, and rests with a connection of its own.
        sources.film?.askAnew()
    }

    override fun onPlaybackStateChanged(playbackState: Int) {
        val exo = exo ?: return
        pictures(playbackState == Player.STATE_READY)
        if (playbackState == Player.STATE_READY) isReady(hasPicture = exo.currentTracks.containsType(C.TRACK_TYPE_VIDEO))
        if (playbackState == Player.STATE_ENDED) isThrough(exo)
    }

    private fun isReady(hasPicture: Boolean) {
        if (hasPicture) {
            // Sound alone doesn't count: one that is waited for in vain would be waited for again and again.
            done -= Once.AWAITED
            hasShownPicture = true
            sources?.firstPicture = FirstPicture.AS_IT_COMES
        } else if (sources?.firstPicture == FirstPicture.LEFT_OUT) {
            // Whatever is prepared from here on may find it back.
            sources?.firstPicture = FirstPicture.AWAITED
        }
    }

    private fun pictures(areThere: Boolean) {
        outage.pictures(areThere)
        patience.pictures(areThere)
    }

    override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = tellWanted()

    override fun onPlaybackSuppressionReasonChanged(playbackSuppressionReason: Int) = tellWanted()

    /** Not its rule for a seek: a viewer who goes nearer to the live point than CloudStream likes gets there. */
    override fun onTimelineChanged(timeline: Timeline, reason: Int) {
        live?.onTimelineChanged(timeline, reason)
    }

    /** Does what there is to do about an [error] that has stopped the player. */
    fun after(error: PlaybackException) {
        val exo = exo ?: return
        undecoded(error)?.let { return giveUp(it) }
        val failure = failureOf(error)
        carryOut(recoveryFrom(error, known(exo, failure)), failure, isOurDoing = error.has<HungUp>())
    }

    /** Nothing more comes, and picture and sound are through, or Media3 says so. */
    private fun isThrough(exo: ExoPlayer) {
        val end = endOf(exo)
        if (end == End.END) {
            // Where Media3 says so itself, it stands at the end already.
            if (exo.playbackState != Player.STATE_ENDED) ends() else tellWanted()
            return
        }
        // Before anybody hears that it has ended: the app would start the next episode.
        reports.isEnd = false
        val failure = failureOf(if (end == End.BROKEN) brokenConnection() else EOFException())
        carryOut(recoveryAtEnd(failure, known(exo, failure)), failure)
    }

    /** What it means that there is no more data (the plan's decision 13). */
    private fun endOf(exo: ExoPlayer): End {
        // Nothing was shown. Media3 only gets here with a length when the open was to begin behind it.
        if (!outage.wasReady) return if ((exo.lengthMs ?: 0) > 0) End.END else End.CUT_OFF
        val file = sources?.takeIf { it.kind == StreamKind.FILE && it.end.facts.hasTracks }?.end
        return file?.ofData(hasShown = true) ?: endOf(exo.lengthMs, exo.currentPosition)
    }

    /** How it stands at a [failure]. To be asked once for each: some of it counts. */
    private fun known(exo: ExoPlayer, failure: Failure): KnownOfOpen {
        if (!isWanted || !isOnline) patience.begin()
        patience.error()
        if (patience.errors == 1) done -= Once.FRESH_PLAYLIST
        val sources = checkNotNull(sources) { "There is an ExoPlayer without a source" }
        val placeMs = exo.currentPosition
        // Of anything but a file, and of a file before it is read, these say nothing.
        val facts = sources.end.facts.takeIf { sources.kind == StreamKind.FILE && it.hasTracks }
        val startsAnew = facts?.startsAnew ?: false
        // Nobody wants to see a film from its start again: another mirror goes on there.
        val canGoOn = !patience.isOver && !(startsAnew && sources.end.isFilm)
        return KnownOfOpen(
            kind = sources.kind,
            firstBytes = sources.firstBytes,
            isLive = exo.isCurrentMediaItemLive,
            isSurelyLive = reports.clock.isLive,
            wasReady = outage.wasReady,
            noPictureMs = patience.lastsMs,
            positionMs = placeMs,
            lengthMs = exo.lengthMs ?: reports.clock.lengthMs,
            aheadOfLiveMs = live?.getTimeAheadOfLive(placeMs) ?: 0,
            end = endOf(exo),
            startsAnew = startsAnew,
            restartAfterMs = outage.restartAfterMs(failure.isRefusal)?.takeIf { canGoOn },
            isWanted = isWanted,
            firstFailure = sources.rules?.firstFailure,
            done = done.toSet(),
        )
    }

    /** The plan's seven answers to a [failure]. */
    private fun carryOut(what: Recovery, failure: Failure, isOurDoing: Boolean = false) {
        Log.i(TAG, "Open $openId: $what")
        when (what) {
            is Recovery.ToLive -> prepareAnew { exo ->
                if (what.positionMs == null) exo.seekToDefaultPosition() else exo.seekTo(what.positionMs)
            }
            is Recovery.ReadAs -> {
                done += Once.READ_AS
                sources?.readAs(what.kind)
                rebuild()
            }
            Recovery.FreshPlaylist -> {
                done += Once.FRESH_PLAYLIST
                // What may be a film goes on where it was.
                prepareAnew(aim = if (reports.clock.isLive) ExoPlayer::seekToDefaultPosition else null)
            }
            Recovery.BuildAgain -> {
                done += Once.BUILT_AGAIN
                rebuild()
            }
            Recovery.AwaitPicture -> {
                done += Once.AWAITED
                sources?.firstPicture = FirstPicture.AWAITED
                rebuild()
            }
            Recovery.Ended -> ends()
            is Recovery.PrepareAnew -> {
                // The loads tell the outage of their errors themselves, and this may be none of theirs. Without
                // one the minute doesn't run, and this would go on for ever.
                val isOfNetwork = failure.kind == FailureKindMessage.NETWORK
                val isNoted = if (isOfNetwork || failure.isRefusal) failure else failureOf(brokenConnection())
                if (!isOurDoing) outage.noted(isNoted)
                prepareAnew(what.afterMs ?: 0, if (what.fromStart) ExoPlayer::seekToDefaultPosition else null)
            }
            is Recovery.GiveUp -> giveUp(what.failure)
        }
    }

    /** Has the same ExoPlayer prepared again: in [afterMs], or later where this comes again and again. */
    private fun prepareAnew(afterMs: Long = 0, aim: ((ExoPlayer) -> Unit)?) {
        step = Step(aim)
        time.cancel(go)
        val inARowMs = times.againMs.let { it[(patience.errors - 1).coerceIn(it.indices)] }
        // Otherwise it is only noted, and done when somebody waits for the stream again.
        if (isWanted) time.later(maxOf(afterMs, inARowMs), go)
    }

    /**
     * Has what has just been found read anew, from where it starts by itself. A seek wouldn't do: before Media3 knows the
     * tracks of a playlist it loads what lies where it was asked to begin, and takes no other place. A channel may never
     * have anything there (`HlsSampleStreamWrapper.continuePreparing`).
     */
    fun beginsAtEdge() {
        step = Step(ExoPlayer::seekToDefaultPosition)
        take()
    }

    /** Takes the [step] that waits. */
    private fun take() {
        time.cancel(go)
        val aim = (step ?: return).aim
        step = null
        val exo = exo ?: return
        // After an end Media3 takes no `prepare`.
        if (exo.playbackState != Player.STATE_IDLE) exo.stop()
        reports.isEnd = null
        aim?.invoke(exo)
        exo.prepare()
        // Nobody knows its new place until it is there. Until then Dart shows the last one.
        if (aim != null) reports.goingLive()
    }

    /** It is over, though Media3 doesn't say so. Its clock would run on in silence. */
    private fun ends() {
        reports.isEnd = true
        reports.tell()
        exo?.stop()
        tellWanted()
    }

    /** The picture has stopped for an outage, or the server refuses. The app may look for another link meanwhile. */
    private fun tellsOf(failure: Failure) = reports.event(failure.toEvent(openId, isRecoverable = true))

    private fun giveUp(failure: Failure) {
        Log.w(TAG, "Open $openId failed: $failure")
        onFailed(failure)
    }

    /**
     * Looks once a second, on the playback thread, whether picture and sound of [exo] are through. Media3 only
     * says so when the clock has come to the length that the file promises. And it never says for how long the
     * picture has been waited for.
     */
    private inner class Watch(private val exo: ExoPlayer) : Runnable {
        private val playback = Handler(exo.playbackLooper)
        private val renderers = List(exo.rendererCount, exo::getRenderer)
        private val sources = this@Recovering.sources

        @Volatile
        private var isOver = false

        /** How many looks in a row have found no picture. */
        private var looksInVain = 0

        fun begin() {
            playback.postDelayed(this, LOOK_MS)
        }

        fun end() {
            isOver = true
            playback.removeCallbacks(this)
        }

        override fun run() {
            if (isOver) return
            // First of all: where that means another ExoPlayer, this one's end is none.
            if (isPictureThrough(renderers)) time.later(0) { if (!isOver) pictureIsThrough() }
            if (areThrough(renderers)) time.later(0, ::tell)
            if (isPictureDue(renderers)) {
                val hasMore = hasPictureToDecode(renderers)
                time.later(0) { if (!isOver) pictureIsDue(hasMore) }
            }
            renderers.firstNotNullOfOrNull { (it as? WatchedPicture)?.look() }?.let { look ->
                time.later(0) { if (!isOver) pictureIsAt(look) }
            }
            if (isSoundDue(renderers)) time.later(0) { if (!isOver) soundIsDue() }
            // Until something of it has come in a channel's segments Media3 doesn't say either that there is sound.
            val isAway = isPictureDue(renderers) && sources?.lacksPicture == true
            looksInVain = if (isAway || isPictureMissing(renderers)) looksInVain + 1 else 0
            if (looksInVain * LOOK_MS >= MISSING_MS) time.later(0, ::goOnWithoutPicture)
            playback.postDelayed(this, LOOK_MS)
        }

        /**
         * A channel's picture may stop while its sound goes on, as when its camera has failed. Media3 waits for the next
         * one until its buffer is full, and then for good. Nobody knows that of a file: there Media3 counts as loaded
         * only what both have. It may also be away as somebody opens the channel ([SourceFactory.lacksPicture]).
         *
         * Another player each time that it comes and goes is too much where that is often.
         */
        private fun goOnWithoutPicture() {
            if (isOver || !isWanted || exo.playbackState != Player.STATE_BUFFERING) return
            if (!hasShownPicture && sources?.lacksPicture != true) return
            val all = (exo.currentManifest as? HlsManifest)?.multivariantPlaylist ?: return
            val hasEnough = exo.totalBufferedDuration >= ENOUGH_MS || isFull()
            if (!hasEnough || !canLeaveOut(exo.videoFormat, all)) return
            val nowMs = time.nowMs
            if (leftOutAtMs?.let { nowMs - it < OFTEN_MS } == true) return
            Log.i(TAG, "Open $openId: the picture is away, and the sound goes on")
            leftOutAtMs = nowMs
            // The next one is another one that comes late.
            done -= Once.AWAITED
            sources?.firstPicture = FirstPicture.LEFT_OUT
            rebuild()
        }

        private fun tell() {
            // Since a seek it isn't ready. And what is left of less than a second Media3 plays by itself.
            val isPlaying = !isOver && exo.isPlaying
            val restMs = exo.lengthMs?.let { it - exo.currentPosition }
            if (isPlaying && (restMs == null || restMs > LOOK_MS)) isThrough(exo)
        }
    }

    private companion object {
        const val TAG = "SkyPlayer"

        /** The app's own patience with an open ends after 25 s. */
        const val READY_MS = 30_000L
        const val LOOK_MS = 1_000L

        /** After a pause or an absence of so long no connection is trusted. The same on every system (B18). */
        const val LONG_MS = 60_000L

        /**
         * So long the film stands before it goes on without its picture. So much of its sound has to be there, or as much as the
         * buffer may have.
         */
        const val MISSING_MS = 5_000L
        const val ENOUGH_MS = 10_000L
        const val OFTEN_MS = 20_000L
    }
}
