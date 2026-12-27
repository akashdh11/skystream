package dev.akash.skyplayer

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Timeline
import androidx.media3.common.VideoSize
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.DecoderCounters
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.drm.DrmSessionManager
import androidx.media3.exoplayer.metadata.MetadataOutput
import androidx.media3.exoplayer.text.TextOutput
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeMediaPeriod.TrackDataFactory
import androidx.media3.test.utils.FakeMediaSource
import androidx.media3.test.utils.FakeRenderer
import androidx.media3.test.utils.FakeTimeline
import androidx.media3.test.utils.FakeTimeline.TimelineWindowDefinition
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.decode.FakeFfmpeg
import dev.akash.skyplayer.decode.SkyRenderersFactory
import dev.akash.skyplayer.net.NetworkStack
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.net.waitUntil
import dev.akash.skyplayer.pigeon.BudgetMessage
import dev.akash.skyplayer.pigeon.DrmSchemeMessage
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.SubtitleSelectionMessage
import dev.akash.skyplayer.pigeon.TrackPreferencesMessage
import dev.akash.skyplayer.tracks.newTrackSelector
import java.time.Duration
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import okhttp3.OkHttpClient
import org.junit.Assert.assertTrue
import org.junit.rules.ExternalResource
import org.robolectric.Shadows.shadowOf

/**
 * A player with all of our code in it and a real ExoPlayer, on a real playback thread. Only the source
 * and the decoders pretend. A test runs it until it sees what it waits for: the clock goes on with the
 * real one meanwhile, and stands still otherwise.
 */
internal class PlayerBench : ExternalResource() {
    val context: Context = ApplicationProvider.getApplicationContext()
    private val main = shadowOf(Looper.getMainLooper())

    /** What the player told Dart, in order: snapshots and events. */
    val told = mutableListOf<Any>()
    val snapshots get() = told.filterIsInstance<SnapshotMessage>()
    val events get() = told.filterIsInstance<EventMessage>()
    val now get() = snapshots.last()

    /** The ExoPlayers that were built, in order, by what they are built from. */
    val builds = CopyOnWriteArrayList<Build>()

    /** What happened on playback threads, in order. */
    val happened = CopyOnWriteArrayList<String>()

    /** What the next ExoPlayer plays: a minute that can be sought in. */
    var timeline: Timeline = film(lengthMs = 60_000)
    var tracks = listOf(PICTURE, SOUND)

    /** What the film's own text has in it. With it Media3's own renderer shows that, as in the app. */
    var text: TrackDataFactory? = null

    /** How much there is to play, whatever the [timeline] says. */
    private var samplesMs = 120_000L

    /** Has the next ExoPlayer play a film that is over after [lengthMs]. */
    fun playShortFilm(lengthMs: Long) {
        timeline = film(lengthMs)
        samplesMs = lengthMs
    }

    /** Has the next ExoPlayer play what the open names, from its server. Only the decoders pretend then. */
    var isReal = false

    /** How much faster than the real one the clock goes on. */
    var speed = 1

    /** Gets each new build before it is used. */
    var prepare: (Build) -> Unit = {}

    /** Gets the way to a source ready, on the worker thread. */
    @Volatile
    var openNetwork: (SkySource) -> SourceNetwork = { networkTo(it) }
    var newParts: (BuildNeeds) -> PlayerParts = { newBuild(it).parts }

    /** What the last way may keep on the disk. */
    @Volatile
    var mayKeepBytes: Long? = null
        private set

    /** Those of tests before this one. A thread takes a moment to end. */
    private val othersThreads = playerThreads()

    /** The threads of this player, by name. */
    val threads: List<String> get() = (playerThreads() - othersThreads).map { it.name }

    private val networks = AtomicInteger()

    /** The ways to a source that are open. */
    val openNetworks: Int get() = networks.get()

    val sink = object : SkyPlayerSink {
        override fun snapshot(message: SnapshotMessage) {
            told += message
        }

        override fun event(message: EventMessage) {
            told += message
        }
    }
    val tools = Tools(
        context,
        { source, _, bytes -> openNetwork(source).also { mayKeepBytes = bytes } },
        { newParts(it) },
    )
    val player = SkyPlayer(tools, sink)

    /** What is held up, and has to go on in the end. */
    private val held = CopyOnWriteArrayList<CountDownLatch>()

    /** Something that waits until the test lets it go. */
    fun hold() = CountDownLatch(1).also { held += it }

    override fun after() {
        held.forEach(CountDownLatch::countDown)
        player.release()
        tools.kept.forget()
        runUntil("no thread is left") { threads.isEmpty() }
    }

    fun networkTo(source: SkySource): SourceNetwork {
        networks.incrementAndGet()
        return SourceNetwork(
            context = context,
            source = source,
            stack = NetworkStack.NONE,
            cronet = null,
            callbacks = Executor(Runnable::run),
            client = lazy { OkHttpClient() },
            cache = null,
            onClose = { networks.decrementAndGet() },
        )
    }

    /** One ExoPlayer, by what it is built from. */
    class Build(
        val needs: BuildNeeds,
        val picture: FakePicture,
        val sound: FakeSound,
        val source: FakeMediaSource,
        val parts: PlayerParts,
    ) {
        /** Whether anybody here can decode the sound, should it leave as it is in the file. */
        var canDecodeSound = true

        /** The decoder that the device calls hardware. */
        var hardware: String? = null
    }

    fun newBuild(needs: BuildNeeds): Build {
        val number = builds.size + 1
        val sound = FakeSound()
        val text = text
        lateinit var build: Build
        lateinit var picture: FakePicture
        val pretended = TrackDataFactory.samplesWithRateDurationAndKeyframeInterval(
            /* initialSampleTimeUs = */ 0,
            /* frameRate = */ 10f,
            /* durationUs = */ samplesMs * 1_000,
            /* keyFrameInterval = */ 1,
        )
        val samples = TrackDataFactory { format, id ->
            (text?.takeIf { MimeTypes.isText(format.codecs) } ?: pretended).create(format, id)
        }
        val source = FakeMediaSource(timeline, DrmSessionManager.DRM_UNSUPPORTED, samples, *tracks.toTypedArray())
        val parts = PlayerParts(
            renderers = object : SkyRenderersFactory(context, needs.plan, FakeFfmpeg) {
                override fun createRenderers(
                    eventHandler: Handler,
                    videoRendererEventListener: VideoRendererEventListener,
                    audioRendererEventListener: AudioRendererEventListener,
                    textRendererOutput: TextOutput,
                    metadataRendererOutput: MetadataOutput,
                ): Array<Renderer> {
                    picture.listener = videoRendererEventListener
                    sound.listener = audioRendererEventListener
                    val texts = ArrayList<Renderer>()
                    if (text == null) texts += FakeRenderer(C.TRACK_TYPE_TEXT)
                    else buildTextRenderers(context, textRendererOutput, Looper.getMainLooper(), 0, texts)
                    return arrayOf(picture, sound, *texts.toTypedArray())
                }

                override fun decodes(sound: Format) = build.canDecodeSound

                override fun isHardware(decoder: String) = decoder == build.hardware
            },
            loadControl = needs.buffers.loadControl,
            trackSelector = newTrackSelector(context, needs.tracks),
            around = if (isReal) needs.buffers::around else { _ -> source },
        )
        picture = FakePicture { happened += "$number $it" }
        build = Build(needs, picture, sound, source, parts)
        return build.also {
            prepare(it)
            builds += it
        }
    }

    fun request(
        openId: Long,
        startMs: Long? = null,
        autoPlay: Boolean = true,
        isLocal: Boolean = true,
        uri: String = "file:///film.mp4",
        headers: Map<String, String> = emptyMap(),
        type: MediaTypeMessage = MediaTypeMessage.PROGRESSIVE,
        maxBytes: Long = 16_000_000,
        maxBufferMs: Long = 2_000,
        subtitles: List<SubtitleMessage> = emptyList(),
        preferences: TrackPreferencesMessage = NO_WISHES,
        keepPicture: Boolean = false,
    ) = OpenRequest(
        openId = openId,
        keepPicture = keepPicture,
        source = SourceMessage(
            kind = if (isLocal) SourceKindMessage.LOCAL else SourceKindMessage.REMOTE,
            uri = uri,
            mediaType = type,
            headers = headers,
            clearKeys = emptyMap(),
            drm = DrmSchemeMessage.NONE,
            licenseHeaders = emptyMap(),
            subtitles = subtitles,
            isKnownFilm = false,
        ),
        autoPlay = autoPlay,
        budget = BudgetMessage(
            maxBytes = maxBytes,
            minBufferMs = 1_000,
            maxBufferMs = maxBufferMs,
            startBufferMs = 500,
            afterRebufferMs = 500,
            backBufferMs = 0,
            diskCacheBytes = 0,
        ),
        preferences = preferences,
        startMs = startMs,
    )

    fun open(openId: Long, startMs: Long? = null, autoPlay: Boolean = true, isLocal: Boolean = true) =
        player.open(request(openId, startMs, autoPlay, isLocal))

    val exo: ExoPlayer get() = player.playback!!.exo!!

    /** Lets the player run until something [isSo]. */
    fun runUntil(what: String, isSo: () -> Boolean) {
        var movedTo = System.nanoTime()
        try {
            waitUntil(what) {
                // Not in leaps, or five seconds may pass here while the other threads get no turn.
                val step = ((System.nanoTime() - movedTo) / NANOS_PER_MS).coerceAtMost(20)
                movedTo += step * NANOS_PER_MS
                main.idleFor(Duration.ofMillis(step * speed))
                // On a busy computer seconds of a fast film would be over before that thread gets its turn.
                if (speed > 1) letPlaybackHear()
                isSo()
            }
        } catch (e: IllegalStateException) {
            val failed = events.filter { it.kind == EventKindMessage.FAILED }.map { it.message }
            throw AssertionError("${e.message}. It told last: ${snapshots.lastOrNull()}, and of failures: $failed", e)
        }
    }

    /** Waits for another thread, and runs what it hands over. The clock stands still. */
    fun idleUntil(what: String, isSo: () -> Boolean) = waitUntil(what) {
        main.idle()
        isSo()
    }

    fun runUntil(state: PlaybackStateMessage) = runUntil("it is $state") { now.state == state }

    /** Has Media3 make the same mistake of its own twice. The first one only gets it another ExoPlayer. */
    fun failForGood(error: Exception) {
        val next = builds.size + 1
        builds.last().picture.error = error
        runUntil("number $next plays") { builds.size == next && now.playing }
        builds.last().picture.error = error
        runUntil(PlaybackStateMessage.FAILED)
    }

    /** For the end of a test: after a recoverable failure it plays on or says one that isn't, and that is the last word. */
    fun assertFailuresEndWell() {
        val last = events.lastOrNull { it.kind == EventKindMessage.FAILED }
        val isMended = last?.recoverable == true && last.openId == now.openId
        if (isMended && !now.paused && now.state != PlaybackStateMessage.IDLE) {
            runUntil("it plays on, or says that it can't") {
                now.playing || now.state in listOf(PlaybackStateMessage.ENDED, PlaybackStateMessage.FAILED)
            }
        }
        for ((openId, said) in events.groupBy { it.openId }) {
            val final = said.indexOfFirst { it.kind == EventKindMessage.FAILED && it.recoverable == false }
            assertTrue("$openId: $said", final == -1 || final == said.lastIndex)
        }
    }

    /** Runs what is due now. The clock stands still. */
    fun idle() = main.idle()

    /**
     * Lets time pass at once. Only for what the main thread waits for: others may get no turn. But what the player has
     * been told before must have reached it, or a film that was paused plays on through all of that time.
     */
    fun pass(ms: Long) {
        letPlaybackHear()
        main.idleFor(Duration.ofMillis(ms))
    }

    /** Waits until the playback thread has done all that is due by now. */
    private fun letPlaybackHear() {
        val hasHeard = CountDownLatch(1)
        val playback = player.playback?.exo?.playbackLooper?.let(::Handler)
        if (playback?.post(hasHeard::countDown) == true) hasHeard.await(1, TimeUnit.SECONDS)
    }

    /** Whether the main thread has nothing to do for the moment. */
    val isMainIdleNow: Boolean get() = main.isIdle

    /** Whether the main thread has nothing to do, now or later. */
    val isMainIdle: Boolean get() = main.isIdle && main.nextScheduledTaskTime == Duration.ZERO

    companion object {
        private const val NANOS_PER_MS = 1_000_000L

        val PICTURE: Format =
            Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H264).setWidth(1280).setHeight(720).build()
        val SOUND: Format = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AAC)
            .setChannelCount(2).setSampleRate(48_000).build()

        val NO_WISHES = TrackPreferencesMessage(
            audioLanguages = emptyList(),
            subtitleLanguages = emptyList(),
            subtitles = SubtitleSelectionMessage.AUTO,
            avoidCommentary = true,
        )

        private fun playerThreads() = Thread.getAllStackTraces().keys
            .filter { it.isAlive && (it.name == "SkyPlayer playback" || it.name == "SkyPlayer open") }

        /** It starts at [startMs] unless an open says otherwise. */
        fun film(lengthMs: Long, isSeekable: Boolean = true, isLive: Boolean = false, startMs: Long = 0) = FakeTimeline(
            TimelineWindowDefinition.Builder()
                .setDurationUs(Util.msToUs(lengthMs))
                .setDefaultPositionUs(startMs * 1_000)
                .setSeekable(isSeekable)
                .setDynamic(isLive)
                .setLive(isLive)
                .setWindowPositionInFirstPeriodUs(0)
                .build(),
        )
    }
}

/**
 * A decoder of pictures that tells what Media3's own tells (`MediaCodecVideoRenderer`): the first picture
 * after each start and on each new surface, there also while it is paused.
 */
internal class FakePicture(private val happened: (String) -> Unit) : FakeRenderer(C.TRACK_TYPE_VIDEO) {
    private val main = Handler(Looper.getMainLooper())
    lateinit var listener: VideoRendererEventListener
    private var format: Format? = null

    /** What it draws on. Null while it has no surface. */
    @Volatile
    var surface: Surface? = null
        private set
    private var isDrawn = false

    /** How many first pictures it has drawn. */
    @Volatile
    var pictures = 0
        private set

    /** Whether it draws at all. */
    @Volatile
    var draws = true

    /** What it counts since it was last switched on. */
    @Volatile
    var counters = DecoderCounters()
        private set

    /** Whether it takes what it is given and has never anything to show. */
    @Volatile
    var isSilent = false

    /** What becomes of the pictures, where the film has any. */
    enum class Flow { UNCOUNTED, SHOWN, SWALLOWED, REFUSED }

    @Volatile
    var flow = Flow.UNCOUNTED

    /** When each of the counted ones is due, by the player's own clock. */
    val timesMs = CopyOnWriteArrayList<Long>()

    /** Whether it has taken all there is of the picture, long before that is due. */
    @Volatile
    var hasSwallowed = false

    /** Whether it goes on for ever, whatever the length of the film. */
    @Volatile
    var neverEnds = false

    /** What the next look at its input ends with. */
    @Volatile
    var error: Exception? = null

    /** What it says to every format, where that isn't yes. */
    var support: Int? = null

    override fun supportsFormat(format: Format): Int =
        support?.let { RendererCapabilities.create(it) } ?: super.supportsFormat(format)

    /** What it takes to get the decoder, and to let go of it. A decoder may take its time, or hang. */
    @Volatile
    var getsDecoder: () -> Unit = {}

    @Volatile
    var letsGo: () -> Unit = {}

    /** What it takes to change the surface. */
    @Volatile
    var changesSurface: () -> Unit = {}

    override fun onEnabled(joining: Boolean, mayRenderStartOfStream: Boolean) {
        super.onEnabled(joining, mayRenderStartOfStream)
        getsDecoder()
        happened("has the decoder")
        val counters = DecoderCounters().also { counters = it }
        main.post { listener.onVideoEnabled(counters) }
    }

    /** After a seek there is a first one again. */
    override fun onPositionReset(positionUs: Long, joining: Boolean, sampleStreamIsResetToKeyFrame: Boolean) {
        super.onPositionReset(positionUs, joining, sampleStreamIsResetToKeyFrame)
        isDrawn = false
    }

    override fun onFormatChanged(format: Format) {
        this.format = format
        val size = VideoSize(format.width, format.height, format.pixelWidthHeightRatio)
        main.post { listener.onVideoSizeChanged(size) }
    }

    override fun handleMessage(messageType: Int, message: Any?) {
        if (messageType == MSG_SET_VIDEO_OUTPUT) {
            changesSurface()
            surface = message as Surface?
            isDrawn = false
        } else {
            super.handleMessage(messageType, message)
        }
    }

    override fun render(positionUs: Long, elapsedRealtimeUs: Long) {
        error?.let { throw it }
        if (flow == Flow.REFUSED) return
        super.render(positionUs, elapsedRealtimeUs)
        val surface = surface
        if (!draws || isDrawn || surface == null || format == null) return
        isDrawn = true
        val at = SystemClock.elapsedRealtime()
        main.post { listener.onRenderedFirstFrame(surface, at) }
        pictures++
    }

    override fun shouldProcessBuffer(bufferTimeUs: Long, playbackPositionUs: Long): Boolean {
        val isTaken = super.shouldProcessBuffer(bufferTimeUs, playbackPositionUs)
        if (isTaken && flow != Flow.UNCOUNTED) {
            counters.queuedInputBufferCount++
            timesMs += bufferTimeUs / 1_000
            if (flow == Flow.SHOWN) counters.renderedOutputBufferCount++
        }
        return isTaken
    }

    override fun isReady() = !isSilent && super.isReady()

    override fun isEnded() = hasSwallowed || !neverEnds && super.isEnded()

    override fun onRelease() {
        letsGo()
        happened("has let go")
        super.onRelease()
    }
}

/** A decoder of sound. A test tells what Media3's would, by its [listener]. */
internal class FakeSound : FakeRenderer(C.TRACK_TYPE_AUDIO) {
    lateinit var listener: AudioRendererEventListener

    /** What the next look at its input ends with. */
    @Volatile
    var error: Exception? = null

    /** What it says to every format, where that isn't yes. */
    var support: Int? = null

    /** What it counts since it was last switched on. */
    @Volatile
    var counters = DecoderCounters()
        private set

    /** Whether it has sound to decode and never gets ready. */
    @Volatile
    var isSilent = false

    override fun supportsFormat(format: Format): Int =
        support?.let { RendererCapabilities.create(it) } ?: super.supportsFormat(format)

    override fun onEnabled(joining: Boolean, mayRenderStartOfStream: Boolean) {
        super.onEnabled(joining, mayRenderStartOfStream)
        val counters = DecoderCounters().also { counters = it }
        Handler(Looper.getMainLooper()).post { listener.onAudioEnabled(counters) }
    }

    override fun isReady() = !isSilent && super.isReady()

    override fun render(positionUs: Long, elapsedRealtimeUs: Long) {
        error?.let { throw it }
        super.render(positionUs, elapsedRealtimeUs)
    }
}
