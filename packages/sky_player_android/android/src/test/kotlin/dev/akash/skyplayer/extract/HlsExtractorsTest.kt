package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.BundledHlsMediaChunkExtractor
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.exoplayer.source.SampleQueue
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.media3.extractor.DefaultExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.ts.AdtsExtractor
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import androidx.media3.test.utils.FakeTrackOutput
import dev.akash.skyplayer.errors.LeftOut
import dev.akash.skyplayer.errors.sound
import dev.akash.skyplayer.mp4Fragment
import dev.akash.skyplayer.mp4Front
import dev.akash.skyplayer.transportStream
import java.lang.ref.WeakReference
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Only the wrapper: `LadderTest` plays such a stream. */
@RunWith(RobolectricTestRunner::class)
class HlsExtractorsTest {
    private val output = output()

    /** Gives [track] samples of one byte, one a second. Those [whole] are keyframes. */
    private fun give(track: TrackOutput, seconds: IntRange, whole: Set<Int>) {
        track.format(Format.Builder().build())
        for (second in seconds) {
            track.sampleData(ParsableByteArray(byteArrayOf(second.toByte())), 1)
            val flags = if (second in whole) C.BUFFER_FLAG_KEY_FRAME else 0
            track.sampleMetadata(second * C.MICROS_PER_SECOND, flags, 1, 0, null)
        }
    }

    private fun taken(id: Int) = output.trackOutputs[id].sampleTimesUs.map { (it / C.MICROS_PER_SECOND).toInt() }

    @Test
    fun `pictures begin with the first whole one, and the bytes of each stay its own`() {
        val track = fromWholePicture(output, isPartlyThere = true).track(1, C.TRACK_TYPE_VIDEO)
        give(track, 0..6, whole = setOf(2, 5))
        assertEquals((2..6).toList(), taken(1))
        val pictures = output.trackOutputs[1]
        assertEquals((2..6).toList(), taken(1).indices.map { pictures.getSampleData(it).single().toInt() })
    }

    @Test
    fun `sound waits for nothing, and each new reader begins anew`() {
        val both = fromWholePicture(output, isPartlyThere = true)
        give(both.track(2, C.TRACK_TYPE_AUDIO), 0..3, whole = emptySet())
        assertEquals((0..3).toList(), taken(2))
        give(both.track(1, C.TRACK_TYPE_VIDEO), 0..3, whole = setOf(0))
        give(fromWholePicture(output, isPartlyThere = true).track(1, C.TRACK_TYPE_VIDEO), 4..7, whole = setOf(6))
        assertEquals(listOf(0, 1, 2, 3, 6, 7), taken(1))
    }

    /** What Media3's own queue gets from an extractor that [begins] again, after one that broke off at [endsAt]. */
    private fun queued(type: Int, begins: Int, isPartlyThere: Boolean = true, endsAt: Int = 5): List<Int> {
        val queue = SampleQueue.createWithoutDrm(DefaultAllocator(true, 1_024))
        val into = object : ForwardingExtractorOutput(output) {
            override fun track(id: Int, type: Int): TrackOutput = queue
        }
        give(fromWholePicture(into, isPartlyThere = false).track(1, type), endsAt - 5..endsAt, whole = setOf(endsAt - 5))
        val before = queue.writeIndex
        give(fromWholePicture(into, isPartlyThere).track(1, type), begins..9, whole = setOf(4, 8))
        return (10 - (queue.writeIndex - before)..9).toList()
    }

    @Test
    fun `what is in the queue already isn't handed on again`() {
        assertEquals((8..9).toList(), queued(C.TRACK_TYPE_VIDEO, begins = 4))
        assertEquals((6..9).toList(), queued(C.TRACK_TYPE_AUDIO, begins = 4))
    }

    @Test
    fun `where nothing broke off, or the times begin anew, nothing is left out`() {
        assertEquals((4..9).toList(), queued(C.TRACK_TYPE_VIDEO, begins = 4, isPartlyThere = false))
        assertEquals((4..9).toList(), queued(C.TRACK_TYPE_AUDIO, begins = 4, isPartlyThere = false))
    }

    @Test
    fun `nor where a quality counts them from elsewhere`() {
        assertEquals((4..9).toList(), queued(C.TRACK_TYPE_VIDEO, begins = 4, endsAt = 90))
        assertEquals((4..9).toList(), queued(C.TRACK_TYPE_AUDIO, begins = 4, endsAt = 90))
    }

    /** Each new reader names its format again, as Media3's queue lets it, also where nothing has come since. */
    private fun output() =
        FakeExtractorOutput { _, type -> FakeTrackOutput(type, /* deduplicateConsecutiveFormats= */ true) }

    // What the stream goes on without.

    private val times = TimestampAdjuster(TimestampAdjuster.MODE_SHARED).apply { sharedInitializeOrWait(true, 0, 0) }
    private val lackClock = mutableListOf<Boolean>()
    private val extractors = HlsExtractors(SkyHlsExtractors(), { lackClock += it }) { output, _ -> output }

    /** A segment with these [bytes], or without anything. */
    private fun segment(bytes: ByteArray?): DefaultExtractorInput {
        val source = ByteArrayDataSource(bytes ?: ByteArray(1)).apply { open(DataSpec(Uri.EMPTY)) }
        val nothing = DataReader { _, _, _ -> throw LeftOut(isText = false, cause = null) }
        return DefaultExtractorInput(if (bytes == null) nothing else source, 0, C.LENGTH_UNSET.toLong())
    }

    private fun begin(
        input: DefaultExtractorInput,
        mimeType: String? = null,
        path: String = "/1",
        into: FakeExtractorOutput = output,
    ) = extractors.createExtractor(
        Uri.parse("https://films.example$path"), Format.Builder().setSampleMimeType(mimeType).build(), null, times,
        emptyMap(), input, PlayerId.UNSET,
    ).apply { init(into) }

    private fun HlsMediaChunkExtractor.readAll(input: DefaultExtractorInput) {
        while (read(input)) Unit
    }

    private fun samples(of: FakeExtractorOutput = output) =
        (0 until of.trackOutputs.size()).sumOf { of.trackOutputs.valueAt(it).sampleCount }

    @Test
    fun `a text goes on behind a part that isn't there, also behind the first`() {
        fun line(second: Int) = "WEBVTT\n\n00:0$second.000 --> 00:0$second.500\nLine\n".encodeToByteArray()
        // It waits for the film's first time, so that is there.
        times.adjustSampleTimestamp(0)
        val nothing = segment(null)
        var text = begin(nothing, MimeTypes.TEXT_VTT).apply { readAll(nothing) }
        assertEquals("it has a track all the same", 1 to 0, output.trackOutputs.size() to samples())
        for ((bytes, samples) in listOf(line(1) to 1, null to 1, line(3) to 2)) {
            text = text.recreate().apply { init(output) }
            text.readAll(segment(bytes))
            assertEquals(samples, samples())
        }
        assertEquals("only the film's sound has a clock or none", emptyList<Boolean>(), lackClock)
    }

    @Test
    fun `a sound without a container does so, but not behind the first`() {
        val nothing = segment(null)
        val first = begin(nothing, path = "/1.aac")
        assertThrows(LeftOut::class.java) { first.readAll(nothing) }
        assertEquals("and it doesn't say where its times lie", listOf(true), lackClock)
        val sound = segment(sound(1))
        val second = begin(sound, path = "/2.aac").apply { readAll(sound) }
        val before = samples()
        second.recreate().apply { init(output) }.readAll(segment(null))
        assertEquals(before, samples())
        // In another quality, too.
        begin(segment(null), path = "/3.aac").readAll(segment(null))
    }

    @Test
    fun `nor does a transport stream or an MP4 behind the first one since a break in the times`() {
        val streams = listOf(
            listOf(transportStream(0, 640), transportStream(640, 640)),
            listOf(mp4Front() + mp4Fragment(0), mp4Fragment(2_000)),
        )
        for ((bytes, next) in streams) {
            val into = output()
            times.reset(TimestampAdjuster.MODE_SHARED)
            times.sharedInitializeOrWait(true, 0, 0)
            val some = segment(bytes)
            val stream = begin(some, into = into)
            assertThrows(LeftOut::class.java) { stream.readAll(segment(null)) }
            stream.readAll(some)
            stream.readAll(segment(null))
            val before = samples(into)
            stream.readAll(segment(next))
            assertTrue("$before", samples(into) > before && before > 0)
            times.reset(TimestampAdjuster.MODE_SHARED)
            assertThrows(LeftOut::class.java) { stream.readAll(segment(null)) }
        }
    }

    @Test
    fun `an MP4's list of tracks is no first part`() {
        // The sound that lies beside it has begun.
        times.adjustSampleTimestamp(0)
        val front = segment(mp4Front())
        val stream = begin(front).apply { readAll(front) }
        assertThrows(LeftOut::class.java) { stream.readAll(segment(null)) }
        stream.readAll(segment(mp4Fragment(0)))
        stream.readAll(segment(null))
    }

    @Test
    fun `an output that Media3 has let go of isn't kept`() {
        val extractors = HlsExtractors(
            inner = { _, format, _, adjuster, _, _, _ -> BundledHlsMediaChunkExtractor(AdtsExtractor(), format, adjuster) },
            around = { output, _ -> output },
        )
        fun begin(): WeakReference<ExtractorOutput> {
            val output = FakeExtractorOutput()
            val nothing = FakeExtractorInput.Builder().setData(ByteArray(1)).build()
            extractors.createExtractor(
                Uri.EMPTY, Format.Builder().build(), null, TimestampAdjuster(0), emptyMap(), nothing, PlayerId.UNSET,
            ).init(output)
            return WeakReference(output)
        }
        val gone = begin()
        val endNs = System.nanoTime() + 5_000_000_000
        while (gone.get() != null && System.nanoTime() < endNs) {
            System.gc()
            Thread.sleep(20)
        }
        assertNull(gone.get())
        // Or the whole of it would be gone by then.
        assertNotNull(extractors)
    }
}
