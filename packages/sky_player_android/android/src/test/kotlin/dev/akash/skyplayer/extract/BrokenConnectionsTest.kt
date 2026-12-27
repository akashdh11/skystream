package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Timeline
import androidx.media3.datasource.ByteArrayDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.source.BundledExtractorsAdapter
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource.MediaPeriodId
import androidx.media3.exoplayer.source.ProgressiveMediaExtractor
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.trackselection.FixedTrackSelection
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.test.utils.MediaSourceTestRunner
import dev.akash.skyplayer.errors.LoadRules
import dev.akash.skyplayer.errors.Outage
import dev.akash.skyplayer.errors.OutageTimes
import dev.akash.skyplayer.errors.PatientSource
import dev.akash.skyplayer.errors.SourceEnd
import dev.akash.skyplayer.errors.SourceFacts
import dev.akash.skyplayer.errors.WatchedExtractor
import dev.akash.skyplayer.net.StreamKind
import java.io.IOException
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** As long as nothing plays, an error at one place counts when it comes the third time. */
private const val TRIES = 3

private const val FOR_EVER = Int.MAX_VALUE

/** When the pictures of a whole [film] come, and when its sounds, in milliseconds. */
private val WHOLE = List(2) { listOf(0L, 1000, 2000, 3000, 4000, 5000) }

/** Films over a connection that breaks or is refused, read by Media3's own loader with our [LoadRules]. */
@RunWith(RobolectricTestRunner::class)
class BrokenConnectionsTest {
    private val film = filmWithTwoSeekHeads()

    /** The same film, with its index named in [place] by the only SeekHead. */
    private fun namedIn(place: String) =
        MatroskaFile(seekHead("front", CUES at place), info(), tracks(), *film(), cues())

    /** What the first cluster holds begins here. */
    private val MatroskaFile.start get() = this["cluster0"] + PART_HEADER

    /**
     * Opens a film at every place. At each one in [breaks] the connection breaks before a byte of
     * it has come, that many times. At each one in [refusals] it isn't opened, as many times.
     */
    private class Server(
        film: ByteArray,
        breaks: Map<Long, Int> = emptyMap(),
        refusals: Map<Long, Int> = emptyMap(),
        private val tellsLength: Boolean = true,
    ) : DataSource.Factory {
        private val source = ByteArrayDataSource(film)
        private val breaks = breaks.toMutableMap()
        private val refusals = refusals.toMutableMap()
        val opened = CopyOnWriteArrayList<Long>()

        override fun createDataSource(): DataSource = object : DataSource by source {
            private var place = 0L

            override fun open(dataSpec: DataSpec): Long {
                place = dataSpec.position
                opened += place
                if (refusals.takeOne(place)) throw IOException("no connection at $place")
                val length = source.open(dataSpec)
                return if (tellsLength) length else C.LENGTH_UNSET.toLong()
            }

            override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                if (breaks.takeOne(place)) throw IOException("the connection broke at $place")
                val whole = breaks.keys.filter { it > place }.minOfOrNull { it - place }
                val most = minOf(length.toLong(), whole ?: Long.MAX_VALUE).toInt()
                return source.read(buffer, offset, most).also { if (it > 0) place += it }
            }
        }
    }

    /** What the player gets to know of a film: whether it can be sought in by the film's own index, and its samples. */
    private data class Loaded(val hasIndex: Boolean, val samples: List<List<Long>>)

    private fun load(server: Server, extractors: ExtractorsFactory = SkyExtractors()): Loaded {
        // As the player puts them together, but without the waits between the tries.
        val outage = Outage(isTorrent = false, { 0 }, OutageTimes(firstMs = 0))
        val end = SourceEnd(isLiveHint = null)
        val sources = DataSource.Factory { PatientSource(server.createDataSource(), outage, isFile = true) }
        val watched = ProgressiveMediaExtractor.Factory {
            val facts = SourceFacts().also { end.facts = it }
            WatchedExtractor(BundledExtractorsAdapter(extractors), facts)
        }
        val runner = MediaSourceTestRunner(
            ProgressiveMediaSource.Factory(sources, watched)
                .setLoadErrorHandlingPolicy(LoadRules(StreamKind.FILE, outage, end, { false }, { false }) {})
                .createMediaSource(MediaItem.fromUri("https://host.test/film.mkv")),
        )
        val period = runner.createPeriod(MediaPeriodId(runner.prepareSource().getUidOfPeriod(0)))
        try {
            val ready = runner.preparePeriod(period, 0)
            var waits = 500
            while (!ready.await(10, TimeUnit.MILLISECONDS)) {
                runner.runOnPlaybackThread { period.maybeThrowPrepareError() }
                check(waits-- > 0) { "not ready, and opened at ${server.opened.take(9)}" }
            }
            val told = runner.assertTimelineChangeBlocking().getWindow(0, Timeline.Window())
            return Loaded(told.isSeekable && !end.facts.lacksIndex, samples(runner, period))
        } catch (error: ExecutionException) {
            // The runner packs up what its playback thread throws.
            throw error.cause!!
        } finally {
            runner.releasePeriod(period)
            runner.releaseSource()
            runner.release()
        }
    }

    /** The times of a film's samples in each track, once there are as many as in a whole one. */
    private fun samples(runner: MediaSourceTestRunner, period: MediaPeriod): List<List<Long>> {
        val tracks = period.trackGroups.length
        val streams = arrayOfNulls<SampleStream>(tracks)
        runner.runOnPlaybackThread {
            val all = Array<ExoTrackSelection?>(tracks) {
                FixedTrackSelection(period.trackGroups[it], 0)
            }
            period.selectTracks(all, BooleanArray(tracks), streams, BooleanArray(tracks), 0)
        }
        val samples = List(tracks) { mutableListOf<Long>() }
        val buffer = DecoderInputBuffer(DecoderInputBuffer.BUFFER_REPLACEMENT_MODE_NORMAL)
        var waits = 500
        while (samples.sumOf { it.size } < WHOLE.sumOf { it.size } && waits-- > 0) {
            runner.runOnPlaybackThread {
                period.continueLoading(LoadingInfo.Builder().setPlaybackPositionUs(0).build())
                for ((stream, times) in streams.zip(samples)) {
                    do {
                        buffer.clear()
                        val result = stream!!.readData(FormatHolder(), buffer, 0)
                        val isSample = result == C.RESULT_BUFFER_READ && !buffer.isEndOfStream
                        if (isSample) times += buffer.timeUs / 1000
                    } while (isSample || result == C.RESULT_FORMAT_READ)
                }
            }
            Thread.sleep(10)
        }
        return samples
    }

    @Test
    fun `where the way to the index can't be read, a film plays without it`() {
        val (second, cues) = film["second"] to film["cues"]
        for ((mute, way) in mapOf(
            second to listOf(0, second, second, second, film.start),
            cues to listOf(0, second, cues, cues, cues, film.start),
        )) {
            fun server() = Server(film.bytes, mapOf(mute to FOR_EVER))
            // Media3's own extractor doesn't go there before all the pictures are read.
            val expected = load(server(), DefaultExtractorsFactory())
            assertEquals(Loaded(hasIndex = false, WHOLE), expected)

            val server = server()
            assertEquals("$mute", expected, load(server))
            assertEquals(way, server.opened.take(way.size))
        }
    }

    @Test
    fun `where a connection to the way to the index is refused, a film plays without it`() {
        val (second, cues) = film["second"] to film["cues"]
        for (closed in listOf(second, cues)) {
            val server = Server(film.bytes, refusals = mapOf(closed to FOR_EVER))
            assertEquals(Loaded(hasIndex = false, WHOLE), load(server))
            assertEquals("${server.opened}", TRIES, server.opened.count { it == closed })
        }
    }

    @Test
    fun `where one is refused twice, it goes to the place asked for all the same`() {
        val (second, cues) = film["second"] to film["cues"]
        for (closed in listOf(second, cues, film.start)) {
            val server = Server(film.bytes, refusals = mapOf(closed to TRIES - 1))
            assertEquals(Loaded(hasIndex = true, WHOLE), load(server))
            val way = listOf(0, second, cues, film.start)
            assertEquals(way.flatMap { place -> List(if (place == closed) TRIES else 1) { place } }, server.opened)
        }
    }

    @Test
    fun `where an index named in front can't be read, a film plays without it`() {
        val film = namedIn("cues")
        val cues = film["cues"]
        fun server() = Server(film.bytes, mapOf(cues to FOR_EVER))
        // Media3's own goes there first of all, and stays.
        assertThrows(IOException::class.java) { load(server(), DefaultExtractorsFactory()) }

        val server = server()
        assertEquals(Loaded(hasIndex = false, WHOLE), load(server))
        val way = listOf(0, cues, cues, cues, film.start)
        assertEquals(way, server.opened.take(way.size))
    }

    @Test
    fun `where the length isn't known either, an index that can't be had is left out at the third start`() {
        val film = namedIn("cues")
        val cues = film["cues"]
        for (server in listOf(
            Server(film.bytes, breaks = mapOf(cues to FOR_EVER), tellsLength = false),
            Server(film.bytes, refusals = mapOf(cues to FOR_EVER), tellsLength = false),
        )) {
            assertEquals(Loaded(hasIndex = false, WHOLE), load(server))
            // At the end of the film it comes to the same bytes again.
            val way = server.opened.dropLastWhile { it == cues }
            assertEquals("$way", listOf(0, cues, 0, cues, 0), way.zipWithNext().filter { it.first != it.second }.map { it.first } + way.last())
        }
    }

    @Test
    fun `a film cut off before its index plays`() {
        val film = namedIn("cues")
        val cut = film.bytes.copyOf(film["cues"].toInt())
        assertThrows(IOException::class.java) { load(Server(cut), DefaultExtractorsFactory()) }

        val server = Server(cut)
        assertEquals(Loaded(hasIndex = false, WHOLE), load(server))
        assertEquals("nothing is asked for behind its end", listOf(0L), server.opened)
    }

    @Test
    fun `an index that comes at the third try is there`() {
        val (second, cues) = film["second"] to film["cues"]
        for ((slow, way) in mapOf(
            second to listOf(0, second, second, second, cues, film.start),
            cues to listOf(0, second, cues, cues, cues, film.start),
        )) {
            val server = Server(film.bytes, mapOf(slow to TRIES - 1))
            assertEquals("$slow", Loaded(hasIndex = true, WHOLE), load(server))
            assertEquals(way, server.opened)
        }
        val named = namedIn("cues")
        val server = Server(named.bytes, mapOf(named["cues"] to TRIES - 1))
        assertEquals(Loaded(hasIndex = true, WHOLE), load(server))
        assertEquals(listOf(0L) + List(TRIES) { named["cues"] } + named.start, server.opened)
    }

    @Test
    fun `the tries are counted anew at each place that the reader comes to`() {
        // An element's id is read, its size in two steps, then the same of the first one in it.
        val steps = listOf(0, 4, 5, 8, 9)
        val places =
            listOf("second", "cues").flatMap { name -> steps.map { film[name] + it } } + film.start
        val server = Server(film.bytes, places.associateWith { TRIES - 1 })
        assertEquals(Loaded(hasIndex = true, WHOLE), load(server))
        val jumps = 3
        assertEquals("a connection for each break", 1 + jumps + 2 * places.size, server.opened.size)
    }

    @Test
    fun `an index named where a cluster lies takes three connections, at the start only one`() {
        for ((place, isAhead) in mapOf("cluster1" to true, "front" to false)) {
            val film = namedIn(place)
            val server = Server(film.bytes)
            assertEquals(place, Loaded(hasIndex = false, WHOLE), load(server))
            val trip = if (isAhead) listOf(film[place], film.start) else emptyList()
            assertEquals(place, listOf(0L) + trip, server.opened)
        }
    }

    @Test
    fun `a film without a length is begun anew after a break, and so is its index`() {
        val film = namedIn("cues")
        for (extractors in listOf(DefaultExtractorsFactory(), SkyExtractors())) {
            val server = Server(film.bytes, mapOf(film["cues"] to 1), tellsLength = false)
            assertEquals("$extractors", Loaded(hasIndex = true, WHOLE), load(server, extractors))
            assertEquals(listOf(0, film["cues"], 0, film["cues"], film.start), server.opened)
        }
    }
}

/** Whether one was left at this [place]. It is gone then. */
private fun MutableMap<Long, Int>.takeOne(place: Long): Boolean {
    val left = this[place] ?: return false
    if (left > 1) this[place] = left - 1 else this -= place
    return true
}
