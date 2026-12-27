package dev.akash.skyplayer.decode

/**
 * Whether an MPEG-4 film is known to be of the simple kind that every device's decoder is made for, as phones have
 * recorded it. [header] is what its file says about the whole stream, up to the end of the "video object layer" (ISO/IEC
 * 14496-2, 6.2.3).
 *
 * Films from DivX, Xvid and the like have B-frames, motion in quarters of a pixel or a warp of the whole picture. Android
 * asks no decoder to know these. Some refuse them, and some paint rubbish.
 */
internal fun isSimpleMpeg4(header: ByteArray?): Boolean {
    if (header == null) return false
    val layer = header.startCode(0x20..0x2F) ?: return false
    val profile = header.startCode(0xB0..0xB0)?.let { header.getOrNull(it) }?.toInt()?.and(0xff)
    return try {
        Bits(header, layer).isSimpleLayer(profile in SIMPLE)
    } catch (_: IndexOutOfBoundsException) {
        false
    }
}

/** Simple Profile, levels 0 to 6. */
private val SIMPLE = setOf(1, 2, 3, 4, 5, 6, 8, 9)

private const val RECTANGLE = 0
private const val EXTENDED_SHAPE = 15

/** Behind the first start code with one of [kinds]. */
private fun ByteArray.startCode(kinds: IntRange): Int? = (0..size - 4).firstOrNull {
    this[it].toInt() == 0 && this[it + 1].toInt() == 0 && this[it + 2].toInt() == 1 && (this[it + 3].toInt() and 0xff) in kinds
}?.plus(4)

private class Bits(private val bytes: ByteArray, from: Int) {
    private var at = from * 8

    fun next(count: Int): Int = (1..count).fold(0) { value, _ ->
        val bit = bytes[at / 8].toInt() shr (7 - at % 8) and 1
        at++
        value shl 1 or bit
    }

    fun flag() = next(1) == 1
    fun skip(count: Int) {
        at += count
    }
}

private fun Bits.isSimpleLayer(isSimpleProfile: Boolean): Boolean {
    skip(1 + 8) // Whether one can begin anywhere, and the type.
    val version = if (flag()) next(4).also { skip(3) } else 1
    if (next(4) == EXTENDED_SHAPE) skip(8 + 8)
    val isInOrder = if (flag()) {
        skip(2) // How the colours are sampled.
        flag().also { if (flag()) skip(79) } // The size of the buffer, in several pieces.
    } else {
        // It doesn't say. No B-frame belongs into the simple profile.
        isSimpleProfile
    }
    if (!isInOrder || next(2) != RECTANGLE) return false
    skip(1)
    val ticks = next(16)
    skip(1)
    if (flag()) skip(maxOf(1, 32 - Integer.numberOfLeadingZeros(ticks - 1)))
    skip(1 + 13 + 1 + 13 + 1) // The size, between bits that are always set.
    val isInterlaced = flag()
    skip(1) // Overlapping motion.
    val hasSprite = next(if (version == 1) 1 else 2) != 0
    if (isInterlaced || hasSprite) return false
    if (flag()) skip(4 + 4) // Not 8 bits.
    if (flag()) return false // MPEG's way of quantising, which the simple profile doesn't have.
    return version == 1 || !flag()
}
