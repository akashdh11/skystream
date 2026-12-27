package dev.akash.skyplayer.tracks

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import dev.akash.skyplayer.pigeon.TrackFlagMessage
import dev.akash.skyplayer.pigeon.TrackFlagMessage.COMMENTARY
import dev.akash.skyplayer.pigeon.TrackFlagMessage.FORCED
import dev.akash.skyplayer.pigeon.TrackFlagMessage.HEARING_IMPAIRED
import dev.akash.skyplayer.pigeon.TrackFlagMessage.IS_DEFAULT
import java.nio.ByteBuffer
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class TrackTableTest {
    private val table = TrackTable(film = null)

    private fun TrackTable.read(
        groups: TrackGroupArray,
        support: (group: Int, index: Int) -> Int = { _, _ -> C.FORMAT_HANDLED },
    ) = tracksOf(groups, support)

    private fun ids(groups: TrackGroupArray) = table.read(groups).map { it.id }

    /** What the only track of a source is told as. */
    private fun only(format: Format, film: String? = null) = TrackTable(film).read(source(format)).single()

    private val ladder = listOf(picture(360, 800_000), picture(720, 3_000_000), picture(1080, 6_000_000))

    @Test
    fun `an id is a track's place in the source, and the list has the source's order`() {
        val tracks = table.read(source(sound("en"), ladder, sound("ja"), text("en")))
        assertEquals(listOf("a:0:0", "v:1:0", "v:1:1", "v:1:2", "a:2:0", "t:3:0"), tracks.map { it.id })
        assertEquals(listOf(0 to 0, 1 to 0, 1 to 1, 1 to 2, 2 to 0, 3 to 0), tracks.map { it.group to it.index })
    }

    @Test
    fun `a merged source renames its formats, and the ids stay`() {
        fun films(prefix: String) = source(picture(720, id = prefix + "1"), sound("en", id = prefix + "2"))
        assertEquals(ids(films("")), ids(films("0:")))
    }

    @Test
    fun `other renderers take away what they can't play, and leave the others their ids`() {
        val film = source(picture(720), sound("en", mime = MimeTypes.AUDIO_DTS), sound("ja"))
        fun ids(dts: Int) = table.read(film) { group, _ -> if (group == 1) dts else C.FORMAT_HANDLED }.map { it.id }
        assertEquals(listOf("v:0:0", "a:2:0"), ids(C.FORMAT_UNSUPPORTED_SUBTYPE))
        assertEquals(listOf("v:0:0", "a:1:0", "a:2:0"), ids(C.FORMAT_HANDLED))
        assertEquals(listOf("v:0:0", "a:2:0"), ids(C.FORMAT_UNSUPPORTED_TYPE))
    }

    @Test
    fun `the next period may have its tracks in other places, and they are still the same`() {
        val film = source(ladder, sound("en"), sound("ja"), text("en"))
        val advertisement = source(sound("en"), picture(540))
        val rest = source(ladder, sound("ja"), sound("en"), sound("fr"), text("en"))
        assertEquals(listOf("v:0:0", "v:0:1", "v:0:2", "a:1:0", "a:2:0", "t:3:0"), ids(film))
        assertEquals("a place that was another's", listOf("a:1:0", "v:1:0"), ids(advertisement))
        assertEquals(listOf("v:0:0", "v:0:1", "v:0:2", "a:2:0", "a:1:0", "a:3:0", "t:3:0"), ids(rest))
        assertEquals("and back", listOf("v:0:0", "v:0:1", "v:0:2", "a:1:0", "a:2:0", "t:3:0"), ids(film))
    }

    @Test
    fun `an id is never given to another track`() {
        assertEquals(listOf("a:0:0"), ids(source(sound("en"))))
        val (id) = ids(source(sound("ja")))
        assertEquals("a:1:0", id)
        assertEquals(listOf("a:0:0", id), ids(source(sound("en"), sound("ja"))))
    }

    @Test
    fun `a live channel that is prepared again measures its tracks anew`() {
        assertEquals(listOf("v:0:0", "a:1:0"), ids(source(picture(720, 3_000_000), sound("en"))))
        val again = source(sound("en", mime = MimeTypes.AUDIO_AC3), picture(720, 2_800_000, frameRate = 50f))
        assertEquals(listOf("a:1:0", "v:0:0"), ids(again))
    }

    @Test
    fun `two that look the same keep their order`() {
        assertEquals(listOf("a:0:0", "a:1:0", "a:2:0"), ids(source(sound("en"), sound("en"), sound("en"))))
        assertEquals(listOf("v:0:0", "a:0:0", "a:1:0", "a:2:0"), ids(source(picture(720), sound("en"), sound("en"), sound("en"))))
    }

    @Test
    fun `whatever Media3 makes of a language, it comes back`() {
        val wrong = Locale.getISOLanguages().flatMap { listOf(it, Locale.forLanguageTag(it).isO3Language) }.filter { code ->
            only(sound(code)).language != languageTagOf(code)
        }
        assertEquals(emptyList<String>(), wrong)
        assertEquals("id", only(sound("ind")).language)
        assertEquals("hr", only(sound("hrv")).language)
        assertEquals("pt-BR", only(sound("pt-BR")).language)
        assertEquals("zh", only(sound("cmn")).language)
        assertEquals("nb", only(sound("nob")).language)
        assertEquals(null, only(sound("und")).language)
        assertEquals("hi", only(sound("und", "Hindi DD 5.1")).language)
        assertEquals("pt-BR", only(text("por", "Brazilian")).language)
    }

    private fun labels(vararg groups: Any) = toldApart(table.read(source(*groups)).map { it.told }).map { it.label }

    @Test
    fun `a label is the file's own word, else the language, else a number`() {
        assertEquals(
            listOf("360p", "720p", "1080p", "Director's cut", "Japanese", "Track 3", "Track 4", "SDH", "Track 2"),
            labels(
                ladder,
                sound("en", "Director's cut"),
                sound("ja"),
                sound(null),
                sound("und", "null"),
                text("en", "SDH"),
                text(null, "https://subs.example/1.srt"),
            ),
        )
    }

    @Test
    fun `two of one label can be told apart`() {
        assertEquals(
            listOf("1080p30", "1080p60", "English", "English 2"),
            labels(listOf(picture(1080, frameRate = 30f), picture(1080, frameRate = 60f)), sound("en"), sound("eng")),
        )
    }

    private fun flagsOf(vararg formats: Format, film: String? = null) =
        TrackTable(film).read(source(*formats)).map { it.told.flags }

    @Test
    fun `flags are the file's own`() {
        assertEquals(
            listOf(listOf(COMMENTARY), listOf(IS_DEFAULT), listOf(FORCED), listOf(HEARING_IMPAIRED), listOf()),
            flagsOf(
                sound("en", roles = C.ROLE_FLAG_COMMENTARY),
                sound("en", isDefault = true),
                text("en", isForced = true),
                text("en", roles = C.ROLE_FLAG_CAPTION),
                text("en"),
            ),
        )
    }

    @Test
    fun `where a file has no flags, the title says it`() {
        assertEquals(
            listOf(listOf(COMMENTARY), listOf(), listOf(FORCED), listOf(HEARING_IMPAIRED)),
            flagsOf(sound("en", "Director's comments"), sound("en"), text("en", "Forced"), text("en", "English SDH")),
        )
        assertEquals(
            "one that has them means them",
            listOf(listOf(), listOf(COMMENTARY)),
            flagsOf(sound("en", "No commentary"), sound("en", "Talk", roles = C.ROLE_FLAG_COMMENTARY)),
        )
        assertEquals(
            "a film that is called so",
            listOf(emptyList<TrackFlagMessage>()),
            flagsOf(sound("en", "The Commentary 5.1"), film = "The Commentary"),
        )
    }

    @Test
    fun `a mark on every track is none`() {
        // What a Matroska file says that says nothing: there "default" is the default.
        assertEquals(
            listOf(listOf(), listOf(), listOf(IS_DEFAULT)),
            flagsOf(sound("en", isDefault = true), sound("ja", isDefault = true), text("en", isDefault = true)),
        )
    }

    @Test
    fun `a sound for the blind is known, though Dart has no word for it`() {
        assertTrue(only(sound("en", roles = C.ROLE_FLAG_DESCRIBES_VIDEO)).isDescription)
        assertTrue(only(sound("en", "English (AD)")).isDescription)
        assertFalse(only(sound("en")).isDescription)
    }

    @Test
    fun `numbers are told where they are known`() {
        val picture = only(picture(1080, 6_000_000, MimeTypes.VIDEO_H265, 23.976f)).told
        assertEquals(1920L, picture.width)
        assertEquals(1080L, picture.height)
        assertEquals(6_000_000L, picture.bitrate)
        assertEquals(23.976, picture.frameRate!!, 0.001)
        assertEquals("hevc", picture.codec)
        assertEquals(null, picture.channels)
        val sound = only(sound("en", mime = MimeTypes.AUDIO_E_AC3_JOC)).told
        assertEquals(2L, sound.channels)
        assertEquals(null, sound.bitrate)
        assertEquals("eac3", sound.codec)
        assertEquals("subrip", only(text("en")).told.codec)
        assertEquals("as HLS and DASH have it", "webvtt", only(text("en", mime = "${MimeTypes.TEXT_VTT} wvtt")).told.codec)
        assertEquals("hdmv_pgs_subtitle", only(text("en", mime = MimeTypes.APPLICATION_PGS)).told.codec)
        assertEquals(null, only(picture(Format.NO_VALUE)).told.height)
    }

    @Test
    fun `a picture tells its range where it is known`() {
        fun hdr(mime: String, transfer: Int?) = only(
            picture(2160, mime = mime).buildUpon()
                .setColorInfo(transfer?.let { ColorInfo.Builder().setColorTransfer(it).build() })
                .build(),
        ).told.hdr
        assertEquals("hdr10", hdr(MimeTypes.VIDEO_H265, C.COLOR_TRANSFER_ST2084))
        assertEquals("hlg", hdr(MimeTypes.VIDEO_H265, C.COLOR_TRANSFER_HLG))
        assertEquals("dv", hdr(MimeTypes.VIDEO_DOLBY_VISION, C.COLOR_TRANSFER_ST2084))
        assertEquals("dv", hdr(MimeTypes.VIDEO_DOLBY_VISION, null))
        assertEquals(null, hdr(MimeTypes.VIDEO_H265, C.COLOR_TRANSFER_SDR))
        assertEquals(null, hdr(MimeTypes.VIDEO_H265, null))
        // Of an HLS ladder Media3 knows the first piece's colours, and gives them to every rung.
        assertEquals("an SDR rung beside an HDR one", null, hdr(MimeTypes.VIDEO_H264, C.COLOR_TRANSFER_ST2084))
    }

    @Test
    fun `what is no choice for a viewer isn't listed`() {
        val nothing = source(
            picture(1080, roles = C.ROLE_FLAG_TRICK_PLAY),
            picture(1080, roles = C.ROLE_FLAG_AUXILIARY),
            picture(720, mime = MimeTypes.VIDEO_MJPEG),
            Format.Builder().setSampleMimeType(MimeTypes.IMAGE_JPEG).setTileCountHorizontal(5).build(),
            Format.Builder().setSampleMimeType(MimeTypes.APPLICATION_ID3).build(),
            picture(360),
        )
        assertEquals(listOf("v:5:0"), ids(nothing))
        assertEquals("the film itself may be such", listOf("v:0:0"), TrackTable(null).read(source(picture(720, mime = MimeTypes.VIDEO_MJPEG))).map { it.id })
    }

    @Test
    fun `a device that plays more than it declares gets to try`() {
        val tracks = table.read(source(ladder)) { _, index ->
            if (index == 2) C.FORMAT_EXCEEDS_CAPABILITIES else C.FORMAT_HANDLED
        }
        assertEquals(listOf(true, true, false), tracks.map { it.isSure })
    }

    /** The captions that Media3 puts into every HLS channel, from its own hands. */
    private fun undeclaredCaptions(): Format {
        fun packet(pid: Int, table: ByteArray?): ByteArray {
            val packet = ByteBuffer.allocate(188).put(0x47)
            packet.putShort(((if (table == null) 0 else 0x4000) or pid).toShort()).put(0x10)
            if (table != null) packet.put(0).put(table).putInt(Util.crc32(table, 0, table.size, -1))
            while (packet.hasRemaining()) packet.put(-1)
            return packet.array()
        }
        fun bytes(vararg values: Int) = ByteArray(values.size) { values[it].toByte() }
        val programs = packet(0, bytes(0x00, 0xB0, 13, 0, 1, 0xC1, 0, 0, 0, 1, 0xE1, 0x00))
        val streams = packet(
            0x100,
            bytes(0x02, 0xB0, 18, 0, 1, 0xC1, 0, 0, 0xE1, 0x01, 0xF0, 0, 0x1B, 0xE1, 0x01, 0xF0, 0),
        )
        val piece = programs + streams + packet(0x1FFF, null) + packet(0x1FFF, null) + packet(0x1FFF, null)
        val input = FakeExtractorInput.Builder().setData(piece).build()
        val extractor = DefaultHlsExtractorFactory().createExtractor(
            Uri.parse("https://live.example/1.ts"),
            Format.Builder().setCodecs("avc1.42c01e,mp4a.40.2").build(),
            /* muxedCaptionFormats = */ null,
            TimestampAdjuster(0),
            emptyMap(),
            input,
            PlayerId.UNSET,
        )
        val output = FakeExtractorOutput()
        extractor.init(output)
        while (output.numberOfTracks < 2) assertTrue("the piece says its tracks", extractor.read(input))
        return (0 until output.trackOutputs.size()).mapNotNull { output.trackOutputs.valueAt(it).lastFormat }
            .single { it.sampleMimeType == MimeTypes.APPLICATION_CEA608 }
    }

    @Test
    fun `the captions that Media3 adds to every channel are not listed, declared ones are`() {
        fun listed(format: Format) = TrackTable(film = null).read(source(format)).map { it.id }
        fun captions(change: Format.Builder.() -> Unit) =
            Format.Builder().setSampleMimeType(MimeTypes.APPLICATION_CEA608).apply(change).build()
        val channel = captions { setAccessibilityChannel(1).setContainerMimeType(MimeTypes.VIDEO_MP2T) }
        assertEquals(emptyList<String>(), listed(undeclaredCaptions()))
        assertEquals("by a language", listOf("t:0:0"), listed(captions { setLanguage("en") }))
        assertEquals("by a name", listOf("t:0:0"), listed(captions { setLabel("Captions") }))
        assertEquals("by a channel", listOf("t:0:0"), listed(channel))
        assertEquals("by a DASH manifest that says no more", listOf("t:0:0"), listed(captions { setId("3:cea608") }))
        assertEquals("for the hearing impaired", listOf(HEARING_IMPAIRED), only(captions { setLanguage("en") }).told.flags)
    }

    @Test
    fun `captions in the picture are listed as soon as they are seen, and nobody's id changes by it`() {
        fun channel(number: Int) = Format.Builder().setSampleMimeType(MimeTypes.APPLICATION_CEA608)
            .setId("1/257/hidden-cc$number").setAccessibilityChannel(number).build()
        var seen = emptySet<Int>()
        val table = TrackTable(film = null, seenCaptions = { seen })
        val channels = source(picture(720), sound("en"), channel(1), channel(2), channel(3), channel(4), text("fr"))
        fun ids() = table.read(channels).map { it.id }
        assertEquals(listOf("v:0:0", "a:1:0", "t:6:0"), ids())
        seen = setOf(3)
        assertEquals(listOf("v:0:0", "a:1:0", "t:4:0", "t:6:0"), ids())
        seen = setOf(1, 3)
        assertEquals(listOf("v:0:0", "a:1:0", "t:2:0", "t:4:0", "t:6:0"), ids())
        val told = table.read(channels).single { it.id == "t:4:0" }.told
        assertEquals(listOf("eia_608", null, "", listOf(HEARING_IMPAIRED)), listOf(told.codec, told.language, told.label, told.flags))
    }

    @Test
    fun `captions that are seen don't make the default of every other subtitle`() {
        val hidden = Format.Builder().setSampleMimeType(MimeTypes.APPLICATION_CEA608).setId("/hidden-cc1").setAccessibilityChannel(1)
        val table = TrackTable(film = null, seenCaptions = { setOf(1) })
        val film = source(picture(720), hidden.build(), text("en", isDefault = true), text("fr", isDefault = true))
        assertEquals(emptyList<String>(), table.read(film).filter { IS_DEFAULT in it.told.flags }.map { it.id })
    }

    @Test
    fun `the same question is answered once`() {
        val film = source(ladder, sound("en"), text("en"))
        val copy = source(ladder, sound("en"), text("en"))
        assertTrue(table.read(film).isNotEmpty())
        assertTrue("it is asked on the main thread, again and again", table.read(film) === table.read(copy))
    }
}
