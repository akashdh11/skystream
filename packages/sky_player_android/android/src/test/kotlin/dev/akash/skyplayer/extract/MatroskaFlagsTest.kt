package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.mkv.SkyMatroskaExtractor
import androidx.media3.extractor.text.DefaultSubtitleParserFactory
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What a Matroska file says of its tracks, and Media3 doesn't read. */
@RunWith(RobolectricTestRunner::class)
class MatroskaFlagsTest {
    private fun flag(id: Int, value: Int) = element(id, byteArrayOf(value.toByte()))

    private fun sound(number: Int, vararg flags: ByteArray) = track(number, 2, "A_AC3", *flags)

    private fun text(number: Int, vararg flags: ByteArray) = track(number, 17, "S_TEXT/UTF8", *flags)

    private fun track(number: Int, type: Int, codec: String, vararg flags: ByteArray) =
        element(0xAE, flag(0xD7, number), flag(0x83, type), element(0x86, codec.toByteArray()), *flags)

    private fun read(vararg tracks: ByteArray): List<Format> {
        val file = MatroskaFile(info(), Part("tracks") { element(TRACKS, *tracks) }, *film())
        val input = FakeExtractorInput.Builder().setData(file.bytes).build()
        val output = FakeExtractorOutput()
        val extractor = SkyMatroskaExtractor(DefaultSubtitleParserFactory(), 0)
        extractor.init(output)
        while (!output.tracksEnded) extractor.read(input, PositionHolder())
        return tracks.indices.map { output.trackOutputs.valueAt(it).lastFormat!! }
    }

    private val commentary = 0x55AF
    private val hearingImpaired = 0x55AB

    @Test
    fun `a commentary is one, on a sound and on its subtitles`() {
        val formats = read(
            sound(1, flag(commentary, 1)),
            sound(2, flag(commentary, 0)),
            sound(3),
            text(4, flag(commentary, 1)),
        )
        assertEquals(
            listOf(C.ROLE_FLAG_COMMENTARY, 0, 0, C.ROLE_FLAG_COMMENTARY),
            formats.map { it.roleFlags },
        )
    }

    @Test
    fun `for the hearing impaired there are captions, and sounds with clearer speech`() {
        val formats = read(text(1, flag(hearingImpaired, 1)), text(2), sound(3, flag(hearingImpaired, 1)))
        assertEquals(
            listOf(C.ROLE_FLAG_CAPTION, 0, C.ROLE_FLAG_ENHANCED_DIALOG_INTELLIGIBILITY),
            formats.map { it.roleFlags },
        )
    }

    @Test
    fun `the whole tag counts where there is one, on whichever side of the old code`() {
        fun code(said: String) = element(0x22B59C, said.toByteArray())
        fun tag(said: String) = element(0x22B59D, said.toByteArray())
        val formats = read(
            text(1, code("por"), tag("pt-BR")),
            text(2, tag("zh-Hant"), code("chi")),
            sound(3, tag("es-419")),
            text(4, code("por")),
            text(5, code("por"), tag("")),
            text(6),
        )
        assertEquals(listOf("pt-br", "zh-hant", "es-419", "pt", "pt", "en"), formats.map { it.language })
    }

    @Test
    fun `the marks that Media3 reads stay beside them`() {
        val (format) = read(text(1, flag(0x88, 1), flag(0x55AA, 1), flag(hearingImpaired, 1), flag(commentary, 1)))
        assertEquals(C.SELECTION_FLAG_DEFAULT or C.SELECTION_FLAG_FORCED, format.selectionFlags)
        assertEquals(C.ROLE_FLAG_CAPTION or C.ROLE_FLAG_COMMENTARY, format.roleFlags)
    }
}
