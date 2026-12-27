package dev.akash.skyplayer

/** What a list of streams calls a picture in H.264. */
internal const val H264 = 0x1B

private fun bytes(hex: String) = hex.chunked(2).map { it.toInt(16).toByte() }.toByteArray()

/** Black pictures in H.264, each whole by itself but for its [setup] (SPS and PPS), which a stream may leave out. */
internal class Black(val size: Int, setup: String, picture: String) {
    val setup = bytes(setup)
    private val picture = bytes(picture)

    /** One with a delimiter in front, as nearly all streams have it. */
    val whole = DELIMITER + this.setup + this.picture
    val bare = DELIMITER + this.picture

    /** One that no delimiter tells from the one before. */
    val bareAlone get() = picture.copyOf()

    companion object {
        val DELIMITER = bytes("0000000109f0")

        val SMALL = Black(16, "000000016742c00ad91ec044000003000400000300c83c4899200000000168cb83cb20", "000000016588840af2628000a7be")
        val LARGE =
            Black(32, "000000016742c00ad9096c0440000003004000000c83c489920000000168cb83cb20", "000000016588840af2628000a7bc9d75e0")

        /** The start of a picture that hangs on the one before. */
        val HANGING = DELIMITER + bytes("00000001419a840af2628000a7be")
    }
}

/** The same [part] as most write it: how long a picture is it doesn't say. */
internal fun withoutLengths(part: ByteArray) = part.copyOf().also {
    val head = listOf<Byte>(0, 0, 1, 0xE0.toByte())
    for (at in 0..it.size - 6) if (it[at + 3] == head[3] && (0..2).all { i -> it[at + i] == head[i] }) it.fill(0, at + 4, at + 6)
}

/** [ms] of a film from [fromMs] on, sound and a [picture] every 64 ms. */
internal fun filmPart(fromMs: Long, ms: Long, picture: ByteArray) = transportStream(fromMs, ms, H264 to picture)
