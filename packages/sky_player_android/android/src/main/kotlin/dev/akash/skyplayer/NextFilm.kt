package dev.akash.skyplayer

import android.app.ActivityManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.BaseRenderer
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import dev.akash.skyplayer.buffer.ByteBudget
import dev.akash.skyplayer.buffer.OpenBuffers
import dev.akash.skyplayer.buffer.byteBudgetOf
import dev.akash.skyplayer.buffer.heapToShare
import dev.akash.skyplayer.decode.decoderPlanOf
import dev.akash.skyplayer.net.DohServer
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.net.isLoopback
import dev.akash.skyplayer.net.isWebAddress
import dev.akash.skyplayer.net.toSource
import dev.akash.skyplayer.pigeon.BudgetMessage
import dev.akash.skyplayer.pigeon.DrmSchemeMessage
import dev.akash.skyplayer.pigeon.OptionsMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.TrackPreferencesMessage
import dev.akash.skyplayer.tracks.OpenTracks
import java.io.IOException
import kotlin.concurrent.thread

private const val TAG = "SkyPlayer"

/** Whether the disk cache would keep [source], and an open of it find it there. */
internal fun canBeReadied(source: SourceMessage, budget: BudgetMessage): Boolean =
    source.kind == SourceKindMessage.REMOTE && budget.diskCacheBytes > 0 && source.isLiveHint != true &&
        source.drm == DrmSchemeMessage.NONE && source.clearKeys.isEmpty() &&
        isWebAddress(source.uri) && !isLoopback(source.uri)

/**
 * All that a way to a source is made of. One that is ready serves only an open that would make the same: with another
 * resolver, licence header or disk cache it would do what the viewer or the app doesn't want any more.
 */
internal data class Way(val source: SourceMessage, val doh: DohServer?, val diskCacheBytes: Long) {
    constructor(source: SourceMessage, budget: BudgetMessage, options: OptionsMessage?) : this(
        // It is told of each subtitle on its own.
        source.copy(subtitles = emptyList()),
        DohServer.of(options?.dohUrl, options?.dohAddresses.orEmpty()),
        budget.diskCacheBytes,
    )
}

/**
 * The next film, got ready beside the one that plays: its first half minute goes to the disk cache, by the very
 * requests that its own open will make. For that a second ExoPlayer loads it that never plays and has no decoder.
 *
 * It takes nothing from the film that plays, and loads only while that [canSpare] the link. Whatever goes wrong ends
 * it without a word: the open finds out by itself. All of it is for the main thread.
 */
internal class NextFilm(
    private val source: SourceMessage,
    private val budget: BudgetMessage,
    private val preferences: TrackPreferencesMessage,
    private val options: OptionsMessage?,
    private val tools: Tools,
    private val canSpare: () -> Boolean,
) : Player.Listener {
    private val main = Handler(Looper.getMainLooper())
    private val look = Runnable(::looks)
    private val way = Way(source, budget, options)

    @Volatile
    private var isOver = false

    /** Null until the way to the source is ready. */
    private var network: SourceNetwork? = null
    private var buffers: OpenBuffers? = null

    /** Null while the film that plays needs the link, and once all is there. */
    private var exo: ExoPlayer? = null

    /** At how many looks in a row that film has needed the link. */
    private var needed = 0

    fun begin() {
        thread(name = "SkyPlayer next") {
            if (isOver) return@thread
            val network = runCatching {
                tools.openNetwork(source.toSource(), way.doh, way.diskCacheBytes)
            }
            val bytes = byteBudgetOf(budget.forTheStart(), heapToShare(tools.context), memory().totalMem)
            main.post { connected(network.getOrNull(), bytes) }
        }
    }

    private fun connected(network: SourceNetwork?, bytes: ByteBudget) {
        if (isOver || network == null) {
            network?.close()
            return
        }
        this.network = network
        buffers = OpenBuffers(tools.context, bytes)
        looks()
    }

    /**
     * Looks now and then whether the film can still spare the link, until all is there. A load that rests keeps its
     * connection, and there are hosts that give a viewer only one. So where the film needs the link for longer than a
     * moment, all of this one's loading ends. Later it goes on from what the disk has.
     */
    private fun looks() {
        val buffers = buffers ?: return
        val mayLoad = canSpare()
        needed = if (mayLoad) 0 else needed + 1
        buffers.rest(!mayLoad)
        val exo = exo
        when {
            exo == null -> if (mayLoad) build(buffers)
            buffers.isFull || exo.isAllThere -> return hasEnough()
            needed > 1 -> leave()
        }
        if (!isOver) main.postDelayed(look, LOOK_MS)
    }

    private val ExoPlayer.isAllThere get() = duration != C.TIME_UNSET && bufferedPosition >= duration

    private fun build(buffers: OpenBuffers) {
        val network = network ?: return
        if (memory().lowMemory) return end()
        try {
            // The viewer's languages, and what the device can play: it has to be what the open will choose.
            val needs = BuildNeeds(decoderPlanOf(options, isTv = false), buffers.next(), OpenTracks(preferences))
            val parts = tools.newParts(needs)
            val exo = ExoPlayer.Builder(tools.context, onlyLoading(parts.renderers))
                .setLoadControl(parts.loadControl)
                .setTrackSelector(parts.trackSelector)
                .setReleaseTimeoutMs(0)
                .setStuckBufferingDetectionTimeoutMs(Int.MAX_VALUE)
                .setUsePlatformDiagnostics(false)
                .build()
            this.exo = exo
            exo.addListener(this)
            exo.addAnalyticsListener(loads)
            exo.setMediaSource(parts.around(SourceFactory(source.toSource(), network).create()))
            exo.prepare()
        } catch (e: Exception) {
            fail(e)
        } catch (e: LinkageError) {
            fail(e)
        } catch (e: OutOfMemoryError) {
            fail(e)
        }
    }

    override fun onTimelineChanged(timeline: Timeline, reason: Int) {
        val exo = exo ?: return
        if (exo.knowsSource && exo.isCurrentMediaItemLive) end()
    }

    override fun onPlayerError(error: PlaybackException) = fail(error)

    /** What a load ends with. Media3 tells its player of that only once it needs what is missing: this one never does. */
    private val loads = object : AnalyticsListener {
        override fun onLoadError(
            eventTime: AnalyticsListener.EventTime,
            loadEventInfo: LoadEventInfo,
            mediaLoadData: MediaLoadData,
            error: IOException,
            wasCanceled: Boolean,
        ) = fail(error)
    }

    /** Its words stay here: they may hold an address. */
    private fun fail(e: Throwable) {
        Log.i(TAG, "The next film can't be got ready: ${e.javaClass.name}")
        end()
    }

    /** The way to the source stays for the open, with the cookies that it has got. */
    private fun hasEnough() {
        Log.d(TAG, "The next film is ready")
        letGo()
    }

    /** What an open that needs the way [wanted] can go on with, or null. It has to close that. Here all is over. */
    fun takeOver(wanted: Way): SourceNetwork? {
        val isSame = wanted == way
        val taken = network.takeIf { isSame }
        if (isSame) network = null
        end()
        return taken
    }

    /** Lets go of everything. What is on the disk stays there. */
    fun end() {
        isOver = true
        letGo()
        network?.close()
        network = null
    }

    private fun leave() {
        exo?.run {
            removeListener(this@NextFilm)
            removeAnalyticsListener(loads)
            release()
        }
        exo = null
    }

    private fun letGo() {
        main.removeCallbacks(look)
        leave()
        buffers?.close()
        buffers = null
    }

    private fun memory() = ActivityManager.MemoryInfo().also {
        tools.context.getSystemService(ActivityManager::class.java).getMemoryInfo(it)
    }

    private companion object {
        const val LOOK_MS = 500L

        /** With so much on the disk a film starts at once, and what follows has the time to come. */
        const val START_MS = 30_000L
        const val START_BYTES = 16L shl 20

        fun BudgetMessage.forTheStart() = copy(
            maxBytes = minOf(maxBytes, START_BYTES),
            minBufferMs = START_MS,
            maxBufferMs = START_MS,
            backBufferMs = 0,
        )

        /** What [renderers] makes, but nothing of it ever gets a decoder. */
        fun onlyLoading(renderers: RenderersFactory) = RenderersFactory { handler, video, audio, text, metadata ->
            val made = renderers.createRenderers(handler, video, audio, text, metadata)
            Array(made.size) { Stand(made[it]) }
        }
    }
}

/** Answers for [real] what that can play, so that the same tracks are chosen, and does nothing with them. */
private class Stand(private val real: Renderer) : BaseRenderer(real.trackType) {
    override fun getName(): String = real.name

    override fun supportsFormat(format: Format): Int = real.capabilities.supportsFormat(format)

    override fun supportsMixedMimeTypeAdaptation(): Int = real.capabilities.supportsMixedMimeTypeAdaptation()

    override fun onInit() = real.init(index, playerId, clock)

    override fun render(positionUs: Long, elapsedRealtimeUs: Long) = Unit

    override fun isReady() = true

    override fun isEnded() = false

    override fun onRelease() = real.release()
}
