package dev.akash.skyplayer.net

import android.os.Handler
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.ParserException
import androidx.media3.common.StreamKey
import androidx.media3.common.Timeline
import androidx.media3.common.util.Util
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.rtsp.SkyRtsp
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.WrappingMediaSource
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.trackselection.FixedTrackSelection
import androidx.media3.exoplayer.upstream.Allocator
import dev.akash.skyplayer.errors.End
import dev.akash.skyplayer.errors.SourceFacts
import dev.akash.skyplayer.errors.endOf
import dev.akash.skyplayer.errors.has
import java.io.IOException
import java.net.InetAddress
import java.net.Socket
import javax.net.SocketFactory
import kotlin.math.abs

/** What the source that plays has to do with the rest of the engine. */
internal interface RtspOwner {
    /** A session begins, and with it what is known of the source. */
    fun begins(): SourceFacts

    /** So many bytes of media have come in this session. */
    fun received(bytes: Long)

    /** The server doesn't send media over the session's own line. */
    fun refusesTcp()
}

/**
 * A media server's stream ([Transport.RTSP]): Media3's own reader of it, over a line of ours ([RtspLine]), and with
 * what a viewer needs beside it ([RtspPeriod]).
 *
 * The media comes over the session's own TCP line. That gets through every router. Media3 would begin with UDP, wait
 * eight seconds for a packet, and only then try TCP. Here UDP is for a server that refuses the other ([isOverUdp]).
 */
internal class RtspSource private constructor(private val sessions: Sessions, userAgent: String) :
    WrappingMediaSource(
        SkyRtsp.newSource(
            MediaItem.fromUri(sessions.place.link),
            if (sessions.isOverUdp) sessions::current else null,
            userAgent,
            sessions,
        ),
    ) {
    constructor(
        place: RtspPlace,
        userAgent: String,
        isOverUdp: Boolean,
        lookup: (host: String) -> List<InetAddress>,
        owner: RtspOwner,
        times: RtspTimes = RtspTimes(),
    ) : this(Sessions(place, isOverUdp, lookup, owner, times), userAgent)

    /** The one session at a time, and the sockets for it. */
    private class Sessions(
        val place: RtspPlace,
        val isOverUdp: Boolean,
        private val lookup: (host: String) -> List<InetAddress>,
        val owner: RtspOwner,
        private val times: RtspTimes,
    ) : SocketFactory() {
        @Volatile
        lateinit var current: RtspSession
            private set

        fun begin(ask: () -> Unit) = RtspSession(times, ask, owner::received).also { current = it }

        /** Only to where the app's link leads, whoever asks. */
        override fun createSocket(host: String?, port: Int): Socket {
            if (host != place.host || port != place.port) throw UnsupportedAddress()
            return RtspLine(place, current, isOverUdp, times, lookup)
        }

        override fun createSocket(host: String?, port: Int, localHost: InetAddress?, localPort: Int) =
            createSocket(host, port)

        override fun createSocket(host: InetAddress?, port: Int): Socket = throw UnsupportedAddress()

        override fun createSocket(address: InetAddress?, port: Int, localAddress: InetAddress?, localPort: Int): Socket =
            throw UnsupportedAddress()
    }

    private var facts = SourceFacts()

    override fun createPeriod(id: MediaSource.MediaPeriodId, allocator: Allocator, startPositionUs: Long): MediaPeriod {
        facts = sessions.owner.begins()
        val playback = Handler(checkNotNull(Looper.myLooper()))
        var period: RtspPeriod? = null
        val session = sessions.begin { playback.post { period?.goOn() } }
        return RtspPeriod(super.createPeriod(id, allocator, startPositionUs), sessions.place, session, facts, sessions.owner)
            .also { period = it }
    }

    override fun releasePeriod(mediaPeriod: MediaPeriod) {
        (mediaPeriod as RtspPeriod).isReleased = true
        super.releasePeriod(mediaPeriod.period)
    }

    override fun onChildSourceInfoRefreshed(newTimeline: Timeline) {
        val window = newTimeline.getWindow(0, Timeline.Window())
        if (!window.isPlaceholder) facts.durationMs = window.durationMs.takeIf { it != C.TIME_UNSET }
        super.onChildSourceInfoRefreshed(newTimeline)
    }
}

/**
 * Media3's [period] of one session. This adds what it leaves out:
 *
 * - An end. A film is over when all but its last moments are there and nothing more comes. Every other silence is
 *   an error, which the engine knows how to deal with. One that is still being recorded goes on past its length.
 * - A choice of tracks that can change. Media3 asks the server for them once. So here all of them come, and what
 *   nobody plays is thrown away along the way: a picture that was switched off is there again at once.
 * - Seeks that end. After one within its buffer Media3 never again says how much it has, and the player waits for
 *   ever. Here the server is asked each time.
 *
 * Everything in here happens on the playback thread.
 */
private class RtspPeriod(
    val period: MediaPeriod,
    private val place: RtspPlace,
    private val session: RtspSession,
    private val facts: SourceFacts,
    private val owner: RtspOwner,
) : MediaPeriod by period, MediaPeriod.Callback {
    private lateinit var callback: MediaPeriod.Callback
    var isReleased = false

    /** Media3's streams, one for each group of tracks. Empty until the first choice. */
    private var all = emptyArray<SampleStream?>()
    private var chosen = emptySet<SampleStream?>()

    /** Where to seek to as soon as Media3 can. */
    private var wantedUs: Long? = null

    /** The film is over: there is nothing after what is there. */
    private var isOver = false

    override fun prepare(callback: MediaPeriod.Callback, positionUs: Long) {
        this.callback = callback
        facts.reachedMs = Util.usToMs(positionUs)
        // Media3 takes it for a mistake of ours when the link names no server.
        if (place.host.isEmpty()) session.fail(malformed()) else period.prepare(this, positionUs)
    }

    override fun onPrepared(mediaPeriod: MediaPeriod) {
        facts.hasTracks = true
        callback.onPrepared(this)
    }

    override fun onContinueLoadingRequested(source: MediaPeriod) = callback.onContinueLoadingRequested(this)

    /** What the load control has allowed has come. */
    fun goOn() {
        if (!isReleased) callback.onContinueLoadingRequested(this)
    }

    override fun maybeThrowPrepareError() = check(period::maybeThrowPrepareError)

    private inline fun check(media3: () -> Unit) {
        val failure = session.failure ?: try {
            return media3()
        } catch (e: IOException) {
            session.fail(inOwnWords(e))
        }
        if (failure is TcpRefused) owner.refusesTcp()
        throw failure
    }

    override fun selectTracks(
        selections: Array<out ExoTrackSelection?>,
        mayRetainStreamFlags: BooleanArray,
        streams: Array<SampleStream?>,
        streamResetFlags: BooleanArray,
        positionUs: Long,
    ): Long {
        val groups = period.trackGroups
        if (all.isEmpty() && groups.length > 0) {
            all = arrayOfNulls(groups.length)
            val each = Array<ExoTrackSelection?>(groups.length) { FixedTrackSelection(groups[it], 0) }
            period.selectTracks(each, BooleanArray(groups.length), all, BooleanArray(groups.length), positionUs)
        }
        for (i in streams.indices) {
            val selection = selections[i]
            if (selection == null || !mayRetainStreamFlags[i]) streams[i] = null
            if (selection == null || streams[i] != null) continue
            streams[i] = Watched(checkNotNull(all[groups.indexOf(selection.trackGroup)]))
            streamResetFlags[i] = true
        }
        chosen = streams.mapNotNull { (it as Watched?)?.stream }.toSet()
        return positionUs
    }

    override fun discardBuffer(positionUs: Long, toKeyframe: Boolean) {
        if (wantedUs != null) return
        // Media3 throws away only what was read.
        for (stream in all) if (stream !in chosen) stream?.skipData(positionUs)
        period.discardBuffer(positionUs, toKeyframe)
    }

    override fun seekToUs(positionUs: Long): Long {
        isOver = false
        wantedUs = positionUs
        // What was there is thrown away, and it may have been the end.
        facts.reachedMs = Util.usToMs(positionUs)
        seek()
        return positionUs
    }

    /** Media3 forgets a seek that comes before the first media, and throws at one while it asks for the tracks. */
    private fun seek() {
        val positionUs = wantedUs ?: return
        if (!period.isLoading || period.bufferedPositionUs == 0L) return
        wantedUs = null
        // The first one lies before all that is there, so Media3 asks the server. The second takes its place.
        period.seekToUs(-1)
        period.seekToUs(positionUs)
    }

    override fun getBufferedPositionUs(): Long =
        if (isOver) C.TIME_END_OF_SOURCE else wantedUs ?: period.bufferedPositionUs

    override fun getNextLoadPositionUs(): Long = bufferedPositionUs

    override fun continueLoading(loadingInfo: LoadingInfo): Boolean {
        session.letOn()
        return isLoading
    }

    override fun isLoading() = period.isLoading && !session.isHeld && !isOver && session.failure == null

    /** Comes in every turn of the player. */
    override fun reevaluateBuffer(positionUs: Long) {
        period.reevaluateBuffer(positionUs)
        seek()
        if (isOver) return
        val bufferedUs = bufferedPositionUs
        // Zero is what Media3 says before anything has come.
        if (bufferedUs > 0) facts.reachedMs = Util.usToMs(bufferedUs)
        isOver = isThrough()
    }

    private fun isThrough(): Boolean {
        val durationMs = facts.durationMs ?: return false
        val missingMs = durationMs - facts.reachedMs
        return when {
            // Whatever else is missing, it isn't only the end.
            wantedUs != null || !session.isPlaying || endOf(durationMs, facts.reachedMs) != End.END -> false
            session.failure == null -> abs(missingMs) <= QUIET_END_MS && session.isQuiet()
            // Where a session begins so late and brings nothing, the server has promised too much.
            !session.hasMedia -> true
            // Nobody knows where it ends then: only a server that says nothing for long has no more.
            missingMs < -QUIET_END_MS -> isSilence(session.failure)
            else -> missingMs <= MISSING_MS
        }
    }

    private inner class Watched(val stream: SampleStream) : SampleStream by stream {
        override fun isReady() = wantedUs == null && (stream.isReady || isOver)

        override fun maybeThrowError() {
            if (!isOver) check(stream::maybeThrowError)
        }

        override fun readData(formatHolder: FormatHolder, buffer: DecoderInputBuffer, readFlags: Int): Int {
            if (wantedUs != null) return C.RESULT_NOTHING_READ
            val result = stream.readData(formatHolder, buffer, readFlags)
            val isAtEnd = isOver && result == C.RESULT_NOTHING_READ &&
                readFlags and SampleStream.FLAG_REQUIRE_FORMAT == 0
            if (!isAtEnd) return result
            buffer.setFlags(C.BUFFER_FLAG_END_OF_STREAM)
            buffer.timeUs = C.TIME_END_OF_SOURCE
            return C.RESULT_BUFFER_READ
        }

        override fun skipData(positionUs: Long) = if (wantedUs == null) stream.skipData(positionUs) else 0

        override fun getFlags(): Int = stream.flags
    }

    // Default methods, which a delegate leaves out.

    override fun getStreamKeys(trackSelections: List<ExoTrackSelection>): List<StreamKey> =
        period.getStreamKeys(trackSelections)

    override fun setUsesStreamPrerollFlags() = period.setUsesStreamPrerollFlags()

    override fun setEndPositionUs(endPositionUs: Long): Long = period.setEndPositionUs(endPositionUs)

    private companion object {
        /** So much may be missing at a film's end when the server hangs up. */
        const val MISSING_MS = 5_000L

        /** And so much when it only sends nothing more, as most do. What lies further behind the end is no end. */
        const val QUIET_END_MS = 1_000L
    }
}

/** What an error of Media3's own means. Its words hold the tracks' addresses, or what the server has sent. */
private fun inOwnWords(error: IOException): IOException = when {
    error.has<ParserException>() || error.has<IllegalArgumentException>() -> malformed()
    // "No playable track", and "DESCRIBE not supported".
    error.cause == null -> ParserException.createForUnsupportedContainerFeature(null)
    else -> brokenConnection()
}
