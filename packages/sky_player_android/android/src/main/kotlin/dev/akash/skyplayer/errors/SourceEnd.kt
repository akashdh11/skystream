package dev.akash.skyplayer.errors

import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import dev.akash.skyplayer.extract.beginsAnywhere
import dev.akash.skyplayer.extract.isPart
import dev.akash.skyplayer.net.AnswerEnds
import dev.akash.skyplayer.net.brokenConnection
import dev.akash.skyplayer.net.saysItsEnd
import java.io.IOException

/** What the end of a source's data means. */
internal enum class End {
    /** The film is over, once picture and sound are through. */
    END,

    /** The connection broke. */
    BROKEN,

    /** A part is missing, and nothing more comes. Another mirror may have it whole. */
    CUT_OFF,
}

/** A server's length and a container's duration are seldom exact. More than this is missing for a reason. */
private const val TOLERANCE_MS = 5_000L

/** The share of a film that may be missing at its end. */
private const val MISSING_SHARE = 10

/**
 * So much farther than the time that has passed only a film is read. A channel begins with what its server has of the last
 * seconds, and with many that is half a minute.
 */
private const val IN_ADVANCE_MS = 45_000L

/**
 * Where the buffer holds less than that, so much of what it holds is enough, in tenths. A film can't come much farther: up to
 * a third of the buffer lies behind the picture, and some time went by before that began to move.
 */
private const val OF_BUFFER = 6

/** A step so long isn't read, but a jump of the clock in the stream: a channel has one where another programme begins. */
private const val JUMP_MS = 5_000L

/**
 * What a file has told of itself so far. [WatchedExtractor] and [SourceEnd] write it on the loading thread. Others may
 * read it. Each `prepare()` begins with a new one.
 */
internal class SourceFacts(
    /**
     * Whether the host sends a part of the file from any place, as far as it has said so to this ExoPlayer or the one
     * before. In doubt it doesn't.
     */
    @Volatile
    var beginsAnywhere: Boolean = false,
    private val nowMs: () -> Long = SystemClock::elapsedRealtime,
) {
    /** Whether the host has sent a part of it, as nobody does of a channel. */
    @Volatile
    var sendsParts = false

    /** Whether the host has sent the whole file where a part of it was asked for. */
    @Volatile
    var sendsWhole = false

    /** How many bytes the file has, if the server has said so. */
    @Volatile
    var sizeBytes: Long? = null

    val knowsLength get() = sizeBytes != null

    /** Whether the answer ends when the connection is closed. Then nobody knows whether that was all ([saysItsEnd]). */
    @Volatile
    var endsWithConnection = false

    /** Whether it is known what is in the file. */
    @Volatile
    var hasTracks = false

    /**
     * Whether a playlist's sound doesn't say how its times lie to those of the texts. These wait for that for ever.
     * Null until something of the film is there. Where a text is asked for before that, the playlist has named a
     * picture, and that says it: any other film is prepared from its first segment (`PictureUnsaid`).
     */
    @Volatile
    var lacksClock: Boolean? = null

    /** As the container has it, or null. */
    @Volatile
    var durationMs: Long? = null

    /**
     * Whether nothing but what has been read says where in the film something is: a jump may lead through all of it. Whoever
     * begins anew takes it for so until the film says otherwise.
     */
    @Volatile
    var lacksIndex = false

    /** Up to where picture or sound have been read. */
    @Volatile
    var reachedMs = 0L

    /** How much farther than the time that had passed it has ever been read. */
    @Volatile
    var inAdvanceMs = 0L

    /** Behind which places its own clock has jumped on, and by how much. Each is a new list, for others read it. */
    @Volatile
    private var jumps = emptyList<Pair<Long, Long>>()

    /** So many of its bytes had come where the last answer ended. */
    @Volatile
    var bytes = 0L

    /** The time of the first that was read, and when that was. */
    @Volatile
    private var fromMs: Long? = null
    private var beganAtMs = 0L

    /** How much of it has been read. */
    val readMs get() = reachedMs - (fromMs ?: 0) - jumpedMs(reachedMs)

    /**
     * By how much its own clock has jumped on before [placeMs], all in all. Picture and sound don't jump at the same moment,
     * and the one that comes later may still go on a little behind the place where the other did.
     */
    fun jumpedMs(placeMs: Long): Long = jumps.sumOf { (fromMs, byMs) -> if (placeMs > fromMs + byMs / 2) byMs else 0 }

    /** Picture or sound of [timeMs] has been read. */
    fun read(timeMs: Long) {
        val stepMs = timeMs - reachedMs
        if (stepMs > 0) reachedMs = timeMs
        // Whoever knows how long it is asks for nothing else.
        if (!startsAnew) return
        val nowMs = nowMs()
        val first = fromMs
        if (first == null) {
            fromMs = timeMs
            beganAtMs = nowMs
            return
        }
        if (stepMs > JUMP_MS) jumps += timeMs - stepMs to stepMs
        inAdvanceMs = maxOf(inAdvanceMs, timeMs - first - jumpedMs(timeMs) - (nowMs - beganAtMs))
    }

    /** Whether Media3 can only begin at the start again after a break (`ProgressiveMediaPeriod.configureRetry`). */
    val startsAnew get() = !knowsLength && durationMs == null

    /** What is known when it is read from its start again: what the host has said of itself, and whether there is an index. */
    fun anew() = SourceFacts(beginsAnywhere, nowMs).also {
        it.sendsParts = sendsParts
        it.sendsWhole = sendsWhole
        it.lacksIndex = lacksIndex
    }

    /** Whether nobody can say that the end of the data is the end of the file. */
    val isEndUnsure get() = startsAnew && endsWithConnection
}

/**
 * The plan's decision 13. Media3 also says "ended" for a live stream whose server hung up, and says
 * nothing about a file that was cut off, but the app starts the next episode on it.
 */
internal class SourceEnd(
    private val isLiveHint: Boolean?,
    @Volatile var facts: SourceFacts = SourceFacts(),
    /** Whether its first bytes are a film's in any case. */
    private val beginsAsFilm: () -> Boolean = { false },
    /** Whether it is known by now to have no end. */
    private val isLive: () -> Boolean = { false },
    /** How many bytes the buffer may hold. */
    private val capBytes: () -> Int = { Int.MAX_VALUE },
) : AnswerEnds {
    /** Whether it is a film in any case: somebody says so, or its server knows its size or sends any part of it. */
    val isFilm: Boolean
        get() = isLiveHint?.not() ?: (!isLive() && (facts.run { knowsLength || sendsParts } || beginsAsFilm()))

    /** Whether it is a film that Media3 could only begin at its start again. Then [PatientSource] goes on with it. */
    val goesOnByItself: Boolean get() = facts.run { hasTracks && startsAnew } && isFilm

    /**
     * Whether we may hang up in the middle of an answer to ask for the rest over a new connection. A film whose server
     * hasn't said that it sends parts keeps the connection it has: all of the film might come again, or nothing.
     *
     * A channel in one file would begin anew. After a pause it keeps its connection, too: a good server has held its place, and
     * where it hasn't, that shows while the loaded part plays. But [isOtherNetwork] takes it away in any case. Then the
     * channel plays what it has, and is at its live end as soon as it can be.
     */
    fun mayHangUp(isOtherNetwork: Boolean): Boolean = facts.run {
        !hasTracks || if (startsAnew && !isFilm) isOtherNetwork else beginsAnywhere
    }

    /** Many hosts name their ranges only in an answer that begins further on. There, only a part shows that they have any. */
    override fun answered(position: Long, headers: Map<String, List<String>>) {
        val facts = facts
        if (isPart(headers)) facts.sendsParts = true
        // The rest of a film may come with its length, though its first answer had none.
        facts.endsWithConnection =
            !saysItsEnd(headers) && headers.keys.none { it.equals("Content-Length", ignoreCase = true) }
        if (position > 0) isPart(headers).let {
            facts.beginsAnywhere = it
            facts.sendsWhole = !it
        }
        else if (headers.isNotEmpty() && beginsAnywhere(headers)) facts.beginsAnywhere = true
    }

    /** For a file only: playlists and segments often come without a length. */
    override fun at(position: Long, received: Long): IOException? {
        if (received > 0) facts.bytes = position
        val isBroken = when {
            position == 0L -> received == 0L
            // Nothing more comes here. [ofData] says what that means.
            received == 0L -> false
            // While Media3 still tries what it is, each answer just ends.
            !facts.hasTracks || facts.knowsLength -> false
            else -> isChannel() ?: (missingMs() > TOLERANCE_MS)
        }
        return if (isBroken) brokenConnection() else null
    }

    /** There is nothing more to read, and picture and sound are through. */
    fun ofData(hasShown: Boolean): End = when {
        !hasShown -> End.CUT_OFF
        !facts.knowsLength && isChannel() == true -> End.BROKEN
        else -> endOf(facts.durationMs, facts.reachedMs)
    }

    /**
     * Whether only its server has hung up. Null where there is a duration, which says more.
     *
     * Where nobody knows what it is, a word of the server that this was all isn't enough: one that passes a channel on
     * says so too when it has lost that. But no channel comes far in advance.
     */
    private fun isChannel(): Boolean? = when {
        facts.durationMs != null -> null
        isFilm -> false
        isLiveHint == true || isLive() -> true
        else -> facts.endsWithConnection || facts.inAdvanceMs < minOf(IN_ADVANCE_MS, holdsMs() / 10 * OF_BUFFER)
    }

    /** How much of it the buffer may hold, by what has been read. */
    private fun holdsMs(): Long = facts.run {
        if (bytes == 0L || readMs <= 0) Long.MAX_VALUE else (readMs.toDouble() * capBytes() / bytes).toLong()
    }

    private fun missingMs() = (facts.durationMs ?: 0) - facts.reachedMs
}

/** For a source of any kind that is through at [reachedMs] of [durationMs]. */
internal fun endOf(durationMs: Long?, reachedMs: Long): End =
    if (durationMs == null || (durationMs - reachedMs) * MISSING_SHARE <= durationMs) End.END else End.CUT_OFF

/**
 * Whether picture and sound have come to their end, on the playback thread only. Media3 doesn't say so
 * where the container promises more: its clock runs on in silence until then
 * (`ExoPlayerImplInternal.doSomeWork`). A renderer has ended only when everything of it was loaded.
 */
internal fun areThrough(renderers: List<Renderer>): Boolean {
    val playing = renderers.filter {
        it.state != Renderer.STATE_DISABLED &&
            (it.trackType == C.TRACK_TYPE_VIDEO || it.trackType == C.TRACK_TYPE_AUDIO)
    }
    return playing.isNotEmpty() && playing.all { it.isEnded }
}

/** Whether the picture has nothing to show and more to come, on the playback thread only. */
internal fun isPictureDue(renderers: List<Renderer>): Boolean = renderers.any {
    it.trackType == C.TRACK_TYPE_VIDEO && it.state != Renderer.STATE_DISABLED && !it.isReady && !it.isEnded
}

/** Whether there is sound to decode and nothing of the picture that belongs to it, on the playback thread only. */
internal fun isPictureMissing(renderers: List<Renderer>): Boolean =
    isPictureDue(renderers) && !hasPictureToDecode(renderers) && renderers.any {
        it.trackType == C.TRACK_TYPE_AUDIO && it.state != Renderer.STATE_DISABLED && it.stream?.isReady == true
    }

/**
 * Whether the sound of an HLS stream can go on without its [picture], and have it back when there is one again. Not where a
 * sound has segments of its own: those of the picture would tell nobody then that it is back. And the keys of a protected
 * picture may only be on their way.
 */
internal fun canLeaveOut(picture: Format?, all: HlsMultivariantPlaylist): Boolean =
    picture?.drmInitData == null && all.audios.none { it.url != null }

/** Whether the sound isn't ready although there is some to decode, on the playback thread only. */
internal fun isSoundDue(renderers: List<Renderer>): Boolean = renderers.any {
    it.trackType == C.TRACK_TYPE_AUDIO && it.state != Renderer.STATE_DISABLED &&
        !it.isReady && !it.isEnded && it.stream?.isReady == true
}

/** Whether all there is of the picture has gone through its decoder, on the playback thread only. */
internal fun isPictureThrough(renderers: List<Renderer>): Boolean = renderers.any {
    it.trackType == C.TRACK_TYPE_VIDEO && it.state != Renderer.STATE_DISABLED && it.isEnded
}

/** Whether there is something of the picture that its decoder has still to take, on the playback thread only. */
internal fun hasPictureToDecode(renderers: List<Renderer>): Boolean = renderers.any {
    it.trackType == C.TRACK_TYPE_VIDEO && it.state != Renderer.STATE_DISABLED && it.stream?.isReady == true
}
