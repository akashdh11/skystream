package dev.akash.skyplayer.decode

import android.util.Log
import android.view.Surface
import java.nio.ByteBuffer

/**
 * What [OldPictureDecoder] and [OldSoundDecoder] need of the library. The tests have another: there it can't be loaded.
 */
internal interface OldFormatsLibrary {
    /** Whether it is there. Whoever asks first loads it, which takes a moment. */
    val isThere: Boolean

    /** The answers of [send], [receive], [paint] and [decodeSound]. old_formats.h has the same. */
    companion object {
        const val OK = 0
        const val BAD_DATA = -1
        const val FAILED = -2
        const val AGAIN = -3
        const val END = -4

        /** What [receive] fills in, by its place. */
        const val PICTURE = 0
        const val TIME_US = 1
        const val WIDTH = 2
        const val HEIGHT = 3
        const val PIXEL_WIDTH = 4
        const val PIXEL_HEIGHT = 5
        const val FIELDS = 6

        /** The answers of [whyRgba], by their number. */
        val REASONS = listOf(
            "",
            " (the surface names no row length)",
            " (the surface refuses YV12)",
            " (its size or its colours have no YV12)",
        )
    }

    /**
     * 0 when this stream can't be decoded. Where it [keepsLines], interlaced pictures come out as they are. Otherwise a whole
     * one is made of each.
     */
    fun open(
        codec: String,
        tag: Int,
        extra: ByteArray?,
        width: Int,
        height: Int,
        threads: Int,
        isDecodeOrder: Boolean,
        keepsLines: Boolean,
    ): Long

    /** [data] has to be a direct buffer. Null is the end. */
    fun send(decoder: Long, data: ByteBuffer?, size: Int, timeUs: Long): Int
    fun receive(decoder: Long, picture: LongArray): Int
    fun paint(decoder: Long, picture: Long, surface: Surface, transform: Int): Int
    fun free(picture: Long)
    fun flush(decoder: Long)

    /** Nobody may decode or paint any more, and all pictures have to be freed. */
    fun close(decoder: Long)

    /** Whether Android turns a picture by itself. */
    fun canTurn(): Boolean

    /** The form of the pixels that went to the surface last, as Android numbers it. */
    fun paintsAs(decoder: Long): Int

    /** Why it isn't YV12, the film's own and cheapest form: one of [REASONS]. 0 where it is. */
    fun whyRgba(decoder: Long): Int

    /** 0 when this sound can't be decoded. [block] is the size of what it takes at once, and [bits] a sample's in the file. */
    fun openSound(codec: String, extra: ByteArray, channels: Int, rate: Int, block: Int, bits: Int, bytesPerSecond: Int): Long

    /**
     * Decodes a block that begins at [timeUs], where the time of what comes of it stands afterwards. [data] has to be a
     * direct buffer.
     *
     * @return how many bytes [takeSound] gives of it, in samples of 16 bits. A block may have none.
     */
    fun decodeSound(decoder: Long, data: ByteBuffer, size: Int, timeUs: LongArray): Int

    /** [out] has to be a direct buffer, with room for all of it. */
    fun takeSound(decoder: Long, out: ByteBuffer): Int
    fun flushSound(decoder: Long)

    /** Nobody may decode any more. */
    fun closeSound(decoder: Long)
}

/** libskyold.so, which tool/old_formats builds from FFmpeg's decoders. */
internal object OldFormats : OldFormatsLibrary {
    override val isThere: Boolean by lazy {
        try {
            System.loadLibrary("skyold")
            true
        } catch (e: UnsatisfiedLinkError) {
            Log.w("SkyPlayer", "The decoders for old formats don't load", e)
            false
        }
    }

    external override fun open(
        codec: String,
        tag: Int,
        extra: ByteArray?,
        width: Int,
        height: Int,
        threads: Int,
        isDecodeOrder: Boolean,
        keepsLines: Boolean,
    ): Long

    external override fun send(decoder: Long, data: ByteBuffer?, size: Int, timeUs: Long): Int
    external override fun receive(decoder: Long, picture: LongArray): Int
    external override fun paint(decoder: Long, picture: Long, surface: Surface, transform: Int): Int
    external override fun free(picture: Long)
    external override fun flush(decoder: Long)
    external override fun close(decoder: Long)
    external override fun canTurn(): Boolean
    external override fun paintsAs(decoder: Long): Int
    external override fun whyRgba(decoder: Long): Int
    external override fun openSound(
        codec: String,
        extra: ByteArray,
        channels: Int,
        rate: Int,
        block: Int,
        bits: Int,
        bytesPerSecond: Int,
    ): Long

    external override fun decodeSound(decoder: Long, data: ByteBuffer, size: Int, timeUs: LongArray): Int
    external override fun takeSound(decoder: Long, out: ByteBuffer): Int
    external override fun flushSound(decoder: Long)
    external override fun closeSound(decoder: Long)
}
