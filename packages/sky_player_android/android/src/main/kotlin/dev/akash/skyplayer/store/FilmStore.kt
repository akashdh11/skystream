package dev.akash.skyplayer.store

import android.net.Uri
import android.os.SystemClock
import android.util.Log
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.upstream.Loader.UnexpectedLoaderException
import dev.akash.skyplayer.errors.FileSigns
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.errors.failedLoad
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.errors.signsIn
import dev.akash.skyplayer.net.AnotherFile
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.net.Spare
import java.io.Closeable
import java.io.IOException
import java.io.InterruptedIOException
import java.util.TreeMap
import kotlin.concurrent.thread

private const val TAG = "SkyPlayer"

/** So much is read at once. */
private const val PIECE_BYTES = 64 shl 10

/** So much is loaded ahead as long as nobody knows how much of the film that is. */
private const val AHEAD_BYTES = 64L shl 20

/** Once it has all that it wants, it goes on when so much is free. */
private const val FREE_MS = 20_000L

/** So much stays behind the picture, for a jump back. */
private const val BEHIND_MS = 30_000L

/** A connection that nobody has read from for so long isn't trusted any more, and many a server has closed it. */
private const val LONGEST_REST_MS = 60_000L

/**
 * For so long whoever jumps ahead waits for the connection that is there, while nobody can say how fast it is, and no farther
 * than this. A film's index lies at its end, and a player that has just begun wants it at once.
 */
private const val UNSURE_MS = 1_000L
private const val UNSURE_BYTES = 16L shl 20

/** Another connection has to come up to speed, once it is there. */
private const val SPEED_UP_MS = 500L

/** An answer that took longer has waited for a server that refused before it. */
private const val LONGEST_ANSWER_MS = 3_000L

/** How often somebody who waits looks whether it is still worth it, and over how long the speed is taken. */
private const val LOOK_MS = 100L
private const val PACE_MS = 500L

/** What is left where the device's storage fails: the film comes as without a store. */
private const val SPARE_SLOT_BYTES = 256 shl 10
private const val SPARE_SLOTS = 8

private val NOTHING = ByteArray(0)

/**
 * Media3 has both of a load that goes from a film's beginning to its index and back: "send a part only if the film is still
 * the one with this mark". The store asks for much more than that load, for longer, and maybe a server that has other marks.
 * That one would send all of the film each time.
 */
private const val CONDITION = "If-Range"
private const val MARK = "ETag"

/** Whoever looks for one writes its name in small letters or not. */
internal fun withoutMark(headers: Map<String, List<String>>): Map<String, List<String>> =
    TreeMap<String, List<String>>(String.CASE_INSENSITIVE_ORDER).apply {
        putAll(headers)
        remove(MARK)
    }

/**
 * What lies between the network and Media3 for a film that is one file: more of it than Media3 can hold, outside the Java
 * heap. One thread fills it, over one connection, and asks again by the rules of the [Outage] when that fails. As long as
 * there is something of the film, neither Media3 nor the viewer notices.
 *
 * It holds three parts of the film: its beginning, its end from where the index was looked for, and a window that goes
 * along with whoever reads. A jump inside of that asks nobody. For any other the old connection is closed first, and
 * what was there goes when the first bytes of the new place are there. Nobody asks for these before they are waited for:
 * a new ExoPlayer reads the film's beginning and its index first, and then goes on in the middle. So what is missing of
 * these two isn't asked for either, once there is something of the middle.
 *
 * All of it is guarded by one lock, which is held for a moment only. The main thread takes it where memory is short.
 */
internal class FilmStore(
    private var room: Room,
    private var size: StoreSize,
    private val longestRestMs: Long = LONGEST_REST_MS,
    private val nowMs: () -> Long = SystemClock::elapsedRealtime,
) : Closeable {
    /** A connection. Its next byte belongs [at] that place of the film. */
    private class Line(val source: DataSource, val way: Way, val begunAt: Long, val isSpare: Boolean = false) {
        var isOpen = true
        var at = begunAt

        /** Two moments of the last second, and where it was then. */
        private var older: Pair<Long, Long>? = null
        private var newer: Pair<Long, Long>? = null

        fun came(count: Int, nowMs: Long) {
            at += count
            if (newer.let { it == null || nowMs - it.first >= PACE_MS }) {
                older = newer
                newer = nowMs to at
            }
        }

        /** For [ms] nobody has read from it, which says nothing about its speed. */
        fun rested(ms: Long) {
            older = older?.let { it.first + ms to it.second }
            newer = newer?.let { it.first + ms to it.second }
        }

        /** In how many milliseconds it is at [place], if it goes on like this. Null: nobody knows. */
        fun msTo(place: Long, nowMs: Long): Long? {
            val (sinceMs, from) = older ?: return null
            val bytes = at - from
            return if (bytes <= 0 || nowMs <= sinceMs) null else (place - at) * (nowMs - sinceMs) / bytes
        }
    }

    private val lock = Object()

    // Guarded by the lock.
    private var head = Stretch(room)
    private var body = Stretch(room)
    private var tail = Stretch(room)
    private var headBytes = 0L
    private var tailBytes = 0L

    @Volatile
    private var line: Line? = null
    private var last: Pair<Way, DataSource>? = null

    /** Connections that somebody else has opened, until the thread takes the last of them. */
    private val given = ArrayDeque<Line>()

    /** Whether they come from another link than Media3 knows of. */
    private var hasOtherLink = false

    /** What the reader gets when it comes to where the film breaks off. */
    private var error: IOException? = null

    /** Whether the reader has got that, or an early end: Media3 comes back for more only with another load. */
    @Volatile
    var hasToldEnd = false
        private set

    /** Whether the thread is to leave what it is at. */
    private var isTurned = false

    /** Whether somebody wants to know if the server still gives the film, also where there is no room for more. */
    private var isAsked = false

    /** Whether nobody is there. */
    private var sleeps = false

    /** Where the server says that there is no more, though the film was to be longer. */
    private var endsAt = Long.MAX_VALUE

    /** The number of whoever reads now. */
    @Volatile
    var reader = 0
        private set

    /** Since when they are where they are. */
    private var jumpedAtMs = 0L

    /** Whether they wait for what isn't here. */
    private var isWaiting = false

    private var restsSinceMs = 0L

    /** The way to the server, and what is asked for there. */
    private lateinit var way: Way
    private lateinit var spec: DataSpec

    /** How long the last answer took. */
    private var openMs = 0L

    /** Whether it is in memory that Android counts as the app's. */
    val isMemory = size.isMemory

    @Volatile
    private var worker: Thread? = null

    @Volatile
    private var isOver = false

    /** How many bytes the film has, and what its server has said of it. */
    @Volatile
    var filmBytes = 0L
        private set

    @Volatile
    var uri: Uri? = null
        private set

    @Volatile
    var headers: Map<String, List<String>> = emptyMap()
        private set

    /** What its server has said of this file at [address]. */
    private var signs = FileSigns()

    /**
     * Whether the film was closed since. Another file may lie at [address] by now, and nobody goes on before that is known:
     * not even whoever read here until then, and comes late.
     */
    @Volatile
    var isDoubted = false

    /** What was asked for the last time. A redirect may have led elsewhere: see [uri]. */
    @Volatile
    var address: Uri? = null
        private set

    /** Up to where whoever plays has read, and up to where it is here from there. */
    @Volatile
    private var readAt = 0L

    @Volatile
    private var filledTo = 0L

    /** Whether it has all that it wants for now, or can't go on. */
    @Volatile
    var rests = false
        private set

    /** How long the film is, or zero. */
    @Volatile
    var lengthMs = 0L
        set(value) {
            field = value
            synchronized(lock) { lock.notifyAll() }
        }

    /** Whether there is more of the film here than whoever plays has read. */
    val hasMore get() = filledTo > readAt

    /** How much memory it has now. */
    val heldBytes get() = if (isMemory) allBytes else 0

    /** How much of the storage. */
    val diskBytes get() = if (isMemory) 0 else allBytes
    private val allBytes get() = synchronized(lock) { head.heldBytes + body.heldBytes + tail.heldBytes }

    /** How much of the film is here that Media3 hasn't read. */
    val aheadMs: Long
        get() {
            val bytes = filledTo - readAt
            return if (bytes <= 0 || lengthMs <= 0) 0 else (bytes.toDouble() * lengthMs / filmBytes).toLong()
        }

    /**
     * Takes over the open [source], whose answer to [spec] took [tookMs] to come, and names all of the film's [bytes]. Of
     * these somebody has read the [first]. From now on the film is read here, and asked for by the same [way]. Gives the
     * number for [read].
     */
    fun begin(
        source: DataSource,
        spec: DataSpec,
        bytes: Long,
        tookMs: Long,
        way: Way,
        first: ByteArray = NOTHING,
    ): Int = synchronized(lock) {
        this.spec = spec.withoutCondition()
        this.way = way
        address = spec.uri
        uri = source.uri
        headers = withoutMark(source.responseHeaders)
        signs = signsIn(source.responseHeaders)
        filmBytes = bytes
        openMs = minOf(tookMs, LONGEST_ANSWER_MS)
        layOut(size.headBytes, size.tailBytes)
        readAt = spec.position
        val line = Line(source, way, spec.position, isSpare = spec.customData == Spare)
        this.line = line
        last = way to source
        jumpedAtMs = nowMs()
        if (first.isNotEmpty()) came(line, first, first.size)
        way.onRest(false)
        worker = thread(start = false, name = "SkyPlayer store", block = ::work)
        if (isOver) room.close() else worker?.start()
        ++reader
    }

    private fun DataSpec.withoutCondition(): DataSpec =
        buildUpon().setHttpRequestHeaders(httpRequestHeaders.filterKeys { !it.equals(CONDITION, ignoreCase = true) }).build()

    private fun layOut(headBytes: Long, tailBytes: Long) {
        this.headBytes = minOf(headBytes, filmBytes)
        this.tailBytes = tailBytes
        head = Stretch(room)
        body = Stretch(room, maxOf(room.bytes - headBytes - tailBytes, room.slotBytes.toLong()))
        tail = Stretch(room).also { it.begin(filmBytes) }
    }

    // What the reader does, on Media3's loading thread. Another ExoPlayer may come before the last one has gone.

    /**
     * Whoever plays goes on where [spec] begins, and what isn't here is asked for as it says, by their [way]. Gives the
     * number for [read], or null when it is closed.
     */
    fun open(spec: DataSpec, way: Way): Int? = synchronized(lock) {
        if (isOver) return null
        if (isDoubted) throw InterruptedIOException()
        val place = spec.position
        if (way.outage !== this.way.outage) {
            // Another open, which has its reasons not to trust the last one's connection.
            turn()
            way.onRest(rests)
            hasOtherLink = false
        }
        val address = address.takeIf { hasOtherLink } ?: spec.uri
        if (!hasOtherLink) this.way = way
        this.spec = spec.withoutCondition().withUri(address)
        if (address != this.address) signs = FileSigns()
        this.address = address
        readAt = place
        jumpedAtMs = nowMs()
        isWaiting = false
        error = null
        hasToldEnd = false
        sleeps = false
        endsAt = Long.MAX_VALUE
        if (missing(place) == place && !isServed(place)) beginTail(place)
        moved()
        lock.notifyAll()
        ++reader
    }

    /** The index has a part of its own, from [place] on. So the window stays where it is while that is read. */
    private fun beginTail(place: Long) {
        if (tail.from == filmBytes && place in filmBytes - tailBytes..<filmBytes) tail.begin(place)
    }

    /** Waits until the first byte is here from where [who] has opened it, or says why it can't be had. */
    fun awaitFirst(who: Int) = synchronized(lock) {
        while (readAt < minOf(filmBytes, endsAt) && partAt(readAt).spot(readAt) == null) awaitMore(who)
        isWaiting = false
    }

    /** As [DataSource.read], for whoever has the number [who]: it waits for the film to come. */
    fun read(who: Int, bytes: ByteArray, offset: Int, length: Int): Int = synchronized(lock) {
        while (true) {
            if (who != reader || isOver) throw InterruptedIOException()
            if (length == 0) return 0
            if (readAt >= minOf(filmBytes, endsAt)) {
                hasToldEnd = readAt < filmBytes
                return C.RESULT_END_OF_INPUT
            }
            val count = copy(readAt, bytes, offset, length)
            if (count > 0) {
                isWaiting = false
                readAt += count
                if (rests && isRoomAgain(filledTo - readAt)) lock.notifyAll()
                return count
            }
            awaitMore(who)
        }
        @Suppress("UNREACHABLE_CODE") 0
    }

    private fun awaitMore(who: Int) {
        if (who != reader || isOver) throw InterruptedIOException()
        error?.let {
            hasToldEnd = true
            throw it
        }
        turnUnlessServed()
        if (!isWaiting) {
            isWaiting = true
            lock.notifyAll()
        }
        await(who, LOOK_MS.takeIf { line?.at != missing(readAt) } ?: 0)
    }

    private fun await(who: Int, ms: Long) = try {
        lock.wait(ms)
    } catch (_: InterruptedException) {
        // By now somebody else may wait.
        if (who == reader) isWaiting = false
        throw InterruptedIOException()
    }

    /** So many bytes of the film that are here, and where they begin. */
    class Piece(val place: Long, val bytes: ByteArray) {
        val end get() = place + bytes.size
    }

    /**
     * What another link can show by that it leads to the same film: [most] bytes in front of the first that is missing, so
     * that the film can go on behind them. Or others, where there are none. Null: not even [least] of them are here.
     */
    fun piece(most: Int, least: Int): Piece? = synchronized(lock) {
        if (isOver) null
        else listOf(missing(readAt) ?: filmBytes, body.to, head.to, tail.to).firstNotNullOfOrNull { before(it, most, least) }
    }

    private fun before(end: Long, most: Int, least: Int): Piece? {
        if (end == 0L) return null
        val part = partAt(end - 1)
        if (end - 1 !in part) return null
        val place = maxOf(part.from, end - most)
        val bytes = ByteArray((end - place).toInt())
        var got = 0
        while (got < bytes.size) got += copy(place + got, bytes, got, bytes.size - got).also { if (it == 0) return null }
        return Piece(place, bytes).takeIf { got >= least }
    }

    /**
     * From now on what is missing is asked for at [address], by the [way] there. Its [source] is open [at] some place, and
     * the film goes on over that if it is the right one. What Media3 asks for by the way that it knows is asked for here
     * too. False: it is closed, or nobody would read what comes ([hasToldEnd]). Then the [source] stays with whoever has
     * opened it.
     */
    fun goOnFrom(address: Uri, way: Way, source: DataSource, at: Long): Boolean = synchronized(lock) {
        if (isOver || hasToldEnd) return false
        hasOtherLink = true
        signs = signsIn(source.responseHeaders)
        this.address = address
        this.way = way
        spec = spec.withUri(address)
        error = null
        endsAt = Long.MAX_VALUE
        given += Line(source, way, at)
        last = way to source
        turn()
        way.onRest(rests)
        lock.notifyAll()
        true
    }

    /** As much from [place] on as is here in one piece. Zero: nothing is. It asks for nothing. */
    fun peek(place: Long, bytes: ByteArray, offset: Int, length: Int): Int =
        synchronized(lock) { if (isOver) 0 else copy(place, bytes, offset, length) }

    private fun copy(place: Long, bytes: ByteArray, offset: Int, length: Int): Int {
        if (place >= filmBytes) return 0
        val spot = partAt(place).spot(place) ?: return 0
        val count = minOf(spot.count, length)
        return try {
            room.read(spot.slot, spot.at, bytes, offset, count)
            count
        } catch (e: IOException) {
            goStraight(e)
            0
        }
    }

    /** The connection that runs is left when it is of no use to whoever waits. */
    private fun turnUnlessServed() {
        val place = missing(readAt) ?: return
        if (!isServed(place)) turn()
    }

    private fun turn() {
        val line = line ?: return
        isTurned = true
        worker?.interrupt()
        line.way.hangUp()
    }

    /** Whether the connection that is there is at [place] sooner than another would be. */
    private fun isServed(place: Long): Boolean {
        val line = line ?: return false
        if (place <= line.at || !line.isOpen) return place == line.at
        // Another connection would come by here as well, and later.
        if (way.sendsWhole()) return true
        val inMs = line.msTo(place, if (rests) restsSinceMs else nowMs())
            ?: return place - line.at <= UNSURE_BYTES && nowMs() - jumpedAtMs < UNSURE_MS
        return inMs <= openMs + SPEED_UP_MS
    }

    // Where what is.

    /** The part that [place] belongs to, there or not. */
    private fun partAt(place: Long) = if (place < headBytes) head else if (place >= tail.from) tail else body

    /** The first byte from [place] on that isn't here. Null: all is, up to the film's end. */
    private fun missing(place: Long): Long? {
        var at = place
        while (at < filmBytes) {
            val part = partAt(at)
            // The film's beginning has no gaps.
            if (at !in part) return if (part === head) head.to else at
            at = part.to
        }
        return null
    }

    private fun moved() {
        filledTo = maxOf(readAt, missing(readAt) ?: filmBytes)
    }

    // What the thread does.

    private fun work() {
        val piece = ByteArray(PIECE_BYTES)
        try {
            while (true) {
                val place = synchronized(lock) { next() }
                if (place != null) fill(place, piece) else if (isOver) break else letGo()
            }
        } finally {
            synchronized(lock) { isOver = true }
            do letGo() while (line != null)
            synchronized(lock) {
                room.close()
                lock.notifyAll()
            }
        }
    }

    /** Waits until something is to be fetched, and says from where on. Null: the connection isn't needed any more. */
    private fun next(): Long? {
        while (!isOver) {
            try {
                if (isTurned || given.isNotEmpty()) return null
                val wants = missing(readAt).takeIf { error == null && !sleeps && it != null && it < endsAt }
                val place = if (wants != null && isServed(wants)) line?.at else wants
                if (place != null && (isWaiting || !drops(place)) && (space(place) > 0 || isAsked && line == null)) {
                    rest(false)
                    return place
                }
                rest(true)
                val isDone = sleeps || line.let { it == null || !it.isOpen || it.at >= minOf(filmBytes, endsAt) }
                val leftMs = if (isDone) 0 else restsSinceMs + longestRestMs - nowMs()
                if (line == null) lock.wait() else if (leftMs > 0) lock.wait(leftMs) else return null
            } catch (_: InterruptedException) {
                // Whoever did that has said why.
            }
        }
        return null
    }

    /**
     * Whether another connection for [place] would cost something as long as nobody waits for it: the window would begin
     * anew there, and lose what it has. Or whoever reads has only come for the film's beginning or its index, and what they
     * go back to has a connection already.
     */
    private fun drops(place: Long): Boolean {
        val part = partAt(place)
        return when {
            body.bytes == 0L -> false
            part === body -> place != body.to && place !in body
            else -> part === partAt(readAt) && line?.at != place
        }
    }

    private fun rest(rests: Boolean) {
        if (rests == this.rests) return
        if (rests) restsSinceMs = nowMs() else line?.rested(nowMs() - restsSinceMs)
        this.rests = rests
        way.onRest(rests)
    }

    private fun isRoomAgain(aheadBytes: Long): Boolean {
        val wants = wantedBytes()
        return aheadBytes <= wants - minOf(bytesOf(FREE_MS) ?: Long.MAX_VALUE, wants / 2)
    }

    /** How much may be fetched for [place] at once. Zero: there is no room, or enough is here. */
    private fun space(place: Long): Int {
        val part = partAt(place)
        val end = if (part === head) headBytes else if (part === tail) filmBytes else tail.from
        val most = minOf(end - place, PIECE_BYTES.toLong())
        // It only passes by here, on its way to what is missing.
        if (place in part) return minOf(most, part.to - place).toInt()
        if (isMemory) dropBehind()
        if (part === body) {
            val aheadBytes = place - readAt
            if (if (rests) !isRoomAgain(aheadBytes) else aheadBytes >= wantedBytes()) return 0
        }
        if (part.to != place) return minOf(most, room.slotBytes.toLong()).toInt()
        val spot = part.end() ?: run {
            dropBehind()
            part.end()
        }
        return minOf(most, spot?.count?.toLong() ?: 0).toInt()
    }

    /** Whoever reads the index comes back to the window. Whoever has jumped beyond that needs the room in it. */
    private fun dropBehind(keepsBytes: Long = behindBytes()) {
        if (partAt(readAt) === body) body.dropBefore(readAt - keepsBytes)
    }

    /** How much of the film is to be here ahead of whoever reads. What Media3 holds itself counts. */
    private fun wantedBytes(): Long {
        val most = body.mostBytes - behindBytes() - room.slotBytes
        val byTime = bytesOf(size.aheadMs)?.let { maxOf(it - size.media3Bytes, size.leastBytes) }
        return maxOf(minOf(byTime ?: AHEAD_BYTES, most), PIECE_BYTES.toLong())
    }

    /** The picture is behind whoever reads by what Media3 holds. */
    private fun behindBytes() =
        minOf((bytesOf(BEHIND_MS) ?: 0) + size.media3Bytes, body.mostBytes / size.behindShare)

    private fun bytesOf(ms: Long): Long? =
        if (lengthMs <= 0) null else (filmBytes.toDouble() * ms / lengthMs).toLong()

    /** Reads on at [place], over the connection that is there if it is the right one. */
    private fun fill(place: Long, piece: ByteArray) {
        try {
            val line = line
            if (line == null || !line.isOpen || line.at != place) return ask(place)
            val most = synchronized(lock) { space(place) }
            if (most == 0) return
            val count = line.source.read(piece, 0, most)
            synchronized(lock) {
                if (!isTurned) came(line, piece, count)
                lock.notifyAll()
            }
        } catch (e: IOException) {
            broke(e)
        } catch (e: Exception) {
            broke(UnexpectedLoaderException(e))
        } catch (e: OutOfMemoryError) {
            broke(UnexpectedLoaderException(e))
        }
    }

    /**
     * The old connection goes first: there are hosts that allow one. That may take a moment, and then it is looked at once
     * more what is wanted.
     */
    private fun ask(place: Long) {
        if (line != null) return letGo()
        val (source, to) = synchronized(lock) {
            if (isOver || sleeps || given.isNotEmpty() || missing(readAt) != place) return
            isAsked = false
            // The connection that was to come by there hasn't.
            if (place != body.to) beginTail(place)
            // One of the same way is opened again, as Media3 does it.
            val source = last?.takeIf { it.first === way }?.second ?: way.source()
            last = way to source
            line = Line(source, way, place, isSpare = spec.customData == Spare)
            // Whoever says where it ends, for the film's last part, has the server told, too.
            val bytes = if (spec.length == C.LENGTH_UNSET.toLong()) spec.length else filmBytes - place
            source to spec.buildUpon().setPosition(place).setLength(bytes).build()
        }
        val sinceMs = nowMs()
        source.open(to)
        val saysBytes = source.responseHeaders["Content-Range"]?.firstOrNull()?.substringAfterLast('/')?.toLongOrNull()
        synchronized(lock) {
            openMs = minOf(nowMs() - sinceMs, LONGEST_ANSWER_MS)
            // One that is still being written grows.
            if (saysBytes != null && saysBytes < filmBytes) throw AnotherFile()
        }
    }

    private fun came(line: Line, bytes: ByteArray, count: Int) {
        if (count == C.RESULT_END_OF_INPUT) {
            endsAt = line.at
            return
        }
        val part = partAt(line.at)
        if (line.at !in part) {
            if (drops(line.at) && !isWaiting) {
                // Whoever was to get it has gone back to what is here.
                isTurned = true
                return
            }
            if (part.to != line.at) part.begin(line.at)
            val spot = part.end()
            if (spot == null || spot.count < count) {
                // Somebody has taken the room away meanwhile.
                isTurned = true
                return
            }
            try {
                room.write(spot.slot, spot.at, bytes, count)
            } catch (e: IOException) {
                goStraight(e)
                // These bytes are lost.
                isTurned = true
                return
            }
            part.wrote(count)
        }
        line.came(count, nowMs())
        moved()
        // Whoever has waited has it now, and says so anew when it isn't enough.
        if (filledTo > readAt) isWaiting = false
    }

    /**
     * The connection has failed, or the server has refused it. In `open` the outage has been asked already: only what counts
     * gets out of there.
     */
    private fun broke(e: IOException) {
        val (broken, outage) = synchronized(lock) { line.takeIf { !isTurned && !isOver } to way.outage }
        closeLine()
        // Where we have hung up ourselves nothing has failed, and it is asked for again.
        if (broken == null || e.has<HungUp>()) return
        val afterMs = if (broken.isSpare || e === outage.hasCounted) null
        else outage.failed(failedLoad(spec.buildUpon().setPosition(broken.begunAt).build(), e, isFile = true))
        if (afterMs != null) {
            try {
                outage.pause(afterMs)
            } catch (_: InterruptedException) {
                // Somebody goes elsewhere in the film, or it is over.
            }
            return
        }
        if (!broken.isSpare) outage.hasCounted = e
        synchronized(lock) {
            if (!isTurned) error = e
            lock.notifyAll()
        }
    }

    /** It stays known where the connection was: whoever waits for that place still does. */
    private fun closeLine() {
        val line = line ?: return
        if (!line.isOpen) return
        DataSourceUtil.closeQuietly(line.source)
        synchronized(lock) { line.isOpen = false }
    }

    /** Lets go of the connection, and goes on with one that was given. */
    private fun letGo() {
        do {
            closeLine()
            val isLast = synchronized(lock) {
                line = given.removeFirstOrNull()
                isTurned = false
                // It was for the connection that is gone.
                Thread.interrupted()
                given.isEmpty()
            }
        } while (!isLast)
    }

    /** The device's storage has failed. From now on only a little is kept, in the Java heap. */
    private fun goStraight(e: IOException) {
        Log.w(TAG, "The film's store has failed: ${e.javaClass.name}")
        room.close()
        room = HeapRoom(SPARE_SLOT_BYTES, SPARE_SLOTS)
        layOut(headBytes = 0, tailBytes = 0)
        moved()
        turnUnlessServed()
        lock.notifyAll()
    }

    // What others want of it.

    /** Somebody is back, or presses play. After a long rest it is asked at once whether the server still gives the film. */
    fun goOn() = synchronized(lock) {
        sleeps = false
        if (line == null) isAsked = true
        lock.notifyAll()
    }

    /**
     * Nobody trusts the connection any more. The next byte that is missing is asked for over another, and at once, though
     * there is no room for more: what is here plays meanwhile. While it [sleep]s that waits until somebody is back.
     */
    fun askAnew() = synchronized(lock) {
        turn()
        isAsked = true
        lock.notifyAll()
    }

    /**
     * Nobody may come back for hours. What is here stays, and the connection goes, until somebody opens it or it [goOn]s.
     * That was said while [who] read. When somebody else does by now, they are back already.
     */
    fun sleep(who: Int = reader) = synchronized(lock) {
        if (who != reader) return
        sleeps = true
        lock.notifyAll()
    }

    /** The same where nothing is to stay: as [close]. Tells whether nobody else reads it by now. */
    fun closeFor(who: Int): Boolean {
        synchronized(lock) {
            if (who != reader) return false
            isOver = true
        }
        close()
        return true
    }

    /** Whether [way] leads to the same film at [address]: an interceptor may change what comes from there. */
    fun isAt(address: Uri, way: Way) = synchronized(lock) {
        ::way.isInitialized && this.address == address && this.way.interceptor == way.interceptor
    }

    /** Whether its server says by these [headers] that the file at [address] isn't this one any more. */
    fun hasChanged(headers: Map<String, List<String>>): Boolean = synchronized(lock) { signs.with(signsIn(headers)) == null }

    /** The server at the new [address] has said this with the bytes by which the film was known. */
    fun isKnownBy(headers: Map<String, List<String>>) = synchronized(lock) { signs = signsIn(headers) }

    /**
     * The open that this [outage] belongs to is over. What is here waits for the next one, which may have come already: then
     * it is that one's. Nobody can have come to a film that [isDoubted].
     */
    fun leave(outage: Outage?) {
        synchronized(lock) {
            if (!isDoubted && (!::way.isInitialized || way.outage !== outage)) return
            ++reader
            sleeps = true
            turn()
            lock.notifyAll()
        }
    }

    /** The next open has other wishes. The room stays as large as it is. */
    fun wants(size: StoreSize) = synchronized(lock) { if (size.isMemory == isMemory) this.size = size }

    /** Half of it goes, for memory is short: first what lies behind, then what is farthest ahead. False: there is hardly any. */
    fun halve(): Boolean = synchronized(lock) {
        if (isOver || body.mostBytes <= 2 * room.slotBytes) return false
        shrinkTo(headBytes + tailBytes + body.mostBytes / 2)
        true
    }

    /** No more than [bytes] from now on. */
    fun shrinkTo(bytes: Long) = synchronized(lock) {
        if (isOver) return
        body.mostBytes = maxOf(minOf(body.mostBytes, bytes - headBytes - tailBytes), room.slotBytes.toLong())
        dropBehind(keepsBytes = 0)
        body.cutTo(body.mostBytes)
        moved()
        turnUnlessServed()
        lock.notifyAll()
    }

    /** The film is over. The thread lets go of all, a moment later. */
    override fun close() {
        isOver = true
        val worker = worker ?: return room.close()
        worker.interrupt()
        (line?.way ?: way).hangUp()
    }
}
