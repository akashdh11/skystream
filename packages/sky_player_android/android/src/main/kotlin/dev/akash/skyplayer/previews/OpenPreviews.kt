package dev.akash.skyplayer.previews

import android.app.ActivityManager
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.analytics.AnalyticsListener.EventTime
import androidx.media3.exoplayer.hls.HlsManifest
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import dev.akash.skyplayer.LooperClock
import dev.akash.skyplayer.Tools
import dev.akash.skyplayer.decode.toPicture
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.errors.isCancelled
import dev.akash.skyplayer.errors.isPastTheEnd
import dev.akash.skyplayer.errors.isTurnedAway
import dev.akash.skyplayer.knowsSource
import dev.akash.skyplayer.lengthMs
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.SourceFactory
import java.io.IOException

private const val TAG = "SkyPlayer"

/** A film that stands with so much ahead doesn't wait for data. */
private const val ENOUGH_MS = 3_000L

/** After a jump or a change of tracks the film stands at once, if it does so because of that. */
private const val AT_ONCE_MS = 2_000L

/** Hosts hang up on a connection from which nothing is read for about a minute. */
private const val LONG_REST_MS = 30_000L

/** The pictures on the seek bar for one open, as the ExoPlayer that plays it at the time allows them: see [SeekPreviews]. */
internal class OpenPreviews(
    private val tools: Tools,
    /** Where the film comes from. That may change while it plays. */
    var source: SkySource,
    /** Null until the way to the source is ready. */
    private val sources: () -> SourceFactory?,
    private val canSpare: () -> Boolean,
    /** Whether the film's buffer had to shrink. */
    private val hasShrunk: () -> Boolean,
    /** Whether somebody looks. Who only listens needs no pictures. */
    private val isSeen: () -> Boolean,
) : AnalyticsListener {
    private var exo: ExoPlayer? = null

    /** Whether a decoder is the device's hardware, by its name. */
    private var isHardware: (decoder: String) -> Boolean = { false }

    /** Whether the film's is. Null while nobody knows. */
    private var isInHardware: Boolean? = null

    /** Until when the film has a reason to stand that isn't the device's: a jump, or another track. */
    private var mayStandUntilMs = 0L

    /**
     * Since when nothing is read from the film's connection, and the longest that this ever was. Not the last: Android
     * first hands on what had come before the host hung up, and with that the film may rest once more.
     */
    private var restsSinceMs: Long? = null
    private var restedMs = 0L

    /** Whether the film's host sends a part of the file from any place, as far as it has said so, and what it had said before. */
    private val sendsParts get() = sources()?.end?.facts?.beginsAnywhere == true
    private var sentParts = false

    private val film = object : Previewed {
        override val fits: Boolean? get() = exo?.takeIf { isSeen() && isKnown(it) }?.let { hasPreviews(it.playing()) }
        override val lengthMs: Long get() = exo?.lengthMs ?: 0
        override val canSpare: Boolean get() = this@OpenPreviews.canSpare()
        override val aheadMs: Long get() = exo?.let { it.totalBufferedDuration + (sources()?.film?.aheadMs ?: 0) } ?: 0
        override val isShortOfMemory: Boolean get() = memory().lowMemory
        override val hasShrunk: Boolean get() = this@OpenPreviews.hasShrunk()
    }

    private val clock = LooperClock()
    private val work = SeekPreviews(film, clock, ::newTaker, ::narrow)

    var isWanted by work::isWanted

    fun follow(exo: ExoPlayer, isHardware: (decoder: String) -> Boolean) {
        this.exo = exo
        this.isHardware = isHardware
        isInHardware = null
        restsSinceMs = null
        restedMs = 0
        exo.addAnalyticsListener(this)
    }

    /** The ExoPlayer goes. The pictures that are there stay. */
    fun leave() {
        exo?.removeAnalyticsListener(this)
        exo = null
        work.rest()
    }

    /** Somebody looks from now on, or nobody does. */
    fun seenChanged() = work.filmChanged()

    /** For [positionMs] as Media3 counts. See [SeekPreviews.ask]. */
    fun ask(positionMs: Long, maxWidth: Int, answer: (ByteArray?) -> Unit) = work.ask(positionMs, maxWidth, answer)

    fun memoryIsLow() = work.giveUp()

    fun end() {
        // First: whoever waits is told of a picture when only the ExoPlayer goes, and of none when the film does.
        work.end()
        leave()
    }

    /** Media3 tells of a jump before it tells of the state that comes with it. */
    override fun onPositionDiscontinuity(
        eventTime: EventTime,
        oldPosition: Player.PositionInfo,
        newPosition: Player.PositionInfo,
        reason: Int,
    ) {
        mayStandUntilMs = clock.nowMs + AT_ONCE_MS
    }

    override fun onPlaybackStateChanged(eventTime: EventTime, state: Int) {
        if (state == Player.STATE_BUFFERING) {
            return work.filmWaits(isBehind = clock.nowMs >= mayStandUntilMs && film.aheadMs >= ENOUGH_MS)
        }
        mayStandUntilMs = 0
        work.filmChanged()
    }

    override fun onTracksChanged(eventTime: EventTime, tracks: Tracks) {
        mayStandUntilMs = clock.nowMs + AT_ONCE_MS
        work.filmChanged()
    }

    override fun onIsLoadingChanged(eventTime: EventTime, isLoading: Boolean) {
        if (!isLoading) {
            restsSinceMs = clock.nowMs
            hearOfHost()
        } else {
            restedMs = longestRestMs()
            restsSinceMs = null
        }
    }

    /**
     * What somebody goes on with begins in the disk cache. Its host is asked only where that ends, in the middle of a
     * load, and says then whether it sends parts. Until then there are no pictures: they would hold the only connection
     * that some hosts give, and the film would be refused where the viewer lets go of the bar.
     */
    private fun hearOfHost() {
        if (sentParts == sendsParts) return
        sentParts = sendsParts
        work.filmChanged()
    }

    /** With a connection of its own. */
    override fun onLoadStarted(
        eventTime: EventTime,
        loadEventInfo: LoadEventInfo,
        mediaLoadData: MediaLoadData,
        retryCount: Int,
    ) {
        restsSinceMs = null
        restedMs = 0
    }

    override fun onVideoDecoderInitialized(
        eventTime: EventTime,
        decoderName: String,
        initializedTimestampMs: Long,
        initializationDurationMs: Long,
    ) {
        isInHardware = isHardware(decoderName)
        work.filmChanged()
    }

    override fun onLoadError(
        eventTime: EventTime,
        loadEventInfo: LoadEventInfo,
        mediaLoadData: MediaLoadData,
        error: IOException,
        wasCanceled: Boolean,
    ) {
        // By that word it is only not tried again: it may go on in another quality.
        if (isCancelled(error) || isPastTheEnd(error) || error.has<HungUp>()) return
        filmFailed(isAnswered = failureOf(error).httpStatus != null, isTurnedAway(error))
    }

    /**
     * A load of the film has failed. Where a file is refused as it opens, Media3 doesn't hear of it. Unless the server
     * [isAnswered], the connection broke, and after a long pause that is what hosts do with one that nobody reads from.
     */
    fun filmFailed(isAnswered: Boolean, isTurnedAway: Boolean = false) {
        if (isAnswered || isTurnedAway || longestRestMs() < LONG_REST_MS) work.filmFailed(isTurnedAway)
    }

    private fun longestRestMs() = maxOf(restedMs, restsSinceMs?.let { clock.nowMs - it } ?: 0L)

    private fun isKnown(exo: ExoPlayer) = exo.knowsSource && !exo.currentTracks.isEmpty &&
        (exo.playbackState == Player.STATE_READY || exo.playbackState == Player.STATE_ENDED)

    private fun ExoPlayer.playing(): Playing {
        val picture = picture()
        val small = small()
        return Playing(
            kind = sources()?.kind ?: source.kind,
            lengthMs = lengthMs,
            // Each picture of a film without an index would take reading through it.
            canSeek = isCurrentMediaItemSeekable && sources()?.lacksIndex != true,
            isEncrypted = picture?.drmInitData != null || (currentManifest as? HlsManifest)?.isEncrypted() == true,
            mimeType = small?.sampleMimeType,
            codecs = small?.codecs,
            width = small?.width ?: 0,
            height = small?.height ?: 0,
            // Media3 takes no word of a playlist for that but Dolby Vision. The decoder has heard of it from the film.
            isHdr = listOfNotNull(picture, small, videoFormat).any { it.toPicture().hdr },
            isInHardware = isInHardware,
            beginsAnywhere = sendsParts,
        )
    }

    /** What the picture that is chosen is coded in. */
    private fun Player.picture(): Format? = currentTracks.groups
        .firstOrNull { it.type == C.TRACK_TYPE_VIDEO && it.isSelected }
        ?.let { group -> (0 until group.length).firstOrNull(group::isTrackSelected)?.let(group::getTrackFormat) }

    /** What the pictures are made of. */
    private fun ExoPlayer.small(): Format? {
        val chosen = picture() ?: return null
        // A playlist need not say how large its picture is. Its decoder knows.
        val playing = if (chosen.width > 0) chosen else videoFormat ?: chosen
        return madeOf(playing, (currentManifest as? HlsManifest)?.multivariantPlaylist)
    }

    private fun memory() = ActivityManager.MemoryInfo().also {
        tools.context.getSystemService(ActivityManager::class.java).getMemoryInfo(it)
    }

    private fun HlsManifest.isEncrypted() = multivariantPlaylist.sessionKeyDrmInitData.isNotEmpty() ||
        mediaPlaylist.protectionSchemes != null ||
        mediaPlaylist.segments.any { it.fullSegmentEncryptionKeyUri != null || it.drmInitData != null }

    private fun newTaker(): PictureTaker? {
        val sources = sources() ?: return null
        val picture = exo?.small() ?: return null
        return try {
            tools.newPictureTaker(source.copy(kind = sources.kind), sources.network, picture).also {
                if (it == null) Log.i(TAG, "No pictures for the seek bar while one hangs")
            }
        } catch (e: Exception) {
            none(e)
        } catch (e: LinkageError) {
            none(e)
        } catch (e: OutOfMemoryError) {
            none(e)
        }
    }

    private fun none(e: Throwable): PictureTaker? {
        Log.i(TAG, "No pictures for the seek bar: ${e.javaClass.name}")
        return null
    }
}
