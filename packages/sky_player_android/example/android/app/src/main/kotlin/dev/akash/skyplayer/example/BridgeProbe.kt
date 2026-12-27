package dev.akash.skyplayer.example

import android.os.Handler
import android.os.Looper
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SkyPlayerEventApi
import dev.akash.skyplayer.pigeon.SkyPlayerHostApi
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.StatsMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import io.flutter.plugin.common.BinaryMessenger

// Two stand-ins for the engine's native side, each on a bridge of its own. With
// them bridge_order_test.dart finds out in which order Dart hears what the
// native side says and what it answers. What they don't do themselves the real
// plugin does.

private fun snapshot(
    openId: Long = 0,
    seekId: Long = 0,
    state: PlaybackStateMessage = PlaybackStateMessage.OPENING,
    positionMs: Long = 0,
    durationMs: Long = 0,
    tick: Long? = null,
    source: Long? = null,
    route: String = "probe",
) = SnapshotMessage(
    openId = openId,
    seekId = seekId,
    state = state,
    paused = false,
    positionMs = positionMs,
    playing = false,
    rate = 1.0,
    durationMs = durationMs,
    bufferedMs = 0,
    isSeekable = durationMs > 0,
    isLive = false,
    atLiveEdge = false,
    volume = 1.0,
    route = route,
    videoWidth = tick,
    videoHeight = source,
)

private fun sizeChanged(openId: Long, tick: Long, source: Long) = EventMessage(
    openId = openId,
    kind = EventKindMessage.VIDEO_SIZE_CHANGED,
    width = tick,
    height = source,
)

/**
 * Says something at each moment the native side can: inside a call, right after its answer, and
 * from the main thread's queue. A snapshot's route names the moment, its `openId` the call.
 */
internal class MomentsProbe(messenger: BinaryMessenger, private val plugin: SkyPlayerHostApi) :
    SkyPlayerHostApi by plugin {
    private val events = SkyPlayerEventApi(messenger, NAME)

    // A plain one, as the engine's own handlers are.
    private val main = Handler(Looper.getMainLooper())

    init {
        SkyPlayerHostApi.setUp(messenger, this, NAME)
    }

    private fun say(playerId: Long, moment: String, call: Long) =
        events.onSnapshot(playerId, snapshot(openId = call, route = moment)) {}

    override fun create() = plugin.create().also { say(it, "inside", 0) }

    override fun open(playerId: Long, request: OpenRequest) = insideAndPosted(playerId, request.openId)

    override fun seekTo(playerId: Long, seekId: Long, positionMs: Long, keyframe: Boolean) =
        insideAndPosted(playerId, seekId)

    private fun insideAndPosted(playerId: Long, call: Long) {
        say(playerId, "inside", call)
        main.post { say(playerId, "posted", call) }
    }

    override fun addSubtitle(
        playerId: Long,
        subtitle: SubtitleMessage,
        callback: (Result<Boolean>) -> Unit,
    ) {
        val call = subtitle.uri.toLong()
        say(playerId, "inside", call)
        main.post { say(playerId, "posted", call) }
        callback(Result.success(true))
        say(playerId, "after", call)
    }

    /** Many messages in one go, over both channels in turn. */
    override fun stop(playerId: Long) {
        for (tick in 1L..10L) {
            if (tick % 2 == 1L) {
                events.onSnapshot(playerId, snapshot(tick = tick)) {}
            } else {
                events.onEvent(playerId, sizeChanged(0, tick, 0)) {}
            }
        }
    }

    private companion object {
        const val NAME = "moments"
    }
}

/**
 * Players that never stop talking. So there is always something on its way to Dart from before it
 * asked for something else.
 *
 * Each snapshot, and the event that follows it, names its turn as the picture's width and the
 * source it is about as the height. The test gets a copy of all of it ahead of the engine, to see
 * what the engine had to drop.
 */
internal class RestlessProbe(messenger: BinaryMessenger, private val plugin: SkyPlayerHostApi) :
    SkyPlayerHostApi by plugin {
    private val toEngine = SkyPlayerEventApi(messenger)
    private val toTest = SkyPlayerEventApi(messenger, NAME)
    private val main = Handler(Looper.getMainLooper())
    private val players = HashMap<Long, Player>()

    init {
        SkyPlayerHostApi.setUp(messenger, this, NAME)
    }

    override fun create() = plugin.create().also { players[it] = Player(it) }

    override fun dispose(playerId: Long) {
        players.remove(playerId)?.let(main::removeCallbacks)
        plugin.dispose(playerId)
    }

    private fun player(id: Long, call: String) = players.getValue(id).also { it.calls += call }

    override fun open(playerId: Long, request: OpenRequest) =
        player(playerId, "open").open(request.openId, request.source.uri.substringAfterLast('/').toLong())

    override fun seekTo(playerId: Long, seekId: Long, positionMs: Long, keyframe: Boolean) =
        player(playerId, "seekTo $positionMs").seekTo(seekId, positionMs)

    override fun play(playerId: Long) {
        player(playerId, "play")
    }

    override fun pause(playerId: Long) {
        player(playerId, "pause")
    }

    override fun setRate(playerId: Long, rate: Double) {
        player(playerId, "setRate $rate")
    }

    override fun setVolume(playerId: Long, volume: Double) {
        player(playerId, "setVolume $volume")
    }

    /** The calls that came since the last time. */
    override fun stats(playerId: Long): StatsMessage {
        val calls = players.getValue(playerId).calls
        val extra = mapOf("calls" to calls.joinToString())
        calls.clear()
        return StatsMessage(droppedFrames = 0, route = "probe", extra = extra)
    }

    private inner class Player(private val id: Long) : Runnable {
        val calls = ArrayList<String>()
        private var openId = 0L
        private var seekId = 0L
        private var source = 0L
        private var tick = 0L
        private var state = PlaybackStateMessage.IDLE
        private var positionMs = 0L

        fun open(openId: Long, source: Long) {
            this.openId = openId
            this.source = source
            state = PlaybackStateMessage.OPENING
            positionMs = 0
            say()
            goOn()
        }

        fun seekTo(seekId: Long, positionMs: Long) {
            this.seekId = seekId
            this.positionMs = positionMs
            state = PlaybackStateMessage.BUFFERING
            say()
            goOn()
        }

        private fun goOn() {
            main.removeCallbacks(this)
            main.postDelayed(this, EVERY_MS)
        }

        override fun run() {
            positionMs = minOf(positionMs + EVERY_MS, DURATION_MS)
            state = if (positionMs == DURATION_MS) PlaybackStateMessage.ENDED else PlaybackStateMessage.READY
            say()
            if (state != PlaybackStateMessage.ENDED) goOn()
        }

        private fun say() {
            tick++
            val where = snapshot(openId, seekId, state, positionMs, DURATION_MS, tick, source)
            val event = sizeChanged(openId, tick, source)
            toTest.onSnapshot(id, where) {}
            toEngine.onSnapshot(id, where) {}
            toTest.onEvent(id, event) {}
            toEngine.onEvent(id, event) {}
        }
    }

    private companion object {
        const val NAME = "restless"
        const val EVERY_MS = 4L
        const val DURATION_MS = 3_600_000L
    }
}
