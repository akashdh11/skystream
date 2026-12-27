package dev.akash.skyplayer

import android.app.ActivityManager
import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.analytics.AnalyticsListener
import dev.akash.skyplayer.buffer.ByteBudget
import dev.akash.skyplayer.buffer.OpenBuffers
import dev.akash.skyplayer.buffer.byteBudgetOf
import dev.akash.skyplayer.buffer.heapToShare
import dev.akash.skyplayer.decode.PictureRest
import dev.akash.skyplayer.decode.Trouble
import dev.akash.skyplayer.decode.WatchedPicture
import dev.akash.skyplayer.decode.decoderPlanOf
import dev.akash.skyplayer.decode.troubleIn
import dev.akash.skyplayer.errors.Failure
import dev.akash.skyplayer.errors.FailedLoad
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.errors.OutageTimes
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.extract.HiddenCaptions
import dev.akash.skyplayer.net.DohServer
import dev.akash.skyplayer.net.DrmKind
import dev.akash.skyplayer.net.HttpStacks
import dev.akash.skyplayer.net.InterceptorGone
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.Transport
import dev.akash.skyplayer.net.toSource
import dev.akash.skyplayer.net.transport
import dev.akash.skyplayer.pigeon.BudgetMessage
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.OptionsMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.StatsMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.previews.FrameTaker
import dev.akash.skyplayer.previews.OpenPreviews
import dev.akash.skyplayer.previews.PictureTaker
import dev.akash.skyplayer.previews.mayHavePreviews
import dev.akash.skyplayer.screen.FrameRateMatcher
import dev.akash.skyplayer.screen.OpenFrameRate
import dev.akash.skyplayer.screen.Screen
import dev.akash.skyplayer.session.SessionPlace
import dev.akash.skyplayer.store.KeptFilm
import dev.akash.skyplayer.store.StorePlace
import dev.akash.skyplayer.store.StoredFilm
import dev.akash.skyplayer.store.storeSizeOf
import dev.akash.skyplayer.subtitles.OpenSubtitles
import dev.akash.skyplayer.tracks.OpenTracks
import java.io.File
import kotlin.concurrent.thread

private const val TAG = "SkyPlayer"

/** Whether Media3 has read what it plays. Until then its timeline only holds the place. */
internal val Player.knowsSource: Boolean
    get() = !currentTimeline.isEmpty &&
        !currentTimeline.getWindow(currentMediaItemIndex, Timeline.Window()).isPlaceholder

/** Null where there is none, as in a live stream. */
internal val Player.lengthMs: Long?
    get() = duration.takeIf { it != C.TIME_UNSET && !isCurrentMediaItemLive }

/** What an open is made with. A test brings its own. */
internal class Tools(
    val context: Context,
    /** Gets the way to a source ready. It is slow, and not for the main thread. */
    val openNetwork: (SkySource, DohServer?, diskCacheBytes: Long) -> SourceNetwork =
        { source, doh, diskCacheBytes -> HttpStacks.of(context).open(source, doh, diskCacheBytes) },
    newParts: ((BuildNeeds) -> PlayerParts)? = null,
) {
    /** Tells whether the device's sound decoders fail by now. A device test sets it, by its name. */
    @Volatile
    var soundFails: (() -> Boolean)? = null

    /** The one for all players: there is one display. */
    val display = FrameRateMatcher(context)

    /** There may be one decoder, too. */
    val threads = PlaybackThreads()

    /** What is loaded of the film that was closed last. The storage has room for one. */
    val kept = KeptFilm(LooperClock()) { context.cacheDir.usableSpace }

    /** Who has the system's buttons. There is one headset, too. */
    val sessions = SessionPlace()

    /** How long an outage may last, and when to try again. A test shortens them. */
    var outageTimes = OutageTimes()

    /** What is open of the parts that have to prove themselves. A test opens more, before there is a player. */
    @Volatile
    var gates = Gates()

    /** Opens the gate of the pictures on the seek bar, or shuts it. A device test does so, by its name. */
    fun openSeekPreviews(isOpen: Boolean) {
        gates = gates.copy(seekPreviews = isOpen)
    }

    /** Takes the pictures for the seek bar, or is null where none can be made. A test brings its own, without a GPU. */
    var newPictureTaker: (SkySource, SourceNetwork, Format) -> PictureTaker? =
        { source, network, picture -> FrameTaker.orNone(context, source, network, picture) }

    /** What more of a film is kept in than Media3 holds, if it turns out to be one file. Null: the device has no room for it. */
    var newStore: (BudgetMessage, ByteBudget, isTv: Boolean, ActivityManager.MemoryInfo, last: StoredFilm?) -> StoredFilm? =
        { asked, budget, isTv, memory, last ->
            // What the last film has goes to this one, or goes.
            val freeBytes = memory.availMem + (last?.heldBytes ?: 0)
            val place = StorePlace(isTv, memory.totalMem, freeBytes, context.cacheDir.usableSpace)
            storeSizeOf(asked, budget.capBytes.toLong(), place)
                ?.let { StoredFilm(it, File(context.cacheDir, StoredFilm.FOLDER), last) }
        }

    val newParts: (BuildNeeds) -> PlayerParts = newParts ?: { newPlayerParts(context, it, soundFails) }
}

/**
 * One open, from the call until [end]. It gets the way to its source ready, off the main thread, builds
 * an ExoPlayer as soon as the last one has let go, and builds another in its place where that is needed.
 *
 * After [end] it holds nothing, and nothing of it speaks any more, whatever still arrives.
 */
internal class Playback(
    private val request: OpenRequest,
    private val options: OptionsMessage?,
    private val isTv: Boolean,
    private val tools: Tools,
    private val wishes: Wishes,
    private val playbackThread: PlaybackThread,
    private val screen: Screen,
    private val reports: Reports,
    /** The way to the source, where [NextFilm] has it ready. */
    private var ready: SourceNetwork?,
    /** What the last open has left of its film. This one may be of the same. */
    private var last: StoredFilm?,
    gates: Gates,
    /** Whether the app is on the screen. */
    private val isSeen: () -> Boolean,
    /** The wish to play has changed here, and not by a call of Dart's. */
    private val onWish: () -> Unit,
    private val onFailed: (Failure) -> Unit,
) : Player.Listener {
    private val main = Handler(Looper.getMainLooper())
    private val source = request.source.toSource()

    @Volatile
    private var isOver = false

    private var askedAtMs = 0L

    /**
     * Whether it plays for nobody. Then no ExoPlayer is built, and one that breaks is only let go of. What it takes to
     * go on is done at the return.
     */
    private var isAway = wishes.isHeld

    /** When somebody came back. Null once there is a picture again, and when an error has been put down to that. */
    private var cameBackAtMs: Long? = null

    /** Whether the way to the source is being got ready. */
    private var isGettingReady = false

    /** Null until the way to the source is ready. */
    private var sources: SourceFactory? = null

    /** Another link to the film, while it is tried. */
    private var newLink: NewLink? = null

    /** The ways to links that the film has gone on from since. The texts beside it still come by the one before. */
    private val before = mutableListOf<SourceNetwork>()

    /** Null while there is none: at first, and between two. */
    var exo: ExoPlayer? = null
        private set

    /** Whether there has ever been one. */
    private var hasBuilt = false

    /** What [exo] is built from. */
    private var parts: PlayerParts? = null

    /** Whether its picture rests, because it is only heard: see [seenChanged]. */
    private var pictureRest = PictureRest()
    private val restsPicture = Runnable(::restPicture)

    /** Captions in the picture that nobody has said a word of. They are offered as soon as they have been seen. */
    private val hidden = HiddenCaptions { main.post(::tellTracks) }

    /** They stay the same whatever is built, and so does what the viewer has picked. */
    private val tracks = OpenTracks(request.preferences, request.source.subtitles, request.metadata?.title, hidden::seen)

    val subtitles = OpenSubtitles(
        files = source.subtitles,
        tracks = tracks,
        screen = screen.subtitles,
        alarms = LooperClock(),
        main = { main.post(it) },
        encoding = wishes.subtitleEncoding,
        delayMs = wishes.subtitleDelayMs,
        tellDart = ::tellTracks,
    )

    private val stats = Stats(
        isHardware = { parts?.renderers?.isHardware(it) },
        offMain = { thread(name = "SkyPlayer stats") { it.run() } },
    )

    /**
     * Where the next ExoPlayer starts, as Dart counts: where the open is to, or where the viewer has sought
     * since. Null is where the source starts by itself.
     */
    private var startMs = request.startMs

    /** How long the source said that it is, the last time that it said so. */
    private var saidLengthMs: Long? = null

    /**
     * Whether the film was let go of at [startMs], and no ExoPlayer begins there: see [Reports.wouldBeginAgain]. The app
     * may have another source that goes on at that place. Where it has none it begins this one again, and says so.
     */
    private var hasLostPlace = false

    /** Whether the ExoPlayer still has to get to [startMs]. */
    private var isStarting = false

    /** Whether nobody has seen yet what the source is. */
    private var isUnseen = true

    /** Whether it was asked to begin at a place, and may still turn out to have none: see [leavesItsStart]. */
    private var mayLeaveItsStart = request.startMs != null && source.isLiveHint == null

    private val decoding =
        Decoding(decoderPlanOf(options, isTv), wishes, reports, tracks::goBack, ::rebuild) { kind, message ->
            giveUp(Failure(kind, message))
        }

    private val isTorrent = request.source.kind == SourceKindMessage.TORRENT

    /** What is done about errors, and about the end of the data. */
    val recovering = Recovering(
        openId = request.openId,
        isTorrent = isTorrent,
        isLocal = source.isLocal,
        times = tools.outageTimes,
        wishes = wishes,
        reports = reports,
        // Off the screen a decoder has no surface, and may well give nothing back.
        pictureIsDue = { if (!isAway) decoding.pictureIsDue(hasMore = it) },
        pictureIsAt = { if (!isAway) decoding.pictureIsAt(it) },
        pictureIsThrough = { if (!isAway) decoding.pictureIsThrough() },
        soundIsDue = { if (!isAway) decoding.soundIsDue() },
        isFull = { buffers?.isFull == true },
        askNow = { buffers?.askNow() },
        rebuild = { rebuild() },
        onFailed = ::giveUp,
    )

    private val frameRate = OpenFrameRate(options?.frameRateMatching, isTv, tools.display, screen)

    /** The pictures on the seek bar. Null where this source or this device has none. */
    val previews: OpenPreviews? = if (
        gates.seekPreviews && !isTv && mayHavePreviews(source, request.source.kind == SourceKindMessage.TORRENT)
    ) OpenPreviews(tools, source, { sources }, { canSpare }, { buffers?.hasShrunk == true }, isSeen) else null

    /** Whether a run of seeks is under way. A new ExoPlayer goes on with it. */
    private var isScrubbing = false

    /** Until then the sound may still be on its way back from a run of seeks. By the clock of [main]. */
    private var soundIsDueMs = 0L

    /** Null until the way to the source is ready. */
    private var buffers: OpenBuffers? = null

    /** Whether the next ExoPlayer has to wait: somebody else may hold the decoder for a moment. */
    private var isWaiting = false
    private val waited = Runnable {
        isWaiting = false
        build()
    }

    /** As they are heard, which may be less than what the viewer wants. */
    val volume: Double get() = decoding.volume
    val rate: Double get() = decoding.rate

    fun begin() {
        playbackThread.start()
        recovering.isSeen = !isAway
        previews?.isWanted = options?.seekPreviews == true
        recovering.outage.onFailure = { load -> main.post { loadFailed(load) } }
        getReady()
    }

    private fun loadFailed(load: FailedLoad) {
        // The next film is known by its playlist's host alone, and the parts of this one may come from another.
        if (load.isTurnedAway) listOf(load.address, source.uri).mapNotNullTo(turnedAwayBy) { Uri.parse(it).authority }
        previews?.filmFailed(isAnswered = load.failure.httpStatus != null, load.isTurnedAway)
    }

    /** Which hosts have turned this film away. They get no other connection from us while it plays. */
    private val turnedAwayBy = mutableSetOf<String>()

    fun isTurnedAwayBy(host: String?): Boolean = host in turnedAwayBy

    /** Gets the way to the source ready, and then builds. */
    private fun getReady() {
        if (isGettingReady) return
        isGettingReady = true
        askedAtMs = SystemClock.elapsedRealtime()
        recovering.begin()
        val ready = ready
        this.ready = null
        val last = last
        this.last = null
        thread(name = "SkyPlayer open") {
            // The next open may have come before this thread did.
            if (isOver && ready == null) {
                last?.close()
                return@thread
            }
            val network = runCatching {
                val doh = DohServer.of(options?.dohUrl, options?.dohAddresses.orEmpty())
                // TorrServer has the film on this device already.
                val diskBytes = if (isTorrent) 0 else request.budget.diskCacheBytes
                ready ?: tools.openNetwork(source, doh, diskBytes)
            }
            val tookMs = SystemClock.elapsedRealtime() - askedAtMs
            val memory = ActivityManager.MemoryInfo()
            tools.context.getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
            val budget = byteBudgetOf(request.budget, heapToShare(tools.context), memory.totalMem)
            val film = if (mayStore && network.isSuccess) tools.newStore(request.budget, budget, isTv, memory, last) else null
            if (film == null) last?.close()
            main.post { connected(network, budget, film, tookMs) }
        }
    }

    /** Whether more of it may be kept than Media3 holds. Its answer has to say that it is a film, too. */
    private val mayStore get() = !isTorrent && !source.isLocal && source.transport == Transport.WEB && source.isLiveHint != true

    private fun connected(network: Result<SourceNetwork>, budget: ByteBudget, film: StoredFilm?, tookMs: Long) {
        if (isOver) {
            film?.close()
            network.getOrNull()?.close()
            return
        }
        isGettingReady = false
        network.onFailure(::fail).onSuccess {
            Log.d(TAG, "Open ${request.openId}: the network (${it.stack.label}) took $tookMs ms")
            it.film = film
            val sources = SourceFactory(
                source,
                it,
                outage = recovering.outage,
                pictures = frameRate.pictures,
                liveTargetOffsetMs = request.liveTargetOffsetMs,
                hidden = hidden,
            )
            this.sources = sources
            reports.lacksIndex = sources::lacksIndex
            recovering.connected(tools.context, sources)
            buffers = OpenBuffers(
                tools.context,
                budget,
                isCalm = { recovering.outage.isCalm && it.line?.isSilent != true },
                giveBack = { film?.giveBack() ?: false },
            ).also { buffers ->
                if (playbackThread.hasLost) buffers.lost()
                sources.capBytes = buffers::capBytes
            }
            subtitles.ready(it)
            build()
        }
    }

    /**
     * Builds the ExoPlayer once all is there: the way to the source, a free thread, and somebody to play for. After the
     * end there is nothing to play until somebody seeks: it would only end once more, and the app would start another
     * episode.
     */
    fun build() {
        val sources = sources ?: return
        val buffers = buffers ?: return
        if (exo != null || isWaiting || isAway || reports.hasEnded || !playbackThread.isFree) return
        val fromMs = SystemClock.elapsedRealtime()
        try {
            buildOver(sources, buffers)
            val nowMs = SystemClock.elapsedRealtime()
            Log.d(TAG, "Open ${request.openId}: built in ${nowMs - fromMs} ms, after ${nowMs - askedAtMs} ms in all")
        } catch (e: Exception) {
            fail(e)
        } catch (e: LinkageError) {
            fail(e)
        } catch (e: OutOfMemoryError) {
            // Android says so, too, when it has no thread left to give.
            fail(e)
        }
    }

    /** The one place where an ExoPlayer is built. */
    private fun buildOver(sources: SourceFactory, buffers: OpenBuffers) {
        val parts = tools.newParts(BuildNeeds(decoding.nextPlan(), buffers.next(), tracks))
        val pictureRest = PictureRest()
        val exo = ExoPlayer.Builder(tools.context, WatchedPicture.over(frameRate.over(parts.renderers), pictureRest))
            .setLoadControl(parts.loadControl)
            .setTrackSelector(parts.trackSelector)
            .setPlaybackLooper(playbackThread.looper)
            .setAudioAttributes(MOVIE, /* handleAudioFocus = */ true)
            .setHandleAudioBecomingNoisy(true)
            .setSeekParameters(NEARLY_EXACT)
            // Nobody waits for a decoder here. `PlaybackThread` knows when it is let go of.
            .setReleaseTimeoutMs(0)
            .setDetachSurfaceTimeoutMs(C.TIME_UNSET)
            // Or a film that runs on past a wrong length would break off a minute later.
            .setStuckPlayingNotEndingTimeoutMs(Int.MAX_VALUE)
            // How long it may wait for the server is the outage's matter, and without a network it waits for ever.
            .setStuckBufferingDetectionTimeoutMs(Int.MAX_VALUE)
            // Or Android's own service is told of every playback.
            .setUsePlatformDiagnostics(false)
            .build()
        this.exo = exo
        this.parts = parts
        this.pictureRest = pictureRest
        hasBuilt = true
        exo.tellSteps()
        exo.addListener(this)
        exo.addAnalyticsListener(trackNews)
        stats.follow(exo, sources.network.line, sources.film, pictureRest)
        reports.follow(exo, SourceSigns(sources, buffers), buffers::keptBehindMs)
        screen.show(exo)

        decoding.follow(exo, parts.renderers)
        frameRate.follow(exo)
        exo.scrub(isScrubbing)
        recovering.follow(exo)
        previews?.follow(exo, parts.renderers::isHardware)
        playbackThread.watch(::hangs)
        setPlays()
        val startMs = startMs
        // A film may go on behind the length that it says, and Media3 starts nowhere behind that.
        val hiddenMs = saidLengthMs?.takeIf { startMs != null && startMs > it }
        reports.hiddenLengthMs = hiddenMs
        val media = parts.around(sources.create(hidesLength = hiddenMs != null, pictureRest))
        // A live window has moved on since it was last heard of, by a segment or so. Then this is so much
        // further on, as far behind the live edge as before. Whoever was away for longer wants to be where they were.
        val nowMs = cameBackAtMs?.let { SystemClock.elapsedRealtime() }
        if (startMs == null) exo.setMediaSource(media)
        else exo.setMediaSource(media, forMedia3(startMs, nowMs))
        // Not before it knows where it starts, or the text from the film's beginning would show.
        subtitles.follow(exo)
        isStarting = true
        exo.prepare()
        if (!isSeen()) restSoon()
    }

    /**
     * Builds the ExoPlayer again, from new parts, at the same place and with the same wishes. Until it
     * plays the last picture stays. All calls until then count for it, also within [delayMs].
     */
    fun rebuild(delayMs: Long = 0) {
        if (exo == null || reports.hasEnded) return
        layDown()
        if (delayMs > 0) {
            isWaiting = true
            main.postDelayed(waited, delayMs)
        }
        reports.tell()
    }

    /** Lets go of the ExoPlayer, and keeps what the next one has to know. */
    private fun layDown() {
        // Until it has got to its start, that is still where it is to go.
        if (!isStarting) reports.placeMs?.let { startMs = it }
        if (reports.hiddenLengthMs == null) saidLengthMs = reports.clock.lengthMs ?: saidLengthMs
        yieldToCall()
        letGo()
    }

    /**
     * A call that holds the sound back is a pause from now on. A new ExoPlayer would ask for the sound during the call,
     * get it promised, and play over it (`AudioFocusManager.java:241`). And whoever comes back from a call may still be
     * talking.
     */
    private fun yieldToCall() {
        val why = exo?.playbackSuppressionReason
        if (why != Player.PLAYBACK_SUPPRESSION_REASON_TRANSIENT_AUDIO_FOCUS_LOSS) return
        wishes.plays = false
        onWish()
    }

    override fun onPlaybackSuppressionReasonChanged(playbackSuppressionReason: Int) {
        buffers?.hold(playbackSuppressionReason != Player.PLAYBACK_SUPPRESSION_REASON_NONE)
    }

    fun setPlays() {
        val plays = wishes.playsNow
        val goesOn = plays && exo?.playWhenReady == false
        exo?.playWhenReady = plays
        recovering.tellWanted()
        // Only now it is known which connections are still trusted.
        if (goesOn) sources?.film?.goOn()
    }

    // Off the screen and on it again, see [Presence].

    /** Whether it plays for nobody from now on, or for somebody again. */
    fun setAway(isAway: Boolean) {
        if (isAway == this.isAway) return
        this.isAway = isAway
        cameBackAtMs = if (isAway) null else SystemClock.elapsedRealtime()
        yieldToCall()
        // That may have been a pause, and who has paused it doesn't listen: then this was here again, and all is done.
        if (this.isAway != isAway) return
        recovering.isSeen = !isAway
        setPlays()
        if (!isAway) goOn()
    }

    /** Whether the app is on the screen has changed, or for whom this plays. */
    fun seenChanged() {
        // Whoever only listens is there for the film, and not for these.
        previews?.seenChanged()
        if (isSeen()) wakePicture() else restSoon()
    }

    /**
     * Has the picture rest in a while, if there is somebody to hear the film by then: at once would be for nothing where
     * they are back in a moment. Each film begins with its picture, or nobody would know how large that is.
     */
    private fun restSoon() {
        main.removeCallbacks(restsPicture)
        if (!isAway) main.postDelayed(restsPicture, Presence.RESTS_MS)
    }

    private fun restPicture() {
        val exo = exo ?: return
        // In tunnel mode picture and sound are one for the device.
        if (decoding.isTunneling) return
        if (exo.playbackState == Player.STATE_READY) pictureRest.set(exo, true) else restSoon()
    }

    private fun wakePicture() {
        main.removeCallbacks(restsPicture)
        exo?.let { pictureRest.set(it, false) }
    }

    /**
     * Goes on with the film from [message], if that is a link to the same: see [NewLink]. [answer] comes once, here on the
     * main thread. Only a film with a store can do that, and it has one as soon as its server has said how large it is.
     */
    fun goOnFrom(message: SourceMessage, answer: (Boolean) -> Unit) {
        val outage = recovering.outage
        // Nor is the film's own link asked between one and the next.
        outage.holds(true)
        newLink?.end()
        newLink = null
        triesLink(message, outage, answer)
        outage.holds(false)
    }

    private fun triesLink(message: SourceMessage, outage: Outage, answer: (Boolean) -> Unit) {
        val sources = sources
        val film = sources?.film
        val other = runCatching { message.toSource() }.getOrNull()
        // What Media3 has given up nobody would read.
        if (film?.store?.hasToldEnd != false || !source.mayBeFilm || other?.mayBeFilm != true) return answer(false)
        val doh = DohServer.of(options?.dohUrl, options?.dohAddresses.orEmpty())
        newLink = NewLink(
            other,
            film,
            outage,
            openNetwork = { tools.openNetwork(other, doh, request.budget.diskCacheBytes) },
            newWay = { sources.newWay(other, it, outage) },
            onTaken = { network ->
                before += sources.network
                sources.goOnFrom(other, network)
                previews?.source = other
            },
            answer = {
                newLink = null
                Log.d(TAG, "Open ${request.openId}: ${if (it) "the film goes on from another link" else "another link is no help"}")
                answer(it)
            },
        ).also(NewLink::begin)
    }

    /** What needs keys is none: those of one link are nothing for the server of another. */
    private val SkySource.mayBeFilm
        get() = !isLocal && transport == Transport.WEB && kind == StreamKind.FILE && isLiveHint != true &&
            drm == DrmKind.NONE && licenceUri == null && clearKeys.isEmpty()

    /** Somebody will see it again. On a TV it plays once that has changed back to the rate of the film. */
    fun awaitDisplay() = frameRate.comesBack()

    /**
     * Nobody may come back for hours: lets go of the decoder, the buffer and the connections. A film that could only
     * begin at its start again keeps them, for as long as Android lets it.
     */
    fun rest() {
        if (!isAway || exo == null) return
        if (reports.canGoOnAnew || reports.hasEnded) goAway() else {
            Log.d(TAG, "Open ${request.openId}: nobody is there, but its ExoPlayer can't be replaced, and stays")
        }
    }

    private fun goAway() {
        if (exo == null) return
        Log.d(TAG, "Open ${request.openId}: nobody is there, so its ExoPlayer goes")
        hasLostPlace = reports.wouldBeginAgain && !reports.hasEnded
        layDown()
        sources?.film?.rest()
        reports.tell()
    }

    /** Whether it had an ExoPlayer, and lets somebody else have its decoder now. */
    val isResting: Boolean get() = isAway && exo == null && hasBuilt

    /** Takes up what is missing to play. */
    private fun goOn() {
        if (hasLostPlace && (startMs ?: 0) > 0) return onFailed(LOST_PLACE)
        val hasLeft = startMs?.let { reports.clock.hasLeft(it, SystemClock.elapsedRealtime()) } ?: false
        if (exo == null && hasLeft) {
            startMs = null
            reports.goingLive()
        }
        if (sources == null) getReady() else build()
    }

    /**
     * Whether something has only broken because nobody was there: Android cuts such an app off from the network, and
     * gives its decoder to another. That is no failure. It is made anew at the return, which is also when some of it
     * shows first. But where a server has given its answer ([isAnswer]), another try would only bring the same.
     */
    private fun isOfTheTimeAway(isAnswer: Boolean = false): Boolean {
        if (isAway) {
            goAway()
            return true
        }
        val atMs = cameBackAtMs ?: return false
        cameBackAtMs = null
        if (isAnswer || SystemClock.elapsedRealtime() - atMs > SHOWS_MS) return false
        Log.i(TAG, "Open ${request.openId}: something broke while nobody was there, and is made anew")
        when {
            reports.wouldBeginAgain && !reports.hasEnded -> onFailed(LOST_PLACE)
            exo != null -> rebuild()
            else -> goOn()
        }
        return true
    }

    private fun giveUp(failure: Failure) {
        if (!isOfTheTimeAway(isAnswer = failure.httpStatus != null)) onFailed(asAsked(failure))
    }

    /**
     * The app plays a link from its start when it hears that the server has nothing else. So it is told only of a
     * place that was asked for, or lost with the connection: a film that failed on the way from its start to its
     * index fails there again.
     */
    private fun asAsked(failure: Failure): Failure {
        val isFromStart = !recovering.outage.wasReady && (startMs ?: 0) == 0L
        val isSaid = failure.kind == FailureKindMessage.WHOLE_FILE_ONLY
        return if (isSaid && isFromStart) failure.copy(kind = FailureKindMessage.NETWORK) else failure
    }

    override fun onRenderedFirstFrame() {
        cameBackAtMs?.let {
            Log.d(TAG, "Open ${request.openId}: a picture ${SystemClock.elapsedRealtime() - it} ms after the return")
        }
        cameBackAtMs = null
    }

    /** The picture nearest to [positionMs], as Dart counts: see [OpenPreviews.ask]. */
    fun seekPreview(positionMs: Long, maxWidth: Int, answer: (ByteArray?) -> Unit) {
        val previews = previews ?: return answer(null)
        previews.ask(reports.clock.toMedia3(positionMs), maxWidth, answer)
    }

    fun setRate() = decoding.setRate()

    fun setVolume() = decoding.setVolume()

    /** Takes what an ExoPlayer can change while it plays. The rest counts from the next open. */
    fun configure(options: OptionsMessage) {
        decoding.setTunneling(options.tunneling)
        frameRate.configure(options.frameRateMatching)
        previews?.isWanted = options.seekPreviews
    }

    /** The app makes the seeks itself, the exact one at the end, too. */
    fun setScrubbing(active: Boolean) {
        isScrubbing = active
        val exo = exo ?: return
        exo.scrub(active)
        if (active) return
        soundIsDueMs = SystemClock.uptimeMillis() + SOUND_RETURNS_MS
        main.postAtTime(::tellTracks, soundIsDueMs)
        // Nothing was told during the run.
        tellTracks()
    }

    /** What Media3 is told for a start at [targetMs], as Dart counts, before it knows the source. */
    private fun forMedia3(targetMs: Long, nowMs: Long? = null): Long = reports.clock.run {
        startIn(sources?.kind, hasLeft(targetMs, nowMs), toMedia3(targetMs, nowMs))
    }

    /**
     * Goes to [targetMs], as Dart counts, or as far as there is of a film in the making. Tells where it goes, or null when
     * it stays.
     */
    fun seekTo(targetMs: Long, toKeyframe: Boolean): Long? {
        var goalMs = targetMs
        exo?.let {
            val clock = reports.clockByNow
            val canSeek = if (it.knowsSource) clock.isSeekable else null
            if (it.knowsSource) goalMs = clock.nearest(targetMs)
            // It is in its last segment already, and would go back.
            if (goalMs < targetMs && goalMs <= clock.toPort(it.currentPosition)) return null
            val placeMs = clock.toMedia3(goalMs)
            if (!isForMedia3(placeMs, it.currentPosition, it.lengthMs, canSeek)) return null
            it.setSeekParameters(if (toKeyframe) SeekParameters.CLOSEST_SYNC else NEARLY_EXACT)
            goes { it.seekTo(if (it.knowsSource) placeMs else forMedia3(goalMs)) }
            // From now on it is where somebody wants to be.
            if (it.knowsSource) mayLeaveItsStart = false
        }
        if (exo == null) subtitles.sought(reports.clock.toMedia3(goalMs))
        startMs = goalMs
        return goalMs
    }

    /**
     * Goes to where the source starts by itself, and tells whether it does. A channel without a window is
     * asked for anew there: Media3 takes every seek in one for that. What may still be a film has no edge.
     */
    fun seekToLiveEdge(): Boolean {
        exo?.let {
            if (it.knowsSource && reports.clockByNow.isInDoubt) return false
            if (it.knowsSource && !it.isCurrentMediaItemSeekable && !it.isCurrentMediaItemLive) return false
            goes(it::seekToDefaultPosition)
        }
        startMs = null
        mayLeaveItsStart = false
        return true
    }

    /**
     * Makes a [seek]. If that leads away from the end, a decoder that hangs matters again. So does the speed
     * that was set there: [setRate] is to be called once Dart has heard of the seek.
     */
    private fun goes(seek: () -> Unit) {
        if (reports.hasEnded) playbackThread.watch(::hangs)
        seek()
        recovering.sought()
    }

    /** [id] is one that Dart was told of, or one of the port's two words. */
    fun selectTrack(type: TrackTypeMessage, id: String) {
        if (!tracks.pick(type, id)) return
        if (type == TrackTypeMessage.TEXT) subtitles.picked(id)
        tellTracks()
    }

    /** Tells Dart of the tracks, if anything about them is new. */
    private fun tellTracks() {
        // Media3 switches the sound off for a run of seeks. The viewer hasn't.
        val exo = exo?.takeUnless { it.isScrubbingModeEnabled || it.currentTracks.isEmpty } ?: return
        // Nor when it is over: the sound comes back a moment later, on a weak box half a second.
        if (SystemClock.uptimeMillis() < soundIsDueMs && tracks.isWithoutItsSound(exo)) return
        tracks.news(exo)?.let {
            reports.event(EventMessage(request.openId, EventKindMessage.TRACKS_CHANGED, tracks = it))
        }
        subtitles.told()
    }

    private val trackNews = object : AnalyticsListener {
        override fun onEvents(player: Player, events: AnalyticsListener.Events) {
            val isDue = events.containsAny(
                AnalyticsListener.EVENT_TRACKS_CHANGED,
                AnalyticsListener.EVENT_VIDEO_INPUT_FORMAT_CHANGED,
                AnalyticsListener.EVENT_AUDIO_INPUT_FORMAT_CHANGED,
            )
            if (isDue && player === exo) tellTracks()
        }
    }

    /** A decoder that hangs was given up, and its player's buffer with it. */
    fun lostBuffer() {
        buffers?.lost()
    }

    fun stats(): StatsMessage =
        stats.read(sources?.network, buffers?.bufferedBytes, buffers?.capBytes?.toLong(), sources?.sizeBytes)

    /** Whether it has all that it wants to have ahead for now, and leaves the link to others. */
    val canSpare: Boolean
        get() = reports.hasEnded || exo?.run { playbackState == Player.STATE_READY && !isLoading } == true &&
            sources?.film?.store?.rests != false

    /**
     * Lets go of everything. It may still take a while on other threads. Only what is loaded of the film is left where
     * somebody [keepsFilm]: that is given back, and to be closed.
     */
    fun end(keepsFilm: Boolean = false): StoredFilm? {
        isOver = true
        newLink?.end()
        newLink = null
        main.removeCallbacks(waited)
        recovering.end()
        subtitles.end()
        previews?.end()
        letGo()
        frameRate.end()
        buffers?.close()
        buffers = null
        val film = sources?.film ?: last
        last = null
        if (keepsFilm) film?.leave(recovering.outage) else film?.close()
        sources?.network?.close()
        sources = null
        before.forEach(SourceNetwork::close)
        before.clear()
        ready?.close()
        ready = null
        return film.takeIf { keepsFilm }
    }

    private fun letGo() {
        val old = exo ?: return
        exo = null
        main.removeCallbacks(restsPicture)
        subtitles.leave()
        old.removeListener(this)
        recovering.leave()
        previews?.leave()
        decoding.leave()
        frameRate.leave()
        old.removeAnalyticsListener(trackNews)
        stats.leave()
        parts = null
        reports.leave()
        screen.leave()
        playbackThread.letGo {
            // The order is CloudStream's (`CS3IPlayer.kt:604-634`): some TV boxes play on otherwise. And
            // whatever one of them throws, the last one gives back the decoder.
            for (step in listOf(old::pause, old::stop, old::release)) {
                try {
                    step()
                } catch (e: RuntimeException) {
                    Log.e(TAG, "An ExoPlayer didn't ${step.name}: ${e.javaClass.name}")
                }
            }
        }
    }

    /** What Android does by itself is the viewer's wish too, or the next ExoPlayer would undo it. */
    override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
        // That is what we have set ourselves, and it may be less than the wish.
        if (reason == Player.PLAY_WHEN_READY_CHANGE_REASON_USER_REQUEST) return
        wishes.plays = playWhenReady
        onWish()
    }

    override fun onTimelineChanged(timeline: Timeline, reason: Int) {
        val exo = exo?.takeIf { it.knowsSource } ?: return
        sources?.network?.timeline(exo.isCurrentMediaItemLive)
        if (isUnseen) begins()
        if (mayLeaveItsStart) leavesItsStart()
    }

    /**
     * It is known what the source is. Who took it for a film has asked for its beginning, or for the place where it was
     * left. There is no such place in a channel that has gone on since: it begins at its edge. So does whatever hasn't
     * come as far yet as it was asked to.
     */
    private fun begins() {
        isUnseen = false
        val startMs = startMs ?: return
        val clock = reports.clockByNow
        if (!clock.hasYetToCome(startMs) && (source.isLiveHint != null || !clock.isLive)) return
        this.startMs = null
        mayLeaveItsStart = false
        recovering.beginsAtEdge()
    }

    /**
     * A playlist that comes again without its beginning is a channel's, and only then is that known. It goes to its edge,
     * once: whoever took it for a film has asked for its beginning, and that is what goes next. One that was found out by its
     * pace stays where it is, for all of it is still there.
     */
    private fun leavesItsStart() {
        val exo = exo ?: return
        if (reports.clock.isLiveByPace) mayLeaveItsStart = false
        if (!mayLeaveItsStart || sources?.hasLetGo != true) return
        mayLeaveItsStart = false
        startMs = null
        if (exo.currentTracks.isEmpty) return recovering.beginsAtEdge()
        goes(exo::seekToDefaultPosition)
        reports.goingLive()
    }

    override fun onPlaybackStateChanged(playbackState: Int) {
        val exo = exo ?: return
        if (playbackState != Player.STATE_READY || !isStarting) return
        isStarting = false
        val startMs = startMs ?: return
        if (startsAgain(startMs, exo.currentPosition, source.isLocal)) exo.seekTo(startMs)
    }

    override fun onPlayerError(error: PlaybackException) {
        when {
            isOfTheTimeAway(isAnswer = failureOf(error).httpStatus != null) -> Unit
            // Media3 looks at the clock alone, and sees no difference.
            troubleIn(error) == Trouble.Clock && playbackThread.isSilent() -> hangs()
            !decoding.goesOnAfter(error) -> recovering.after(error)
        }
    }

    private fun hangs() {
        // Nobody misses it before the next seek, see [goes].
        if (reports.hasEnded || isOfTheTimeAway()) return
        if (!decoding.goesOnAfterHang()) onFailed(Failure(FailureKindMessage.DECODER, Decoding.HANGS))
    }

    /** Its words stay here: they may hold an address. */
    private fun fail(e: Throwable) {
        Log.w(TAG, "Open ${request.openId} failed: ${e.javaClass.name}")
        val isGone = e is InterceptorGone
        giveUp(if (isGone) failureOf(e) else Failure(FailureKindMessage.UNKNOWN, "This source can't be opened"))
    }

    private companion object {
        /** A film that something took away while nobody was there, and that only ever begins at its start. */
        val LOST_PLACE = Failure(FailureKindMessage.WHOLE_FILE_ONLY, "The film can only begin at its start again")

        /** So long after a return an error may be of the time before it, as long as there is no picture. */
        const val SHOWS_MS = 10_000L

        /** How long the sound may take to come back after a run of seeks before Dart hears that there is none. */
        const val SOUND_RETURNS_MS = 3_000L

        val MOVIE: AudioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
            .build()

        /** A keyframe that near will do, and shows sooner. CloudStream's number (`CS3IPlayer.kt:129-137`). */
        val NEARLY_EXACT = SeekParameters(300_000, 300_000)
    }
}
