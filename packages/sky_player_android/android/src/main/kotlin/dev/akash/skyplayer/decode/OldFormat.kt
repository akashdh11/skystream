package dev.akash.skyplayer.decode

/**
 * A picture format from the years before H.264, which few devices decode. [OldFormats] has a decoder for each, and
 * [codec] is FFmpeg's name for that decoder: "msmpeg4", where the format is "msmpeg4v3" in its build and in its messages.
 */
internal enum class OldFormat(
    val codec: String,
    /** What Media3 calls it, and first of all what we do. Where that begins with "x-", Media3 has no name for it. */
    val mimeTypes: List<String>,
    /** What AVI and Matroska files call it, by the encoder that made them. */
    val tags: List<String>,
) {
    MPEG4(
        "mpeg4",
        listOf("video/mp4v-es", "video/divx"),
        listOf(
            "XVID", "DIVX", "DX50", "FMP4", "MP4V", "MP4S", "M4S2", "DIV1", "3IV2", "3IVX", "BLZ0", "UMP4", "WV1F", "SEDG",
            "RMP4", "HDX4", "DM4V", "XVIX", "SMP4", "ZMP4", "GMP4", "QMP4",
        ),
    ),
    MSMPEG4_V3("msmpeg4", listOf("video/mp43"), listOf("DIV3", "MP43", "DIV4", "DIV5", "DIV6", "MPG3", "DVX3", "AP41", "COL0", "COL1")),
    MSMPEG4_V2("msmpeg4v2", listOf("video/mp42"), listOf("MP42", "DIV2")),
    MSMPEG4_V1("msmpeg4v1", listOf("video/x-mp41"), listOf("MP41", "MPG4")),
    WMV1("wmv1", listOf("video/x-wmv1"), listOf("WMV1")),
    WMV2("wmv2", listOf("video/x-wmv2"), listOf("WMV2")),
    WMV3("wmv3", listOf("video/x-wmv3"), listOf("WMV3")),
    VC1("vc1", listOf("video/wvc1"), listOf("WVC1", "WMVA")),
    MPEG1("mpeg1video", listOf("video/mpeg"), listOf("MPG1", "PIM1")),
    MPEG2("mpeg2video", listOf("video/mpeg2"), listOf("MPG2", "MPEG", "PIM2", "MPGV")),
    H263("h263", listOf("video/3gpp"), listOf("H263", "X263", "U263", "M263")),
    ;

    val mimeType: String get() = mimeTypes.first()
}

private val byTag = OldFormat.entries.flatMap { format -> format.tags.map { it to format } }.toMap()
private val byType = OldFormat.entries.flatMap { format -> format.mimeTypes.map { it to format } }.toMap()

/** The format that a file calls [tag], or null when it isn't one of these. */
internal fun oldFormatOf(tag: String): OldFormat? = byTag[tag.uppercase()]

internal fun oldFormatFor(mimeType: String?): OldFormat? = byType[mimeType]

/**
 * Whether a film is of a kind that devices call their own and then refuse, or paint as rubbish: MPEG-4 as DivX and Xvid
 * made it. Phones have recorded a simpler kind, always into MP4, and that every decoder of theirs plays. [header] is what
 * the file says of the whole stream.
 */
internal fun isUnsafeForDevice(mimeType: String?, containerMimeType: String?, header: ByteArray?): Boolean =
    oldFormatFor(mimeType) == OldFormat.MPEG4 && !(containerMimeType == "video/mp4" && isSimpleMpeg4(header))

/**
 * Whether our decoders take a picture of this size: `decoder.c` refuses a larger one, by the limits in `old_formats.h`.
 * No size at all is fine, since most of these formats say it in the stream itself.
 */
internal fun fitsOldFormats(width: Int, height: Int): Boolean = width <= 0 && height <= 0 ||
    minOf(width, height) >= 2 && maxOf(width, height) <= OLD_MAX_SIDE && width.toLong() * height <= OLD_MAX_PIXELS

internal const val OLD_MAX_SIDE = 1920
internal const val OLD_MAX_PIXELS = 1920 * 1088

/** [tag] as the number that FFmpeg knows it by, or 0 for what isn't four letters. */
internal fun tagOf(tag: String?): Int {
    if (tag?.length != 4) return 0
    return tag.foldRight(0) { letter, rest -> rest shl 8 or (letter.code and 0xff) }
}
