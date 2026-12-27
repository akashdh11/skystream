package dev.akash.skyplayer.extract

/** The parts of a film as on a Video CD, for a test to put together. */
internal object Mpeg1File {
    fun bytes(vararg values: Int) = ByteArray(values.size) { values[it].toByte() }

    /** A time in milliseconds, as the format writes it, behind four bits that say which one it is. */
    fun time(kind: Int, ms: Long): ByteArray {
        val ticks = ms * 90
        return bytes(
            kind shl 4 or (ticks shr 30 and 7 shl 1).toInt() or 1,
            (ticks shr 22 and 0xff).toInt(),
            (ticks shr 15 and 0x7f shl 1).toInt() or 1,
            (ticks shr 7 and 0xff).toInt(),
            (ticks and 0x7f shl 1).toInt() or 1,
        )
    }

    fun pack(ms: Long) = bytes(0, 0, 1, 0xBA) + time(2, ms) + bytes(0x80, 0x1B, 0x91)

    fun packet(stream: Int, content: ByteArray, showMs: Long? = null, decodeMs: Long? = null): ByteArray {
        val times = when {
            showMs == null -> bytes(0x0F)
            decodeMs == null -> time(2, showMs)
            else -> time(3, showMs) + time(1, decodeMs)
        }
        val rest = bytes(0xFF, 0xFF, 0x60, 0x2E) + times + content
        return bytes(0, 0, 1, stream, rest.size shr 8, rest.size and 0xff) + rest
    }

    /** 352 x 288 pictures. The format has a number for each rate, and 3 is 25 a second. */
    fun sequence(rate: Int) = bytes(0, 0, 1, 0xB3, 0x16, 0x01, 0x20, 0x80 or rate, 0x02, 0xCE, 0x20, 0xA0)

    val sequence: ByteArray = sequence(3)
    val group = bytes(0, 0, 1, 0xB8, 0x80, 0x08, 0x00, 0x40)

    /** A picture by its number in the group. [kind] is 1 for a whole one, 2 for one that needs an earlier one, 3 for a B. */
    fun picture(number: Int, kind: Int, size: Int = 30) =
        bytes(0, 0, 1, 0, number shr 2, number and 3 shl 6 or (kind shl 3) or 7, 0xFF, 0xF8, 0, 0, 1, 1) + ByteArray(size) { 0x55 }
}
