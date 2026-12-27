package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.UriUtil
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsMediaPlaylist.Segment
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParserFactory
import androidx.media3.exoplayer.upstream.ParsingLoadable
import androidx.media3.extractor.ts.TsExtractor
import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.failureOf
import dev.akash.skyplayer.errors.faultOf
import dev.akash.skyplayer.errors.first
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.errors.isCancelled
import dev.akash.skyplayer.errors.isNoMedia
import dev.akash.skyplayer.errors.retryAfterMs
import dev.akash.skyplayer.extract.MissingSetup
import dev.akash.skyplayer.extract.setupIn
import java.io.IOException
import java.io.InterruptedIOException
import java.net.SocketTimeoutException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec

/** No more of a first part is asked for. The setup stands in front of its first picture. */
private const val HEAD_BYTES = 1 shl 16

/** So much of it is looked at first, and twice as much each time after that. */
private const val FIRST_LOOK_BYTES = 1 shl 12

/**
 * What a server that is busy or refuses gets for a rest, as in the table for the film's own parts. There are no more tries than
 * these.
 */
private val RESTS_MS = listOf(1_000L, 2_000L, 4_000L)

/** The longest rest that a server may ask for, and the one after a head that was too slow. */
private const val MOST_REST_MS = 30_000L

/** Nobody waits for a longer one: the film goes on meanwhile. */
private const val LONG_REST_MS = 5_000L

/** A film with an intro and advertisements has no more kinds of parts. What has more says nothing about them. */
private const val MOST_KINDS = 4

/** An AES-128 key, and what decrypting begins with. */
private const val KEY_BYTES = 16

/** Each piece of a head came in time, and all of it didn't. */
private class DropByDrop : IOException()

/** What came in place of a head is none, though its server says that all is well. */
private class NoStream : IOException()

/**
 * Knows of each film as HLS where its first part is, and gets the setup of the pictures from there for a part that has come
 * without one: see [MissingSetup]. One for each open. The setup is kept for each first part by itself, so for each quality.
 *
 * The head of the first part is asked for only then, by the film's own [DataSource] on its own loading thread, in the middle
 * of the part that needs it: with the film's headers, cookies and disk cache. The film's answer is let go of first and
 * its rest asked for afterwards, so no server ever sees two connections for it. Where the head can't be had the film goes on as
 * it came. What goes wrong with it nobody hears of: only what goes wrong with the film's own part afterwards.
 *
 * A server that is busy or refuses is asked again after a short rest. Where it wants a long one, or was too slow, the film
 * goes on without, and a later part that needs the head asks for it when that time is over.
 *
 * Only where the first part surely tells how the other is read: in a finished playlist, without a setup that the playlist
 * names itself (`EXT-X-MAP`), and either in the clear or with a key that was loaded for the film already. The first one is
 * that behind the last break in the times, for what lies before a break may be another film, as an intro is.
 *
 * Not every playlist marks that break. So the first part of the same [Kind] is asked before: an intro comes from another
 * place, has other names, or is in the clear before a film that is encrypted. Only where that one surely has no setup, or is
 * gone for good, the first of all is asked, for the parts of one film may come from several places in turn. An intro that
 * looks like the film in all of this can't be told from it.
 *
 * [forget] takes an address out of the disk cache. [pause] holds up a loading thread, and is null where nobody does that: then
 * there is one try.
 */
internal class FirstParts(
    private val forget: (Uri) -> Unit,
    private val pause: ((ms: Long) -> Unit)?,
    private val nowMs: () -> Long = { TimeUnit.NANOSECONDS.toMillis(System.nanoTime()) },
) {
    /** Where the head of a first part is, and how it is encrypted. */
    private data class First(val address: Uri, val place: Long, val bytes: Int, val key: Uri?, val start: String?)

    /**
     * What the parts of one film have in common: where they lie, their names and what is asked of them, both but for the
     * numbers, and whether they are encrypted.
     */
    private data class Kind(val folder: String?, val name: String?, val query: String?, val isEncrypted: Boolean)

    /** What has become of asking for one. */
    private class Head {
        @Volatile
        var setup: ByteArray? = null

        /** It was read, and has none, or it is gone for good. */
        @Volatile
        var isWithout = false

        @Volatile
        var isGivenUp = false

        @Volatile
        var tries = 0

        /** Before that nobody asks for it again. */
        @Volatile
        var notBeforeMs = Long.MIN_VALUE

        private var wasSetBack = false

        /** It was the connection, and nothing about the head. Only once, or a bad connection would make a loop of it. */
        fun setBack() {
            if (wasSetBack) return
            wasSetBack = true
            tries = 0
            isGivenUp = false
        }
    }

    /** The finished playlists of the film's qualities, by their addresses. */
    private val lists = ConcurrentHashMap<String, HlsMediaPlaylist>()
    private val heads = ConcurrentHashMap<First, Head>()

    /** Those that Media3 has loaded, by their addresses. */
    private val keys = ConcurrentHashMap<Uri, ByteArray>()

    /** What each loading thread reads now. */
    private val reading = ThreadLocal<Part>()

    /** Sees the playlists as they come. */
    fun over(inner: HlsPlaylistParserFactory): HlsPlaylistParserFactory = object : HlsPlaylistParserFactory {
        /** Media3 asks for this one at each start. Then all of them are read anew. */
        override fun createPlaylistParser(): ParsingLoadable.Parser<HlsPlaylist> {
            lists.clear()
            return seen(inner.createPlaylistParser())
        }

        override fun createPlaylistParser(
            multivariantPlaylist: HlsMultivariantPlaylist,
            previousMediaPlaylist: HlsMediaPlaylist?,
        ) = seen(inner.createPlaylistParser(multivariantPlaylist, previousMediaPlaylist))
    }

    private fun seen(parser: ParsingLoadable.Parser<HlsPlaylist>) = ParsingLoadable.Parser { uri, input ->
        parser.parse(uri, input).also { if (it is HlsMediaPlaylist && it.hasEndTag) lists[it.baseUri] = it }
    }

    /** Sees what is read of the film, and its keys. */
    fun over(role: Role, inner: DataSource.Factory): DataSource.Factory = when (role) {
        Role.MEDIA -> DataSource.Factory { Part(inner.createDataSource()) }
        Role.KEY -> DataSource.Factory { Key(inner.createDataSource()) }
        else -> inner
    }

    fun over(inner: HlsExtractorFactory): HlsExtractorFactory = MissingSetup(inner, ::setup)

    /** The setup for the part that this thread reads, or null. It may take a while. */
    fun setup(): ByteArray? = reading.get()?.setup()

    /** The first parts that the one at [place] of [address] goes by, one after the other. None where two lists don't agree. */
    private fun firstsOf(address: Uri, place: Long): List<First> {
        val text = address.toString()
        val firsts = lists.values.flatMapTo(mutableSetOf()) { list ->
            list.segments.filter { it.has(place) && UriUtil.resolve(list.baseUri, it.url) == text }.map { firstsOf(list, it) }
        }
        return firsts.singleOrNull().orEmpty()
    }

    private fun Segment.has(place: Long) =
        byteRangeLength == C.LENGTH_UNSET.toLong() || place - byteRangeOffset in 0..<byteRangeLength

    private fun firstsOf(list: HlsMediaPlaylist, part: Segment): List<First> {
        if (part.initializationSegment != null || isEncryptedInside(list)) return emptyList()
        val run = list.segments.filter { it.relativeDiscontinuitySequence == part.relativeDiscontinuitySequence }
        return setOf(firstOfKind(list, run, part), run.first())
            .filter { it !== part && !it.hasGapTag && it.initializationSegment == null }
            .map { headOf(list, it) }
    }

    /** The first in this [run] of parts that is of the same kind as [part]. */
    private fun firstOfKind(list: HlsMediaPlaylist, run: List<Segment>, part: Segment): Segment {
        val kinds = run.map {
            val whole = UriUtil.resolve(list.baseUri, it.url)
            val address = whole.substringBefore('?')
            Kind(
                folder = address.substringBeforeLast('/'),
                name = address.substringAfterLast('/').replace(NUMBER, "#"),
                query = whole.substringAfter('?', "").replace(NUMBER, "#"),
                isEncrypted = it.fullSegmentEncryptionKeyUri != null,
            )
        }
        val areFoldersFew = kinds.distinctBy { it.folder }.size <= MOST_KINDS
        val areNamesFew = kinds.distinctBy { it.name }.size <= MOST_KINDS
        val areQueriesFew = kinds.distinctBy { it.query }.size <= MOST_KINDS
        fun Kind.told() = copy(
            folder = folder.takeIf { areFoldersFew },
            name = name.takeIf { areNamesFew },
            query = query.takeIf { areQueriesFew },
        )
        val own = kinds[run.indexOfFirst { it === part }].told()
        return run[kinds.indexOfFirst { it.told() == own }]
    }

    private fun headOf(list: HlsMediaPlaylist, first: Segment): First {
        val length = first.byteRangeLength
        return First(
            address = UriUtil.resolveToUri(list.baseUri, first.url),
            place = first.byteRangeOffset,
            bytes = if (length == C.LENGTH_UNSET.toLong()) HEAD_BYTES else minOf(length, HEAD_BYTES.toLong()).toInt(),
            key = first.fullSegmentEncryptionKeyUri?.let { UriUtil.resolveToUri(list.baseUri, it) },
            start = first.encryptionIV,
        )
    }

    /** Whether some of it is encrypted in another way than whole parts are. Of some of these Media3 has only the line. */
    private fun isEncryptedInside(list: HlsMediaPlaylist) = list.protectionSchemes != null ||
        list.tags.any { it.startsWith("#EXT-X-KEY") && "METHOD=NONE" !in it && !WHOLE.containsMatchIn(it) }

    /** Notes the key that is read, once it is whole. */
    private inner class Key(private val source: DataSource) : DataSource by source {
        private var address = Uri.EMPTY
        private val bytes = ByteArray(KEY_BYTES)
        private var size = 0

        override fun open(dataSpec: DataSpec): Long {
            address = dataSpec.uri
            size = 0
            return source.open(dataSpec)
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            val count = source.read(buffer, offset, length)
            if (count == C.RESULT_END_OF_INPUT) {
                if (size == KEY_BYTES) keys[address] = bytes.copyOf()
                return count
            }
            if (size < KEY_BYTES) buffer.copyInto(bytes, size, offset, offset + minOf(count, KEY_BYTES - size))
            size += count
            return count
        }

        /** Kotlin hands on nothing that has a body in Java. */
        override fun getResponseHeaders(): Map<String, List<String>> = source.responseHeaders
    }

    /** A part of the film. In the middle of it [server] can bring the head of the first one. */
    private inner class Part(private val server: DataSource) : DataSource by server {
        private var asked: DataSpec? = null

        /** How long the part is, if that is known, and how much of it was read. */
        private var length = C.LENGTH_UNSET.toLong()
        private var has = 0L
        private var isOpen = false
        private var firsts: Lazy<List<First>> = lazyOf(emptyList())

        override fun open(dataSpec: DataSpec): Long {
            reading.set(this)
            asked = dataSpec
            has = 0
            firsts = lazy(LazyThreadSafetyMode.NONE) { firstsOf(dataSpec.uri, dataSpec.position) }
            isOpen = true
            return server.open(dataSpec).also { length = it }
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            if (!isOpen) {
                if (has == this.length) return C.RESULT_END_OF_INPUT
                goOn()
            }
            val count = server.read(buffer, offset, length)
            if (count != C.RESULT_END_OF_INPUT) has += count
            return count
        }

        override fun close() {
            reading.remove()
            leave()
        }

        override fun getResponseHeaders(): Map<String, List<String>> = server.responseHeaders

        private fun leave() {
            if (!isOpen) return
            isOpen = false
            server.close()
        }

        private fun goOn() {
            isOpen = true
            server.open(checkNotNull(asked).subrange(has))
        }

        fun setup(): ByteArray? {
            val beganMs = nowMs()
            for (first in firsts.value) {
                // The film has waited for one already. A later part that needs the setup asks for the other.
                if (nowMs() - beganMs > LONG_REST_MS) return null
                val head = heads.getOrPut(first, ::Head)
                head.setup?.let { return it }
                // It may still come, with a part that needs it too.
                val key = first.key?.let(keys::get)
                if (head.isWithout || first.key != null && key == null) continue
                setup(first, head, key)?.let { return it }
                // Where it can't be had now, another film's would be the wrong one.
                if (!head.isWithout) return null
            }
            return null
        }

        private fun setup(first: First, head: Head, key: ByteArray?): ByteArray? {
            if (head.isGivenUp || nowMs() < head.notBeforeMs) return null
            leave()
            while (true) {
                try {
                    head.setup = read(first, key)
                    head.isWithout = head.setup == null
                    return head.setup
                } catch (_: NoStream) {
                    forget(first.address)
                    head.isGivenUp = true
                    return null
                } catch (e: IOException) {
                    if (isCancelled(e)) throw e
                    if (!isAskedAgain(e, first, head)) return null
                }
            }
        }

        /** After the [error]. Where it isn't, the film goes on, or fails by its own. */
        private fun isAskedAgain(error: IOException, first: First, head: Head): Boolean {
            if (isNoMedia(error)) forget(first.address)
            val pause = pause
            if (pause == null || faultOf(error) != LoadFault.CONNECTION && !failureOf(error).isRefusal) {
                head.isGivenUp = true
                head.isWithout = failureOf(error).httpStatus in GONE
                return false
            }
            val restMs = restMs(error, head.tries)
            head.isGivenUp = ++head.tries == RESTS_MS.size
            if (restMs > LONG_REST_MS) {
                head.notBeforeMs = nowMs() + restMs
            } else if (restMs > 0) {
                // Also after the last try: the film's next request is one to that server as well.
                rest(pause, restMs)
                if (!head.isGivenUp) return true
            }
            try {
                if (has != length) goOn()
            } catch (e: IOException) {
                if (isCancelled(e)) throw e
                head.setBack()
                // The server wasn't slow: there was none.
                if (isTooSlow(error) && failureOf(e).httpStatus == null) head.notBeforeMs = Long.MIN_VALUE
                throw e
            }
            return false
        }

        private fun restMs(error: IOException, tries: Int): Long = when {
            isTooSlow(error) -> MOST_REST_MS
            // Whether the way is broken shows with the film's own part.
            failureOf(error).httpStatus == null -> 0
            else -> maxOf(RESTS_MS[tries], retryAfterMs(error, System.currentTimeMillis())?.coerceAtMost(MOST_REST_MS) ?: 0)
        }

        private fun isTooSlow(error: IOException) = error is DropByDrop || error.has<SocketTimeoutException>() ||
            error.first<DataSourceException>()?.reason == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT

        private fun rest(pause: (Long) -> Unit, ms: Long) = try {
            pause(ms)
        } catch (_: InterruptedException) {
            throw InterruptedIOException()
        }

        /** Reads the head of the [first] part up to its setup. Null: it is a stream's, and there is none. */
        private fun read(first: First, key: ByteArray?): ByteArray? {
            val bytes = ByteArray(first.bytes)
            var size = 0
            var look = FIRST_LOOK_BYTES
            try {
                val spec = DataSpec.Builder().setUri(first.address).setPosition(first.place).setLength(first.bytes.toLong())
                server.open(spec.build())
                val untilMs = nowMs() + TIMEOUT_MS
                while (true) {
                    if (Thread.interrupted()) throw InterruptedIOException()
                    val count = server.read(bytes, size, minOf(look, bytes.size) - size)
                    val isAll = count == C.RESULT_END_OF_INPUT || size + count == bytes.size
                    if (count != C.RESULT_END_OF_INPUT) size += count
                    if (isAll || size == look) {
                        val packets = readable(bytes.copyOf(size), first, key)
                        setupIn(packets)?.let { return it }
                        if (isAll) return if (areOfAStream(packets)) null else throw NoStream()
                        look *= 2
                    }
                    // It comes drop by drop, and the film waits for it.
                    if (nowMs() > untilMs) throw DropByDrop()
                }
            } finally {
                DataSourceUtil.closeQuietly(server)
            }
        }

        private fun readable(bytes: ByteArray, first: First, key: ByteArray?): ByteArray {
            if (key == null) return bytes
            val start = startOf(first.start) ?: return ByteArray(0)
            // Whoever reads all of a part takes off what fills up its end. Here that is too little to matter.
            val cipher = Cipher.getInstance("AES/CBC/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), IvParameterSpec(start))
            return cipher.doFinal(bytes, 0, bytes.size - bytes.size % KEY_BYTES)
        }
    }

    private companion object {
        val WHOLE = Regex("METHOD=AES-128(,|\\s|$)")
        val NUMBER = Regex("[0-9]+")

        /** The answers for what its server doesn't have any more, or never had. */
        val GONE = setOf(404, 410)

        /** Whether some of these [packets] follow each other as those of a transport stream do. */
        fun areOfAStream(packets: ByteArray): Boolean {
            val size = TsExtractor.TS_PACKET_SIZE
            return (0 until packets.size - 2 * size).any { at ->
                (0..2).all { packets[at + it * size] == TsExtractor.TS_SYNC_BYTE.toByte() }
            }
        }

        /** The sixteen bytes that a playlist's number stands for. Media3 has put the part's own where the playlist has none. */
        fun startOf(number: String?): ByteArray? {
            val bytes = number?.lowercase()?.removePrefix("0x")?.toBigIntegerOrNull(16)?.toByteArray() ?: return null
            val last = bytes.takeLast(KEY_BYTES).toByteArray()
            return ByteArray(KEY_BYTES - last.size) + last
        }
    }
}
