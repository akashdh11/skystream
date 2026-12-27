package dev.akash.skyplayer.extract

import androidx.media3.common.MimeTypes
import dev.akash.skyplayer.decode.OldFormat
import dev.akash.skyplayer.decode.oldFormatOf

/**
 * What a file says of pictures in the way of Windows, by a `BITMAPINFOHEADER`: every AVI does, and Matroska for what was
 * in one before.
 */
internal class OldPicture(
    /** The file's name for the format: four letters, or none. */
    tag: String,
    /** What stands behind the header, for the decoder. */
    extra: ByteArray,
) {
    private val format = oldFormatOf(tag)

    /** That of nobody, if it isn't an old one: a film with it has failed, and doesn't play as sound alone. */
    val mimeType: String = format?.mimeType ?: MimeTypes.VIDEO_UNKNOWN

    /** For the decoder, which knows some encoders by it, and for whoever reads an error. */
    val codecs: String? = tag.ifEmpty { null }

    val initializationData: List<ByteArray> =
        (if (format == OldFormat.VC1) fromSequence(extra) else extra).let { if (it.isEmpty()) emptyList() else listOf(it) }

    /** VC-1's begins with its first start code. Windows puts a byte in front, at which a device's decoder would stop. */
    private fun fromSequence(extra: ByteArray): ByteArray {
        val at = (0..extra.size - 4).firstOrNull {
            extra[it].toInt() == 0 && extra[it + 1].toInt() == 0 && extra[it + 2].toInt() == 1 && extra[it + 3].toInt() == 0x0F
        }
        return if (at == null) extra else extra.copyOfRange(at, extra.size)
    }
}

/** The size of a `BITMAPINFOHEADER`, and where in it the format's name stands. */
internal const val BITMAP_HEADER = 40
internal const val TAG_AT = 16

/** What [header] says, from [from] to [end]. One that breaks off says nothing. */
@JvmOverloads
internal fun oldPictureIn(header: ByteArray, from: Int = 0, end: Int = header.size): OldPicture {
    if (end - from < BITMAP_HEADER) return OldPicture("", byteArrayOf())
    return OldPicture(tagIn(header, from), header.copyOfRange(from + BITMAP_HEADER, end))
}

internal fun tagIn(header: ByteArray, from: Int): String = String(header, from + TAG_AT, 4, Charsets.ISO_8859_1)
    .takeIf { letters -> letters.all { it in ' '..'~' } }
    .orEmpty()

/** The type of a Matroska track of pictures whose codec Media3 doesn't know. */
internal fun oldMatroskaType(codecId: String): String = when (codecId) {
    "V_MPEG1" -> OldFormat.MPEG1.mimeType
    "V_MPEG4/MS/V3" -> OldFormat.MSMPEG4_V3.mimeType
    else -> MimeTypes.VIDEO_UNKNOWN
}
