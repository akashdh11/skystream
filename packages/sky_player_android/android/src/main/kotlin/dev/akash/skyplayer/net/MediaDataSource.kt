package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.cache.Cache
import dev.akash.skyplayer.errors.first
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.errors.isCancelled
import java.io.IOException

/*
 * Two thin layers around Media3's disk cache, one above it and one below.
 *
 * When an answer ends whose server named no length, CacheDataSource notes that place as the length of
 * the file until the app is started again, though it keeps none of the bytes (CacheDataSource.java:
 * 648-654, 820-826). A channel that an extension calls a film would then be a film of that length. A
 * link that once gave an empty answer would stay dead (:806-817). A segment that broke off would never
 * be asked for its rest. So the lower layer never lets such an end through: it throws, and the cache
 * notes nothing. The upper one turns that into what it means.
 *
 * An answer that says itself that more is to come has not ended at all (see [ServerDataSource]).
 */

/** Hears each answer, and says what it means that one has ended whose server named no length, or that brought nothing. */
internal fun interface AnswerEnds {
    /**
     * The server has answered a request for the file from [position] on with these [headers]. Whoever reads the file sees
     * only those of its beginning, and none where that comes from the disk cache.
     */
    fun answered(position: Long, headers: Map<String, List<String>>) = Unit

    /**
     * The answer ended at [position] of the file, after [received] bytes. Null: that is the file's
     * end, as Media3 takes it. An exception: that is what the reading fails with.
     */
    fun at(position: Long, received: Long): IOException?
}

/** Between the two layers only: nobody else ever sees it. */
private class AnswerEnded(val position: Long, val received: Long) : IOException()

/** A connection that broke. Media3 tries again, from where it was. */
internal fun brokenConnection() =
    DataSourceException("The answer broke off", PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED)

/** `Content-Range`: the first and the last byte of an answer, and the length of the file. */
private val RANGE = Regex("""bytes (\d+)-(\d+)/(\d+)""")

/** What an answer says it is: the bytes of a file up to [end], that one not included, of [all]. */
private class Part(val end: Long, val all: Long)

/**
 * The layer below the disk cache, around the way to the server.
 *
 * Some hosts cap their ranges: they answer with less than was asked for, and say how long the whole
 * is. Media3 takes the end of that for the end of the film, and the cache would note it as such. Here
 * the next range follows by itself, so that it is one answer to everybody else. Others refuse to be asked for all of it at
 * once: of these it asks what they give, by the film's [forms].
 */
internal class ServerDataSource(
    private val http: HttpDataSource,
    private val ends: AnswerEnds,
    private val forms: RangeForms? = null,
    /** Whether the server may still count another connection of ours, when it is asked for something at an address. */
    private val mayCount: (Uri) -> Boolean = { false },
    /**
     * Whether it is for something beside the film. What may be refused for the second connection isn't asked for once more then:
     * only the film finds out that way in which form its server gives it.
     */
    private val isBesideFilm: Boolean = false,
) : DataSource by http {
    private var asked: DataSpec? = null
    private var received = 0L
    private var promised = 0L

    /** What the answer that runs says it is. Null when it is the whole file, or doesn't say. */
    private var part: Part? = null

    /** Behind a file's last byte the server says 416. A page that comes with it is none of the file. */
    private val isPastTheEnd get() = http.responseCode == 416

    override fun open(dataSpec: DataSpec): Long {
        asked = dataSpec
        received = 0
        promised = ask(dataSpec)
        part?.let { if (dataSpec.length == C.LENGTH_UNSET.toLong()) promised = it.all - dataSpec.position }
        val isEmpty = promised == 0L && !(isPastTheEnd && dataSpec.position > 0)
        if (isEmpty) throw AnswerEnded(dataSpec.position, received)
        return promised
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (received == promised) return C.RESULT_END_OF_INPUT
        val count = if (isPastTheEnd) C.RESULT_END_OF_INPUT else http.read(buffer, offset, length)
        if (count == C.RESULT_END_OF_INPUT) {
            goOn()
            return read(buffer, offset, length)
        }
        received += count
        return count
    }

    /** Kotlin passes on only what an interface leaves open, and this has a body there. */
    override fun getResponseHeaders(): Map<String, List<String>> = http.responseHeaders

    private fun ask(spec: DataSpec): Long {
        // The app's own proxy asks in every form by itself.
        val forms = forms?.takeUnless { isLoopbackHost(spec.uri.host) }
        val length = if (forms == null) http.open(spec).also { part = partFrom(spec) } else open(spec, forms)
        if (!isPastTheEnd) ends.answered(spec.position, http.responseHeaders)
        return length
    }

    /**
     * Asks for [spec] in the form that its server takes, and notes the [part] that comes. Where it takes none of them, its
     * first refusal counts.
     */
    private fun open(spec: DataSpec, forms: RangeForms): Long {
        var asked = forms.of(spec).let { if (it === spec) it else it.only() }
        var refused: DataSpec? = null
        var refusal: IOException? = null
        val isBeside = mayCount(spec.uri)
        while (true) {
            val length = try {
                http.open(asked)
            } catch (e: IOException) {
                if (isCancelled(e) || e.has<HungUp>()) throw e
                if (asked !== spec && e.has<WholeFileInstead>()) throw noPart(forms, refusal)
                val first = refusal ?: e
                refusal = first
                refused = asked
                val status = e.first<InvalidResponseCodeException>()?.responseCode
                val mayPass = status == null || status == 403 && isBeside
                val mayTry = forms.wantsEnds || !(isBesideFilm && mayPass)
                val next = if (mayTry && spec.customData != Spare && mayBeForTheForm(e)) forms.after(asked, spec, mayPass) else null
                asked = next?.only() ?: throw first
                DataSourceUtil.closeQuietly(http)
                continue
            }
            // Whatever it says of itself, no more of it is read than was asked for.
            part = partFrom(asked)
            val all = part?.all
            if (asked !== spec && all == null) throw noPart(forms, refusal)
            forms.sends(asked, spec, all, more = refused)
            // The rest of what is wanted follows.
            return if (asked === spec) length else spec.length
        }
    }

    /** Media3 would read through a whole file to the place first, and that is thrown away here. */
    private fun DataSpec.only() = if (customData == Spare) this else buildUpon().setCustomData(PartOnly).build()

    private fun noPart(forms: RangeForms, refusal: IOException?): IOException {
        forms.sendsNoPart()
        return refusal ?: brokenConnection()
    }

    /**
     * The answer has ended before everything came. Asks for the rest when it was a part that is
     * complete. What comes then has to follow it, or it could go round in circles.
     */
    private fun goOn() {
        val spec = checkNotNull(asked)
        val reached = spec.position + received
        val before = part
        if (before == null || reached >= before.all) throw AnswerEnded(reached, received)
        if (reached != before.end) throw brokenConnection()
        http.close()
        ask(spec.subrange(received))
        if (part == null && http.responseCode != 200) throw brokenConnection()
    }

    /** What the answer to [spec] says it is, if that makes sense. Of what it says beyond that nobody reads anything. */
    private fun partFrom(spec: DataSpec): Part? {
        if (http.responseCode != 206) return null
        val range = http.responseHeaders["Content-Range"]?.firstOrNull()?.let(RANGE::matchEntire) ?: return null
        val (first, last, all) = range.groupValues.drop(1).map { it.toLongOrNull() ?: return null }
        val end = if (spec.length == C.LENGTH_UNSET.toLong()) last + 1 else minOf(last + 1, spec.position + spec.length)
        return Part(end, all).takeIf { first == spec.position && last in first until all }
    }
}

/**
 * The layer above the disk cache, and what Media3 reads. It asks [mayCache] for each request, since a
 * stream may turn out to be live or not while it plays. [cached] leads to [server] too, through the
 * cache, and is null where there is none: the rest is the same then.
 */
internal class MediaDataSource(
    private val server: DataSource,
    private val cached: DataSource?,
    private val mayCache: () -> Boolean,
    private val ends: AnswerEnds,
) : DataSource {
    private var asked: DataSpec? = null
    private var current: DataSource? = null
    private var delivered = 0L
    private var hasEnded = false

    /** One of the two is enough: the cache passes it on to the server's. */
    override fun addTransferListener(transferListener: TransferListener) =
        (cached ?: server).addTransferListener(transferListener)

    override fun open(dataSpec: DataSpec): Long {
        // Media3 sets this for a file, but not for a segment.
        val flags = dataSpec.flags or DataSpec.FLAG_DONT_CACHE_IF_LENGTH_UNKNOWN
        val spec = dataSpec.buildUpon().setFlags(flags).build()
        asked = spec
        delivered = 0
        hasEnded = false
        return begin(if (cached != null && spec.customData != Fresh && mayCache()) cached else server, spec)
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (hasEnded) return C.RESULT_END_OF_INPUT
        try {
            val count = checkNotNull(current).read(buffer, offset, length)
            if (count > 0) delivered += count
            return count
        } catch (e: AnswerEnded) {
            end(e)
            return C.RESULT_END_OF_INPUT
        } catch (_: Cache.CacheException) {
            goOnWithoutCache()
            return read(buffer, offset, length)
        }
    }

    override fun getUri(): Uri? = current?.uri

    override fun getResponseHeaders(): Map<String, List<String>> = current?.responseHeaders.orEmpty()

    override fun close() {
        val last = current
        current = null
        try {
            last?.close()
        } catch (_: Cache.CacheException) {
            // The disk has no room for the end of the file. Who reads has got it all.
        }
    }

    private fun begin(source: DataSource, spec: DataSpec): Long {
        current = source
        return try {
            source.open(spec)
        } catch (e: AnswerEnded) {
            end(e)
            C.LENGTH_UNSET.toLong()
        } catch (_: Cache.CacheException) {
            goOnWithoutCache()
        }
    }

    /**
     * The disk is full or broken. Media3 would fail this request and leave the cache out of the next,
     * but a stream whose data comes from a sound server has no reason to stop at all.
     */
    private fun goOnWithoutCache(): Long {
        DataSourceUtil.closeQuietly(current)
        return begin(server, checkNotNull(asked).subrange(delivered))
    }

    private fun end(answer: AnswerEnded) {
        ends.at(answer.position, answer.received)?.let { throw it }
        hasEnded = true
    }
}
