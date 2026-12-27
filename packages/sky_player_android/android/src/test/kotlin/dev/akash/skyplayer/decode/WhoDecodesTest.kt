package dev.akash.skyplayer.decode

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.TrackGroup
import androidx.media3.common.TrackSelectionParameters
import androidx.media3.exoplayer.RendererCapabilities
import androidx.media3.exoplayer.RendererCapabilities.getFormatSupport
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.exoplayer.trackselection.MappingTrackSelector.MappedTrackInfo
import androidx.media3.exoplayer.trackselection.TrackSelectorResult
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import androidx.media3.exoplayer.video.VideoRendererEventListener
import androidx.media3.test.utils.FakeTimeline
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage.AUTO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_ONLY
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PLUS_SW
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_HW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_SW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.SW_PLUS_HW
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * Who gets a stream. The renderers and their order are ours, the choice between them is made by
 * Media3's own track selector. Only what the device's decoders answer is made up.
 */
@RunWith(RobolectricTestRunner::class)
class WhoDecodesTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    /** What the device's decoders say to every stream of their kind. */
    private class Device(private val type: Int, private val answer: Int) : RendererCapabilities {
        override fun getName() = "device"
        override fun getTrackType() = type
        override fun supportsMixedMimeTypeAdaptation() = RendererCapabilities.ADAPTIVE_NOT_SUPPORTED
        override fun supportsFormat(format: Format): Int = RendererCapabilities.create(
            if (MimeTypes.getTrackType(format.sampleMimeType) == type) answer else C.FORMAT_UNSUPPORTED_TYPE,
        )
    }

    private val answers = listOf(
        C.FORMAT_HANDLED,
        // Too big or too fast by what the decoder declares, or a profile it doesn't, such as High 10.
        C.FORMAT_EXCEEDS_CAPABILITIES,
        // There is no decoder for it.
        C.FORMAT_UNSUPPORTED_SUBTYPE,
    )

    /** Our own decoders for old formats, which are there or not. */
    private var ours = FakeOldFormats()

    private fun renderers(plan: DecoderPlan) =
        SkyRenderersFactory(context, plan, FakeFfmpeg, oldFormats = ours).createRenderers(
            Handler(Looper.getMainLooper()),
            object : VideoRendererEventListener {},
            object : AudioRendererEventListener {},
            {},
            {},
        )

    private fun select(plan: DecoderPlan, device: Int, formats: List<Format>): TrackSelectorResult {
        val capabilities = renderers(plan).map {
            if (it.name.startsWith("MediaCodec")) Device(it.trackType, device) else it.capabilities
        }
        val timeline = FakeTimeline()
        // The screen of a JVM test is a small one, and Media3 looks at that too.
        val parameters = TrackSelectionParameters.Builder().clearViewportSizeConstraints().build()
        val meter = DefaultBandwidthMeter.getSingletonInstance(context)
        return DefaultTrackSelector(context, parameters)
            .apply { init({}, meter) }
            .selectTracks(
                capabilities.toTypedArray(),
                TrackGroupArray(TrackGroup(*formats.toTypedArray())),
                MediaPeriodId(timeline.getUidOfPeriod(0)),
                timeline,
            )
    }

    /** The name of what a stream is given to: the device's decoder, FFmpeg's, ours for old formats, or nobody's. */
    private fun winner(plan: DecoderPlan, device: Int, format: Format): String {
        val result = select(plan, device, listOf(format))
        val mapped = result.info as MappedTrackInfo
        val index = (0 until mapped.rendererCount).firstOrNull { mapped.getTrackGroups(it).length > 0 }
        if (index == null) return "nobody"
        // One that only says no is asked last of all, and plays nothing.
        if (result.selections[index] == null) return "nobody"
        val name = mapped.getRendererName(index)
        return if (name == OldPictures.NAME) "ours" else if (name.startsWith("Ffmpeg")) "ffmpeg" else name
    }

    /** A line per stream: who gets it where the device handles it, calls it too much, has none. */
    private fun table(plan: DecoderPlan, formats: Map<String, Format>) = formats.map { (name, format) ->
        name + ": " + answers.joinToString(" ") { winner(plan, it, format) }
    }.joinToString("\n")

    private fun video(
        width: Int,
        height: Int,
        rate: Float = Format.NO_VALUE.toFloat(),
        mimeType: String = MimeTypes.VIDEO_H265,
        codecs: String? = null,
        transfer: Int? = null,
    ) = Format.Builder()
        .setSampleMimeType(mimeType)
        .setCodecs(codecs)
        .setWidth(width)
        .setHeight(height)
        .setFrameRate(rate)
        .setColorInfo(
            transfer?.let {
                ColorInfo.Builder()
                    .setColorSpace(C.COLOR_SPACE_BT2020)
                    .setColorTransfer(it)
                    .setColorRange(C.COLOR_RANGE_LIMITED)
                    .build()
            },
        )
        .build()

    private fun dolbyVision(codecs: String) =
        video(1920, 1080, 24f, MimeTypes.VIDEO_DOLBY_VISION, codecs, C.COLOR_TRANSFER_ST2084)

    private val sdr = mapOf(
        "1080p24" to video(1920, 1080, 24f),
        "1080p, no rate" to video(1920, 1080),
        "1080p60" to video(1920, 1080, 60f),
        "720p60" to video(1280, 720, 60f),
        "4K" to video(3840, 2160, 24f),
    )
    private val hdr = mapOf(
        "HDR10" to video(1920, 1080, 24f, transfer = C.COLOR_TRANSFER_ST2084),
        "HDR10 in 4K" to video(3840, 2160, 24f, transfer = C.COLOR_TRANSFER_ST2084),
        "HLG" to video(1920, 1080, 50f, transfer = C.COLOR_TRANSFER_HLG),
    )
    private val dolbyVision = mapOf(
        "Dolby Vision 5" to dolbyVision("dvhe.05.06"),
        "Dolby Vision 7" to dolbyVision("dvhe.07.06"),
        "Dolby Vision 8" to dolbyVision("dvhe.08.06"),
    )

    private val old = mapOf(
        "MPEG-2 576i" to video(720, 576, 25f, MimeTypes.VIDEO_MPEG2),
        "MPEG-2 1080i" to video(1920, 1080, 25f, MimeTypes.VIDEO_MPEG2),
        "MPEG-2 1080p50" to video(1920, 1080, 50f, MimeTypes.VIDEO_MPEG2),
        "MPEG-1" to video(352, 288, 25f, MimeTypes.VIDEO_MPEG),
        "DivX 3" to video(640, 352, 25f, "video/mp43"),
        "VC-1" to video(1280, 720, 24f, "video/wvc1"),
    )

    @Test
    fun `an old format is ours where the device can't do it, on a TV too`() {
        fun lines(who: String) = old.keys.map { "$it: $who" }
        val behind = lines("device ours ours").joinToString("\n")
        for (mode in listOf(AUTO, HW_PLUS_SW, HW_PREFER_SW_AUDIO, HW_PREFER_HW_AUDIO)) {
            assertEquals("$mode", behind, table(planFor(mode), old))
            // What is too much for a TV is given to the device, if that has a decoder at all.
            val onTv = behind.replace("1080p50: device ours ours", "1080p50: device device ours")
            assertEquals("$mode on a TV", onTv, table(planFor(mode, isTv = true), old))
        }
        for (isTv in listOf(false, true)) {
            assertEquals(lines("ours ours ours").joinToString("\n"), table(planFor(SW_PLUS_HW, isTv), old))
            assertEquals(lines("device device nobody").joinToString("\n"), table(planFor(HW_ONLY, isTv), old))
        }
    }

    @Test
    fun `what is too wide for our library is left to the others, whatever the viewer wants first`() {
        val wide = mapOf(
            "MPEG-4" to video(2048, 858, 24f, MimeTypes.VIDEO_MP4V),
            "MPEG-2" to video(2048, 858, 24f, MimeTypes.VIDEO_MPEG2),
        )
        assertEquals("MPEG-4: device device nobody\nMPEG-2: device ffmpeg ffmpeg", table(planFor(), wide))
        assertEquals("MPEG-4: device device nobody\nMPEG-2: device device nobody", table(planFor(isTv = true), wide))
        assertEquals("MPEG-4: device device nobody\nMPEG-2: ffmpeg ffmpeg ffmpeg", table(planFor(SW_PLUS_HW), wide))
    }

    @Test
    fun `without our library NextLib still takes the MPEG-2 that it knows`() {
        ours = FakeOldFormats(isThere = false)
        val mpeg2 = old.filterKeys { it == "MPEG-2 576i" }
        assertEquals("MPEG-2 576i: device ffmpeg ffmpeg", table(planFor(), mpeg2))
        assertEquals("DivX 3: device device nobody", table(planFor(), old.filterKeys { it == "DivX 3" }))
    }

    @Test
    fun `a picture that nobody knows is nobody's, and still a picture`() {
        val unknown = Format.Builder().setSampleMimeType(MimeTypes.VIDEO_UNKNOWN).setCodecs("RV40").build()
        for (mode in DecoderModeMessage.entries) {
            assertEquals("$mode", "nobody", winner(planFor(mode), C.FORMAT_UNSUPPORTED_SUBTYPE, unknown))
        }
    }

    @Test
    fun `what FFmpeg answers follows the mode and the device`() {
        val words = mapOf(
            C.FORMAT_HANDLED to "yes",
            C.FORMAT_EXCEEDS_CAPABILITIES to "too much",
            C.FORMAT_UNSUPPORTED_SUBTYPE to "no",
        )
        // By itself on a phone and on a TV, and where the viewer wants it first of all.
        val answers = listOf(planFor(AUTO), planFor(HW_PLUS_SW, isTv = true), planFor(SW_PLUS_HW))
            .map { plan -> renderers(plan).single { it.name == "FfmpegVideoRenderer" }.capabilities }
        val table = (sdr + hdr + dolbyVision).map { (name, format) ->
            "$name: " + answers.joinToString { words.getValue(getFormatSupport(it.supportsFormat(format))) }
        }
        assertEquals(
            """
            1080p24: yes, yes, yes
            1080p, no rate: yes, yes, yes
            1080p60: yes, too much, yes
            720p60: yes, yes, yes
            4K: too much, too much, yes
            HDR10: no, no, yes
            HDR10 in 4K: no, no, yes
            HLG: no, no, yes
            Dolby Vision 5: no, no, no
            Dolby Vision 7: no, no, no
            Dolby Vision 8: no, no, no
            """.trimIndent(),
            table.joinToString("\n"),
        )
    }

    @Test
    fun `on a phone FFmpeg gets what the device can't do, up to 1080p`() {
        val expected = """
            1080p24: device ffmpeg ffmpeg
            1080p, no rate: device ffmpeg ffmpeg
            1080p60: device ffmpeg ffmpeg
            720p60: device ffmpeg ffmpeg
            4K: device device ffmpeg
            HDR10: device device nobody
            HDR10 in 4K: device device nobody
            HLG: device device nobody
            Dolby Vision 5: device device nobody
            Dolby Vision 7: device device nobody
            Dolby Vision 8: device device nobody
        """.trimIndent()
        assertEquals(expected, table(planFor(AUTO), sdr + hdr + dolbyVision))
        assertEquals(expected, table(planFor(HW_PLUS_SW), sdr + hdr + dolbyVision))
    }

    @Test
    fun `on a TV that asks for it, 1080p60 is FFmpeg's only where the device has no decoder`() {
        assertEquals(
            """
            1080p24: device ffmpeg ffmpeg
            1080p, no rate: device ffmpeg ffmpeg
            1080p60: device device ffmpeg
            720p60: device ffmpeg ffmpeg
            4K: device device ffmpeg
            HDR10: device device nobody
            HDR10 in 4K: device device nobody
            HLG: device device nobody
            Dolby Vision 5: device device nobody
            Dolby Vision 7: device device nobody
            Dolby Vision 8: device device nobody
            """.trimIndent(),
            table(planFor(HW_PLUS_SW, isTv = true), sdr + hdr + dolbyVision),
        )
    }

    @Test
    fun `software first gets everything FFmpeg has a decoder for`() {
        for (isTv in listOf(false, true)) {
            assertEquals(
                """
                1080p24: ffmpeg ffmpeg ffmpeg
                1080p, no rate: ffmpeg ffmpeg ffmpeg
                1080p60: ffmpeg ffmpeg ffmpeg
                720p60: ffmpeg ffmpeg ffmpeg
                4K: ffmpeg ffmpeg ffmpeg
                HDR10: ffmpeg ffmpeg ffmpeg
                HDR10 in 4K: ffmpeg ffmpeg ffmpeg
                HLG: ffmpeg ffmpeg ffmpeg
                Dolby Vision 5: device device nobody
                Dolby Vision 7: device device nobody
                Dolby Vision 8: device device nobody
                """.trimIndent(),
                table(planFor(SW_PLUS_HW, isTv), sdr + hdr + dolbyVision),
            )
        }
    }

    @Test
    fun `every other mode leaves the picture to the device, as does a TV by itself`() {
        val pictures = sdr + hdr + dolbyVision
        val device = pictures.keys.joinToString("\n") { "$it: device device nobody" }
        assertEquals(device, table(planFor(AUTO, isTv = true), pictures))
        for (mode in listOf(HW_ONLY, HW_PREFER_SW_AUDIO, HW_PREFER_HW_AUDIO)) {
            for (isTv in listOf(false, true)) assertEquals(device, table(planFor(mode, isTv), pictures))
        }
    }

    @Test
    fun `sound goes to FFmpeg where the device has no decoder, or first of all, as the mode says`() {
        fun sound(mimeType: String) =
            Format.Builder().setSampleMimeType(mimeType).setChannelCount(6).setSampleRate(48_000).build()
        val films = listOf(
            MimeTypes.AUDIO_AC3,
            MimeTypes.AUDIO_E_AC3,
            MimeTypes.AUDIO_DTS,
            MimeTypes.AUDIO_TRUEHD,
        ).associateWith(::sound)
        // One that FFmpeg has no decoder for either.
        val other = mapOf("AC-4" to sound(MimeTypes.AUDIO_AC4))
        fun lines(who: String) =
            (films.keys.map { "$it: $who" } + "AC-4: device device nobody").joinToString("\n")
        for (isTv in listOf(false, true)) {
            for (mode in listOf(AUTO, HW_PLUS_SW, HW_PREFER_HW_AUDIO)) {
                assertEquals(lines("device ffmpeg ffmpeg"), table(planFor(mode, isTv), films + other))
            }
            for (mode in listOf(SW_PLUS_HW, HW_PREFER_SW_AUDIO)) {
                assertEquals(lines("ffmpeg ffmpeg ffmpeg"), table(planFor(mode, isTv), films + other))
            }
            assertEquals(lines("device device nobody"), table(planFor(HW_ONLY, isTv), films + other))
        }
    }

    @Test
    fun `of a stream in several sizes FFmpeg changes between those it can do`() {
        val ladder = listOf(2160, 1080, 720, 480).map {
            video(it * 16 / 9, it, 24f).buildUpon().setId("$it").setAverageBitrate(it * 1000).build()
        }
        val result = select(planFor(), C.FORMAT_UNSUPPORTED_SUBTYPE, ladder)
        val picked = result.selections.filterNotNull().single()
        assertEquals(listOf(1080, 720, 480), (0 until picked.length()).map { picked.getFormat(it).height })
    }

    @Test
    fun `every retry gives the stream to somebody else`() {
        var retries = 0
        val pictures = sdr + hdr + dolbyVision + old
        for (mode in DecoderModeMessage.entries) {
            for (isTv in listOf(false, true)) {
                val plan = planFor(mode, isTv)
                for (format in pictures.values) {
                    for (answer in answers.filter { winner(plan, it, format) == "device" }) {
                        val picture = format.toPicture()
                        val failure = Trouble.Decoder(format.sampleMimeType!!, picture, ffmpeg = false)
                        val next = plan.after(failure, 0, FakeFfmpeg::knows) ?: continue
                        val other = if (format in old.values) "ours" else "ffmpeg"
                        assertEquals("$mode $isTv $format", other, winner(next.plan, answer, format))
                        retries++
                    }
                }
            }
        }
        assertTrue("$retries", retries > 0)
    }

    @Test
    fun `an HDR picture that nobody marked goes where a marked one would have gone`() {
        val unmarked = video(1920, 1080, 24f)
        val marked = hdr.getValue("HDR10")
        for (answer in answers.drop(1)) {
            assertEquals("ffmpeg", winner(planFor(), answer, unmarked))
            val next = planFor().after(Trouble.Colours, 0, FakeFfmpeg::knows)!!.plan
            assertEquals(winner(planFor(), answer, marked), winner(next, answer, unmarked))
        }
    }
}
