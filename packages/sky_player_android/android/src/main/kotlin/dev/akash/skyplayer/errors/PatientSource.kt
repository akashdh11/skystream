package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.net.AnotherFile
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.net.NoPages
import dev.akash.skyplayer.net.Spare
import dev.akash.skyplayer.net.reads
import java.io.IOException
import java.io.InterruptedIOException
import java.net.SocketTimeoutException
import kotlin.math.abs

/**
 * The outermost layer around the media of a stream: it tells the [outage] what comes, and stops at a web
 * page as [NoPages] does.
 *
 * Where the source [isFile], it also opens a connection again that is refused. Media3 would do that too,
 * but not at the place that was asked for: it goes to where the last connection had come to
 * (`ProgressiveMediaPeriod.java:1345-1350`). After a seek nothing plays any more then. Only an error
 * that counts gets out.
 *
 * And where a film [goesOnHere], it asks for the rest of it when the connection breaks. Media3 hears nothing of that:
 * it would begin at the first byte again, with the old extractor (`ProgressiveMediaPeriod.java:1093-1125`). A server
 * that sends all of the file again is read through to there, inside of `open`, up to [Outage.readsThroughBytes].
 * Where such a film just ends it asks whether there is more.
 *
 * Of a playlist's part that the stream goes on without ([Outage.leaveOut]) it gives nothing, without asking anybody.
 */
internal class PatientSource(
    source: DataSource,
    private val outage: Outage,
    private val isFile: Boolean,
    private val goesOnHere: () -> Boolean = { false },
    /** Whether nobody can say that the end of an answer is the film's: where [goesOnHere]. */
    private val isEndUnsure: () -> Boolean = { false },
    /** How many milliseconds ago a connection of ours to the server of an address was over, if there was one. */
    private val endedAgoMs: (Uri) -> Long? = { null },
) : DataSource {
    private val source = NoPages(source, isFile).also { if (isFile) it.addTransferListener(Passing()) }
    private var asked: DataSpec? = null
    private var address = ""
    private var place = 0L

    /** How much has come before the place that is asked for, while that is opened. Null: it is open. */
    private var passed: Long? = null

    /** Where the last answer began. */
    private var beganAt = 0L
    private var signs = FileSigns()

    /** What there is to say of what was asked for, where the stream goes on without it. */
    private var gap: LeftOut? = null

    /** With what the last part of a playlist came. The next one that is missing would be of the same kind. */
    private var lastHeaders = emptyMap<String, List<String>>()

    /** Whether it reads a text's parts. Media3 has a source of its own for each track (`HlsChunkSource.java:218`). */
    private var isOfText = false

    override fun addTransferListener(transferListener: TransferListener) =
        source.addTransferListener(transferListener)

    override fun open(dataSpec: DataSpec): Long {
        asked = dataSpec
        address = dataSpec.uri.toString()
        place = dataSpec.position
        beganAt = place
        outage.begins(address, place)
        gap = if (isFile) null else leftOut()
        if (gap != null) return C.LENGTH_UNSET.toLong()
        val length = if (dataSpec.customData == Spare) askOnce(dataSpec) else connect(dataSpec)
        if (isFile) signs = signsOf(length) else lastHeaders = source.responseHeaders
        return length
    }

    private fun leftOut(): LeftOut? {
        outage.gapAt(address, place)?.let { return it.also { isOfText = it.isText } }
        return if (isOfText && outage.restsText) LeftOut(isText = true, cause = null) else null
    }

    private fun connect(dataSpec: DataSpec): Long {
        while (true) {
            awaits { outage.awaitTurn(address) }
            // Now, for the answer may take longer than the server counts.
            val agoMs = endedAgoMs(dataSpec.uri)
            passed = 0
            try {
                return source.open(dataSpec).also {
                    passed = null
                    outage.letIn(address)
                }
            } catch (e: IOException) {
                if (!isFile) throw e.also { outage.failsAt(address, it) }
                if (isCancelled(e)) throw e.also { outage.concluded(address) }
                waitAfter(e, dataSpec, agoMs)
            }
        }
    }

    /**
     * Asks for [dataSpec], and again where the server may only have refused it for a connection of ours that has just ended, as
     * long as there [isTime].
     */
    private fun ask(dataSpec: DataSpec, isTime: () -> Boolean = { true }): Long {
        while (true) {
            val agoMs = endedAgoMs(dataSpec.uri)
            try {
                return source.open(dataSpec)
            } catch (e: IOException) {
                if (isCancelled(e) || !isTime()) throw e
                val afterMs = outage.mayCountMs(failedLoad(dataSpec, e, isFile = true, endedAgoMs = agoMs)) ?: throw e
                DataSourceUtil.closeQuietly(source)
                awaits { outage.pause(afterMs) }
            }
        }
    }

    /** For what the film can do without. The film waits meanwhile, so a server that is slow to refuse it isn't asked again. */
    private fun askOnce(dataSpec: DataSpec): Long = try {
        val untilMs = outage.nowMs() + QUICK_MS
        ask(dataSpec) { outage.nowMs() < untilMs }
    } catch (e: IOException) {
        if (!isCancelled(e)) outage.spares(failedLoad(dataSpec, e, isFile = true))
        throw e
    }

    /**
     * Waits until it is time to ask again after an [error], or throws it, where it counts. When it was asked for, a connection
     * of ours had ended [agoMs] before.
     */
    private fun waitAfter(error: IOException, dataSpec: DataSpec, agoMs: Long? = null) {
        // Before it waits: a host that allows one connection counts this one.
        DataSourceUtil.closeQuietly(source)
        // Nothing has failed. But if the server had refused it before, it still has to wait for its turn.
        if (error.has<HungUp>()) return
        val load = failedLoad(dataSpec, error, isFile = true, endedAgoMs = agoMs)
        val afterMs = outage.failed(load) ?: itCounts(error)
        awaits { outage.pause(afterMs) }
    }

    private fun itCounts(error: IOException): Nothing {
        outage.hasCounted = error
        throw error
    }

    /**
     * The same without a word to the [outage], for a link that is only tried: the first [most] bytes from there, and how many
     * there are in all. An error comes as it is.
     */
    fun tries(dataSpec: DataSpec, most: Int): Pair<ByteArray, Long> {
        asked = dataSpec
        address = dataSpec.uri.toString()
        place = dataSpec.position
        val length = ask(dataSpec)
        return source.reads(most).also { place += it.size } to length
    }

    private inline fun awaits(what: () -> Unit) {
        try {
            what()
        } catch (_: InterruptedException) {
            outage.concluded(address)
            throw InterruptedIOException()
        }
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        gap?.let { throw it }
        while (true) {
            val count = try {
                source.read(buffer, offset, length)
            } catch (e: IOException) {
                if (!isFile) throw e.also { outage.failsAt(address, it) }
                val isSpare = asked?.customData == Spare
                if (isSpare || isCancelled(e) || faultOf(e) != LoadFault.CONNECTION || !goesOnHere()) throw e
                goOnAfter(e)
                continue
            }
            if (count == C.RESULT_END_OF_INPUT) {
                if (hasMore()) continue
                return count
            }
            place += count
            outage.received(address, place)
            return count
        }
    }

    /**
     * Whether there is more of a film behind the end of an answer that hasn't said how long it is. A server that lets go of
     * the connection in the middle looks no different. It is asked for the next byte, and has none where the film is over.
     */
    private fun hasMore(): Boolean {
        if (!isFile || place == beganAt || !goesOnHere() || !isEndUnsure()) return false
        DataSourceUtil.closeQuietly(source)
        beganAt = place
        outage.looksBehind = true
        val length = try {
            ask(rest())
        } catch (e: IOException) {
            if (isCancelled(e)) throw e
            // Where nobody answers it is asked again, and whatever else it says, it says no.
            val isAway = faultOf(e) == LoadFault.CONNECTION && failureOf(e).httpStatus == null
            return isAway && goOnAfter(e, isMaybeOver = true)
        } finally {
            outage.looksBehind = false
        }
        val more = signs.with(signsOf(length))?.takeIf { isOf(source.responseHeaders, place) }
        if (more == null) DataSourceUtil.closeQuietly(source) else signs = more
        return more != null
    }

    private fun rest() = checkNotNull(asked).run { subrange(place - position) }

    /**
     * Asks for the rest of a film whose connection has [broken]. Where it can't be had, that is what counts, or that the
     * link leads to another file by now. False: the film [isMaybeOver], and there is nothing more.
     */
    private fun goOnAfter(broken: IOException, isMaybeOver: Boolean = false): Boolean {
        outage.isAt(address, place)
        beganAt = place
        val rest = rest()
        waitAfter(broken, rest)
        val length = try {
            connect(rest)
        } catch (e: IOException) {
            if (!isPastTheEnd(e)) throw e
            if (isMaybeOver) {
                // That was no failure, but the film's end.
                outage.hasCounted = null
                return false
            }
            // The server has nothing there. Whoever hears that would take it for the film's end.
            itCounts(broken)
        }
        if (!isOf(source.responseHeaders, place)) endsWith(broken)
        signs = signs.with(signsOf(length)) ?: endsWith(AnotherFile())
        return true
    }

    private fun endsWith(error: IOException): Nothing {
        DataSourceUtil.closeQuietly(source)
        itCounts(error)
    }

    private fun signsOf(length: Long) =
        signsIn(source.responseHeaders, size = if (length == C.LENGTH_UNSET.toLong()) null else place + length)

    /** Tells the [outage] of what comes before the place that is asked for. */
    private inner class Passing : TransferListener {
        override fun onBytesTransferred(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean, bytesTransferred: Int) {
            val all = (passed ?: return) + bytesTransferred
            passed = all
            outage.passes(all)
        }

        override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
        override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
        override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
    }

    override fun getUri(): Uri? = if (gap != null) asked?.uri else source.uri

    override fun getResponseHeaders(): Map<String, List<String>> =
        if (gap != null) lastHeaders else source.responseHeaders

    override fun close() {
        outage.isAt(address, place)
        source.close()
    }
}

/** So soon a server has refused something that it may give a second or two later. */
private const val QUICK_MS = 2_000L

/** What has changed since then has done so for the one who asks. */
private const val NEW_MS = 60_000L

/** What the answers of a server have said of a file. Null is what none has said. */
internal class FileSigns(
    private val size: Long? = null,
    private val tag: String? = null,
    private val changed: String? = null,
) {
    /** What they say with [next] together, or null where that is another file. */
    fun with(next: FileSigns): FileSigns? {
        fun <T> differ(one: T?, other: T?) = one != null && other != null && one != other
        val isShorter = size != null && next.size != null && next.size < size
        if (isShorter || differ(tag, next.tag) || differ(changed, next.changed)) return null
        return FileSigns(next.size ?: size, tag ?: next.tag, changed ?: next.changed)
    }
}

/** What an answer with these [headers] says of its file, which has that [size] if that is known. */
internal fun signsIn(headers: Map<String, List<String>>, size: Long? = null): FileSigns {
    val changed = headers.value("Last-Modified")
    val changedMs = changed?.let(::dateMs)
    val nowMs = headers.value("Date")?.let(::dateMs)
    // A script may say that of each answer, and a file that is still written to has other signs each time.
    val isNew = changedMs != null && nowMs != null && abs(nowMs - changedMs) < NEW_MS
    return FileSigns(
        size,
        // Whether it is weak is no matter of the file's.
        tag = if (isNew) null else headers.value("ETag")?.removePrefix("W/"),
        changed = if (isNew) null else changed,
    )
}

/** `Content-Range`, as far as the first byte of an answer. */
private val FIRST_BYTE = Regex("""\s*bytes\s+(\d+)-""", RegexOption.IGNORE_CASE)

/**
 * Whether an answer with these [headers] may follow what has come up to [place]: not where it begins elsewhere, nor
 * where a radio's words lie between the bytes. Those are counted from the start of each answer (`IcyDataSource`).
 */
private fun isOf(headers: Map<String, List<String>>, place: Long): Boolean {
    val first = headers.value("Content-Range")?.let { FIRST_BYTE.matchAt(it, 0) }?.groupValues?.get(1)?.toLongOrNull()
    return (first == null || first == place) && headers.value("icy-metaint") == null
}

internal fun Map<String, List<String>>.value(name: String): String? =
    entries.firstOrNull { it.key.equals(name, ignoreCase = true) }?.value?.firstOrNull()

/** Whatever else a stream loads, its playlists and keys: where a server has refused it, it waits as its media does. */
internal class InTurn(private val source: DataSource, private val outage: Outage) : DataSource by source {
    override fun open(dataSpec: DataSpec): Long {
        val address = dataSpec.uri.toString()
        try {
            outage.awaitTurn(address)
        } catch (_: InterruptedException) {
            throw InterruptedIOException()
        }
        return source.open(dataSpec).also { outage.letIn(address) }
    }

    // Kotlin hands on none of an interface's own answers.
    override fun getResponseHeaders(): Map<String, List<String>> = source.responseHeaders
}

/** What an [outage][Outage] has to know of a load that failed. */
internal fun failedLoad(
    dataSpec: DataSpec,
    error: IOException,
    isFile: Boolean,
    mayBePast: Boolean = false,
    isText: Boolean = false,
    address: String = dataSpec.uri.toString(),
    trackType: Int = C.TRACK_TYPE_UNKNOWN,
    followsGap: Boolean = false,
    endedAgoMs: Long? = null,
) = FailedLoad(
    address = address,
    place = dataSpec.position,
    fault = faultOf(error),
    failure = failureOf(error),
    retryAfterMs = retryAfterMs(error, System.currentTimeMillis()),
    isFile = isFile,
    mayBePast = mayBePast,
    isTurnedAway = isTurnedAway(error),
    isText = isText,
    trackType = trackType,
    followsGap = followsGap,
    isSilent = error.has<SocketTimeoutException>(),
    endedAgoMs = endedAgoMs,
)
