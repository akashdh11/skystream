package dev.akash.skyplayer.extract

/** What a source is, by its first bytes. */
internal enum class MediaKind {
    /** An HLS playlist. */
    PLAYLIST,

    /** A DASH manifest. */
    MANIFEST,

    /** Everything in one file: MP4, Matroska, TS, FLV and the like. */
    FILE,

    /** A film too, but one that no part of the engine reads: Windows Media, RealMedia, a picture in Ogg. */
    FOREIGN,

    /** Files packed into one: ZIP, RAR, 7z. Some hosts have such a one in place of a film. */
    PACK,

    /** A web page, so no media at all. Servers send one for an error, often with status 200. */
    PAGE,

    /** None of these, or too few bytes to tell. */
    UNKNOWN,
}

private const val BYTE_ORDER_MARK = "\u00EF\u00BB\u00BF"

private const val MATROSKA = "\u001AE\u00DF\u00A3"
private const val RIFF = "RIFF"

/** What a file begins with, as text. */
private val FILE_MARKS = listOf(
    MATROSKA, // WebM too
    "FLV\u0001",
    RIFF, // AVI, WAV
    OGG,
    "fLaC",
    "ID3", // MP3 and AAC with a tag in front
    "\u0000\u0000\u0001\u00BA", // MPEG program stream
)

/** What those begin with that are [MediaKind.FOREIGN]. */
private val FOREIGN_MARKS = listOf(
    "0&\u00B2u", // Windows Media: ASF, WMV, WMA
    ".RMF", // RealMedia
)

/** What those begin with that are a [MediaKind.PACK]. */
internal val PACK_MARKS = listOf(
    "PK\u0003\u0004", // ZIP
    "PK\u0005\u0006", // one with nothing in it
    "PK\u0007\u0008", // one in several pieces
    "Rar!\u001A\u0007",
    "7z\u00BC\u00AF\u0027\u001C",
)

private const val OGG = "OggS"

/** What the first packet of an Ogg file begins with where Media3 reads it (`OggExtractor.sniffInternal`). It is all sound. */
private val OGG_SOUNDS = listOf("\u007FFLAC", "\u0001vorbis", "OpusHead")

/** The boxes that an MP4 file can begin with. Not all of them begin with `ftyp`. */
private val MP4_BOXES =
    "ftyp styp moov moof mdat free skip wide uuid pnot sidx ssix emsg prft pdin".split(" ").toSet()

/** How long a packet of a transport stream is: plain, with a time in front, with a check sum. */
private val TS_PACKETS = listOf(188, 192, 204)

/** So many of them in a row are no accident. */
private const val TS_PACKETS_NEEDED = 4

/** The tags by which https://mimesniff.spec.whatwg.org tells a page. */
private val PAGE_TAG = Regex(
    "^<(!doctype\\s+html|html|head|body|title|script|style|iframe|div|table|font|h1|a|b|br|p)" +
        "[\\s/>]",
    RegexOption.IGNORE_CASE,
)

/** What a source is that begins with the first [size] of these [bytes]. A kilobyte is enough. */
internal fun mediaKindOf(bytes: ByteArray, size: Int = bytes.size): MediaKind {
    // One character for each byte, whatever it is.
    val head = String(bytes, 0, size, Charsets.ISO_8859_1)
    if (FOREIGN_MARKS.any(head::startsWith) || isForeignOgg(head)) return MediaKind.FOREIGN
    if (PACK_MARKS.any(head::startsWith)) return MediaKind.PACK
    if (FILE_MARKS.any(head::startsWith) || isMp4(head)) return MediaKind.FILE
    val text = head.removePrefix(BYTE_ORDER_MARK).trimStart()
    val markup = withoutProlog(text)
    return when {
        text.startsWith("#EXTM3U") -> MediaKind.PLAYLIST
        markup.startsWith("<MPD") -> MediaKind.MANIFEST
        PAGE_TAG.containsMatchIn(markup) -> MediaKind.PAGE
        // Last, since a playlist may have a G wherever a packet would begin.
        isTransportStream(head) -> MediaKind.FILE
        else -> MediaKind.UNKNOWN
    }
}

/**
 * Whether what begins with the first [size] of these [bytes] is a film in any case, also where nobody says how long it is:
 * an MKV, an MP4 or an AVI. Hardly any channel comes as one.
 */
internal fun isFilmFile(bytes: ByteArray, size: Int = bytes.size): Boolean {
    val head = String(bytes, 0, size, Charsets.ISO_8859_1)
    return head.startsWith(MATROSKA) || isMp4(head) || head.startsWith(RIFF) && head.startsWith("AVI ", startIndex = 8)
}

/** With something else in front, mostly Theora. The first page has 27 bytes and one for each of its pieces before it. */
private fun isForeignOgg(head: String): Boolean {
    if (!head.startsWith(OGG)) return false
    val pieces = head.getOrNull(26) ?: return false
    val packet = head.drop(27 + pieces.code)
    return packet.length >= OGG_SOUNDS.maxOf(String::length) && OGG_SOUNDS.none(packet::startsWith)
}

/** A box has its size in front of its name. Letters there make it a sentence, or a huge `mdat`. */
private fun isMp4(head: String): Boolean {
    val box = head.drop(4).take(4)
    return box in MP4_BOXES && (head[0] < ' ' || box == "mdat")
}

/** Each packet begins with the same byte. The first whole one may begin anywhere. */
private fun isTransportStream(head: String) = TS_PACKETS.any { packet ->
    (0 until packet).any { first ->
        val starts = first until head.length step packet
        starts.count() >= TS_PACKETS_NEEDED && starts.all { head[it] == '\u0047' }
    }
}

/** [text] behind its XML declaration and comments. */
private fun withoutProlog(text: String): String {
    var rest = text
    while (true) {
        rest = when {
            rest.startsWith("<?") -> rest.substringAfter("?>", "")
            rest.startsWith("<!--") -> rest.substringAfter("-->", "")
            else -> return rest
        }.trimStart()
    }
}
