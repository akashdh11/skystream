package dev.akash.skyplayer.decode

import androidx.media3.common.Format

/**
 * A format of sound that lies beside [OldFormat]'s pictures in an AVI, and that neither the devices nor NextLib's FFmpeg
 * decode. [codec] is FFmpeg's name for the decoder that [OldFormats] has. [number] is the format's own on Windows, whose
 * numbers an AVI has. Media3 has no name for any of them. With more channels than [channels] or a higher rate than [rate]
 * FFmpeg opens none of them.
 */
internal enum class OldSound(val codec: String, val number: Int, val mimeType: String, val channels: Int, val rate: Int) {
    ADPCM_MS("adpcm_ms", 0x02, "audio/x-adpcm-ms", channels = 6, rate = 192_000),
    ADPCM_IMA("adpcm_ima_wav", 0x11, "audio/x-adpcm-ima", channels = 2, rate = 192_000),
    WMA1("wmav1", 0x160, "audio/x-wmav1", channels = 2, rate = 50_000),
    WMA2("wmav2", 0x161, "audio/x-wmav2", channels = 2, rate = 50_000),
}

private val byType = OldSound.entries.associateBy { it.mimeType }
private val byNumber = OldSound.entries.associateBy { it.number }

internal fun oldSoundFor(mimeType: String?): OldSound? = byType[mimeType]

/**
 * What a file says of an old sound: [bytes] is Windows' `WAVEFORMATEX`. Such a sound comes in blocks of [block] bytes, one
 * behind the other, and nothing in them tells where one begins.
 */
internal class OldSoundHeader private constructor(val bytes: ByteArray, val sound: OldSound) {
    private fun number(at: Int, length: Int) =
        (length - 1 downTo 0).fold(0) { value, i -> value shl 8 or (bytes[at + i].toInt() and 0xff) }

    private val isAdpcm = sound == OldSound.ADPCM_MS || sound == OldSound.ADPCM_IMA

    val channels = number(2, 2)
    val rate = number(4, 4)
    val bytesPerSecond = number(8, 4)
    val block = number(12, 2)

    /** Of a sample in the file. Some say nothing of it, and nearly all of ADPCM has four. */
    val bits = number(14, 2).let { if (isAdpcm && it !in 2..5) 4 else it }

    /** What only this format has to say. */
    val extra: ByteArray = run {
        val length = if (bytes.size >= FIRST_PART + 2) number(FIRST_PART, 2) else 0
        val from = minOf(FIRST_PART + 2, bytes.size)
        bytes.copyOfRange(from, minOf(from + length, bytes.size))
    }

    /** How many samples a block has of each channel. Null for WMA: nothing here says it. */
    val samples: Int? get() = when (sound) {
        // The first bytes of a block are a head for each channel, and in that are its first samples.
        OldSound.ADPCM_MS -> 2 + 2 * (block - 7 * channels) / channels
        OldSound.ADPCM_IMA -> {
            // The channels take turns, each with whole samples in so many bytes. What is left at the end of a block is nothing.
            val turn = if (bits % 2 == 0) 4 else 4 * bits
            1 + (block - 4 * channels) / (turn * channels) * (8 * turn / bits)
        }
        OldSound.WMA1, OldSound.WMA2 -> null
    }

    /** So many bytes the sound of a block has, in samples of 16 bits. Of WMA that is about right. */
    val decodedBytes: Int get() = 2 * channels * (samples ?: (1L * rate * block / bytesPerSecond).toInt())

    /** Else no decoder opens it, or no device plays it, and without that sound the film still plays. */
    private val makesSense
        get() = channels in 1..sound.channels && rate in LOWEST_RATE..sound.rate && bytesPerSecond > 0 &&
            extra.size <= MOST_EXTRA && if (isAdpcm) block > 7 * channels else block in 1..MOST_SECONDS * bytesPerSecond.toLong()

    companion object {
        /** The part that all sounds have. Behind it stands how many bytes of [extra] come. */
        private const val FIRST_PART = 16
        private const val MOST_EXTRA = 4_096

        /** Of any sound in Android. */
        private const val LOWEST_RATE = 4_000

        /** The longest block of WMA has one. */
        private const val MOST_SECONDS = 5

        /** Null for any other sound, and where the numbers make no sense. */
        fun of(bytes: ByteArray): OldSoundHeader? {
            if (bytes.size < FIRST_PART) return null
            val sound = byNumber[(bytes[0].toInt() and 0xff) or (bytes[1].toInt() and 0xff shl 8)] ?: return null
            return OldSoundHeader(bytes, sound).takeIf { it.makesSense }
        }
    }
}

/** An old sound in Media3's words. Whoever decodes it finds [header] again with [oldSoundIn]. */
internal fun Format.withOldSound(header: OldSoundHeader): Format = buildUpon()
    .setSampleMimeType(header.sound.mimeType)
    .setInitializationData(listOf(header.bytes))
    .setMaxInputSize(header.block)
    .build()

internal fun oldSoundIn(format: Format): OldSoundHeader? {
    if (oldSoundFor(format.sampleMimeType) == null) return null
    return format.initializationData.firstOrNull()?.let(OldSoundHeader::of)
}
