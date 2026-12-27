package dev.akash.skyplayer.decode

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.decoder.DecoderException
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.test.core.app.ApplicationProvider
import java.util.concurrent.TimeUnit.SECONDS
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class OldSoundTest {
    private val library = FakeOldFormats()
    private var decoder: OldSoundDecoder? = null

    @After
    fun `all is let go of`() {
        decoder?.release()
        if (decoder != null) assertEquals("close", library.done.last())
        assertEquals(emptyList<String>(), library.problems)
    }

    // What a file says

    @Test
    fun `a block of ADPCM says how many samples it has, and one of WMA doesn't`() {
        val ima = OldSoundHeader.of(IMA)!!
        assertEquals(OldSound.ADPCM_IMA, ima.sound)
        assertEquals("2 44100 44359 2048 4", ima.run { "$channels $rate $bytesPerSecond $block $bits" })
        assertArrayEquals(byteArrayOf(0xf9.toByte(), 0x07), ima.extra)
        // Which the file itself has: 0x07f9 samples.
        assertEquals(2_041, ima.samples)
        assertEquals("a rest of 7 bytes is nothing", 2_041, OldSoundHeader.of(words(0x11, 2, 44_100, 44_359, 2_055, 4))!!.samples)
        assertEquals(33, OldSoundHeader.of(words(0x11, 1, 11_025, 5_000, 16, 3))!!.samples)
        assertEquals(2_036, OldSoundHeader.of(words(0x02, 2, 44_100, 44_359, 2_048, 4))!!.samples)
        assertEquals(500, OldSoundHeader.of(words(0x02, 1, 11_025, 5_644, 256, 4))!!.samples)
        for (number in listOf(0x160, 0x161)) {
            assertNull(OldSoundHeader.of(words(number, 2, 44_100, 16_000, 1_485, 16))!!.samples)
        }
    }

    @Test
    fun `where ADPCM doesn't say how many bits a sample has it has four`() {
        for (bits in listOf(0, 1, 16)) assertEquals(4, OldSoundHeader.of(words(0x11, 2, 44_100, 44_359, 2_048, bits))!!.bits)
        assertEquals(3, OldSoundHeader.of(words(0x11, 2, 44_100, 33_000, 2_048, 3))!!.bits)
        assertEquals("not its business", 16, OldSoundHeader.of(words(0x161, 2, 44_100, 16_000, 1_485, 16))!!.bits)
    }

    @Test
    fun `any other sound is none, and neither is one of senseless numbers`() {
        val none = listOf(
            words(0x55, 2, 44_100, 16_000, 1, 0),
            words(0x162, 2, 44_100, 16_000, 1_485, 16),
            words(0x11, 0, 44_100, 44_359, 2_048, 4),
            words(0x11, 3, 44_100, 44_359, 2_048, 4),
            words(0x02, 7, 44_100, 44_359, 2_048, 4),
            words(0x161, 3, 44_100, 16_000, 1_485, 16),
            words(0x160, 2, 96_000, 16_000, 1_485, 16),
            words(0x11, 2, 0, 44_359, 2_048, 4),
            words(0x11, 2, -1, 44_359, 2_048, 4),
            // No device plays so few samples a second.
            words(0x11, 2, 3_999, 44_359, 2_048, 4),
            // A block of a minute.
            words(0x161, 2, 44_100, 25, 1_485, 16),
            words(0x11, 2, 44_100, 0, 2_048, 4),
            words(0x02, 2, 44_100, 44_359, 14, 4),
            words(0x161, 2, 44_100, 16_000, 0, 16),
            words(0x161, 2, 44_100, 16_000, 1_485, 16, ByteArray(5_000)),
        )
        for (bytes in none) assertNull(bytes.take(16).toString(), OldSoundHeader.of(bytes))
        assertEquals(6, OldSoundHeader.of(words(0x02, 6, 44_100, 44_359, 2_048, 4))!!.channels)
        for (size in 0..<IMA.size) {
            val cut = OldSoundHeader.of(IMA.copyOf(size))
            assertEquals("$size", size >= 16, cut != null)
            assertEquals("$size", maxOf(0, size - 18), cut?.extra?.size ?: 0)
        }
    }

    // Who takes it

    private fun renderer(library: OldFormatsLibrary) = OldSounds(
        Handler(Looper.getMainLooper()),
        object : AudioRendererEventListener {},
        DefaultAudioSink.Builder(ApplicationProvider.getApplicationContext<Context>()).build(),
        library,
    )

    private fun OldSounds.says(format: Format) = RendererCapabilities.getFormatSupport(supportsFormat(format))

    @Test
    fun `it takes these sounds where the library is there, and asks for that only then`() {
        assertEquals(C.FORMAT_HANDLED, renderer(library).says(film))
        assertEquals(C.FORMAT_UNSUPPORTED_SUBTYPE, renderer(FakeOldFormats(isThere = false)).says(film))
        val untouched = object : OldFormatsLibrary by library {
            override val isThere: Boolean get() = error("a film without such a sound has loaded the library")
        }
        val none = mapOf(
            Format.Builder().setSampleMimeType(MimeTypes.AUDIO_MPEG).build() to C.FORMAT_UNSUPPORTED_SUBTYPE,
            Format.Builder().setSampleMimeType(MimeTypes.VIDEO_MP4V).build() to C.FORMAT_UNSUPPORTED_TYPE,
            film.buildUpon().setInitializationData(emptyList()).build() to C.FORMAT_UNSUPPORTED_SUBTYPE,
        )
        for ((format, answer) in none) assertEquals("$format", answer, renderer(untouched).says(format))
    }

    // How it is decoded

    private val film = Format.Builder().build().withOldSound(OldSoundHeader.of(IMA)!!)

    private fun open(header: OldSoundHeader = oldSoundIn(film)!!) = OldSoundDecoder.open(library, header).also { decoder = it }

    private fun OldSoundDecoder.send(timeUs: Long, vararg kinds: Byte) {
        val until = System.nanoTime() + SECONDS.toNanos(10)
        for ((i, kind) in kinds.withIndex()) {
            var input = dequeueInputBuffer()
            while (input == null) {
                check(System.nanoTime() < until) { "no room for block $i" }
                Thread.sleep(1)
                input = dequeueInputBuffer()
            }
            input.clear()
            input.ensureSpaceForWrite(8)
            input.data!!.put(ByteArray(8) { kind })
            input.flip()
            input.timeUs = timeUs + 10 * i
            queueInputBuffer(input)
        }
    }

    /** The time of each sound that comes, how many bytes it has, and its last byte. */
    private fun OldSoundDecoder.take(count: Int): List<String> {
        val until = System.nanoTime() + SECONDS.toNanos(10)
        val came = mutableListOf<String>()
        while (came.size < count) {
            check(System.nanoTime() < until) { "only $came" }
            val output = dequeueOutputBuffer()
            if (output == null) {
                Thread.sleep(1)
                continue
            }
            val data = output.data!!
            came += "${output.timeUs} ${data.remaining()} ${data.get(data.limit() - 1)}"
            output.release()
        }
        return came
    }

    @Test
    fun `each block gives its sound, at the time that the library says`() {
        val decoder = open()
        assertEquals("adpcm_ima_wav [-7, 7] 2 44100 2048 4 44359", library.openedSound)
        assertEquals("ffmpeg9.1-adpcm_ima_wav", decoder.name)
        assertTrue("an error tells who decoded", isFfmpeg(decoder.name) && isFfmpeg(OldSounds.NAME))
        decoder.send(100, 0, 9, 8)
        assertEquals(listOf("105 16 0", "115 16 9", "125 16 8"), decoder.take(3))
    }

    @Test
    fun `one that is broken is silent, and one that has nothing costs its own time and no more`() {
        val decoder = open()
        decoder.send(0, 9, FakeOldFormats.LOST, FakeOldFormats.SILENT, 9)
        // 2041 samples of two channels, of two bytes each.
        assertEquals(listOf("5 16 9", "10 8164 0", "35 16 9"), decoder.take(3))
        assertEquals("of WMA by its bytes a second", 4 * 4_093, OldSoundHeader.of(words(0x161, 2, 44_100, 16_000, 1_485, 16))!!.decodedBytes)
    }

    @Test
    fun `behind a jump nothing is left of before`() {
        val decoder = open()
        decoder.send(0, 9)
        decoder.take(1)
        decoder.flush()
        decoder.send(5_000, 8)
        assertEquals(listOf("5005 16 8"), decoder.take(1))
        assertEquals(listOf("flush", "block 5000"), library.done.takeLast(2))
    }

    /** Blocks that come one by one, as long as there is room. */
    private fun OldSoundDecoder.play(vararg kinds: Byte) = kinds.flatMap {
        send(0, it)
        take(1)
    }

    /** An error of a decoder of FFmpeg's ends the film. Without this sound it plays, as it does where nobody has it. */
    @Test
    fun `a sound that can't be decoded is silent, and ends no film`() {
        val decoder = open()
        val silence = "0 8164 0"
        assertEquals(List(100) { silence }, decoder.play(*ByteArray(100) { FakeOldFormats.LOST }))
        assertEquals("some seconds are borne", 64, library.done.count { it.startsWith("block") })
        assertEquals("then it isn't what the file says", listOf(silence), decoder.play(9))
        decoder.flush()
        assertEquals("elsewhere it may be", listOf("5 16 9"), decoder.play(9))
        assertEquals("the library fails", listOf(silence, "5 16 9"), decoder.play(FakeOldFormats.BROKEN, 9))
    }

    @Test
    fun `one that the library doesn't open is silent as well`() {
        val broken = words(0x11, 2, 44_100, 44_359, 2_048, 4, byteArrayOf(FakeOldFormats.BROKEN))
        val decoder = OldSoundDecoder.open(library, OldSoundHeader.of(broken)!!)
        assertEquals(List(3) { "0 8164 0" }, decoder.play(9, 9, 9))
        decoder.flush()
        assertEquals(listOf("0 8164 0"), decoder.play(9))
        decoder.release()
        assertEquals("nothing was asked of what isn't open", emptyList<String>(), library.done)
    }

    companion object {
        private fun words(
            number: Int,
            channels: Int,
            rate: Int,
            bytesPerSecond: Int,
            block: Int,
            bits: Int,
            extra: ByteArray = byteArrayOf(),
        ): ByteArray {
            fun little(value: Int, bytes: Int) = ByteArray(bytes) { (value shr 8 * it).toByte() }
            return little(number, 2) + little(channels, 2) + little(rate, 4) + little(bytesPerSecond, 4) + little(block, 2) +
                little(bits, 2) + little(extra.size, 2) + extra
        }

        /** As a common program writes it. */
        val IMA = words(0x11, 2, 44_100, 44_359, 2_048, 4, byteArrayOf(0xf9.toByte(), 0x07))
    }
}
