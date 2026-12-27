package dev.akash.skyplayer.errors

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.test.utils.FakeRenderer
import dev.akash.skyplayer.Alarms
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.store.StoredFilm
import dev.akash.skyplayer.net.waitUntil
import java.time.Duration
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okio.Buffer
import org.junit.rules.ExternalResource
import org.robolectric.Shadows.shadowOf

/** How much faster than the real one the clock of these tests goes, at most. */
private const val STEP_MS = 20L

/** As the engine's own: text never holds up the film. */
internal class FakeText : FakeRenderer(C.TRACK_TYPE_TEXT) {
    override fun isReady() = true
    override fun isEnded() = true
}

/**
 * Media3's own player and loaders over our network and a real server, with the outage told as the player
 * tells it. Its clock runs about twenty times as fast as the real one. The one that a file's loader waits
 * by can't, so [TIMES] has its numbers for that divided by as much.
 */
internal class ErrorBench(private val net: NetworkBench) : ExternalResource() {
    private val main = shadowOf(Looper.getMainLooper())
    val origin: Origin get() = net.origin

    lateinit var outage: Outage
    lateinit var network: SourceNetwork
    lateinit var sources: SourceFactory
    lateinit var exo: ExoPlayer
    private lateinit var timer: OutageTimer
    private var isOpen = false

    @Volatile
    private var ready = CountDownLatch(1)
    var renderers = emptyList<FakeRenderer>()

    /** Where more of the film is kept than Media3 holds, for the next open. */
    var newFilm: () -> StoredFilm? = { null }
    private var film: StoredFilm? = null

    /** What the next ExoPlayer is built from, where that matters. */
    var newRenderers = { listOf(FakeRenderer(C.TRACK_TYPE_VIDEO), FakeRenderer(C.TRACK_TYPE_AUDIO)) }
    var newLoadControl: () -> LoadControl = { DefaultLoadControl() }

    /** What the outage's timer said. */
    val told = mutableListOf<String>()

    /** What stopped the player, in order. */
    val errors = mutableListOf<PlaybackException>()
    val states = mutableListOf<Int>()

    override fun after() {
        if (isOpen) close()
    }

    /** What the player does with an open. */
    fun open(
        path: String,
        kind: StreamKind = StreamKind.FILE,
        diskCacheBytes: Long = 0,
        isLiveHint: Boolean? = null,
        times: OutageTimes = OutageTimes(),
        startMs: Long = C.TIME_UNSET,
    ) {
        val source = sourceOf(origin.at(path), kind, isLiveHint = isLiveHint)
        network = net.open(source, diskCacheBytes = diskCacheBytes)
        outage = Outage(isTorrent = false, SystemClock::elapsedRealtime, times)
        film = newFilm()
        network.film = film
        sources = SourceFactory(source, network, outage = outage)
        val handler = Handler(Looper.getMainLooper())
        val later = object : Alarms {
            override fun later(delayMs: Long, what: Runnable) {
                handler.postDelayed(what, delayMs)
            }

            override fun cancel(what: Runnable) = handler.removeCallbacks(what)
        }
        timer = OutageTimer(outage, later, { exo.totalBufferedDuration + (film?.aheadMs ?: 0) }, { told += it.told() }, { told += "over" })
        isOpen = true
        ready = CountDownLatch(1)
        build(startMs)
    }

    /** Another ExoPlayer in the same open. */
    fun build(startMs: Long = C.TIME_UNSET) {
        renderers = newRenderers()
        exo = ExoPlayer.Builder(net.context)
            .setRenderersFactory(RenderersFactory { _, _, _, _, _ -> renderers.toTypedArray<Renderer>() })
            .setLoadControl(newLoadControl())
            .setStuckBufferingDetectionTimeoutMs(Int.MAX_VALUE)
            .build()
        exo.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(playbackState: Int) {
                states += playbackState
                outage.pictures(playbackState == Player.STATE_READY)
                if (playbackState == Player.STATE_READY) ready.countDown()
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = outage.wanted(playWhenReady)

            override fun onTimelineChanged(timeline: Timeline, reason: Int) {
                val isKnown = !timeline.isEmpty && !timeline.getWindow(0, Timeline.Window()).isPlaceholder
                if (isKnown) network.timeline(exo.isCurrentMediaItemLive)
            }

            override fun onPlayerError(error: PlaybackException) {
                errors += error
            }
        })
        exo.setMediaSource(sources.create(), startMs)
        exo.playWhenReady = true
        exo.prepare()
    }

    fun close() {
        isOpen = false
        timer.end()
        outage.close()
        exo.release()
        film?.close()
        network.close()
    }

    /** Lets the player run until something [isSo]. */
    fun runUntil(what: String, isSo: () -> Boolean) = try {
        waitUntil(what) {
            main.idleFor(Duration.ofMillis(STEP_MS))
            isSo()
        }
    } catch (e: IllegalStateException) {
        throw AssertionError("${e.message}. States $states, errors ${errors.map { it.causes().toList() }}, told $told", e)
    }

    fun runUntilReady() = runUntil("it plays") { exo.playbackState == Player.STATE_READY }

    /** For the server: holds an answer back until something plays. */
    fun <T> onceItPlays(answer: () -> T): T {
        ready.await(10, TimeUnit.SECONDS)
        return answer()
    }

    fun runUntilEnded() = runUntil("it is over") { exo.playbackState == Player.STATE_ENDED }

    fun runUntilError(): PlaybackException {
        val before = errors.size
        runUntil("an error stops it") { errors.size > before }
        return errors.last()
    }

    fun runFor(ms: Long) {
        val end = SystemClock.elapsedRealtime() + ms
        runUntil("$ms ms are over") { SystemClock.elapsedRealtime() >= end }
    }

    /** A refusal is told at once, and all else when the picture stands. */
    private fun Failure.told() = if (isRefusal) "refused" else "stands"

    companion object {
        /** As in the app, where the wait is on the loading thread's own clock. */
        val TIMES = times()

        /** The same for a stream, of which only the loads that a server refuses wait by the real clock. */
        val STREAM_TIMES = OutageTimes(
            refusedMs = TIMES.refusedMs,
            refusedShortMs = TIMES.refusedShortMs,
            refusedLongMs = TIMES.refusedLongMs,
        )

        fun times(restBytes: Long = OutageTimes().restBytes) = OutageTimes(
            firstMs = 1_000 / STEP_MS,
            againMs = OutageTimes().againMs.map { it / STEP_MS },
            busyMs = OutageTimes().busyMs.map { it / STEP_MS },
            answerMs = OutageTimes().answerMs.map { it / STEP_MS },
            refusedMs = OutageTimes().refusedMs.map { it / STEP_MS },
            refusedShortMs = OutageTimes().refusedShortMs / STEP_MS,
            refusedLongMs = OutageTimes().refusedLongMs / STEP_MS,
            standingMs = OutageTimes().standingMs / STEP_MS,
            endedMs = OutageTimes().endedMs.map { it / STEP_MS },
            restBytes = restBytes,
        )

        fun status(code: Int) = MockResponse(code = code)

        /** So slow that a film plays long before all of it is there: so many [bytes] in ten milliseconds. */
        fun MockResponse.Builder.slowly(bytes: Long = 100) = throttleBody(bytes, 10, TimeUnit.MILLISECONDS)

        fun page(code: Int = 200) = MockResponse.Builder().code(code).addHeader("Content-Type", "text/html")
            .body("<!DOCTYPE html><html><head><title>Sorry</title></head><body>${"x".repeat(3_000)}</body></html>")
            .build()

        /**
         * The part that is asked for, of which only what lies before [end] comes, as [slowly] as [pace] says, and
         * then the connection breaks.
         */
        fun brokenAt(end: Int, bytes: ByteArray, request: RecordedRequest, pace: Long = 100): MockResponse {
            val whole = Origin.part(bytes, request)
            val from = request.headers["Range"]?.removePrefix("bytes=")?.substringBefore('-')?.toInt() ?: 0
            return whole.body(Buffer().write(bytes, from, end - from))
                .setHeader("Content-Length", bytes.size - from)
                .addHeader("Connection", "close")
                .onResponseEnd(SocketEffect.ShutdownConnection)
                .slowly(pace)
                .build()
        }
    }
}
