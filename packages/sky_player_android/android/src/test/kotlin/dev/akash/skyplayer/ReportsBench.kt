package dev.akash.skyplayer

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import androidx.media3.common.TrackGroup
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.dash.manifest.DashManifest
import androidx.media3.exoplayer.hls.HlsManifest
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParser
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import androidx.media3.test.utils.StubExoPlayer
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage

/** A main thread whose time a test moves by hand. */
internal class HandClock : MainClock {
    private class Due(val atMs: Long, val what: Runnable)

    private val waiting = mutableListOf<Due>()
    override var nowMs = 1_000_000L
        private set

    /** Whether anything is still to come by itself. */
    val isWaiting: Boolean get() = waiting.isNotEmpty()

    /** How often something came due. */
    var turns = 0
        private set

    override fun later(delayMs: Long, what: Runnable) {
        waiting += Due(nowMs + delayMs, what)
    }

    override fun cancel(what: Runnable) {
        waiting.removeAll { it.what === what }
    }

    /** Lets [ms] pass, and what is due in them happen in its time. */
    fun pass(ms: Long) {
        val end = nowMs + ms
        val last = turns + 1_000 + ms
        while (true) {
            val next = waiting.filter { it.atMs <= end }.minByOrNull { it.atMs } ?: break
            check(++turns < last) { "It never rests" }
            waiting -= next
            nowMs = maxOf(nowMs, next.atMs)
            next.what.run()
        }
        nowMs = end
    }

    /** The main thread is busy for [ms]: what comes due waits until [pass]. After each [afterMs] of it [happens]. */
    fun busy(ms: Long, vararg afterMs: Long, happens: () -> Unit) {
        val began = nowMs
        for (each in afterMs) {
            nowMs = began + each
            happens()
        }
        nowMs = began + ms
    }
}

/** What Dart was told and when, and where its own clock has got to with that. */
internal class Heard(private val nowMs: () -> Long) : SkyPlayerSink {
    /** Snapshots and events, in order. */
    val all = mutableListOf<Any>()

    /** When each snapshot came. */
    val times = mutableListOf<Long>()
    val snapshots get() = all.filterIsInstance<SnapshotMessage>()
    val events get() = all.filterIsInstance<EventMessage>()

    /** The last snapshot. */
    val now get() = snapshots.last()

    /** Where Dart takes it to be: between two snapshots it runs the clock on at the rate. */
    val positionMs: Long
        get() = now.run { if (playing) positionMs + ((nowMs() - times.last()) * rate).toLong() else positionMs }

    /** Whether Dart's clock is right, as far as anybody can see. */
    fun isAt(ms: Long) = kotlin.math.abs(positionMs - ms) <= 120

    /**
     * How far a snapshot moved Dart's clock back or on at most, while nobody had asked for it. Until it has
     * opened nobody knows where a channel begins.
     */
    var setBackMs = 0L
        private set
    var setOnMs = 0L
        private set

    override fun snapshot(message: SnapshotMessage) {
        val before = snapshots.lastOrNull()?.takeIf { it.openId == message.openId && it.seekId == message.seekId }
        if (before != null && before.state != PlaybackStateMessage.OPENING) {
            val moved = message.positionMs - positionMs
            setBackMs = maxOf(setBackMs, -moved)
            setOnMs = maxOf(setOnMs, moved)
        }
        times += nowMs()
        all += message
    }

    override fun event(message: EventMessage) {
        all += message
    }

    /** What comes while [happens] does. */
    fun during(happens: () -> Unit): List<Any> {
        val before = all.size
        happens()
        return all.drop(before)
    }
}

/** What the player knows and its ExoPlayer doesn't. */
internal class Surroundings : Around {
    override var plays = true
    override var rate = 1.0
    override var volume = 1.0
    override var hasView = true
    override var isInBackground = false
    override var isHeld = false
}

/**
 * An ExoPlayer that stands as a test says. It calls its listeners as Media3's does: of a seek at once,
 * and of everything that changed when the main thread's turn is over.
 */
internal class ScriptedExo(private val time: HandClock) : StubExoPlayer() {
    private val listeners = mutableListOf<Player.Listener>()
    private val analysts = mutableListOf<AnalyticsListener>()

    var state = STATE_IDLE
    var wanted = true
    var suppression = PLAYBACK_SUPPRESSION_REASON_NONE
    var speed = 1f
    var loads = false
    var bufferedMs = 0L
    var timeline: Timeline = Timeline.EMPTY
    var tracks: Tracks = tracksOf(PICTURE, SOUND)
    var size: VideoSize = VideoSize.UNKNOWN
    var picture: Format? = null

    /** Whether the sound's clock runs, and how fast. What was decoded before a new speed still has the old one. */
    var soundRuns = true
    var soundSpeed = 1f

    /** How often it looks at that clock. What it says of its position is so old at most. */
    var looksEveryMs = 1L

    private var placeMs = 0L
    private var placedAtMs = 0L

    /** Where it was at each change of which the main thread is still to hear. */
    private val unheardFromMs = ArrayDeque<Long>()

    /** How many listen. */
    val followers: Int get() = listeners.size + analysts.size

    /** Changes something, of which nobody is told. */
    fun quietly(change: ScriptedExo.() -> Unit) {
        placeMs = soundMs
        placedAtMs = time.nowMs
        change()
    }

    /** One turn of the main thread, in which something changes. */
    fun turn(change: ScriptedExo.() -> Unit = {}) {
        val before = state
        val loaded = loads
        quietly(change)
        if (loads != loaded) listeners.toList().forEach { it.onIsLoadingChanged(loads) }
        if (state != before) listeners.toList().forEach { it.onPlaybackStateChanged(state) }
        listeners.toList().forEach { it.onEvents(this, NO_EVENTS) }
    }

    /**
     * The playback thread changes something of which the main thread is still to hear. Until then that has an old
     * `PlaybackInfo`, whose place stands still. Where more has changed it then gets the next one, which stands still
     * from the next change on.
     */
    fun behindTheScenes(change: ScriptedExo.() -> Unit) {
        unheardFromMs += lookedMs
        time.later(0) {
            unheardFromMs.removeFirst()
            turn(change)
        }
    }

    /** Stands somewhere else, and nobody asked for it. */
    fun moveTo(ms: Long) = quietly { placeMs = ms }

    /** A picture is drawn, [agoMs] before the main thread hears of it. */
    fun draw(agoMs: Long = 0, onTheView: Boolean = true) {
        analysts.toList().forEach { it.onRenderedFirstFrame(anyTime(), Any(), time.nowMs - agoMs) }
        if (onTheView) listeners.toList().forEach { it.onRenderedFirstFrame() }
    }

    override fun seekTo(mediaItemIndex: Int, positionMs: Long, seekCommand: Int, isRepeatingCurrentItem: Boolean) {
        val old = placeAt(currentPosition)
        quietly {
            placeMs = positionMs
            if (state == STATE_READY || state == STATE_ENDED) state = STATE_BUFFERING
        }
        listeners.toList().forEach { it.onPositionDiscontinuity(old, placeAt(positionMs), DISCONTINUITY_REASON_SEEK) }
    }

    private fun placeAt(ms: Long) =
        Player.PositionInfo(null, 0, MediaItem.EMPTY, null, 0, ms, ms, C.INDEX_UNSET, C.INDEX_UNSET)

    private fun anyTime() =
        AnalyticsListener.EventTime(time.nowMs, Timeline.EMPTY, 0, null, 0, Timeline.EMPTY, 0, null, 0, 0)

    override fun addListener(listener: Player.Listener) {
        listeners += listener
    }

    /** Media3's may tell the listener once more what it still has for it. */
    override fun removeListener(listener: Player.Listener) {
        if (listeners.remove(listener)) listener.onEvents(this, NO_EVENTS)
    }

    override fun addAnalyticsListener(listener: AnalyticsListener) {
        analysts += listener
    }

    override fun removeAnalyticsListener(listener: AnalyticsListener) {
        analysts -= listener
    }

    override fun getPlaybackState() = state
    override fun getPlayWhenReady() = wanted
    override fun getPlaybackSuppressionReason() = suppression
    override fun getPlaybackParameters() = PlaybackParameters(speed)
    override fun isLoading() = loads
    override fun getCurrentTimeline() = timeline
    override fun getCurrentMediaItemIndex() = 0
    override fun getCurrentPeriodIndex() = 0
    override fun getCurrentTracks() = tracks
    override fun getVideoSize() = size
    override fun getVideoFormat() = picture
    override fun getBufferedPosition() = maxOf(bufferedMs, currentPosition)
    override fun getCurrentPosition(): Long = unheardFromMs.firstOrNull() ?: lookedMs

    /** Where the playback thread has it, which has looked a moment ago. */
    private val lookedMs get() = after((time.nowMs - placedAtMs) / looksEveryMs * looksEveryMs)

    /** Where the sound is in truth. */
    val soundMs: Long get() = after(time.nowMs - placedAtMs)

    private fun after(ms: Long) = if (isPlaying && soundRuns) placeMs + (ms * soundSpeed).toLong() else placeMs

    private companion object {
        val NO_EVENTS = Player.Events(androidx.media3.common.FlagSet.Builder().build())
    }
}

internal val PICTURE: Format =
    Format.Builder().setSampleMimeType(MimeTypes.VIDEO_H264).setWidth(1280).setHeight(720).build()
internal val SOUND: Format =
    Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AAC).setChannelCount(2).setSampleRate(48_000).build()

/** What Media3 says when it plays [formats]. */
internal fun tracksOf(vararg formats: Format) = Tracks(
    formats.map { Tracks.Group(TrackGroup(it), false, intArrayOf(C.FORMAT_HANDLED), booleanArrayOf(true)) },
)

/** A film of [lengthMs], or one whose length nobody knows. */
internal fun film(lengthMs: Long?, isSeekable: Boolean = true): Timeline = SinglePeriodTimeline(
    if (lengthMs == null) C.TIME_UNSET else lengthMs * 1000,
    isSeekable,
    /* isDynamic = */ false,
    /* useLiveConfiguration = */ false,
    /* manifest = */ null,
    MediaItem.EMPTY,
)

/** A manifest with the word that it is a channel's. */
internal val DASH_CHANNEL = DashManifest(
    /* availabilityStartTimeMs = */ C.TIME_UNSET,
    /* durationMs = */ C.TIME_UNSET,
    /* minBufferTimeMs = */ C.TIME_UNSET,
    /* dynamic = */ true,
    /* minUpdatePeriodMs = */ C.TIME_UNSET,
    /* timeShiftBufferDepthMs = */ C.TIME_UNSET,
    /* suggestedPresentationDelayMs = */ C.TIME_UNSET,
    /* publishTimeMs = */ C.TIME_UNSET,
    /* programInformation = */ null,
    /* utcTiming = */ null,
    /* serviceDescription = */ null,
    /* location = */ null,
    /* periods = */ emptyList(),
)

/** A playlist without its last line: [segments] of six seconds, the first with the number [first]. */
internal fun listed(segments: Int, first: Int = 0): HlsManifest {
    val lines = (first until first + segments).joinToString("") { "#EXTINF:6,\n$it.ts\n" }
    val text = "#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXT-X-MEDIA-SEQUENCE:$first\n$lines"
    val list = HlsPlaylistParser().parse(Uri.parse("https://host.test/list.m3u8"), text.byteInputStream())
    // Only Media3 makes one otherwise.
    val made = HlsManifest::class.java.declaredConstructors.single().apply { isAccessible = true }
    return made.newInstance(HlsMultivariantPlaylist.EMPTY, list as HlsMediaPlaylist) as HlsManifest
}

/** What the parts around an ExoPlayer say of a stream. */
internal class Signs(override var isFilm: Boolean = false, @Volatile override var isChannel: Boolean = false) :
    LiveSigns {
    override var listReadAtMs: Long? = null
    override var isEndUnsure = false
    override var isFile = true

    /** By how much its own clock has jumped on before a place. */
    var jumps: (Long) -> Long = { 0 }

    /** Whether the buffer is full. */
    var rests = false

    /** Whether the parts have heard that it has no end. */
    var knowIsLive = false
        private set

    override fun isLive() {
        knowIsLive = true
    }

    override fun hasRested() = rests

    override fun jumpedMs(placeMs: Long) = jumps(placeMs)
}

/**
 * A channel's window, as Media3's HLS source makes it: [lengthMs] long, and [movedMs] on since the source
 * was prepared. One goes live [heldBackMs] before its end. It began at [startTimeMs], where that is known.
 */
internal fun window(
    movedMs: Long,
    lengthMs: Long = 60_000,
    heldBackMs: Long = 20_000,
    startTimeMs: Long? = null,
    isDynamic: Boolean = true,
    manifest: Any? = DASH_CHANNEL,
): Timeline = SinglePeriodTimeline(
    /* presentationStartTimeMs = */ C.TIME_UNSET,
    /* windowStartTimeMs = */ startTimeMs ?: C.TIME_UNSET,
    /* elapsedRealtimeEpochOffsetMs = */ C.TIME_UNSET,
    /* periodDurationUs = */ if (isDynamic) C.TIME_UNSET else (movedMs + lengthMs) * 1000,
    /* windowDurationUs = */ lengthMs * 1000,
    /* windowPositionInPeriodUs = */ movedMs * 1000,
    /* windowDefaultStartPositionUs = */ (lengthMs - heldBackMs) * 1000,
    /* isSeekable = */ true,
    isDynamic,
    /* suppressPositionProjection = */ false,
    manifest,
    MediaItem.EMPTY,
    MediaItem.LiveConfiguration.UNSET,
)

/** A channel without a window: a transport stream over plain HTTP, that never ends. */
internal val stream: Timeline
    get() = SinglePeriodTimeline(
        C.TIME_UNSET,
        /* isSeekable = */ false,
        /* isDynamic = */ false,
        /* useLiveConfiguration = */ true,
        /* manifest = */ null,
        MediaItem.EMPTY,
    )
