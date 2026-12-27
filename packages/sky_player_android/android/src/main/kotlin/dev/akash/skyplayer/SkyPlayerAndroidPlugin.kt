package dev.akash.skyplayer

import android.content.Context
import android.media.AudioManager
import android.util.Log
import dev.akash.skyplayer.decode.OwnDecodersChannel
import dev.akash.skyplayer.net.DiskCacheChannel
import dev.akash.skyplayer.pigeon.BudgetMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FlutterError
import dev.akash.skyplayer.pigeon.MediaMetadataMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.OptionsMessage
import dev.akash.skyplayer.pigeon.SkyPlayerEventApi
import dev.akash.skyplayer.pigeon.SkyPlayerHostApi
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.SubtitleStyleMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.pigeon.VideoFitMessage
import dev.akash.skyplayer.screen.DisplayChannel
import dev.akash.skyplayer.screen.SkyPlayerViewFactory
import dev.akash.skyplayer.subtitles.SideInsets
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding

/**
 * The native end of the bridge: takes Dart's calls to the player each is for, and what the players
 * say back to Dart. Flutter makes every call on the main thread, in the order Dart made it.
 */
class SkyPlayerAndroidPlugin internal constructor(private val toolsFor: (Context) -> Tools) :
    FlutterPlugin, ActivityAware, SkyPlayerHostApi {
    private lateinit var tools: Tools
    private var events: SkyPlayerEventApi? = null
    internal val players = LinkedHashMap<Long, SkyPlayer>()

    /** Whether the app is on the screen. All players hear of it. */
    private val stage: Stage = Stage(isTv = { isTv(tools.context) }) { isOnScreen ->
        val hasOthersSound = isOnScreen && hasOthersSound()
        for (player in players.values) player.setOnScreen(isOnScreen, hasOthersSound, stage.isOff)
    }
    private var signs: AppSigns? = null
    private var diskCache: DiskCacheChannel? = null
    private var decoders: OwnDecodersChannel? = null
    private var display: DisplayChannel? = null

    /** Flutter makes it with this one. */
    constructor() : this({ Tools(it) })

    /** Counts on over a restart: a message for a player that is gone must never find another. */
    private var lastId = 0L

    private val lifecycle = object : FlutterEngine.EngineLifecycleListener {
        // Dart starts anew after a hot restart, and knows none of these players.
        override fun onPreEngineRestart() = releaseAll()

        override fun onEngineWillDestroy() = Unit
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        tools = toolsFor(binding.applicationContext)
        signs = AppSigns(binding.applicationContext, stage) { level -> players.values.forEach { it.trim(level) } }
        events = SkyPlayerEventApi(binding.binaryMessenger)
        SkyPlayerHostApi.setUp(binding.binaryMessenger, this)
        diskCache = DiskCacheChannel(binding.applicationContext, tools.kept, binding.binaryMessenger)
        decoders = OwnDecodersChannel(binding.binaryMessenger)
        display = DisplayChannel(binding.applicationContext, binding.binaryMessenger)
        binding.platformViewRegistry
            .registerViewFactory(SkyPlayerViewFactory.VIEW_TYPE, SkyPlayerViewFactory { players[it]?.screen })
        @Suppress("DEPRECATION") // Nothing else tells of a hot restart.
        binding.flutterEngine.addEngineLifecycleListener(lifecycle)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        @Suppress("DEPRECATION")
        binding.flutterEngine.removeEngineLifecycleListener(lifecycle)
        SkyPlayerHostApi.setUp(binding.binaryMessenger, null)
        diskCache?.close()
        diskCache = null
        decoders?.close()
        decoders = null
        display?.close()
        display = null
        signs?.close()
        signs = null
        releaseAll()
        events = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        // A display mode is the wish of an activity's window.
        tools.display.attach(binding.activity)
        tools.sessions.attach(binding.activity)
        signs?.attach(binding.activity)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = detach(comesBack = true)

    override fun onDetachedFromActivity() = detach(comesBack = false)

    private fun detach(comesBack: Boolean) {
        tools.display.detach(comesBack)
        tools.sessions.detach()
        signs?.detach(comesBack)
    }

    /** Whether another app is to be heard at the moment, or somebody is on the phone. */
    private fun hasOthersSound(): Boolean {
        val audio = tools.context.getSystemService(AudioManager::class.java)
        return audio.mode != AudioManager.MODE_NORMAL || audio.isMusicActive && players.values.none { it.isHeard }
    }

    /**
     * Lets go of every player, and of what the last one has left. One that fails must not keep the
     * others from it, nor cut off what Flutter still has to do for its restart or its end.
     */
    private fun releaseAll() {
        for ((id, player) in players) {
            try {
                player.release()
            } catch (e: Throwable) {
                val fault = withoutWords(e)
                Log.e(TAG, "Player $id didn't let go: ${fault.message}\n${fault.details}")
            }
        }
        players.clear()
        tools.kept.forget()
    }

    /** Has the player [id] do [work]. */
    private inline fun <T> on(id: Long, work: SkyPlayer.() -> T): T {
        val player = players[id] ?: throw FlutterError("no-player", "There is no player $id")
        return withoutWords { player.work() }
    }

    /**
     * Has the player [id] do [work], which answers later. [callback] gets one answer whatever
     * happens: that of [work], what it throws, or [otherwise] if the player lets go before it.
     */
    private inline fun <T> on(
        id: Long,
        otherwise: T,
        noinline callback: (Result<T>) -> Unit,
        work: SkyPlayer.(answer: (Result<T>) -> Unit) -> Unit,
    ) {
        var answer = callback
        try {
            on(id) {
                answer = answers.once(otherwise, callback)
                work(answer)
            }
        } catch (e: FlutterError) {
            answer(Result.failure(e))
        }
    }

    override fun create(): Long = withoutWords {
        val id = ++lastId
        // Nothing may come from a player, said or posted, before Dart's first call for it. It may
        // reach Dart before the answer that tells the id, and Dart drops what is for a player it
        // doesn't know.
        players[id] = SkyPlayer(tools, Sink(id), stage.isOnScreen)
            .apply { if (stage.isOff) setOnScreen(isOnScreen = false, isOff = true) }
        id
    }

    override fun dispose(playerId: Long) = on(playerId) {
        players.remove(playerId)
        release()
    }

    override fun capabilities(playerId: Long) = on(playerId) { capabilities() }

    /** One path plays every source, so the answer is the same for all. */
    override fun capabilitiesFor(playerId: Long, source: SourceMessage) = capabilities(playerId)

    override fun configure(playerId: Long, options: OptionsMessage) = on(playerId) { configure(options) }

    override fun open(playerId: Long, request: OpenRequest) = on(playerId) { open(request) }

    override fun preload(playerId: Long, source: SourceMessage, budget: BudgetMessage) =
        on(playerId) { preload(source, budget) }

    override fun stop(playerId: Long) = on(playerId) { stop() }

    override fun play(playerId: Long) = on(playerId) { play() }

    override fun pause(playerId: Long) = on(playerId) { pause() }

    override fun seekTo(playerId: Long, seekId: Long, positionMs: Long, keyframe: Boolean) =
        on(playerId) { seekTo(seekId, positionMs, keyframe) }

    override fun seekToLiveEdge(playerId: Long) = on(playerId) { seekToLiveEdge() }

    override fun setScrubbing(playerId: Long, active: Boolean) = on(playerId) { setScrubbing(active) }

    override fun seekPreview(
        playerId: Long,
        positionMs: Long,
        maxWidth: Long,
        callback: (Result<ByteArray?>) -> Unit,
    ) = on(playerId, null, callback) { answer -> seekPreview(positionMs, maxWidth, answer) }

    override fun goOnFrom(
        playerId: Long,
        source: SourceMessage,
        callback: (Result<Boolean>) -> Unit,
    ) = on(playerId, false, callback) { answer -> goOnFrom(source) { answer(Result.success(it)) } }

    override fun setRate(playerId: Long, rate: Double) = on(playerId) { setRate(rate) }

    override fun setVolume(playerId: Long, volume: Double) = on(playerId) { setVolume(volume) }

    override fun selectTrack(playerId: Long, type: TrackTypeMessage, id: String) =
        on(playerId) { selectTrack(type, id) }

    override fun addSubtitle(
        playerId: Long,
        subtitle: SubtitleMessage,
        callback: (Result<Boolean>) -> Unit,
    ) = on(playerId, false, callback) { answer -> addSubtitle(subtitle, answer) }

    override fun setSubtitleStyle(playerId: Long, style: SubtitleStyleMessage) =
        on(playerId) { setSubtitleStyle(style) }

    override fun setSubtitleInsets(playerId: Long, bottomFraction: Double, leftFraction: Double, rightFraction: Double) =
        on(playerId) { setSubtitleInsets(bottomFraction, SideInsets(leftFraction, rightFraction)) }

    override fun setSubtitleEncoding(playerId: Long, charset: String?) =
        on(playerId) { setSubtitleEncoding(charset) }

    override fun setVideoFit(playerId: Long, fit: VideoFitMessage) = on(playerId) { setVideoFit(fit) }

    override fun setVideoTransform(playerId: Long, scale: Double, panX: Double, panY: Double) =
        on(playerId) { setVideoTransform(scale, panX, panY) }

    override fun setBackgroundPlayback(playerId: Long, enabled: Boolean) =
        on(playerId) { setBackgroundPlayback(enabled) }

    override fun setMediaMetadata(playerId: Long, metadata: MediaMetadataMessage?) =
        on(playerId) { setMediaMetadata(metadata) }

    override fun stats(playerId: Long) = on(playerId) { stats() }

    // The capabilities say no to the rest, so Dart sends only what switches it off.

    override fun setDelays(playerId: Long, audioMs: Long, subtitleMs: Long) =
        on(playerId) { setSubtitleDelay(subtitleMs) }

    override fun frameStep(playerId: Long, backward: Boolean) = on(playerId) {}

    override fun selectSecondarySubtitle(playerId: Long, id: String?) = on(playerId) {}

    override fun enterPictureInPicture(playerId: Long, callback: (Result<Boolean>) -> Unit) =
        on(playerId, false, callback) { answer -> answer(Result.success(false)) }

    override fun setAutoPip(playerId: Long, enabled: Boolean) = on(playerId) {}

    /** Sends what the player [id] says. */
    private inner class Sink(private val id: Long) : SkyPlayerSink {
        override fun snapshot(message: SnapshotMessage) {
            events?.onSnapshot(id, message) { it.orLog("a snapshot") }
        }

        override fun event(message: EventMessage) {
            events?.onEvent(id, message) { it.orLog(message.kind.name) }
        }

        /**
         * Dart refuses a message that lacks what its kind needs, and nothing else tells of it. Why
         * it did stays out of the log, since that may hold an address.
         */
        private fun Result<Unit>.orLog(what: String) {
            if (isFailure) Log.e(TAG, "Player $id: Dart didn't take $what")
        }
    }

    private companion object {
        const val TAG = "SkyPlayer"
    }
}
