package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Tracks
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput
import androidx.media3.test.utils.FakeExtractorInput
import androidx.media3.test.utils.FakeExtractorOutput
import dev.akash.skyplayer.BLACK_H264
import dev.akash.skyplayer.decode.codecName
import dev.akash.skyplayer.emptyPackets
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.KnownOfOpen
import dev.akash.skyplayer.errors.Recovery
import dev.akash.skyplayer.errors.has
import dev.akash.skyplayer.errors.recoveryFrom
import dev.akash.skyplayer.mp4Fragment
import dev.akash.skyplayer.mp4Front
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.screen.PictureTimes
import dev.akash.skyplayer.transportStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val VC1 = 0xEA
private const val H264 = 0x1B
private const val H265 = 0x24
private const val MPEG1 = 0x01

/** A stream in segments whose picture nobody can read says so too: [LostPictureTest] has the files. */
@RunWith(RobolectricTestRunner::class)
internal class LostHlsPicturesTest {
    private val net = NetworkBench()
    private val bench = ErrorBench(net)

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(net).around(bench)

    private val noise = ByteArray(700) { (it * 7).toByte() }

    /** The formats of the pictures that the player knows of, once it knows its tracks. */
    private fun picturesOf(path: String): List<String> {
        bench.open(path, StreamKind.HLS)
        return pictures()
    }

    private fun pictures(): List<String> {
        bench.runUntil("its tracks are known") { bench.exo.currentTracks != Tracks.EMPTY }
        val pictures = bench.exo.currentTracks.groups.filter { it.type == C.TRACK_TYPE_VIDEO }
        return pictures.map { it.getTrackFormat(0).codecName().removePrefix(MimeTypes.VIDEO_UNKNOWN).trim() }
    }

    private fun serveList(name: String, vararg segments: String, map: String? = null) = net.origin.serve(
        "/$name.m3u8",
        buildString {
            append("#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:2\n")
            if (map != null) append("#EXT-X-MAP:URI=\"$map\"\n")
            for (segment in segments) append("#EXTINF:2,\n$segment\n")
            append("#EXT-X-ENDLIST\n")
        }.encodeToByteArray(),
    )

    private fun serveStream(name: String, vararg others: Pair<Int, ByteArray>) {
        serveList(name, "$name-0.ts", "$name-1.ts")
        for (i in 0L..1L) net.origin.serve("/$name-$i.ts", transportStream(i * 1_920, 1_920, *others))
    }

    /** A main playlist, each of whose [qualities] says something else of the same stream. */
    private fun serveQualities(name: String, vararg qualities: String) = net.origin.serve(
        "/all.m3u8",
        qualities.withIndex().joinToString("", prefix = "#EXTM3U\n") { (i, says) ->
            "#EXT-X-STREAM-INF:BANDWIDTH=${i + 9}00000$says\n$name.m3u8\n"
        }.encodeToByteArray(),
    )

    @Test
    fun `in a transport stream`() {
        serveStream("film", VC1 to noise)
        assertEquals(listOf("VC-1"), picturesOf("/film.m3u8"))
    }

    /** In a file we read it for MPEG-2, which has the same reader. Media3 makes that of a segment by itself. */
    @Test
    fun `as MPEG-1, which only a file may hold`() {
        serveStream("film", MPEG1 to noise)
        assertEquals(listOf("MPEG-1"), picturesOf("/film.m3u8"))
    }

    /** What comes before the list of a segment is held in memory until then, for the picture's name. */
    @Test
    fun `but not where a segment has a megabyte before it says what is in it`() {
        serveStream("film", VC1 to noise)
        net.origin.serve("/film-0.ts", emptyPackets(6_000) + transportStream(0, 1_920, VC1 to noise))
        assertEquals(emptyList<String>(), picturesOf("/film.m3u8"))
        bench.runUntilEnded()
        assertEquals(emptyList<Any>(), bench.errors)
    }

    @Test
    fun `in an MP4`() {
        net.origin.serve("/front.mp4", mp4Front("SVQ3"))
        for (i in 0L..1L) net.origin.serve("/$i.m4s", mp4Fragment(i * 2_000))
        serveList("film", "0.m4s", "1.m4s", map = "front.mp4")
        assertEquals(listOf("SVQ3"), picturesOf("/film.m3u8"))
    }

    @Test
    fun `but what has none stays sound alone, and plays`() {
        serveStream("radio")
        assertEquals(emptyList<String>(), picturesOf("/radio.m3u8"))
        bench.runUntilEnded()
        bench.close()

        net.origin.serve("/front.mp4", mp4Front())
        for (i in 0L..1L) net.origin.serve("/$i.m4s", mp4Fragment(i * 2_000))
        serveList("music", "0.m4s", "1.m4s", map = "front.mp4")
        assertEquals(emptyList<String>(), picturesOf("/music.m3u8"))
        bench.runUntilEnded()
        assertEquals(emptyList<Any>(), bench.errors)
    }

    /** Media3 then takes the stream for sound alone, whatever its segments hold, and never looks. */
    @Test
    fun `where the main playlist names the sound's format only, the segments say what there is`() {
        serveStream("film", VC1 to noise)
        serveQualities("film", ",RESOLUTION=640x360,CODECS=\"mp4a.40.2\"")
        assertEquals(listOf("VC-1"), picturesOf("/all.m3u8"))
        bench.close()
        serveQualities("film", ",CODECS=\"mp4a.40.2\"", ",CODECS=\"mp4a.40.2\"")
        assertEquals("without a size, and in two qualities", listOf("VC-1"), picturesOf("/all.m3u8"))
        bench.close()
        serveStream("film", H264 to BLACK_H264)
        serveQualities("film", ",RESOLUTION=640x360,CODECS=\"mp4a.40.2\"")
        val readable = picturesOf("/all.m3u8").map { it.substringBefore(' ') }
        assertEquals("one that everybody reads", listOf(MimeTypes.VIDEO_H264), readable)
        bench.runUntilEnded()
        assertEquals(emptyList<Any>(), bench.errors)
    }

    /** Media3 leaves out H.264 where the playlist doesn't name it, because there are streams like this. */
    @Test
    fun `a picture that is listed and never comes keeps nobody waiting`() {
        serveStream("film", H264 to ByteArray(0))
        for (says in listOf(",RESOLUTION=640x360,CODECS=\"mp4a.40.2\"", "")) {
            serveQualities("film", says)
            assertEquals(emptyList<String>(), picturesOf("/all.m3u8"))
            bench.runUntilEnded()
            assertEquals(emptyList<Any>(), bench.errors)
            bench.close()
        }
    }

    /** Media3 believes the playlist, and has promised the player a picture before it has read a segment. */
    @Test
    fun `one that the playlist promises is waited for, though it begins in the second segment`() {
        serveStream("film", H264 to BLACK_H264)
        net.origin.serve("/film-0.ts", transportStream(0, 1_920, H264 to ByteArray(0)))
        serveQualities("film", ",RESOLUTION=640x360,CODECS=\"avc1.42c00a,mp4a.40.2\"")
        assertEquals(1, picturesOf("/all.m3u8").size)
        bench.runUntilEnded()
        assertEquals(emptyList<Any>(), bench.errors)
    }

    @Test
    fun `but not for a second one that never comes`() {
        serveStream("film", H264 to BLACK_H264, H265 to ByteArray(0))
        serveQualities("film", ",RESOLUTION=640x360,CODECS=\"avc1.42c00a,mp4a.40.2\"")
        assertEquals(1, picturesOf("/all.m3u8").size)
        bench.runUntilEnded()
        assertEquals(emptyList<Any>(), bench.errors)
    }

    /** What was there before counts no more: Media3 counts the tracks anew. */
    @Test
    fun `one that is there before and after a part without it comes back, where that part is prepared anew`() {
        serveList(
            "film", "0.ts", "1.ts",
            "#EXT-X-DISCONTINUITY\n#EXTINF:2,\n2.ts", "3.ts",
            "#EXT-X-DISCONTINUITY\n#EXTINF:2,\n4.ts", "5.ts",
        )
        for (i in 0L..5L) {
            val picture = if (i in 2..3) emptyArray() else arrayOf(H264 to BLACK_H264)
            net.origin.serve("/$i.ts", transportStream(i * 1_920, 1_920, *picture))
        }
        assertEquals(1, picturesOf("/film.m3u8").size)
        bench.runUntilReady()
        bench.exo.stop()
        bench.exo.seekTo(4_500)
        bench.exo.prepare()
        // Until then Media3 still shows the tracks from before.
        bench.runUntilReady()
        assertEquals(emptyList<String>(), pictures())
        assertTrue(bench.runUntilError().has<LatePicture>())
    }

    /** Of the segments 0 to 3 of a film that is served, the first two have no picture. It is there up to its end. */
    private fun assertIsWaitedFor() {
        assertEquals(emptyList<String>(), picturesOf("/film.m3u8"))
        bench.runUntil("the film begins") { bench.errors.isNotEmpty() }
        val error = bench.errors.single()
        assertTrue("$error", error.has<LatePicture>())
        assertTrue("what was there has been heard: ${bench.exo.currentPosition}", bench.exo.currentPosition >= 3_000)
        assertEquals(Recovery.AwaitPicture, recoveryFrom(error, KnownOfOpen(kind = StreamKind.HLS, wasReady = true)))

        bench.exo.release()
        bench.sources.firstPicture = FirstPicture.AWAITED
        // A segment before the picture. Where the first player stopped may lie behind its beginning.
        bench.build(startMs = 3_000)
        assertEquals(1, pictures().size)
        bench.runUntilEnded()
        assertEquals(listOf(error), bench.errors)
    }

    @Test
    fun `one that comes after the start has a new player wait for it`() {
        serveList("film", "0.ts", "1.ts", "#EXT-X-DISCONTINUITY\n#EXTINF:2,\n2.ts", "3.ts")
        for (i in 0L..1L) net.origin.serve("/$i.ts", transportStream(i * 1_920, 1_920))
        for (i in 0L..1L) net.origin.serve("/${i + 2}.ts", transportStream(i * 1_920, 1_920, H264 to BLACK_H264))
        assertIsWaitedFor()
    }

    @Test
    fun `also one that nobody can read`() {
        serveList("film", "0.ts", "1.ts", "#EXT-X-DISCONTINUITY\n#EXTINF:2,\n2.ts")
        for (i in 0L..1L) net.origin.serve("/$i.ts", transportStream(i * 1_920, 1_920))
        net.origin.serve("/2.ts", transportStream(0, 1_920, VC1 to noise))
        assertEquals(emptyList<String>(), picturesOf("/film.m3u8"))
        assertTrue(bench.runUntilError().has<LatePicture>())
        bench.exo.release()
        bench.sources.firstPicture = FirstPicture.AWAITED
        bench.build(startMs = 3_000)
        assertEquals(listOf("VC-1"), pictures())
    }

    /** That is loaded by itself, and ends as a segment does. */
    @Test
    fun `and doesn't take an MP4's list of tracks for a segment`() {
        val change = "#EXT-X-DISCONTINUITY\n#EXT-X-MAP:URI=\"both.mp4\"\n#EXTINF:2,\n"
        serveList("film", "0.m4s", "1.m4s", "${change}2.m4s", "3.m4s", map = "front.mp4")
        net.origin.serve("/front.mp4", mp4Front())
        net.origin.serve("/both.mp4", mp4Front("H263"))
        for (i in 0L..3L) {
            val picture = if (i < 2) byteArrayOf() else mp4Fragment(i * 2_000, track = 2, pieces = 50)
            net.origin.serve("/$i.m4s", mp4Fragment(i * 2_000, pieces = 50) + picture)
        }
        assertIsWaitedFor()
    }

    /** Where each part begins with a break in the times, a reader of its own reads it, and none of them reads a second one. */
    @Test
    fun `but once it was there, nobody waits where the film is prepared anew`() {
        val parts = Array(5) { "#EXT-X-DISCONTINUITY\n#EXTINF:2,\n$it.ts" }
        serveList("film", "first.ts", *parts)
        net.origin.serve("/first.ts", transportStream(0, 1_920, H264 to BLACK_H264))
        for (i in parts.indices) net.origin.serve("/$i.ts", transportStream(0, 1_920))
        bench.open("/film.m3u8", StreamKind.HLS)
        bench.exo.release()
        bench.sources.firstPicture = FirstPicture.AWAITED
        bench.build()
        assertEquals(1, pictures().size)
        // As the player does when it is there.
        bench.sources.firstPicture = FirstPicture.AS_IT_COMES
        bench.exo.stop()
        bench.exo.seekTo(4_500)
        bench.exo.prepare()
        // Until then Media3 still shows the tracks from before.
        bench.runUntilReady()
        assertEquals(emptyList<String>(), pictures())
        bench.runUntilEnded()
        assertEquals(emptyList<Any>(), bench.errors)
    }

    /** An MP4 lists its tracks and their formats at every break, also the one of which nothing comes. */
    @Test
    fun `one that has stopped is left out up to the end of its segment, and is late when it comes again`() {
        val anew = "#EXT-X-DISCONTINUITY\n#EXT-X-MAP:URI=\"both.mp4\"\n#EXTINF:2,\n"
        serveList("film", "0.m4s", "${anew}1.m4s", "2.m4s", "${anew}3.m4s", map = "both.mp4")
        net.origin.serve("/both.mp4", mp4Front("H263"))
        for (i in 0L..3L) {
            val picture = if (i in 1..2) byteArrayOf() else mp4Fragment(i * 2_000, track = 2, pieces = 50)
            net.origin.serve("/$i.m4s", mp4Fragment(i * 2_000, pieces = 50) + picture)
        }
        serveQualities("film", ",RESOLUTION=640x360,CODECS=\"avc1.42c00a,mp4a.40.2\"")
        bench.open("/all.m3u8", StreamKind.HLS)
        bench.exo.release()
        bench.sources.firstPicture = FirstPicture.LEFT_OUT
        bench.build(startMs = 1_500)
        assertEquals(emptyList<String>(), pictures())
        assertTrue(bench.runUntilError().has<LatePicture>())
        assertTrue("the sound was heard up to it: ${bench.exo.currentPosition}", bench.exo.currentPosition >= 5_000)
    }

    /** The player stands before these. */
    @Test
    fun `its last ones at the start of the next segment aren't the picture that is back`() {
        serveList("film", "0.ts", "1.ts", "2.ts", "3.ts")
        for (i in listOf(0L, 3L)) net.origin.serve("/$i.ts", transportStream(i * 1_920, 1_920, H264 to BLACK_H264))
        net.origin.serve("/1.ts", transportStream(1_920, 128, H264 to BLACK_H264) + transportStream(2_048, 1_792))
        net.origin.serve("/2.ts", transportStream(3_840, 1_920))
        bench.open("/film.m3u8", StreamKind.HLS)
        bench.exo.release()
        bench.sources.firstPicture = FirstPicture.LEFT_OUT
        bench.build(startMs = 1_900)
        assertEquals(emptyList<String>(), pictures())
        assertTrue(bench.runUntilError().has<LatePicture>())
        assertTrue("the sound was heard up to it: ${bench.exo.currentPosition}", bench.exo.currentPosition >= 5_000)
    }

    /** Those of subtitles in MP4 end as well, and never have a picture. */
    @Test
    fun `the end of a segment of subtitles says nothing of the picture`() {
        val film = factory(FirstPicture.LEFT_OUT)
        val front = mp4Front().toString(Charsets.ISO_8859_1).replace("soun", "text").replace(".mp3", "tx3g")
        val subtitles = front.toByteArray(Charsets.ISO_8859_1) + mp4Fragment(0, pieces = 10)
        film.prepared()
        assertTrue(MimeTypes.APPLICATION_TX3G in film.formatsOf(subtitles))
        assertFalse(MimeTypes.VIDEO_H264 in film.formatsOf(transportStream(0, 640, H264 to BLACK_H264)))
        assertFalse(MimeTypes.VIDEO_H264 in film.formatsOf(transportStream(0, 640, H264 to BLACK_H264)))
    }

    private fun factory(first: FirstPicture = FirstPicture.AS_IT_COMES) =
        LostHlsPictures(DefaultHlsExtractorFactory()) { first }

    private fun HlsExtractorFactory.reader(segment: ByteArray) = createExtractor(
        Uri.parse("http://films.example/0.ts"),
        Format.Builder().build(),
        /* muxedCaptionFormats= */ null,
        TimestampAdjuster(0),
        emptyMap(),
        FakeExtractorInput.Builder().setData(segment).build(),
        PlayerId.UNSET,
    )

    /** What a reader of its own makes of [segment]. */
    private fun LostHlsPictures.read(segment: ByteArray): FakeExtractorOutput {
        val output = FakeExtractorOutput()
        val input = FakeExtractorInput.Builder().setData(segment).build()
        val reader = reader(segment)
        reader.init(output)
        while (reader.read(input)) Unit
        return output
    }

    /** Whether it keeps back at the end what tracks there are. */
    private fun LostHlsPictures.waitsAfter(segment: ByteArray) = !read(segment).tracksEnded

    private fun LostHlsPictures.formatsOf(segment: ByteArray) =
        read(segment).run { (0..<numberOfTracks).map { trackOutputs.valueAt(it).lastFormat?.sampleMimeType } }

    private val sound get() = transportStream(0, 640)

    /** A connection may break on the way to it, or a viewer jump. */
    @Test
    fun `who waits for one goes on waiting when it is prepared again, until it was shown`() {
        var first = FirstPicture.AWAITED
        val film = LostHlsPictures(DefaultHlsExtractorFactory()) { first }
        film.prepared()
        assertTrue(film.waitsAfter(sound))
        assertFalse(film.waitsAfter(transportStream(0, 640, H264 to BLACK_H264)))
        film.prepared()
        assertTrue("its first byte alone shows nobody a picture", film.waitsAfter(sound))
        first = FirstPicture.AS_IT_COMES
        film.prepared()
        assertFalse(film.waitsAfter(sound))
    }

    /** The player stands a little before the last picture, and that may be the first one of the next segment. */
    @Test
    fun `what is left of one that has stopped is left out in two segments at most`() {
        val film = factory(FirstPicture.LEFT_OUT)
        val picture = transportStream(0, 640, H264 to BLACK_H264)
        for ((segments, shown) in mapOf(
            listOf(picture, picture, picture) to listOf(false, false, true),
            listOf(picture, sound, picture) to listOf(false, false, true),
            listOf(sound, picture) to listOf(false, true),
        )) {
            film.prepared()
            assertEquals(shown, segments.map { MimeTypes.VIDEO_H264 in film.formatsOf(it) })
        }
    }

    /** Behind a break in the times each segment has a reader of its own, and none of them ever reads a second one. */
    @Test
    fun `nobody waits for ever, though each segment has another reader`() {
        val film = factory(FirstPicture.AWAITED)
        assertEquals(List(9) { it < 7 }, List(9) { film.waitsAfter(sound) })
    }

    /** That is measured on the way to Media3's queue. */
    @Test
    fun `measuring the pictures doesn't hide that there is no place for them`() {
        val both = transportStream(0, 640, H264 to BLACK_H264)
        val reader = PictureTimes {}.over(factory()).reader(both)
        reader.init(
            object : ExtractorOutput {
                override fun track(id: Int, type: Int): TrackOutput = DiscardingTrackOutput()

                override fun endTracks() = Unit

                override fun seekMap(seekMap: SeekMap) = Unit
            },
        )
        val input = FakeExtractorInput.Builder().setData(both).build()
        assertThrows(LatePicture::class.java) { while (reader.read(input)) Unit }
    }

    /** How many tracks of each kind Media3 hears of in [segment]. */
    private fun LostHlsPictures.tracksOf(segment: ByteArray): List<Int> {
        val output = FakeExtractorOutput()
        val input = FakeExtractorInput.Builder().setData(segment).build()
        val reader = reader(segment)
        reader.init(output)
        while (reader.read(input)) Unit
        assertTrue(output.tracksEnded)
        return (0 until output.numberOfTracks).map { output.trackOutputs.valueAt(it).lastFormat?.sampleMimeType }
            .map(MimeTypes::getTrackType)
    }

    /** An ad in a format of its own would else end the film. */
    @Test
    fun `of a film that has its picture nothing is lost by a part that can't be read`() {
        val film = factory()
        // Beside picture and sound Media3 makes tracks for what else they bring: captions, notes.
        assertTrue(C.TRACK_TYPE_VIDEO in film.tracksOf(transportStream(0, 640, H264 to BLACK_H264)))
        assertFalse(C.TRACK_TYPE_VIDEO in film.tracksOf(transportStream(0, 640, VC1 to noise)))
    }

    @Test
    fun `once the tracks are known, Media3 reads for itself again`() {
        val inputs = mutableListOf<ExtractorInput>()
        val media3 = object : HlsMediaChunkExtractor {
            private lateinit var output: ExtractorOutput

            override fun init(extractorOutput: ExtractorOutput) {
                output = extractorOutput
            }

            override fun read(extractorInput: ExtractorInput): Boolean {
                inputs += extractorInput
                output.endTracks()
                return true
            }

            override fun isPackedAudioExtractor() = false

            override fun isReusable() = true

            override fun recreate() = this

            override fun onTruncatedSegmentParsed() = Unit
        }
        val input = FakeExtractorInput.Builder().setData(ByteArray(0)).build()
        val reader = LostHlsPictures(HlsExtractorFactory { _, _, _, _, _, _, _ -> media3 }).reader(ByteArray(0))
        reader.init(FakeExtractorOutput())
        repeat(2) { reader.read(input) }
        assertEquals(listOf(false, true), inputs.map { it === input })
    }
}
