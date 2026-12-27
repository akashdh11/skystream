package dev.akash.skyplayer.net

import androidx.media3.common.C
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import dev.akash.skyplayer.errors.causes
import dev.akash.skyplayer.errors.first
import dev.akash.skyplayer.errors.has
import java.io.EOFException
import java.io.IOException
import javax.net.ssl.SSLHandshakeException
import org.chromium.net.NetworkException

/** The most that is asked for at once of a server that refuses more: the first of them that it takes. */
private val SIZES = listOf(8L shl 20, 1L shl 20, 256L shl 10)

/** What a server says that doesn't like what it is asked for. */
private val REFUSALS = setOf(400, 403, 416)

/** Cronet's numbers for a connection that is closed or reset. */
private val CLOSED = setOf(NetworkException.ERROR_CONNECTION_CLOSED, NetworkException.ERROR_CONNECTION_RESET)

/** Its words for one that ends without an answer. Android's own Cronet has no number of its own for these. */
private val CLOSED_WORDS = listOf("ERR_EMPTY_RESPONSE", "ERR_HTTP2_PROTOCOL_ERROR")

/** So often the small part is refused, where that may be for something else, until the form isn't it. */
private const val MOST_MISSES = 2

/**
 * In which form a film's server gives its bytes, as far as its answers have shown that. One for all that is asked of it in an
 * open.
 *
 * Some refuse a request for all from a place on (`bytes=0-`), or hang up on it, and send what has an end. Others refuse one
 * for much. So where a request is refused, a small part of the same is asked for, once. With that the server says how long the
 * film is, and all of the rest is asked for with its end, or as much of it as the server takes. Where it refuses the small
 * part as well, it wasn't for the form.
 *
 * A server may also refuse both for a moment, as it still counts another connection. So once is only enough where nothing
 * else can be meant.
 */
internal class RangeForms(private val sizes: List<Long> = SIZES) {
    /** What a refusal is no sign for: nobody has a limit below that. */
    private val least = sizes.last()

    /** How many bytes the film has, once a part of it has said so. */
    private var allBytes: Long? = null

    /** The most that the server has sent at once, where no end was asked for, and where one was. */
    private var sentOpen = 0L
    private var sent = 0L

    /** Whether it takes only what has an end, and the least that it has refused all the same. */
    @Volatile
    var wantsEnds = false
        private set
    private var refused = Long.MAX_VALUE

    /** How often it has refused less than that all the same, though it had sent more at once before. */
    private var doubts = 0

    /** How often it has refused the small part as well since it last sent something. */
    private var misses = 0

    /**
     * Whether it has just refused each form, though it takes one of them: that isn't for the form. The small part says when that
     * is over, and only then is it seen how much the server sends at once.
     */
    private var isSpent = false

    /** How [spec] is asked for first. */
    @Synchronized
    fun of(spec: DataSpec): DataSpec {
        val bytes = bytesOf(spec)
        if (!wantsEnds || bytes <= 0) return spec
        val most = when {
            isSpent -> minOf(bytes, least)
            // What is left of a film grows less with each part, and is refused as before.
            refused == Long.MAX_VALUE && bytes < refused -> bytes
            else -> minOf(bytes, sizes.first { it < refused })
        }
        return if (spec.isOpen || most < bytes) spec.subrange(0, most) else spec
    }

    /**
     * What is asked for after the server has refused [asked] of [spec]. Null where that wasn't for its form. Where it
     * [mayPass] it may have been for something that is over in a moment.
     */
    @Synchronized
    fun after(asked: DataSpec, spec: DataSpec, mayPass: Boolean = false): DataSpec? {
        val bytes = bytesOf(asked)
        if (!wantsEnds && asked !== spec) misses += if (mayPass) 1 else MOST_MISSES
        if (wantsEnds && bytes <= least) isSpent = true
        if (isSpent || misses >= MOST_MISSES) return null
        if (bytes <= maxOf(least, if (asked.isOpen) sentOpen else sent)) return null
        return spec.subrange(0, if (wantsEnds) sizes.first { it < bytes } else least)
    }

    /**
     * The server sends what was [asked] for of [spec], of a film of [allBytes], if it says so. Before that it has refused
     * [more], if anything: only now is that a sign.
     */
    @Synchronized
    fun sends(asked: DataSpec, spec: DataSpec, allBytes: Long?, more: DataSpec? = null) {
        if (allBytes != null) this.allBytes = allBytes
        if (asked !== spec) wantsEnds = true
        misses = 0
        isSpent = false
        // One that has sent as much before may refuse it for another reason, once.
        if (more != null && !more.isOpen && (sent <= sizes.first() || ++doubts > 1)) refused = minOf(refused, more.length)
        val bytes = bytesOf(asked)
        if (bytes > sizes.first()) doubts = 0
        when {
            !asked.isOpen -> sent = maxOf(sent, bytes)
            // Without a place it is no request for a part at all.
            asked.position > 0 -> sentOpen = maxOf(sentOpen, bytes)
        }
    }

    /** It sends something else than the part that it was asked for. */
    @Synchronized
    fun sendsNoPart() {
        misses = if (wantsEnds) 0 else MOST_MISSES
        wantsEnds = false
        refused = Long.MAX_VALUE
        sent = 0
    }

    /** For how many bytes [spec] asks. */
    private fun bytesOf(spec: DataSpec) =
        if (spec.isOpen) allBytes?.minus(spec.position) ?: Long.MAX_VALUE else spec.length

    private val DataSpec.isOpen get() = length == C.LENGTH_UNSET.toLong()
}

/**
 * Whether a server may have refused a request with this [error] for its form: it says so, or hangs up without an answer. One
 * that is busy, silent or away says nothing of that.
 */
internal fun mayBeForTheForm(error: IOException): Boolean {
    error.first<InvalidResponseCodeException>()?.let { return it.responseCode in REFUSALS }
    // Then it hasn't heard yet what is asked for.
    if (error.has<SSLHandshakeException>()) return false
    error.first<NetworkException>()?.let { return it.errorCode in CLOSED || CLOSED_WORDS.any(it.message.orEmpty()::contains) }
    // "Connection reset", and over HTTP/2 "stream was reset".
    return error.causes().any { it is EOFException || it.message.orEmpty().contains("reset", ignoreCase = true) }
}
