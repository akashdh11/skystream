package dev.akash.skyplayer.extract

import dev.akash.skyplayer.box
import dev.akash.skyplayer.ints
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The boxes of a list of tracks, handed over one by one as Media3 reads them. */
class Mp4PicturesTest {
    private fun header(on: Boolean = true, width: Int = 320, height: Int = 240, long: Boolean = false): ByteArray {
        val times = if (long) ints(0, 0, 0, 0, 1, 0, 0, 0) else ints(0, 0, 1, 0, 0)
        return box("tkhd", ints((if (long) 1 shl 24 else 0) or (if (on) 7 else 6)), times, ints(*IntArray(13)), ints(width shl 16, height shl 16))
    }

    private fun kind(name: String, component: String = "mhlr") = box("hdlr", ints(0), component.toByteArray(), name.toByteArray(), ints(0, 0, 0))

    private fun format(name: String, width: Int = 0, height: Int = 0) = box(
        "stsd",
        ints(0, 1),
        box(name, ByteArray(24), ints(width shl 16 or height), ByteArray(50)),
    )

    /** How long a track is. A second has 600 parts, as in QuickTime. */
    private fun length(seconds: Int) = box("mdhd", ints(0, 0, 0, 600, seconds * 600, 0))

    private fun samples(count: Int, name: String = "stsz") = box(name, ints(0, 0, count))

    private fun list(vararg tracks: List<ByteArray>, needsSamples: Boolean = true) = Mp4Pictures(needsSamples).apply {
        begins(box("moov"))
        for (track in tracks) {
            begins(box("trak"))
            for (part in track) read(part, part.size)
        }
    }

    private fun Mp4Pictures.said() = shown?.run { "$name ${width}x$height" }

    /** Ten pictures a second. */
    private val film = listOf(header(), length(10), kind("vide"), format("SVQ3"), samples(100))
    private val sound = listOf(header(width = 0, height = 0), kind("soun"), format("mp4a"), samples(100))

    @Test
    fun `it is the first track that shows a picture`() {
        assertEquals("SVQ3 320x240", list(film).said())
        assertEquals("SVQ3 320x240", list(sound, film, sound).said())
        val other = listOf(header(), length(10), kind("vide"), format("rpza"), samples(5))
        assertEquals("rpza 320x240", list(sound, other, film).said())
        assertNull(list(sound).said())
        assertNull(list().said())
    }

    @Test
    fun `one that is off, has no size, has nothing in it or only covers shows none`() {
        fun picture(header: ByteArray = header(), format: ByteArray = format("SVQ3"), samples: ByteArray = samples(100)) =
            listOf(header, length(10), kind("vide"), format, samples)
        assertNull("off", list(picture(header(on = false))).said())
        assertNull("no size", list(picture(header(width = 0))).said())
        assertNull("nothing in it", list(picture(samples = samples(0))).said())
        assertNull("a cover", list(picture(samples = samples(1))).said())
        assertEquals("each kind of list", "SVQ3 320x240", list(picture(samples = samples(9, "stz2"))).said())
        assertEquals("times of eight bytes", "SVQ3 320x240", list(picture(header(long = true))).said())
        assertEquals("the format's own size first", "SVQ3 352x288", list(picture(format = format("SVQ3", 352, 288))).said())
        assertEquals("or alone", "SVQ3 352x288", list(picture(header(width = 0, height = 0), format("SVQ3", 352, 288))).said())
    }

    /** Old cameras film in Motion JPEG, and a book has a JPEG to each chapter: the name is the same. */
    @Test
    fun `a film has a picture every two seconds or more, whatever its format is called`() {
        fun picture(name: String, samples: Int, length: ByteArray) = list(listOf(header(), length, kind("vide"), format(name), samples(samples))).said()
        for (name in listOf("jpeg", "mjpa", "mjpb", "png ", "mp4v", "SVQ3")) {
            assertEquals("$name 320x240", picture(name, 25 * 60, length(60)))
            assertEquals("one in two seconds", "$name 320x240", picture(name, 300, length(600)))
            assertNull("$name: one in a little more", picture(name, 299, length(600)))
            assertNull("$name: to twelve chapters in ten hours", picture(name, 12, length(36_000)))
            assertNull("$name: a cover", picture(name, 1, length(200)))
            assertNull("$name: a cover without a length", picture(name, 1, length(0)))
        }
        val hours = 10 * 3600 * 90_000L
        fun long(length: Long, ticks: Int) = box("mdhd", ints(1 shl 24, 0, 0, 0, 0, ticks, (length shr 32).toInt(), length.toInt(), 0))
        assertNull("a length of eight bytes", picture("jpeg", 12, long(hours, 90_000)))
        assertEquals("jpeg 320x240", picture("jpeg", 36_000, long(hours, 90_000)))
        assertNull("one that fills four", picture("jpeg", 12, box("mdhd", ints(0, 0, 0, 90_000, hours.toInt(), 0))))
    }

    @Test
    fun `where a length is missing or says that it isn't known, two pictures are a film`() {
        for (length in listOf(length(0), box("mdhd", ints(0, 0, 0, 600, -1, 0)), box("mdhd", ints(0, 0, 0, 0, 6000, 0)))) {
            assertEquals("SVQ3 320x240", list(listOf(header(), length, kind("vide"), format("SVQ3"), samples(2))).said())
        }
        assertEquals("SVQ3 320x240", list(film - film[1]).said())
    }

    @Test
    fun `the list of a film in fragments names no samples`() {
        for (name in listOf("jpeg", "png ", "mjpa", "mjpb", "mp4v")) {
            assertNull("$name may be a cover", list(listOf(header(), kind("vide"), format(name)), needsSamples = false).said())
        }
        assertEquals("SVQ3 320x240", list(film.dropLast(1) + samples(0), needsSamples = false).said())
        assertEquals("SVQ3 320x240", list(film.dropLast(1), needsSamples = false).said())
    }

    @Test
    fun `other boxes of the same name change nothing`() {
        // QuickTime says in the track, too, where its samples lie, and an album has a word on who tags it.
        assertEquals("SVQ3 320x240", list(film + kind("alis", "dhlr") + kind("mdir")).said())
        assertNull(list(sound + kind("alis", "dhlr")).said())
        val pictures = Mp4Pictures(needsSamples = false)
        pictures.begins(box("trak"))
        for (part in film) pictures.read(part, part.size)
        assertNull("outside of the list", pictures.said())
        pictures.begins(box("moov"))
        for (part in film) pictures.read(part, part.size)
        assertNull("in none of its tracks", pictures.said())
    }

    @Test
    fun `where Media3 begins anew, so does it`() {
        val pictures = list(film)
        pictures.forget()
        assertNull(pictures.said())
        pictures.begins(box("trak"))
        for (part in film) pictures.read(part, part.size)
        assertNull(pictures.said())
    }

    @Test
    fun `boxes that break off or lie do no harm`() {
        for ((i, part) in film.withIndex()) {
            for (size in 0..part.size) {
                val cut = part.copyOf(size)
                for (end in listOf(size, part.size, Int.MAX_VALUE, 0, -1)) {
                    val pictures = list(film.take(i))
                    pictures.read(cut, end)
                    for (rest in film.drop(i + 1)) pictures.read(rest, rest.size)
                    pictures.said()
                }
            }
        }
        // It says that there are far more formats, or that this one is far longer.
        assertEquals("SVQ3 320x240", list(listOf(header(), kind("vide"), format("SVQ3").also { it[12] = 0x7F }, samples(-1))).said())
        assertEquals("SVQ3 320x240", list(listOf(header(), kind("vide"), format("SVQ3").also { it[16] = -1 }, samples(9))).said())
        assertEquals("no name", "null 320x240", list(listOf(header(), kind("vide"), format("\u0000\u0001\u0002\u0003"), samples(9))).said())
        assertEquals("no format at all", "null 320x240", list(listOf(header(), kind("vide"), samples(9))).said())
        val dice = Random(7)
        repeat(20_000) {
            val parts = film.map { part ->
                part.copyOf().also { bytes -> repeat(dice.nextInt(1, 6)) { bytes[dice.nextInt(8, bytes.size)] = dice.nextInt().toByte() } }
            }
            list(parts, sound).said()
        }
    }
}
