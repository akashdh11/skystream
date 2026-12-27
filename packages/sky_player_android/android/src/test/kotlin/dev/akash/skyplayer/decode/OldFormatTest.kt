package dev.akash.skyplayer.decode

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class OldFormatTest {
    @Test
    fun `a file's name for a format leads to its decoder`() {
        val names = mapOf(
            "XVID" to "mpeg4", "DIVX" to "mpeg4", "DX50" to "mpeg4", "FMP4" to "mpeg4", "MP4V" to "mpeg4", "3IV2" to "mpeg4",
            "DIV3" to "msmpeg4", "DIV4" to "msmpeg4", "DIV5" to "msmpeg4", "DIV6" to "msmpeg4", "MP43" to "msmpeg4",
            "MP42" to "msmpeg4v2", "DIV2" to "msmpeg4v2",
            "MP41" to "msmpeg4v1", "MPG4" to "msmpeg4v1",
            "WMV1" to "wmv1", "WMV2" to "wmv2", "WMV3" to "wmv3", "WVC1" to "vc1", "WMVA" to "vc1",
            "MPG1" to "mpeg1video", "MPG2" to "mpeg2video", "H263" to "h263",
        )
        for ((name, codec) in names) assertEquals(name, codec, oldFormatOf(name)?.codec)
    }

    @Test
    fun `it doesn't matter how the name is written`() {
        for (name in listOf("xvid", "Xvid", "XviD", "XVID")) assertEquals(name, OldFormat.MPEG4, oldFormatOf(name))
        assertEquals(OldFormat.MSMPEG4_V3, oldFormatOf("div3"))
    }

    @Test
    fun `a picture is as large as the library lets it be, lying or standing, or of a size that only its stream knows`() {
        for ((width, height) in listOf(1920 to 1088, 1088 to 1920, 1920 to 858, 2 to 2, 0 to 0, -1 to -1)) {
            assertTrue("$width x $height", fitsOldFormats(width, height))
        }
        for ((width, height) in listOf(2048 to 858, 858 to 2048, 1922 to 2, 1920 to 1090, 1440 to 1454, 1 to 1, 640 to 0)) {
            assertFalse("$width x $height", fitsOldFormats(width, height))
        }
        val header = File("../tool/old_formats/old_formats.h").readText()
        assertTrue("#define SKY_MAX_SIDE $OLD_MAX_SIDE\n" in header)
        assertTrue("#define SKY_MAX_PIXELS (1920 * 1088)\n" in header)
        assertEquals(1920 * 1088, OLD_MAX_PIXELS)
    }

    @Test
    fun `other formats have none`() {
        for (name in listOf("H264", "avc1", "MJPG", "VP60", "IV50", "cvid", "DIB ", "    ", "")) assertNull(name, oldFormatOf(name))
    }

    @Test
    fun `no name belongs to two formats`() {
        val names = OldFormat.entries.flatMap { it.tags }
        assertEquals(names.toSet().size, names.size)
        assertEquals(names, names.map { it.uppercase() })
        val types = OldFormat.entries.flatMap { it.mimeTypes }
        assertEquals(types.toSet().size, types.size)
    }

    @Test
    fun `a type leads to the decoder too`() {
        val types = mapOf(
            "video/mp4v-es" to "mpeg4", "video/divx" to "mpeg4", "video/mp43" to "msmpeg4", "video/mp42" to "msmpeg4v2",
            "video/wvc1" to "vc1", "video/mpeg" to "mpeg1video", "video/mpeg2" to "mpeg2video", "video/3gpp" to "h263",
        )
        for ((type, codec) in types) assertEquals(type, codec, oldFormatFor(type)?.codec)
        for (type in listOf("video/avc", "video/hevc", "audio/mpeg", "video/x-unknown", null)) assertNull(type, oldFormatFor(type))
    }

    /** The decoder looks at some of them: their encoders made mistakes. */
    @Test
    fun `the name goes to the decoder as four bytes, the first one lowest`() {
        assertEquals(0x44495658, tagOf("XVID"))
        assertEquals(0x30355844, tagOf("DX50"))
        assertEquals("a name that isn't one", 0, tagOf("mp4v.20.3"))
        assertEquals(0, tagOf(null))
    }
}
