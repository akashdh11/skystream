package dev.akash.skyplayer.screen

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.exoplayer.source.chunk.ChunkExtractor
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.extract.SkyExtractors
import dev.akash.skyplayer.extract.cluster
import dev.akash.skyplayer.extract.info
import dev.akash.skyplayer.extract.tracks
import java.io.EOFException
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class PictureTimesTest {
    private var done = 0
    private val times = PictureTimes { done++ }
    private val output = FakeExtractorOutput()

    /** Reads nothing by itself. A test says what it gives out. */
    private class Reader : Extractor {
        lateinit var output: ExtractorOutput
        override fun sniff(input: ExtractorInput) = true
        override fun init(output: ExtractorOutput) {
            this.output = output
        }

        override fun read(input: ExtractorInput, seekPosition: PositionHolder) = Extractor.RESULT_END_OF_INPUT
        override fun seek(position: Long, timeUs: Long) = Unit
        override fun release() = Unit
    }

    /** Gives [track] a sample at each of these times. */
    private fun give(track: TrackOutput, timesUs: List<Long>) {
        track.format(Format.Builder().build())
        timesUs.forEach { track.sampleMetadata(it, C.BUFFER_FLAG_KEY_FRAME, 0, 0, null) }
    }

    private fun at25(range: IntRange) = range.map { it * 40_000L }

    /** A track of [type], as an extractor of ours gets it. */
    private fun track(type: Int, id: Int = 1): TrackOutput {
        val reader = Reader()
        times.over(ExtractorsFactory { arrayOf(reader) }).createExtractors().single().init(output)
        return reader.output.track(id, type)
    }

    @Test
    fun `it is done once, with the 48th picture`() {
        val video = track(C.TRACK_TYPE_VIDEO)
        give(video, at25(0..46))
        // Twice the same is one.
        give(video, at25(40..46))
        assertEquals(0, done)
        assertFalse(times.isDone)
        assertEquals("what there is so far", 25.0, times.rate)
        give(video, at25(47..90))
        assertEquals(1, done)
        assertTrue(times.isDone)
        assertEquals(25.0, times.rate)
        assertEquals("and all of it went on", 47 + 7 + 44, output.trackOutputs[1].sampleCount)
    }

    @Test
    fun `the times of the sound say nothing`() {
        give(track(C.TRACK_TYPE_AUDIO), at25(0..90))
        assertEquals(0, done)
        assertNull(times.rate)
    }

    @Test
    fun `two qualities aren't mixed`() {
        val one = track(C.TRACK_TYPE_VIDEO, id = 1)
        val other = track(C.TRACK_TYPE_VIDEO, id = 2)
        give(one, at25(0..29))
        // It begins a third of a picture later.
        give(other, at25(0..29).map { it + 13_333 })
        assertEquals(0, done)
        give(one, at25(30..47))
        assertEquals(1, done)
        assertEquals(25.0, times.rate)
    }

    @Test
    fun `a film that is resumed is measured from where it goes on`() {
        val reader = Reader()
        val extractor = times.over(ExtractorsFactory { arrayOf(reader) }).createExtractors().single()
        extractor.init(output)
        val video = reader.output.track(1, C.TRACK_TYPE_VIDEO)
        give(video, at25(0..30))
        extractor.seek(1_000_000, 2_400_000_000)
        give(video, at25(60_000..60_046))
        assertEquals(0, done)
        give(video, at25(60_047..60_050))
        assertEquals(1, done)
        assertEquals(25.0, times.rate)
    }

    @Test
    fun `nobody is told once it was stopped`() {
        val video = track(C.TRACK_TYPE_VIDEO)
        give(video, at25(0..20))
        times.stop()
        give(video, at25(21..90))
        assertEquals(0, done)
    }

    @Test
    fun `a real film is read as without it`() {
        val film = MatroskaFile(info(), tracks(), cluster(0), cluster(1)).bytes
        fun read(factory: ExtractorsFactory): FakeExtractorOutput {
            val input = FakeExtractorInput.Builder().setData(film).build()
            val extractor = factory.createExtractors(Uri.EMPTY, emptyMap()).first { extractor ->
                // As Media3's `BundledExtractorsAdapter` asks them.
                try {
                    extractor.sniff(input)
                } catch (_: EOFException) {
                    false
                } finally {
                    input.resetPeekPosition()
                }
            }
            val into = FakeExtractorOutput()
            extractor.init(into)
            val place = PositionHolder()
            while (true) {
                val result = extractor.read(input, place)
                if (result == Extractor.RESULT_END_OF_INPUT) break
                if (result == Extractor.RESULT_SEEK) input.setPosition(place.position.toInt())
            }
            return into
        }
        val plain = read(SkyExtractors())
        val watched = read(times.over(SkyExtractors()))
        assertEquals(plain.trackOutputs.size(), watched.trackOutputs.size())
        for (place in 0 until plain.trackOutputs.size()) {
            val expected = plain.trackOutputs.valueAt(place)
            val actual = watched.trackOutputs.valueAt(place)
            assertEquals(expected.sampleCount, actual.sampleCount)
            assertEquals(expected.sampleTimesUs, actual.sampleTimesUs)
            assertEquals(expected.lastFormat, actual.lastFormat)
        }
        // Media3 looks at that to tell an MP3, and to name it in an error.
        val names = times.over(SkyExtractors()).createExtractors().map { it.underlyingImplementation.javaClass }
        assertEquals(SkyExtractors().createExtractors().map { it.underlyingImplementation.javaClass }, names)
    }

    @Test
    fun `it listens to the segments of a playlist, and what Media3 sets goes on`() {
        val made = mutableListOf<Segments>()
        val set = mutableListOf<Any>()
        val inner = object : HlsExtractorFactory {
            override fun createExtractor(
                uri: Uri,
                format: Format,
                muxedCaptionFormats: List<Format>?,
                timestampAdjuster: TimestampAdjuster,
                responseHeaders: Map<String, List<String>>,
                sniffingExtractorInput: ExtractorInput,
                playerId: PlayerId,
            ) = Segments(made).also { made += it }

            override fun setSubtitleParserFactory(subtitleParserFactory: SubtitleParser.Factory) = apply { set += subtitleParserFactory }
            override fun experimentalParseSubtitlesDuringExtraction(on: Boolean) = apply { set += on }
            override fun experimentalSetCodecsToParseWithinGopSampleDependencies(codecs: Int) = apply { set += codecs }
            override fun getOutputTextFormat(sourceFormat: Format) = TEXT
        }
        val factory = times.over(inner)
        val parsers = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SubtitleParser.Factory::class.java)) { _, _, _ -> null }
        assertSame(factory, factory.setSubtitleParserFactory(parsers as SubtitleParser.Factory))
        assertSame(factory, factory.experimentalParseSubtitlesDuringExtraction(true))
        assertSame(factory, factory.experimentalSetCodecsToParseWithinGopSampleDependencies(3))
        assertEquals(3, set.size)
        assertSame(TEXT, factory.getOutputTextFormat(Format.Builder().build()))

        val input = FakeExtractorInput.Builder().setData(ByteArray(1)).build()
        val first = factory.createExtractor(
            Uri.EMPTY,
            Format.Builder().build(),
            null,
            TimestampAdjuster(0),
            emptyMap(),
            input,
            PlayerId.UNSET,
        )
        assertTrue(first.isReusable)
        assertFalse(first.isPackedAudioExtractor)
        // One for each segment: the next one is made from the last.
        first.recreate().init(output)
        give(made.last().output.track(0, C.TRACK_TYPE_VIDEO), at25(0..47))
        assertEquals(1, done)
        assertEquals(25.0, times.rate)
    }

    @Test
    fun `it listens to the segments of a manifest, and what Media3 sets goes on`() {
        var provider: ChunkExtractor.TrackOutputProvider? = null
        val set = mutableListOf<Any>()
        val reader = object : ChunkExtractor {
            override fun getChunkIndex() = null
            override fun getSampleFormats() = null
            override fun init(output: ChunkExtractor.TrackOutputProvider?, startTimeUs: Long, endTimeUs: Long) {
                provider = output
            }

            override fun release() = Unit
            override fun read(input: ExtractorInput) = false
        }
        val inner = object : ChunkExtractor.Factory {
            override fun createProgressiveMediaExtractor(
                primaryTrackType: Int,
                representationFormat: Format,
                enableEventMessageTrack: Boolean,
                closedCaptionFormats: List<Format>,
                playerEmsgTrackOutput: TrackOutput?,
                playerId: PlayerId,
            ) = reader.takeIf { primaryTrackType == C.TRACK_TYPE_VIDEO }

            override fun setSubtitleParserFactory(subtitleParserFactory: SubtitleParser.Factory) = apply { set += subtitleParserFactory }
            override fun experimentalParseSubtitlesDuringExtraction(on: Boolean) = apply { set += on }
            override fun experimentalSetCodecsToParseWithinGopSampleDependencies(codecs: Int) = apply { set += codecs }
            override fun getOutputTextFormat(sourceFormat: Format) = TEXT
        }
        val factory = times.over(inner)
        val parsers = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SubtitleParser.Factory::class.java)) { _, _, _ -> null }
        factory.setSubtitleParserFactory(parsers as SubtitleParser.Factory)
        factory.experimentalParseSubtitlesDuringExtraction(true)
        factory.experimentalSetCodecsToParseWithinGopSampleDependencies(3)
        assertEquals(3, set.size)
        assertSame(TEXT, factory.getOutputTextFormat(Format.Builder().build()))

        fun extractor(type: Int) =
            factory.createProgressiveMediaExtractor(type, Format.Builder().build(), false, emptyList(), null, PlayerId.UNSET)
        assertNull(extractor(C.TRACK_TYPE_TEXT))
        val chunks = extractor(C.TRACK_TYPE_VIDEO)!!
        chunks.init(null, 0, 0)
        assertNull(provider)
        chunks.init({ id, type -> output.track(id, type) }, 0, 0)
        give(provider!!.track(0, C.TRACK_TYPE_VIDEO), at25(0..47))
        assertEquals(1, done)
        assertEquals(25.0, times.rate)
        assertEquals(48, output.trackOutputs[0].sampleCount)
    }

    private class Segments(private val made: MutableList<Segments>) : HlsMediaChunkExtractor {
        lateinit var output: ExtractorOutput
        override fun init(extractorOutput: ExtractorOutput) {
            output = extractorOutput
            output.seekMap(SeekMap.Unseekable(C.TIME_UNSET))
        }

        override fun read(extractorInput: ExtractorInput) = false
        override fun isPackedAudioExtractor() = false
        override fun isReusable() = true
        override fun recreate() = Segments(made).also { made += it }
        override fun onTruncatedSegmentParsed() = Unit
    }

    private companion object {
        val TEXT: Format = Format.Builder().setId("text").build()
    }
}
