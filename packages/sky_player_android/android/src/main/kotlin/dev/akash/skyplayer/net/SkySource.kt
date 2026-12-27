package dev.akash.skyplayer.net

import dev.akash.skyplayer.pigeon.DrmSchemeMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import java.util.TreeMap
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

/**
 * CloudStream's user agent (`library/.../cloudstream3/MainAPI.kt:93-94`), for a source that names
 * none: extensions are written and tried with it.
 */
internal const val DEFAULT_USER_AGENT =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) " +
        "Chrome/149.0.0.0 Safari/537.36"

/**
 * What the engine or the HTTP stack sets itself, beside every `If-…`. A second `Range` next to ours
 * gives wrong bytes after a seek. For a `Host` see [sourceHeaders].
 */
private val SET_BY_US = setOf("range", "host", "content-length", "connection", "accept-encoding")

/** What a header's name may be made of (RFC 9110, `token`). */
private val TOKEN = Regex("[A-Za-z0-9!#$%&'*+.^_`|~-]+")

/** How the bytes behind an address are read. A torrent is a file like any other. */
internal enum class StreamKind { HLS, DASH, FILE }

internal enum class DrmKind { NONE, CLEAR_KEY, WIDEVINE }

/** What is opened. Its text names no address, header or key, so none gets into a log with it. */
internal data class SkySource(
    val uri: String,
    val kind: StreamKind,
    /** A file on this device. Nothing of it goes over the network. */
    val isLocal: Boolean,
    val headers: RequestHeaders,
    /** For licence requests, see [licenceHeaders]. */
    val licenceHeaders: RequestHeaders,
    val licenceUri: String?,
    val drm: DrmKind,
    val clearKeys: Map<String, String>,
    val subtitles: List<SkySubtitle>,
    val interceptorHandle: String?,
    val isLiveHint: Boolean?,
    /** By its entry in a film database. So its pace alone doesn't make it live, see [dev.akash.skyplayer.LiveProof]. */
    val isKnownFilm: Boolean = false,
) {
    override fun toString() = "$kind source"
}

/** A subtitle file beside the video, with headers of its own. */
internal data class SkySubtitle(
    val uri: String,
    val headers: RequestHeaders,
    val language: String?,
    val label: String?,
    val charset: String?,
    val mimeType: String?,
) {
    override fun toString() = "subtitle"
}

/**
 * What goes with a request. The HTTP stack takes the user agent apart from the rest, and the [host]
 * goes only to the server that it is the name of.
 */
internal data class RequestHeaders(
    val userAgent: String,
    val others: Map<String, String>,
    val host: String? = null,
) {
    override fun toString() = "${others.size} headers"
}

internal fun SourceMessage.toSource() = SkySource(
    uri = uri,
    kind = when (mediaType) {
        MediaTypeMessage.HLS -> StreamKind.HLS
        MediaTypeMessage.DASH -> StreamKind.DASH
        MediaTypeMessage.PROGRESSIVE -> StreamKind.FILE
    },
    isLocal = kind == SourceKindMessage.LOCAL,
    headers = sourceHeaders(uri, headers),
    licenceHeaders = licenceHeaders(headers, licenseHeaders),
    licenceUri = licenseUri,
    drm = when (drm) {
        DrmSchemeMessage.NONE -> DrmKind.NONE
        DrmSchemeMessage.CLEAR_KEY -> DrmKind.CLEAR_KEY
        DrmSchemeMessage.WIDEVINE -> DrmKind.WIDEVINE
    },
    clearKeys = clearKeys,
    subtitles = subtitles.map { it.toSubtitle() },
    interceptorHandle = interceptorHandle,
    isLiveHint = isLiveHint,
    isKnownFilm = isKnownFilm,
)

internal fun SubtitleMessage.toSubtitle() = SkySubtitle(
    uri = uri,
    headers = requestHeaders(headers),
    language = language,
    label = label,
    charset = charset,
    mimeType = mimeType,
)

/**
 * The headers of a request, from what a source gives. Upper and lower case don't matter in a name, so
 * each goes once: the later one counts, unless it is empty.
 */
internal fun requestHeaders(given: Map<String, String> = emptyMap()): RequestHeaders {
    val kept = TreeMap<String, String>(String.CASE_INSENSITIVE_ORDER)
    for ((name, value) in given) {
        if (!isTheirs(name)) continue
        val sent = sendable(value)
        if (sent.isNotEmpty() || name !in kept) kept[name] = sent
    }
    val userAgent = kept.remove("User-Agent")
    return RequestHeaders(if (userAgent.isNullOrEmpty()) DEFAULT_USER_AGENT else userAgent, kept)
}

/**
 * The same for the source at [uri]. It may name a `Host` for the server there, and one that is
 * addressed by its number needs that. What the address says already is left out.
 */
internal fun sourceHeaders(uri: String, given: Map<String, String>): RequestHeaders {
    val address = uri.toHttpUrlOrNull()?.hostHeader() ?: return requestHeaders(given)
    val named = given.filterKeys { it.equals("Host", ignoreCase = true) }.values.map(::sendable)
    val host = named.lastOrNull { it.isNotEmpty() }?.takeUnless { it.equals(address, ignoreCase = true) }
    return requestHeaders(given).copy(host = host)
}

/**
 * The headers of a licence request. The app gives [own] ones in full, and has left out what signs in to
 * the video's site only. Without them the stream itself names the server, so that one gets what the video's
 * site gets, but for what signs in.
 */
internal fun licenceHeaders(source: Map<String, String>, own: Map<String, String>): RequestHeaders =
    requestHeaders(own.ifEmpty { source.filterKeys { !SIGNS_IN.containsMatchIn(it) } })

/** As the app has it (`headersBeside`): cookies, logins, and what media servers have in their place. */
private val SIGNS_IN = Regex(
    "^cookie$|token|auth|session|secret|password|credential|jwt|api[-_]?key",
    RegexOption.IGNORE_CASE,
)

private fun isTheirs(name: String) =
    TOKEN.matches(name) && name.lowercase() !in SET_BY_US && !name.startsWith("If-", ignoreCase = true)

/**
 * [value] as a header can carry it. Both HTTP stacks refuse a request with a line break in a header,
 * and OkHttp one with a letter beyond ASCII. That is written as browsers write it in an address.
 */
private fun sendable(value: String) = buildString {
    for (byte in value.trim().encodeToByteArray()) {
        when (val code = byte.toInt() and 0xff) {
            '\t'.code, in 0x20..0x7e -> append(code.toChar())
            in 0x80..0xff -> append('%').append(code.toString(16).uppercase())
        }
    }
}
