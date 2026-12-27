package dev.akash.skyplayer.previews

import android.os.Handler
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Timeline
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.drm.DrmSessionManagerProvider
import androidx.media3.exoplayer.source.ForwardingTimeline
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SilenceMediaSource
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import androidx.media3.exoplayer.source.WrappingMediaSource
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.SourceNetwork

/**
 * The film once more, for its pictures: read as the film is, over the same [network] with its headers, its cookies and
 * its DNS, but on a connection of its own, in the smallest quality, and with an end that waits for nobody.
 */
internal class PreviewSource(source: SkySource, network: SourceNetwork) : MediaSource.Factory {
    private val tap = Tap(whenFailed = ::turnIntoNothing)
    private val sources = SourceFactory(source, network.beside(tap, source.kind), isForPreviews = true)

    @Volatile
    private var last: Ending? = null

    @Volatile
    private var isOver = false

    /** Media3 takes a source whose item is another for another film, and reads it from the start for each picture. */
    val item: MediaItem = MediaItem.Builder().setUri(source.uri).build()

    /** Whether the host has refused it, or the way there is broken. */
    val hasFailed: Boolean get() = tap.hasFailed

    /** See [Tap.picture]. */
    fun picture(isWanted: Boolean) = tap.picture(isWanted)

    /** Ends all of it at once: what is read, and the player that waits for it. */
    fun end() {
        tap.shut()
        turnIntoNothing()
    }

    /** Also when the way has failed: a player with an error answers no seek either. */
    private fun turnIntoNothing() {
        isOver = true
        last?.end()
    }

    override fun createMediaSource(mediaItem: MediaItem): MediaSource = Ending(sources.create()).also {
        last = it
        if (isOver) it.end()
    }

    override fun setDrmSessionManagerProvider(provider: DrmSessionManagerProvider) = this

    override fun setLoadErrorHandlingPolicy(policy: LoadErrorHandlingPolicy) = this

    override fun getSupportedTypes() = intArrayOf(C.CONTENT_TYPE_HLS, C.CONTENT_TYPE_OTHER)
}

/**
 * A source that can turn into a film of no length at any time. A player that has come to the end of what it plays lets
 * go of its decoder and tells whoever waits for it. A load that fails is noticed only by a player that still needs data.
 *
 * An empty timeline would end the player as well, but once: Media3's `FrameExtractor` makes its first picture and then
 * seeks to the place that was asked for. A player that ended between these two never answers a seek in an empty
 * timeline, and all pictures of the app would wait for that answer. In this film each seek comes to the end again.
 */
private class Ending(source: MediaSource) : WrappingMediaSource(source) {
    /** Guards the two below. The playback thread's, once there is a player. */
    private val lock = Any()
    private var player: Handler? = null
    private var isOver = false

    /** The rest belongs to the playback thread. */
    private val nothing = SilenceMediaSource(/* durationUs= */ 0)
    private val periodsOfNothing = mutableSetOf<MediaPeriod>()
    private var isNothing = false

    fun end() = synchronized(lock) {
        isOver = true
        player?.post(::turnIntoNothing)
        Unit
    }

    override fun prepareSourceInternal() {
        val isOver = synchronized(lock) {
            player = Util.createHandlerForCurrentLooper()
            isOver
        }
        if (isOver) turnIntoNothing() else super.prepareSourceInternal()
    }

    override fun onChildSourceInfoRefreshed(newTimeline: Timeline) {
        if (!synchronized(lock) { isOver }) super.onChildSourceInfoRefreshed(newTimeline)
    }

    private fun turnIntoNothing() {
        if (isNothing) return
        isNothing = true
        refreshSourceInfo(NoLength(mediaItem))
    }

    override fun createPeriod(id: MediaSource.MediaPeriodId, allocator: Allocator, startPositionUs: Long): MediaPeriod =
        if (isNothing) nothing.createPeriod(id, allocator, startPositionUs).also { periodsOfNothing += it }
        else super.createPeriod(id, allocator, startPositionUs)

    override fun releasePeriod(mediaPeriod: MediaPeriod) {
        if (!periodsOfNothing.remove(mediaPeriod)) super.releasePeriod(mediaPeriod)
    }

    override fun releaseSourceInternal() {
        synchronized(lock) { player = null }
        super.releaseSourceInternal()
    }
}

/** Media3's timelines of one period all name that the same. This one's is another, or the player would stay in the old. */
private class NoLength(item: MediaItem) : ForwardingTimeline(
    SinglePeriodTimeline(
        /* durationUs= */ 0,
        /* isSeekable= */ true,
        /* isDynamic= */ false,
        /* useLiveConfiguration= */ false,
        /* manifest= */ null,
        item,
    ),
) {
    override fun getPeriod(periodIndex: Int, period: Period, setIds: Boolean): Period =
        super.getPeriod(periodIndex, period, setIds).also { if (setIds) it.uid = ITS_PERIOD }

    override fun getIndexOfPeriod(uid: Any): Int = if (uid === ITS_PERIOD) 0 else C.INDEX_UNSET

    override fun getUidOfPeriod(periodIndex: Int): Any = ITS_PERIOD

    private companion object {
        val ITS_PERIOD = Any()
    }
}
