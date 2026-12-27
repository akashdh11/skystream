package dev.akash.skyplayer.decode

import android.graphics.SurfaceTexture
import android.view.Surface
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.decoder.Decoder
import androidx.media3.decoder.DecoderException
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.decoder.VideoDecoderOutputBuffer
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.AGAIN
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.BAD_DATA
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.END
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.FAILED
import dev.akash.skyplayer.decode.OldFormatsLibrary.Companion.OK
import java.nio.ByteBuffer
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.atomic.AtomicInteger
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowLog

/**
 * A library that holds one picture back, as FFmpeg does where pictures come out of order. A packet's first byte says what
 * comes of it.
 */
internal class FakeOldFormats(override val isThere: Boolean = true) : OldFormatsLibrary {
    class Opened(
        val codec: String,
        val tag: Int,
        val extra: ByteArray?,
        val size: String,
        val threads: Int,
        val isDecodeOrder: Boolean,
        val keepsLines: Boolean,
    )

    var opened: Opened? = null
    // The decoder's thread may write into these while a test walks through them.
    val done = CopyOnWriteArrayList<String>()
    val living = CopyOnWriteArraySet<Long>()
    val problems = CopyOnWriteArrayList<String>()
    var turns = true

    /** The shape of the pixels, by a picture's time. */
    var pixel: (timeUs: Long) -> Pair<Long, Long> = { 1L to 1L }
    private val handles = AtomicInteger()
    private val ready = ArrayDeque<Long>()
    private var held: Long? = null
    private var ends = false

    override fun open(
        codec: String,
        tag: Int,
        extra: ByteArray?,
        width: Int,
        height: Int,
        threads: Int,
        isDecodeOrder: Boolean,
        keepsLines: Boolean,
    ): Long {
        opened = Opened(codec, tag, extra, "${width}x$height", threads, isDecodeOrder, keepsLines)
        return if (extra?.firstOrNull() == BROKEN) 0 else 1
    }

    override fun send(decoder: Long, data: ByteBuffer?, size: Int, timeUs: Long): Int {
        if (data == null) {
            ends = true
            held?.let(ready::add)
            held = null
            return OK
        }
        if (!data.isDirect || size != data.limit()) problems += "a packet that native code can't read"
        return when (data.get(0)) {
            LOST -> BAD_DATA
            BROKEN -> FAILED
            else -> {
                held?.let(ready::add)
                held = timeUs
                OK
            }
        }
    }

    override fun receive(decoder: Long, picture: LongArray): Int {
        val timeUs = ready.removeFirstOrNull() ?: return if (ends) END else AGAIN
        val handle = handles.incrementAndGet().toLong()
        living += handle
        val (width, height) = pixel(timeUs)
        longArrayOf(handle, timeUs, 720, 576, width, height).copyInto(picture)
        return OK
    }

    override fun paint(decoder: Long, picture: Long, surface: Surface, transform: Int): Int {
        if (picture !in living) problems += "a picture that is gone was painted"
        done += "paint $transform"
        return if (surface.isValid) OK else FAILED
    }

    override fun free(picture: Long) {
        if (!living.remove(picture)) problems += "a picture was freed twice"
    }

    override fun flush(decoder: Long) {
        done += "flush"
        ready.clear()
        held = null
        ends = false
    }

    override fun close(decoder: Long) {
        if (living.isNotEmpty()) problems += "${living.size} pictures were left"
        done += "close"
    }

    /** What a sound was opened with. */
    var openedSound: String? = null

    /** What one block gives: its time, twice as many bytes as it has itself, or one of the errors. */
    private var sound = ByteArray(0)

    override fun openSound(
        codec: String,
        extra: ByteArray,
        channels: Int,
        rate: Int,
        block: Int,
        bits: Int,
        bytesPerSecond: Int,
    ): Long {
        openedSound = "$codec ${extra.toList()} $channels $rate $block $bits $bytesPerSecond"
        return if (extra.firstOrNull() == BROKEN) 0 else 1
    }

    override fun decodeSound(decoder: Long, data: ByteBuffer, size: Int, timeUs: LongArray): Int {
        if (!data.isDirect || size != data.limit()) problems += "a block that native code can't read"
        done += "block ${timeUs[0]}"
        sound = ByteArray(2 * size) { data.get(0) }
        timeUs[0] += LATE_US
        return when (data.get(0)) {
            LOST -> BAD_DATA
            BROKEN -> FAILED
            SILENT -> 0
            else -> sound.size
        }
    }

    override fun takeSound(decoder: Long, out: ByteBuffer): Int {
        if (!out.isDirect || out.capacity() < sound.size) problems += "no room for the sound"
        for ((i, byte) in sound.withIndex()) out.put(i, byte)
        return sound.size
    }

    override fun flushSound(decoder: Long) {
        done += "flush"
    }

    override fun closeSound(decoder: Long) {
        done += "close"
    }

    override fun canTurn() = turns
    override fun paintsAs(decoder: Long) = 1
    override fun whyRgba(decoder: Long) = 1

    companion object {
        const val FINE: Byte = 0
        const val LOST: Byte = 1
        const val BROKEN: Byte = 2
        const val SILENT: Byte = 3

        /** So much later than its block a sound begins. */
        const val LATE_US = 5L
    }
}

@RunWith(RobolectricTestRunner::class)
class OldPictureDecoderTest {
    private val library = FakeOldFormats()
    private val film = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_MP4V).setCodecs("XVID").setWidth(720).setHeight(576).build()
    private var decoder: OldPictureDecoder? = null

    private fun decoder(format: Format = film) =
        OldPictureDecoder(library, "ffmpeg", OldFormat.MPEG4, format, threads = 2).also { decoder = it }

    @After
    fun `nothing is left, and nothing was touched that had gone`() {
        decoder?.release()
        assertEquals(emptyList<String>(), library.problems)
        assertEquals(emptySet<Long>(), library.living)
    }

    private fun <T : Any> soon(what: () -> T?): T {
        val end = System.nanoTime() + 10_000_000_000
        while (System.nanoTime() < end) {
            what()?.let { return it }
            Thread.sleep(1)
        }
        throw AssertionError("it never comes")
    }

    private fun OldPictureDecoder.send(timeUs: Long, kind: Byte = FakeOldFormats.FINE) {
        val input: DecoderInputBuffer = soon(::dequeueInputBuffer)
        input.ensureSpaceForWrite(1)
        input.data!!.put(kind)
        input.flip()
        input.timeUs = timeUs
        queueInputBuffer(input)
    }

    private fun OldPictureDecoder.end() {
        val input: DecoderInputBuffer = soon(::dequeueInputBuffer)
        input.setFlags(C.BUFFER_FLAG_END_OF_STREAM)
        queueInputBuffer(input)
    }

    private fun OldPictureDecoder.next(): VideoDecoderOutputBuffer = soon(::dequeueOutputBuffer)

    /** The times of all that comes until the end. */
    private fun OldPictureDecoder.rest(): List<Long> {
        val times = mutableListOf<Long>()
        while (true) {
            val output = next()
            val isEnd = output.isEndOfStream
            if (!isEnd) times += output.timeUs
            output.release()
            if (isEnd) return times
        }
    }

    @Test
    fun `every picture comes out, also those held back until the end`() {
        val decoder = decoder()
        for (i in 0L..2L) decoder.send(i)
        decoder.end()
        assertEquals(listOf(0L, 1L, 2L), decoder.rest())
    }

    @Test
    fun `more of them than there is room for wait`() {
        val decoder = decoder()
        val sender = Thread {
            for (i in 0L..49L) decoder.send(i)
            decoder.end()
        }
        sender.start()
        assertEquals((0L..49L).toList(), decoder.rest())
        sender.join()
    }

    @Test
    fun `a packet that makes no sense is left out`() {
        val decoder = decoder()
        decoder.send(0)
        decoder.send(1, FakeOldFormats.LOST)
        decoder.send(2)
        decoder.end()
        assertEquals(listOf(0L, 2L), decoder.rest())
    }

    @Test
    fun `after an error the pictures before it come out, and then the error`() {
        val decoder = decoder()
        decoder.send(0)
        decoder.send(1)
        soon { library.living.firstOrNull() }
        decoder.send(2, FakeOldFormats.BROKEN)
        assertEquals(0L, decoder.next().also { it.release() }.timeUs)
        assertThrows(DecoderException::class.java) { soon<VideoDecoderOutputBuffer> { decoder.dequeueOutputBuffer() } }
        assertThrows(DecoderException::class.java) { decoder.dequeueInputBuffer() }
    }

    @Test
    fun `a jump leaves nothing of before, and goes on behind it`() {
        val decoder = decoder()
        for (i in 0L..2L) decoder.send(i)
        val shown = decoder.next()
        decoder.flush()
        decoder.setOutputStartTimeUs(101)
        for (i in 100L..102L) decoder.send(i)
        decoder.end()
        val first = decoder.next()
        assertEquals("the one before the place isn't shown", 101L, first.timeUs)
        assertEquals("and counts as left out", 1, first.skippedOutputBufferCount)
        first.release()
        assertEquals(listOf(102L), decoder.rest())
        shown.release()
        assertTrue("flush" in library.done)
    }

    @Test
    fun `it can jump and go at any time`() {
        repeat(200) { round ->
            val decoder = OldPictureDecoder(library, "ffmpeg", OldFormat.MPEG4, film, 1)
            var held: VideoDecoderOutputBuffer? = null
            repeat(round % 12) {
                decoder.dequeueInputBuffer()?.let { input ->
                    input.ensureSpaceForWrite(1)
                    input.data!!.put(FakeOldFormats.FINE)
                    input.flip()
                    input.timeUs = it.toLong()
                    decoder.queueInputBuffer(input)
                }
                if (it % 5 == 4) decoder.flush()
                decoder.dequeueOutputBuffer()?.let { output ->
                    held?.release()
                    held = output
                }
            }
            decoder.release()
            // The renderer may give it back later than that.
            held?.release()
        }
    }

    @Test
    fun `the library is told what the file says`() {
        val extra = byteArrayOf(5, 6)
        decoder(film.buildUpon().setInitializationData(listOf(extra)).setContainerMimeType(MimeTypes.VIDEO_AVI).build())
        val opened = library.opened!!
        assertEquals("mpeg4 720x576 2", "${opened.codec} ${opened.size} ${opened.threads}")
        assertEquals(tagOf("XVID"), opened.tag)
        assertEquals(extra.toList(), opened.extra?.toList())
        assertTrue("AVI's times count the packets", opened.isDecodeOrder)
    }

    @Test
    fun `only AVI's times count the packets, and a size may be missing`() {
        decoder(Format.Builder().setSampleMimeType(MimeTypes.VIDEO_MP4V).setContainerMimeType(MimeTypes.VIDEO_MATROSKA).build())
        assertEquals(false, library.opened!!.isDecodeOrder)
        assertEquals("0x0", library.opened!!.size)
    }

    @Test
    fun `a stream that can't be opened says so`() {
        val broken = film.buildUpon().setInitializationData(listOf(byteArrayOf(FakeOldFormats.BROKEN))).build()
        assertThrows(DecoderException::class.java) { decoder(broken) }
    }

    @Test
    fun `a film that lies on its side is turned, where Android can`() {
        library.pixel = { 16L to 11L }
        val decoder = decoder(film.buildUpon().setRotationDegrees(90).build())
        decoder.send(0)
        decoder.end()
        val picture = decoder.next() as PaintedPicture
        assertEquals("576x720", "${picture.width}x${picture.height}")
        assertEquals(11f / 16f, picture.pixelRatio, 0.001f)
        val surface = Surface(SurfaceTexture(0))
        decoder.paint(picture, surface)
        picture.release()
        assertEquals("paint 4", library.done.single { it.startsWith("paint") })
        // One that has gone paints nothing.
        decoder.paint(picture, surface)
        surface.release()
        assertEquals(1, library.done.count { it.startsWith("paint") })
    }

    // As RGBA a picture costs a weak TV far more. Whoever reads a log has to see why it does.
    @Test
    fun `it says once in which form it paints, and why`() {
        val decoder = decoder(film)
        val surface = Surface(SurfaceTexture(0))
        repeat(2) { decoder.send(it * 40_000L) }
        decoder.end()
        repeat(2) {
            val picture = decoder.next()
            decoder.paint(picture, surface)
            picture.release()
        }
        surface.release()
        val lines = ShadowLog.getLogs().map { it.msg }.filter { "in form" in it }
        assertEquals(listOf("ffmpeg paints 720x576 in form 1 (the surface names no row length)"), lines)
    }

    @Test
    fun `where Android can't turn it, it stays as it is`() {
        library.turns = false
        val decoder = decoder(film.buildUpon().setRotationDegrees(90).build())
        decoder.send(0)
        decoder.end()
        val picture = decoder.next()
        assertEquals("720x576", "${picture.width}x${picture.height}")
        picture.release()
    }

    @Test
    fun `whoever waits is told`() {
        val decoder = decoder()
        val told = CopyOnWriteArrayList<String>()
        decoder.setCallback(
            object : Decoder.Callback {
                override fun onInputBufferAvailable() {
                    told += "in"
                }

                override fun onOutputBufferAvailable() {
                    told += "out"
                }
            },
            Runnable::run,
        )
        decoder.send(0)
        decoder.send(1)
        assertNotNull(soon { told.firstOrNull { it == "out" } })
        assertTrue("in" in told)
    }

    @Test
    fun `a small picture gets one thread, a large one three at most`() {
        assertEquals(1, threadsFor(720, 576, processors = 8))
        assertEquals(1, threadsFor(1024, 576, processors = 8))
        assertEquals(3, threadsFor(1280, 720, processors = 8))
        assertEquals(2, threadsFor(1920, 1080, processors = 2))
        assertEquals(1, threadsFor(1920, 1080, processors = 1))
        assertEquals("nobody knows yet", 3, threadsFor(Format.NO_VALUE, Format.NO_VALUE, processors = 4))
    }
}
