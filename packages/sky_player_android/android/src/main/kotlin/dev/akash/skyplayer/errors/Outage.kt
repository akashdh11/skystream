package dev.akash.skyplayer.errors

import androidx.media3.common.C
import dev.akash.skyplayer.Alarms
import dev.akash.skyplayer.net.WholeFileInstead
import java.io.EOFException
import java.io.IOException
import java.util.WeakHashMap
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** What an error of a load asks for. See [faultOf]. */
internal enum class LoadFault {
    /** The connection: none, broken off, too slow, or a server that is busy. It may come back. */
    CONNECTION,

    /** The server answers, and with something else than it was asked for. It seldom changes its mind. */
    ANSWER,

    /** Nothing that another try could change. */
    FINAL,
}

/** One load that has failed, as whoever tries it again tells of it. */
internal class FailedLoad(
    /** What was asked for, not where a redirect led. It never gets into a log or an error. */
    val address: String,
    /** Where in it the load began. */
    val place: Long,
    val fault: LoadFault,
    val failure: Failure,
    /** How long the server wants to be left alone, if it says so. */
    val retryAfterMs: Long? = null,
    /** Whether all of the source is this one file. */
    val isFile: Boolean = false,
    /** Whether it is a part of a channel, which goes on without it. */
    val mayBePast: Boolean = false,
    /** Whether the server doesn't want us, or not so much of us: it refuses, is asked too much, or takes no connection. */
    val isTurnedAway: Boolean = false,
    /** Whether it is of a text that lies beside the film, which goes on without it. */
    val isText: Boolean = false,
    /** What of the film it was, by Media3's track types. */
    val trackType: Int = C.TRACK_TYPE_UNKNOWN,
    /** Whether the stream goes on without the part before it already. Then nobody waits for this one either. */
    val followsGap: Boolean = false,
    /** Whether the server has said nothing for as long as anybody waits for it. */
    val isSilent: Boolean = false,
    /** How many milliseconds before it was asked for a connection of ours to that server was over: see `LastEnds`. */
    val endedAgoMs: Long? = null,
)

/**
 * What comes of a part that the stream goes on without: nothing, for that [cause]. Where Media3 only looks at what a
 * part is, that is the end of the data (`HlsMediaChunk.peekId3PrivTimestamp`). `HlsExtractors` does the rest.
 */
internal class LeftOut(val isText: Boolean, cause: IOException?) : EOFException("The stream goes on without it") {
    init {
        initCause(cause)
    }
}

/** The numbers of the plan. A test may shorten them where it can't have a clock of its own. */
internal class OutageTimes(
    /** How long the picture may stand still, and for a torrent. */
    val patienceMs: Long = 60_000,
    val torrentPatienceMs: Long = 180_000,
    /** Before the first picture, and once media has come: there are no more tries than these. */
    val firstMs: Long = 1_000,
    val aliveMs: List<Long> = listOf(1_000, 1_000, 2_000, 4_000),
    val firstMostMs: Long = 5_000,
    /** After it: the last one goes on. The second row is for a server that has answered that it is busy. */
    val againMs: List<Long> = listOf(0, 1_000, 2_000, 4_000, 5_000),
    val busyMs: List<Long> = listOf(1_000, 2_000, 4_000, 8_000),
    val againMostMs: Long = 30_000,
    /**
     * None of the first row is longer than that while the picture stands still and somebody waits for it. But a server
     * that has answered is there, and all its viewers ask it at once.
     */
    val standingMs: Long = 2_000,
    /** For [LoadFault.ANSWER]. There are no more tries than these. */
    val answerMs: List<Long> = listOf(0, 1_000, 3_000),
    /** For so long a text isn't asked for whose server takes its time to say nothing. Then twice as long, up to eight times. */
    val textRestMs: Long = 30_000,
    /**
     * For a server that refuses (403), as on every system: many do for up to a minute after they were asked too often, and
     * some count what they are asked. The last one goes on. It is another matter when no more than [shortMs] of the film is
     * loaded, or the picture stands: then it is asked at once and every [refusedShortMs], and from [longMs] of standing on
     * every [refusedLongMs].
     */
    val refusedMs: List<Long> = listOf(500, 1_000, 5_000, 10_000, 15_000, 20_000),
    val shortMs: Long = 10_000,
    val refusedShortMs: Long = 5_000,
    val longMs: Long = 20_000,
    val refusedLongMs: Long = 10_000,
    /**
     * Before all that, where a connection of ours to that server has just ended: so long after its end the film is asked for
     * again. A server that allows one may still have counted it.
     */
    val endedMs: List<Long> = listOf(1_000, 3_000),
    /** How often it is looked at how much of the film is left meanwhile. */
    val lookMs: Long = 1_000,
    /** While nobody waits for it. Whoever comes back or presses play then waits for the rest of it: Media3 can't be woken. */
    val unwantedMs: Long = 3_000,
    val offlineMs: Long = 2_000,
    /** See [Outage.readsThroughBytes]: before the first picture, and for the rest after a break. */
    val startBytes: Long = 4_000_000,
    val restBytes: Long = 100_000_000,
)

/** What there is to do about an outage at this moment. */
internal class Look(
    /** The picture has stopped for it, or the server refuses, and Dart hasn't heard of it yet. */
    val tell: Failure?,
    /** It has lasted too long. */
    val over: Failure?,
    /** When to look again. Null: not before something changes. */
    val againInMs: Long?,
)

/** How many tries a file has at each place but its start, before its first picture. */
private const val TRIES_AT_A_PLACE = 3

/** A film is gone for good then, or wants a login that nobody has. A part of a stream may only be late. */
private val GONE = setOf(401, 404, 410)

/** Of how many addresses it is kept how far they were read. No stream loads that many at once. */
private const val ADDRESSES_KEPT = 16

/**
 * Whether a load that has failed is tried again and when, or whether its error counts. There is one of
 * these for each open, whatever number of ExoPlayers it takes.
 *
 * **Before the first picture** the app waits to take the next mirror, so there is one more try. A source of which
 * media has come already is alive, and its server only busy: there each load has four more, with waits of eight seconds
 * in all, and so has a part of a film that the server refuses. The app gives a source 25 s. **After it** every reload costs
 * the viewer their place, so a broken connection is tried for as long as the picture hasn't stood still for a minute
 * because of it. That minute begins when four things have come together: an error, a picture that stands, somebody who
 * waits for it, and a network. When one of them goes, it is over, and the next one begins anew.
 *
 * **Who has failed.** An HLS stream loads picture, sound and playlists beside each other. A load that
 * has failed is out until it gets further than before, and as long as one is out, what the others bring
 * doesn't end the outage. Playlists bring nothing to look at: when one that was out is there again, only
 * the next byte of media ends it. A load that is cancelled isn't out any more, but the outage goes on.
 *
 * **A server that refuses** (403) after the first picture may let the same link in again a little later, or it has run out for
 * good. The app hears of it at once, for it can look for another link while the loaded film plays. Meanwhile this
 * link is asked for in its turn ([awaitTurn]), and not at all while nobody waits for it. Some allow one connection, say the
 * same to a second one, and count one that we have closed for a while: at a jump, on the way to the index, and where the next
 * film begins. So a refusal soon after such an end counts only when it is still there three seconds after that, also before
 * the first picture ([OutageTimes.endedMs]). But many servers say the same of a
 * file that they don't have, or no longer. So a part of a channel has the tries of any other answer, and then the channel's
 * playlist is read anew. Only when that doesn't help either does the server refuse ([noted]), and that isn't over before
 * a whole part of the same kind is there ([arrived]): the sound may come all the while. A text that lies beside a film is
 * another such thing.
 *
 * **What a stream goes on without** ([leaveOut]): a part that can't be had is empty from then on, and Media3 takes the
 * next one. A text's is no outage, whatever is wrong with it: its server may be another one than the film's. But where
 * the film is out too, the text waits with it.
 *
 * Media3 asks on its playback thread and a file's loader on its own, and the player tells what it knows
 * on the main thread. Each function takes the lock for a moment only, and [pause] lets go of it.
 */
internal class Outage(
    private val isTorrent: Boolean,
    val nowMs: () -> Long,
    private val times: OutageTimes = OutageTimes(),
) {
    /** Called when it is time for a [look], on whatever thread that comes to light. */
    @Volatile
    var onChange: () -> Unit = {}

    /**
     * Called when a load has failed, also one that is tried again without a word to anybody, on whatever thread that comes
     * to light.
     */
    @Volatile
    var onFailure: (FailedLoad) -> Unit = {}

    /**
     * Whether more of a film is here than whoever plays has read: what the open before has loaded of it. Then its server may
     * fail before the first picture as after it, for that picture comes all the same. It is asked with the lock held.
     */
    @Volatile
    var hasFilm: () -> Boolean = { false }

    /** Whether the server hasn't wanted us, or not so much of us ([FailedLoad.isTurnedAway]), since the film was opened. */
    @Volatile
    var isTurnedAway = false
        private set

    private val lock = Object()

    private class Out(var reached: Long, private val isText: Boolean, val sinceMs: Long) {
        var connections = 0
        var answers = 0

        /** Whether the server has refused it last. */
        var isRefused = false

        /** Whether it may get further by itself, and the film needs it. */
        val isOut get() = !isText && (connections > 0 || isRefused)
    }

    private val out = HashMap<String, Out>()

    /** What the stream goes on without, by where it lies. */
    private val gaps = HashMap<Pair<String, Long>, LeftOut>()
    private var textRestsUntilMs = Long.MIN_VALUE
    private var textRests = 0

    /** How many whole parts have come, by Media3's track types. */
    private val parts = HashMap<Int, Int>()

    /** Whether it is only looked for more of a file behind what looks like its end. */
    @Volatile
    var looksBehind = false

    /** Before the first picture: how often a file's loads failed that began at a place. */
    private val placeErrors = HashMap<Long, Int>()

    /** Where the last loads of the last few addresses stand. */
    private val read = object : LinkedHashMap<String, Long>() {
        override fun removeEldestEntry(eldest: Map.Entry<String, Long>) = size > ADDRESSES_KEPT
    }

    /** The outage: its first error, and when that came. */
    private var failure: Failure? = null
    private var brokenSinceMs = 0L

    /** The most that has passed on the way back to a load's place in this outage, and when that was. See [passes]. */
    private var passedBytes = 0L
    private var passedAtMs = Long.MIN_VALUE

    /** Null while there is a picture, while nobody waits, and without a network. */
    private var standsSinceMs: Long? = nowMs()
    private var wantedSinceMs: Long? = nowMs()
    private var onlineSinceMs: Long? = nowMs()

    /** When what was told last had begun. */
    private var toldOfMs = Long.MIN_VALUE

    private var restarts = 0
    private var wakeUps = 0

    /** Whether Dart has heard that the server refuses. */
    private var isRefusalTold = false

    /** How often it has refused, whatever it was asked for, and when it did so last or was asked again. Null: ask at once. */
    private var refusals = 0
    private var refusedNs: Long? = null

    /** So long after that it is asked again, for it may have counted a connection that has just ended. */
    private var countsMs: Long? = null

    /** How many links are tried just now. As long as there is one, whatever is refused has to wait: see [holds]. */
    private var holds = 0

    /** Whether hardly anything of the film is left to play while the server refuses. */
    private var isShort = false
    private var isOver = false

    /** Of what a channel's last part was that the server has refused, and whether it has refused one at the edge too. */
    private var refusedTrack = C.TRACK_TYPE_UNKNOWN
    private var isRefusedAtEdge = false

    /** At what address a load has failed, where Media3 may name another: see [failsAt]. */
    private val failedAt = WeakHashMap<IOException, String>()

    /** Whether nothing is wrong. Read for each piece of media that comes, without the lock. */
    @Volatile
    var isCalm = true
        private set

    /** Whether this ExoPlayer has got any media. Read for each piece that comes, too. */
    @Volatile
    private var isAlive = false

    /** Whether there has been a picture in this open. */
    @Volatile
    var wasReady = false
        private set

    /**
     * How far into a file a place may lie where the server sends all of the file in place of the part. Media3 reads
     * through it to there, and nobody sees for how long. Before the first picture the app does better with another
     * mirror. But where the load began near the file's start, the disk had what lies between, and that plays meanwhile.
     * After a break the film goes on from its buffer for a while, and only what lies far in is lost. Whatever else leads
     * to a place there, a viewer's seek or an ExoPlayer that the engine builds anew by its own choice, must not end the
     * film.
     */
    val readsThroughBytes: Long
        get() = synchronized(lock) {
            when {
                !wasReady && !isNearStart -> times.startBytes
                failure != null || looksBehind -> times.restBytes
                else -> Long.MAX_VALUE
            }
        }

    /**
     * The way to the place where the film is to go on leads through so many [bytes] that have yet to come, for nobody knows
     * where in the file it is. Before the first picture that may be no more than from a server that sends all of the file.
     */
    fun readsThrough(bytes: Long) {
        if (!wasReady && bytes > times.startBytes) throw WholeFileInstead().also { hasCounted = it }
    }

    /** Whether the load that began last did so at a place near the start of its file. */
    private var isNearStart = false

    /** The last error that counted inside a file's `open`. Media3 asks about the same one again. */
    @Volatile
    var hasCounted: IOException? = null

    private val isPatient get() = wasReady || isTorrent

    /** Whether the server refuses the film, and nothing has come since. */
    val isRefused: Boolean get() = synchronized(lock) { failure?.isRefusal == true }

    // What the player tells, on the main thread. The network may tell on any.

    /** Whether there is something to see and to hear: Media3's `STATE_READY`. */
    fun pictures(areThere: Boolean) = change {
        if (areThere) {
            wasReady = true
            restarts = 0
            placeErrors.clear()
            letInAtEdge()
        }
        standsSinceMs = since(!areThere, standsSinceMs)
    }

    /** Whether somebody waits for the stream: not while it is paused, or plays for nobody to see. */
    fun wanted(isWanted: Boolean) = change {
        if (isWanted && wantedSinceMs == null) wakeUp()
        wantedSinceMs = since(isWanted, wantedSinceMs)
    }

    /** Whether there is a network that we may use. */
    fun network(isThere: Boolean) = change {
        if (isThere && onlineSinceMs == null) {
            wakeUp()
            endTextRest()
        }
        onlineSinceMs = since(isThere, onlineSinceMs)
    }

    /**
     * Another ExoPlayer, or a new `prepare()`: what the last one loaded is begun anew. What it got may have been a
     * playlist that was taken for the film, and says nothing about the servers of its parts. If they are alive, the
     * first media is there before a load has failed twice.
     */
    fun builtAnew() = change {
        isAlive = false
        out.clear()
        gaps.clear()
        read.clear()
        settle()
    }

    /**
     * Somebody is back who was away. What went wrong meanwhile counts no more, for Android cuts off the network of an
     * app that nobody sees: each load has all its tries again. What has come still says that the source is alive.
     */
    fun forget() = change {
        failure = null
        isRefusedAtEdge = false
        out.clear()
        gaps.clear()
        endTextRest()
        placeErrors.clear()
        restarts = 0
        settle()
    }

    /** The open is over. Nobody waits any longer. */
    fun close() = change {
        isOver = true
    }

    private fun endTextRest() {
        textRestsUntilMs = Long.MIN_VALUE
        textRests = 0
    }

    /** Whoever waits asks at once. */
    private fun wakeUp() {
        wakeUps++
        refusedNs = null
    }

    private fun since(isSo: Boolean, before: Long?) = if (isSo) before ?: nowMs() else null

    private inline fun change(what: () -> Unit) {
        synchronized(lock) {
            what()
            lock.notifyAll()
        }
        onChange()
    }

    // What the loads tell and ask, on their threads.

    /** Media from [address] was read up to [place]. */
    fun received(address: String, place: Long) {
        if (!isAlive) isAlive = true
        if (isCalm) return
        synchronized(lock) {
            val load = out[address]
            if (load != null) {
                if (place <= load.reached) return
                out -= address
            }
            if (failure == null || isRefusedAtEdge || out.values.any { it.isOut }) return settle()
            failure = null
            settle()
        }
        onChange()
    }

    /** A whole part has come, of what [trackType] says. */
    fun arrived(trackType: Int) {
        synchronized(lock) {
            parts.merge(trackType, 1, Int::plus)
            if (trackType == C.TRACK_TYPE_TEXT) endTextRest()
            if (!isRefusedAtEdge || trackType != refusedTrack) return
            letInAtEdge()
        }
        onChange()
    }

    private fun letInAtEdge() {
        if (!isRefusedAtEdge) return
        isRefusedAtEdge = false
        if (out.values.none { it.isOut }) failure = null
        settle()
    }

    /**
     * The load from [address] ends with [error]. What Media3 calls a part of HLS is two loads: its init segment may lie in a
     * file of its own, and Media3 names the part's address for both.
     */
    fun failsAt(address: String, error: IOException) = synchronized(lock) { failedAt[error] = address }

    /** Null where nobody has said so. */
    fun addressOf(error: IOException): String? = synchronized(lock) { failedAt[error] }

    /** A load of media from [address] begins or ends at [place]. After a seek back that is behind the last one's. */
    fun isAt(address: String, place: Long) = synchronized(lock) { read[address] = place }

    /** The same for one that begins. */
    fun begins(address: String, place: Long) = synchronized(lock) {
        isAt(address, place)
        isNearStart = place <= times.startBytes
    }

    /**
     * On the way back to where a load was, [bytes] of what lies before that have passed: its server only sends all of the
     * file. That may take longer than the minute, which begins anew then, for the server is alive. But only more than ever
     * in this outage counts, or one that breaks off each time would never be given up.
     */
    fun passes(bytes: Long) {
        if (isCalm) return
        synchronized(lock) {
            if (bytes <= passedBytes) return
            passedBytes = bytes
            passedAtMs = nowMs()
        }
    }

    /**
     * The film goes on from another link: [address] has given it up to [place]. What went wrong with the one before is
     * over.
     */
    fun goesOnFrom(address: String, place: Long) {
        synchronized(lock) {
            out.clear()
            refusedNs = null
            isTurnedAway = false
            begins(address, place)
        }
        received(address, place)
    }

    /**
     * Another link is tried. Meanwhile the one that is refused isn't asked for: it may be the same server, and some count
     * what they are asked. As often as this is said, it has to be taken back.
     */
    fun holds(isSo: Boolean) = change { holds += if (isSo) 1 else -1 }

    /** The load from [address] is not tried again: it is there, was cancelled, or its error counts. */
    fun concluded(address: String) = synchronized(lock) {
        out -= address
        // Whoever comes back to it asks for it again.
        gaps.keys.removeAll { it.first == address }
        settle()
    }

    /** Has the stream go on without the part that has failed as [load], for this [error]. See [LeftOut]. */
    fun leaveOut(load: FailedLoad, error: IOException) = synchronized(lock) {
        // It may take a quarter of a minute for each part of six seconds, and the film loads no faster than its text.
        val isDead = load.isText && load.fault == LoadFault.CONNECTION && (load.isSilent || load.followsGap)
        if (isDead) textRestsUntilMs = nowMs() + (times.textRestMs shl minOf(textRests++, 3))
        gaps[load.address to load.place] = LeftOut(load.isText, error)
    }

    /** What is said of the part at [place] of [address], if it is left out. */
    fun gapAt(address: String, place: Long): LeftOut? = synchronized(lock) { gaps[address to place] }

    /** How many whole parts have come of what [trackType] says. */
    fun partsOf(trackType: Int): Int = synchronized(lock) { parts[trackType] ?: 0 }

    /** Whether no text is asked for just now. */
    val restsText: Boolean get() = synchronized(lock) { nowMs() < textRestsUntilMs }

    /** The film can do without what this [load] was for. But whoever would ask the server for something beside it has to know. */
    fun spares(load: FailedLoad) {
        if (!load.isTurnedAway) return
        isTurnedAway = true
        onFailure(load)
    }

    /** In how many milliseconds to try again. Null: the error counts. */
    fun failed(load: FailedLoad): Long? {
        if (load.isTurnedAway) isTurnedAway = true
        onFailure(load)
        val answer = synchronized(lock) {
            if (load.fault == LoadFault.FINAL || hasEnded()) return null
            if (isPatient || hasFilm()) again(load) else first(load)
        }
        onChange()
        return answer
    }

    private fun first(load: FailedLoad): Long? {
        if (load.failure.isRefusal && load.isFile) {
            // Once it has counted at a place it does so at once. Media3 may come back there on another way.
            if ((placeErrors[load.place] ?: 0) < TRIES_AT_A_PLACE) mayCountMs(load)?.let { return it }
            placeErrors[load.place] = TRIES_AT_A_PLACE
        }
        if (load.fault != LoadFault.CONNECTION) {
            // The server may only lack a text, or a part of a channel.
            if (!load.failure.isRefusal || load.mayBePast || load.isText || !isAlive) return null
            // The app hears of it with the first picture.
            begin(load)
            // What has come of a stream may show that in a moment, and play for a while. From then on this has its turns.
            return if (load.isFile) null else times.aliveMs.getOrNull(of(load).connections++)
        }
        if (load.isText) return ofText(load)
        val waitMs = if (load.isFile) {
            // Our Matroska reader learns by the third break at one place that it has to do without the index.
            val errors = placeErrors.merge(load.place, 1, Int::plus)!!
            times.firstMs.takeIf { errors < if (load.place == 0L) 2 else TRIES_AT_A_PLACE }
        } else {
            val errors = ++of(load).connections
            if (isAlive) times.aliveMs.getOrNull(errors - 1) else times.firstMs.takeIf { errors < 2 }
        }
        begin(load)
        return waitMs?.let { maxOf(it, load.retryAfterMs?.coerceAtMost(times.firstMostMs) ?: 0) }
    }

    /** In how many milliseconds a server that refuses may no longer count a connection of ours. Null: that isn't why. */
    fun mayCountMs(load: FailedLoad): Long? {
        val agoMs = load.endedAgoMs?.takeIf { load.failure.isRefusal && load.isFile } ?: return null
        return times.endedMs.firstOrNull { it > agoMs }?.let { it - agoMs }
    }

    /** How long a text with a broken connection waits, while the film has none. */
    private fun ofText(load: FailedLoad): Long? {
        isCalm = false
        val tries = of(load)
        // Before the first picture the film is there sooner without it.
        val row = if (wasReady) times.aliveMs else listOf(times.firstMs)
        val waitMs = row.getOrNull(tries.connections++)
        // One that says nothing for as long as all of them has had its time.
        val hadItsTime = load.isSilent || nowMs() - tries.sinceMs >= row.sum()
        if (load.followsGap || textRests > 0 || waitMs == null || hadItsTime) return null
        return maxOf(waitMs, load.retryAfterMs?.coerceAtMost(times.firstMostMs) ?: 0)
    }

    private fun again(load: FailedLoad): Long? {
        val tries = of(load)
        val status = load.failure.httpStatus
        val isRefused = failure?.isRefusal == true
        if (load.failure.isRefusal && load.mayBePast) {
            // A text is no matter of the channel's.
            if (!load.isText) refusedTrack = load.trackType
            if (isRefused) return null
        }
        // The server may only lack a text. But where it refuses the film, the text waits as that does.
        val mayBeMissing = load.mayBePast || load.isText && !isRefused
        tries.isRefused = load.failure.isRefusal && !mayBeMissing && (wasReady || hasFilm())
        if (tries.isRefused) {
            begin(load)
            refusals++
            refusedNs = System.nanoTime()
            countsMs = mayCountMs(load)
            // Whoever loads it waits for its turn.
            return 0
        }
        if (load.fault == LoadFault.ANSWER) {
            isCalm = false
            // A server that is late with one part of a channel is so with the next, and has that soon after. It isn't waited
            // for while the picture stands.
            val isGap = load.followsGap && (load.isText || load.failure.isRefusal || standsSinceMs != null)
            val isGone = load.isFile && status in GONE || isGap
            return if (isGone) null else times.answerMs.getOrNull(tries.answers++)
        }
        if (load.isText && !isRefused && onlineSinceMs != null && out.values.none { it.isOut }) return ofText(load)
        tries.connections++
        begin(load)
        return waitBefore(tries.connections, load.retryAfterMs, isAnswered = status != null)
    }

    /** Never less than without the server's word: some say 0 with each "too many". */
    private fun waitBefore(turn: Int, retryAfterMs: Long? = null, isAnswered: Boolean = false): Long {
        val row = if (isAnswered) times.busyMs else times.againMs
        val ownMs = row[minOf(turn, row.size) - 1]
        val waitMs = when {
            onlineSinceMs == null -> return times.offlineMs
            wantedSinceMs == null -> if (isAnswered) maxOf(ownMs, times.unwantedMs) else times.unwantedMs
            standsSinceMs == null || isAnswered -> ownMs
            else -> minOf(ownMs, times.standingMs)
        }
        return maxOf(waitMs, retryAfterMs?.coerceAtMost(times.againMostMs) ?: 0)
    }

    private fun of(load: FailedLoad): Out {
        val reached = read[load.address] ?: -1
        val tries = out.getOrPut(load.address) { Out(reached, load.isText, nowMs()) }
        return tries.also { it.reached = maxOf(it.reached, reached) }
    }

    /**
     * Notes an error that ends its load by a rule of Media3's own, and yet is one of the connection. Or a server has refused
     * what isn't asked for in its turn: a channel's part at its edge too, or a film before its first picture.
     */
    fun noted(failure: Failure) {
        synchronized(lock) {
            begin(failure)
            if (failure.isRefusal) isRefusedAtEdge = true
        }
        onChange()
    }

    private fun begin(load: FailedLoad) = begin(load.failure)

    /** The first one is told, but for a refusal: that one needs another link. */
    private fun begin(error: Failure) {
        isCalm = false
        val first = failure
        if (first == null) {
            brokenSinceMs = nowMs()
            passedBytes = 0
            passedAtMs = Long.MIN_VALUE
        }
        if (first != null && (first.isRefusal || !error.isRefusal)) return
        failure = error
        isRefusalTold = false
        isShort = false
        refusals = 0
    }

    private fun settle() {
        isCalm = failure == null && out.isEmpty()
    }

    /**
     * Holds up a loading thread, which has let go of its connection, for [ms]. It returns earlier when the
     * network comes back, and when somebody waits for the stream again.
     *
     * @throws InterruptedException when the load is cancelled, or the open is over
     */
    fun pause(ms: Long) {
        val untilNs = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(ms)
        synchronized(lock) {
            val turn = wakeUps
            while (turn == wakeUps && !isOver) {
                val leftMs = TimeUnit.NANOSECONDS.toMillis(untilNs - System.nanoTime() + 999_999)
                if (leftMs <= 0) return
                lock.wait(leftMs)
            }
            if (isOver) throw InterruptedException()
        }
    }

    /**
     * Holds up a loading thread before it asks for [address], if the server has refused that. For how long changes while it
     * waits: with what is left of the film, and with whether somebody waits for it. Of several loads that the server has
     * refused one goes at each turn.
     *
     * @throws InterruptedException when the load is cancelled, or the open is over
     */
    fun awaitTurn(address: String): Unit = synchronized(lock) {
        while (!isOver) {
            val leftMs = leftOfTurn(address)
            if (leftMs == null) lock.wait() else if (leftMs > 0) lock.wait(leftMs) else break
        }
        if (isOver) throw InterruptedException()
        if (out[address]?.isRefused == true) refusedNs = System.nanoTime()
    }

    private fun leftOfTurn(address: String): Long? {
        val turnMs = turnMs(address) ?: return null
        val sinceNs = refusedNs ?: return 0
        return turnMs - TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - sinceNs)
    }

    /** The server gives [address]. If it had refused that, whoever else waits needn't any longer. */
    fun letIn(address: String) = synchronized(lock) {
        val load = out[address] ?: return
        if (!load.isRefused) return
        // Where in it that was is all the same, unless the connection had broken there too.
        if (load.connections == 0) out -= address else load.isRefused = false
        refusedNs = null
        lock.notifyAll()
    }

    /** How long after the last answer it is the turn of [address], as things are now. Null: not before that changes. */
    fun turnMs(address: String): Long? = synchronized(lock) {
        when {
            out[address]?.isRefused != true -> 0
            wantedSinceMs == null || holds > 0 -> null
            countsMs != null -> countsMs
            !isShort -> times.refusedMs[(refusals - 1).coerceIn(times.refusedMs.indices)]
            refusals <= 1 -> 0
            else -> standingTurnMs()
        }
    }

    private fun standingTurnMs(): Long {
        val standsMs = standsSinceMs?.let { nowMs() - it } ?: 0
        return if (standsMs >= times.longMs) times.refusedLongMs else times.refusedShortMs
    }

    // What the player asks, on the main thread.

    /**
     * In how many milliseconds to prepare the stream anew, after an error of the connection, or a refusal, has stopped the
     * player. Null: it counts.
     */
    fun restartAfterMs(isRefused: Boolean = false): Long? = synchronized(lock) {
        if (!isPatient || hasEnded()) null else if (isRefused) standingTurnMs() else waitBefore(++restarts)
    }

    /** What there is to do, with so much of the film loaded ahead ([aheadMs]) if that is known. [OutageTimer] asks. */
    fun look(aheadMs: Long? = null): Look = synchronized(lock) {
        val failure = failure
        if (isOver || failure == null || !isPatient) return NOTHING
        val isNews = failure.isRefusal && !isRefusalTold
        if (failure.isRefusal) {
            isRefusalTold = true
            if (wantedSinceMs != null) runsShort(isShortOf(aheadMs))
        }
        val againMs = times.lookMs.takeIf { failure.isRefusal && !isShort && wantedSinceMs != null }
        val stoppedMs = stoppedSince() ?: return Look(failure.takeIf { isNews }, null, againMs)
        val fromMs = maxOf(stoppedMs, onlineSinceMs ?: Long.MIN_VALUE)
        val tell = failure.takeIf { isNews || !failure.isRefusal && fromMs > toldOfMs }
        toldOfMs = maxOf(toldOfMs, fromMs)
        val leftMs = leftMs() ?: return Look(tell, null, null)
        return if (leftMs > 0) Look(tell, null, minOf(leftMs, againMs ?: leftMs)) else Look(tell, failure, null)
    }

    /** With each jump the picture stands for a moment, also inside of what is loaded. */
    private fun isShortOf(aheadMs: Long?): Boolean {
        val standsMs = standsSinceMs?.let { nowMs() - it }
        return if (aheadMs == null) standsMs != null
        else aheadMs <= times.shortMs || standsMs != null && standsMs >= times.lookMs
    }

    /** Whoever waits for a server that refuses asks at once when that begins. */
    private fun runsShort(isSo: Boolean) {
        if (isSo && !isShort && countsMs == null) {
            wakeUp()
            lock.notifyAll()
        }
        isShort = isSo
    }

    /** Since when the picture stands still for the outage, and somebody waits for it. */
    private fun stoppedSince(): Long? {
        val standsMs = standsSinceMs ?: return null
        val wantedMs = wantedSinceMs ?: return null
        return if (failure == null) null else maxOf(brokenSinceMs, standsMs, wantedMs)
    }

    /** What is left of the minute, or null when none runs. */
    private fun leftMs(): Long? {
        val stoppedMs = stoppedSince() ?: return null
        val onlineMs = onlineSinceMs ?: return null
        val patienceMs = if (isTorrent) times.torrentPatienceMs else times.patienceMs
        return maxOf(stoppedMs, onlineMs, passedAtMs) + patienceMs - nowMs()
    }

    private fun hasEnded() = isOver || isPatient && leftMs().let { it != null && it <= 0 }

    private companion object {
        val NOTHING = Look(null, null, null)
    }
}

/**
 * Runs the minute of an [outage]: the player makes one of these for each open. [onStands] is told when
 * the picture has stopped for the outage, or the server refuses, and [onOver] once, when it has lasted too long. That
 * comes on time, also in the middle of a try.
 */
internal class OutageTimer(
    private val outage: Outage,
    private val main: Alarms,
    /** How much of the film is loaded ahead, if there is a player. */
    private val aheadMs: () -> Long?,
    private val onStands: (Failure) -> Unit,
    private val onOver: (Failure) -> Unit,
) {
    @Volatile
    private var isDone = false
    private val isAsked = AtomicBoolean()

    private val look: Runnable = Runnable(::look)

    init {
        outage.onChange = { if (!isDone && isAsked.compareAndSet(false, true)) main.later(0, look) }
    }

    private fun look() {
        // In this order: or the look for a change in between would be cancelled, and none asked for again.
        main.cancel(look)
        isAsked.set(false)
        if (isDone) return
        val now = outage.look(aheadMs())
        now.againInMs?.let { main.later(it, look) }
        now.tell?.let(onStands)
        val over = now.over ?: return
        if (isDone) return
        end()
        onOver(over)
    }

    fun end() {
        isDone = true
        outage.onChange = {}
        main.cancel(look)
    }
}
