package dev.akash.skyplayer

import android.net.Uri
import dev.akash.skyplayer.buffer.saysMemoryIsLow
import dev.akash.skyplayer.decode.SoundOut
import dev.akash.skyplayer.errors.Failure
import dev.akash.skyplayer.net.DohServer
import dev.akash.skyplayer.pigeon.BudgetMessage
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.OptionsMessage
import dev.akash.skyplayer.pigeon.RemoteActionMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.StatsMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.SubtitleStyleMessage
import dev.akash.skyplayer.pigeon.TrackPreferencesMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage
import dev.akash.skyplayer.screen.Screen
import dev.akash.skyplayer.session.SkySession
import dev.akash.skyplayer.session.SystemCommands
import dev.akash.skyplayer.store.StoredFilm
import dev.akash.skyplayer.subtitles.SideInsets

/** Where a player says what Dart must hear. */
internal interface SkyPlayerSink {
    fun snapshot(message: SnapshotMessage)
    fun event(message: EventMessage)
}

/**
 * One native player. It keeps what the viewer wants and takes Dart's calls. What is open is a [Playback]
 * of its own, which the next open, a stop or the end throws away.
 *
 * Every call comes on the main thread, and all it says to [sink] is said there. None of them waits for a
 * decoder or for the network: Dart runs on that thread too.
 */
internal class SkyPlayer(
    private val tools: Tools,
    val sink: SkyPlayerSink,
    /** Whether the app is on the screen now. Later [setOnScreen] tells of it. */
    isOnScreen: Boolean = true,
) {
    private val isTv: Boolean = isTv(tools.context)

    /** Ends with what is open: no answer about it may come after it. */
    val answers = PendingAnswers()

    private val wishes = Wishes()
    private val thread: PlaybackThread =
        PlaybackThread(tools.threads, onFree = { playback?.build() }, onGivenUp = {
            screen.renew()
            playback?.lostBuffer()
        })

    /** Where the picture goes. A view may need it longer than there is this player. */
    val screen = Screen(thread)

    private val around = object : Around {
        override val plays get() = wishes.playsNow
        override val rate get() = playback?.rate ?: wishes.rate
        override val volume get() = playback?.volume ?: SoundOut.PLAIN.heard(wishes.volume)
        override val hasView get() = screen.hasView
        override val isInBackground get() = !presence.isOnScreen
        override val isHeld get() = wishes.isHeld
    }
    private val time = LooperClock()

    /** For whom it plays. */
    val presence: Presence = Presence(
        wishes,
        time,
        isOnScreen,
        onChange = ::audienceChanged,
        onRest = {
            playback?.rest()
            readyNext(null)
        },
    )

    private fun audienceChanged(before: Audience) {
        // Before the snapshot goes there: of two films that come back the session is for the one that plays.
        session.isOnScreen = presence.isOnScreen
        session.isOver = presence.isOver
        // Dart hears nothing of a player that it has asked for nothing yet.
        val playback = playback ?: return
        if (before == Audience.NOBODY && presence.isOnScreen) playback.awaitDisplay()
        playback.setAway(wishes.isHeld)
        playback.seenChanged()
        reports.tell()
    }

    /** What the system asks for: a headset, the lock screen, a remote. Dart hears of each. */
    private val system: SystemCommands = object : SystemCommands {
        // After a failure there is nothing here to play.
        override fun play() = if (reports.hasFailed) tell(RemoteActionMessage.PLAY, isDone = false)
        else done(RemoteActionMessage.PLAY) { pause(false) }

        override fun pause() = done(RemoteActionMessage.PAUSE) { pause(true) }

        override fun stop() = done(RemoteActionMessage.STOP) {
            pause(true)
            session.dismissed()
        }

        override fun seekTo(positionMs: Long) = done(RemoteActionMessage.SEEK_TO, positionMs) { goTo(positionMs) }

        override fun skipTo(positionMs: Long, isForward: Boolean) =
            done(if (isForward) RemoteActionMessage.SEEK_FORWARD else RemoteActionMessage.SEEK_BACKWARD) {
                goTo(positionMs)
            }

        // Only the app knows what comes next.
        override fun next() = tell(RemoteActionMessage.NEXT, isDone = false)

        override fun previous() = tell(RemoteActionMessage.PREVIOUS, isDone = false)

        /** As a seek of Dart's, but that Dart waits for no answer. */
        private fun goTo(positionMs: Long) = seekTo(reports.seekId, positionMs, keyframe = false)

        private inline fun done(action: RemoteActionMessage, positionMs: Long? = null, work: () -> Unit) {
            work()
            tell(action, isDone = true, positionMs)
        }

        private fun tell(action: RemoteActionMessage, isDone: Boolean, positionMs: Long? = null) = reports.event(
            EventMessage(
                reports.openId,
                EventKindMessage.REMOTE_COMMAND,
                remoteAction = action,
                remotePositionMs = positionMs,
                remoteHandled = isDone,
            ),
        )
    }

    /** What the system has of this player. */
    val session: SkySession = SkySession(tools.context, tools.sessions, system, time, presence::endsBehind)

    init {
        session.isOnScreen = presence.isOnScreen
        presence.tell { session.tell() }
    }

    /** The system hears of everything that Dart hears of, and after it. */
    private val ears: SkyPlayerSink = object : SkyPlayerSink {
        override fun snapshot(message: SnapshotMessage) {
            sink.snapshot(message)
            session.tell(message)
        }

        override fun event(message: EventMessage) = sink.event(message)
    }

    /** Those of what is open, or was last: also after a failure Dart hears what a call has changed. */
    private var reports = Reports(openId = 0, opened = null, startMs = null, seekId = 0, ears, around, time)

    /** What Dart has configured. What an ExoPlayer can't change counts from the next open. */
    private var options: OptionsMessage? = null

    /** What the viewer wants to hear and read, as the last open had it. */
    private var preferences: TrackPreferencesMessage? = null

    /** What is open. */
    var playback: Playback? = null
        private set

    /** What Dart will open next, as far as it is ready. */
    private var next: NextFilm? = null

    /** What is loaded of the film that was open last. The app may open it again for a moment, by the same link or another. */
    private var left: StoredFilm? = null
    private val forgetFilm = Runnable {
        left?.close()
        left = null
    }

    init {
        Media3Log.install()
    }

    fun capabilities() =
        capabilitiesOf(isTv, tools.gates, hasInterceptorHook = SkyPlayerAndroidHooks.clientFor != null)

    fun configure(options: OptionsMessage) {
        this.options = options
        val doh = DohServer.of(options.dohUrl, options.dohAddresses)
        // It would go on asking the one that the viewer has just left.
        if (doh != session.doh) readyNext(null)
        session.doh = doh
        playback?.configure(options)
    }

    fun open(request: OpenRequest) {
        letGo(keepsPicture = request.keepPicture, keepsFilm = true)
        time.cancel(forgetFilm)
        val kept = tools.kept.take(this)
        val last = left?.also { kept?.close() } ?: kept
        left = null
        wishes.plays = request.autoPlay
        presence.look()
        request.metadata?.let { session.metadata = it }
        // Not from what the source is made into: that may throw, and Dart has to hear of this open.
        val opened = request.source.run { Opened(isLocal = kind == SourceKindMessage.LOCAL, isLiveHint, isKnownFilm) }
        turnTo(request.openId, opened, request.startMs)
        val ready = next?.takeOver(Way(request.source, request.budget, options))
        next = null
        val opening = Playback(
            request, options, isTv, tools, wishes, thread, screen, reports, ready, last, tools.gates,
            isSeen = presence::isOnScreen, onWish = presence::look, onFailed = ::fail,
        )
        playback = opening
        preferences = request.preferences
        opening.begin()
    }

    /** See `PlayerEngine.goOnFrom`: false where nothing is open that could. */
    fun goOnFrom(source: SourceMessage, answer: (Boolean) -> Unit) = playback?.goOnFrom(source, answer) ?: answer(false)

    /** Gets a film ready beside the one that plays. A TV has neither the memory nor a disk cache to do so. */
    fun preload(source: SourceMessage, budget: BudgetMessage) {
        val preferences = preferences.takeIf { !isTv && canBeReadied(source, budget) }
        val host = Uri.parse(source.uri).authority
        readyNext(preferences?.let { NextFilm(source, budget, it, options, tools) { canSpare(host) } })
    }

    /** Whether the film that plays leaves the link to another one from [host], and that host is as patient. */
    private fun canSpare(host: String?) =
        !wishes.isHeld && playback?.run { canSpare && !isTurnedAwayBy(host) } == true

    private fun readyNext(film: NextFilm?) {
        next?.end()
        next = film
        film?.begin()
    }

    fun stop() {
        close()
        turnTo(reports.openId, opened = null, startMs = null)
    }

    /** From now on Dart hears of this, and nothing any more of what was before it. */
    private fun turnTo(openId: Long, opened: Opened?, startMs: Long?) {
        reports.end()
        reports = Reports(openId, opened, startMs, reports.seekId, ears, around, time)
        reports.tell()
    }

    fun play() = pause(false)

    fun pause() = pause(true)

    private fun pause(isPaused: Boolean) {
        wishes.plays = !isPaused
        presence.look()
        playback?.setPlays()
        reports.tell()
    }

    /** It is answered at once, also where there is nothing to seek in: until then Dart shows the target. */
    fun seekTo(seekId: Long, positionMs: Long, keyframe: Boolean) {
        reports.seeking(seekId, playback?.seekTo(positionMs, keyframe))
        takeRateFromTheEnd()
    }

    fun seekToLiveEdge() {
        if (playback?.seekToLiveEdge() == true) reports.goingLive()
        takeRateFromTheEnd()
    }

    /**
     * A speed for which another ExoPlayer has to be built waits at the end, until somebody leaves that. So does an
     * ExoPlayer that was let go of there. Not before the seek is told: a build tells how it stands, and would tell of
     * the end once more.
     */
    private fun takeRateFromTheEnd() {
        playback?.setRate()
        playback?.build()
    }

    fun setScrubbing(active: Boolean) {
        playback?.setScrubbing(active)
    }

    fun seekPreview(positionMs: Long, maxWidth: Long, answer: (Result<ByteArray?>) -> Unit) {
        val playback = playback ?: return answer(Result.success(null))
        val once = answers.once(null, answer)
        playback.seekPreview(positionMs, maxWidth.coerceIn(0, Int.MAX_VALUE.toLong()).toInt()) {
            once(Result.success(it))
        }
    }

    fun setRate(rate: Double) {
        wishes.rate = rate
        playback?.setRate()
        reports.tell()
    }

    fun setVolume(volume: Double) {
        wishes.volume = volume
        playback?.setVolume()
        reports.tell()
    }

    fun selectTrack(type: TrackTypeMessage, id: String) {
        playback?.selectTrack(type, id)
    }

    fun addSubtitle(subtitle: SubtitleMessage, answer: (Result<Boolean>) -> Unit) {
        val playback = playback ?: return answer(Result.success(false))
        playback.subtitles.add(subtitle) { answer(Result.success(it)) }
    }

    fun setSubtitleStyle(style: SubtitleStyleMessage) {
        screen.subtitles.style = style
    }

    fun setSubtitleInsets(bottomFraction: Double, sides: SideInsets) {
        screen.subtitles.bottomInset = bottomFraction
        screen.subtitles.sideInsets = sides
    }

    fun setSubtitleEncoding(charset: String?) {
        wishes.subtitleEncoding = charset
        playback?.subtitles?.setEncoding(charset)
    }

    fun setSubtitleDelay(delayMs: Long) {
        // No film is longer than a day, and a number that is too large would become its opposite.
        wishes.subtitleDelayMs = delayMs.coerceIn(-DAY_MS, DAY_MS)
        playback?.subtitles?.setDelay(wishes.subtitleDelayMs)
    }

    fun setVideoFit(fit: VideoFitMessage) {
        screen.framing = screen.framing.copy(fit = fit)
    }

    fun setVideoTransform(scale: Double, panX: Double, panY: Double) {
        screen.framing = screen.framing.copy(scale = scale, panX = panX, panY = panY)
    }

    fun setBackgroundPlayback(enabled: Boolean) {
        presence.playsBehind = enabled
        session.playsInBackground = enabled
        session.tell()
    }

    /**
     * Whether the app is on the screen. [hasOthersSound] tells whether another app is to be heard, or somebody is on
     * the phone. As long as there is an ExoPlayer it knows better: Android tells it when somebody takes the sound.
     * [isOff]: nobody wants to hear it either, see [Stage.isOff].
     */
    fun setOnScreen(isOnScreen: Boolean, hasOthersSound: Boolean = false, isOff: Boolean = false) {
        if (isOnScreen && hasOthersSound && playback?.isResting == true) wishes.plays = false
        presence.stands(isOnScreen, isOff)
        // A paused film plays for nobody before and after this, but its session has to go.
        session.isOver = presence.isOver
        session.tell()
    }

    /** Whether something of it is to be heard at the moment. */
    val isHeard: Boolean get() = playback?.exo?.isPlaying == true

    /** Android's `onTrimMemory`. */
    fun trim(level: Int) {
        if (saysMemoryIsLow(level)) {
            readyNext(null)
            forgetFilm.run()
            playback?.previews?.memoryIsLow()
        }
        presence.trim(level)
    }

    fun setMediaMetadata(metadata: MediaMetadataMessage?) {
        session.metadata = metadata
        session.tell()
    }

    fun stats() = playback?.stats() ?: StatsMessage(droppedFrames = 0, route = ENGINE_NAME, extra = emptyMap())

    /** Lets go of everything. Only what is loaded of the film stays for a while. The player is not used again. */
    fun release() {
        presence.end()
        letGo(keepsFilm = !isTv)
        tools.kept.keep(left, this)
        left = null
        close()
        tools.display.leave(screen)
        reports.end()
        session.end()
    }

    /** The last picture stays, until the next open or a stop: the app may go on with another mirror. */
    private fun fail(failure: Failure) {
        letGo(keepsPicture = true, keepsFilm = failure.isOfTheWay)
        time.cancel(forgetFilm)
        if (left != null) time.later(KEEPS_FILM_MS, forgetFilm)
        tools.display.rest(screen)
        thread.end()
        reports.failed(failure.toEvent(reports.openId, isRecoverable = false))
    }

    /** Lets go of what is open, and of the thread: nothing is open after this. */
    private fun close() {
        letGo()
        time.cancel(forgetFilm)
        readyNext(null)
        tools.display.rest(screen)
        thread.end()
    }

    private fun letGo(keepsPicture: Boolean = false, keepsFilm: Boolean = false) {
        val old = playback
        // Nobody may find it any more, whatever its end leads to.
        playback = null
        if (old != null || !keepsFilm) forgetFilm.run()
        left = old?.end(keepsFilm) ?: left
        if (keepsPicture) screen.keep() else screen.shut()
        answers.giveUp()
    }

    private companion object {
        const val DAY_MS = 86_400_000L

        /** An app that has another link opens it at once, and one that asks for it has it in a few seconds. */
        const val KEEPS_FILM_MS = 30_000L
    }
}
