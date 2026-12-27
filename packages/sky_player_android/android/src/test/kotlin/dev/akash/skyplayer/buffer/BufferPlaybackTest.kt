package dev.akash.skyplayer.buffer

import androidx.media3.common.C
import androidx.media3.common.MimeTypes
import androidx.media3.common.TrackGroup
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.TransferListener
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.source.ConcatenatingMediaSource2
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.source.chunk.Chunk
import androidx.media3.exoplayer.source.chunk.ChunkHolder
import androidx.media3.exoplayer.source.chunk.MediaChunk
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.test.utils.FakeAdaptiveDataSet
import androidx.media3.test.utils.FakeAdaptiveMediaSource
import androidx.media3.test.utils.FakeChunkSource
import androidx.media3.test.utils.FakeDataSource
import androidx.media3.test.utils.FakeTimeline
import androidx.test.core.app.ApplicationProvider
import java.util.Random
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Media3's player with our two parts, over its own sources. */
@RunWith(RobolectricTestRunner::class)
class BufferPlaybackTest {
    @Test
    fun `a seek inside what is held loads nothing again, back or forward`() =
        show(Film(180, 2, 4.0), 64) { file ->
            playToTheEnd(
                // All of the 30 s that were asked for are there.
                60 to { seekTo(31) },
                35 to { seekTo(64) },
                70 to { assertEquals(listOf(0L), file.requests) },
                // This is gone.
                71 to { seekTo(10) },
                15 to { assertEquals(2, file.requests.size) },
            )
            assertEquals(2, file.requests.size)
        }

    @Test
    fun `a jump back by all that was asked for loads nothing again, though the film has gone on meanwhile`() =
        show(Film(120, 10, 4.0), 64) { file ->
            playToTheEnd(
                // The sound is kept to the frame. The app has said "30 s back" a moment ago.
                65 to { player.seekTo(34_000) },
                45 to { assertEquals(listOf(0L), file.requests) },
            )
        }

    @Test
    fun `a step back loads nothing again where only ten seconds fit`() =
        show(Film(120, 2, 10.0), 48) { file ->
            playToTheEnd(
                60 to { seekTo(50) },
                61 to { assertEquals(listOf(0L), file.requests) },
                62 to { seekTo(42) },
                45 to { assertEquals(2, file.requests.size) },
            )
        }

    @Test
    fun `after a seek far away, too, a step back loads nothing again`() =
        show(Film(240, 2, 10.0), 48) { file ->
            playToTheEnd(
                40 to { seekTo(180) },
                195 to { seekTo(185) },
                196 to { assertEquals(2, file.requests.size) },
                // Back to where it was long ago.
                197 to { seekTo(50) },
                65 to { seekTo(55) },
                66 to { assertEquals(3, file.requests.size) },
            )
        }

    @Test
    fun `after a jump ahead and half-way back, too`() =
        show(Film(240, 2, 8.0), 48) { file ->
            playToTheEnd(
                40 to { seekTo(200) },
                205 to { seekTo(100) },
                125 to { seekTo(115) },
                126 to { assertEquals(3, file.requests.size) },
            )
        }

    /** From where on it says that what was played is still held, in seconds. */
    private fun Screening.keptFrom() =
        (player.currentPosition - checkNotNull(parts.loadControl.keptBehindMs)) / 1_000.0

    /** Goes back to where it says that [file] is still held from. After that [seeks] sees whether it is. */
    private fun Screening.stepBack(file: FilmFile, name: String) {
        val from = keptFrom()
        val seconds = player.currentPosition / 1_000.0 - from
        assertTrue("$name: $seconds", seconds in 0.0..KEPT + 0.1)
        seeks = {}
        // Of a very loud one nothing is kept, and it says so.
        if (seconds < 0.5) return
        val before = file.requests.size
        player.seekTo((from * 1_000).toLong() + 1)
        steps++
        seeks = { assertEquals("$name: back to $from", before, file.requests.size) }
    }

    @Test
    fun `a step back to where it says that it holds the film loads nothing again`() {
        // Quiet and loud, with many keyframes and with few: all of what may be kept, a part of it, and nothing.
        for ((film, mib) in listOf(
            Film(240, 2, 4.0) to 64, Film(240, 10, 4.0) to 64, Film(240, 2, 10.0) to 48, Film(240, 5, 10.0) to 48,
            Film(240, 10, 10.0) to 48, Film(240, 2, 25.0) to 48, Film(240, 10, 25.0) to 48,
        )) {
            val name = "${film.keyframeEvery} s, ${film.megabits(0)} Mbit/s"
            show(film, mib) { file ->
                playToTheEnd(
                    63 to { stepBack(file, name) },
                    66 to { seeks() },
                    // Far ahead: what it held is gone, though it was much.
                    100 to { seekTo(180) },
                    183 to { assertTrue("$name: ${keptFrom()}", keptFrom() >= 170) },
                    184 to { stepBack(file, name) },
                    190 to { seeks() },
                    // Far back.
                    200 to { seekTo(20) },
                    27 to { stepBack(file, name) },
                    31 to { seeks() },
                )
            }
        }
        // Three for each film, but for the last ones.
        assertTrue("$steps", steps >= 15)
    }

    @Test
    fun `and so does another right behind it, though the picture still has more than the sound`() {
        for (every in listOf(2, 10)) show(Film(120, every, 4.0), 64) { file ->
            playToTheEnd(
                63 to { stepBack(file, "$every s") },
                35 to {
                    seeks()
                    stepBack(file, "$every s, again")
                },
                37 to { seeks() },
            )
        }
        assertEquals(4, steps)
    }

    @Test
    fun `it doesn't say less than it holds, either`() = show(Film(120, 2, 4.0), 64) {
        playToTheEnd(
            10 to { assertEquals(0.0, keptFrom(), 0.1) },
            60 to { assertEquals(60 - KEPT, keptFrom(), 0.1) },
            // A step back leaves what lies before.
            61 to { seekTo(41) },
            43 to { assertEquals(61 - KEPT - SPARE, keptFrom(), 0.1) },
        )
    }

    @Test
    fun `the picture goes off and comes back without a request, however loud the film is`() {
        // In between a step back, which the louder one has no room for.
        for ((megabits, step) in listOf(10.0 to 10, 25.0 to 0)) show(Film(180, 2, megabits), 48) { file ->
            playToTheEnd(
                60 to { show(picture = false) },
                90 to { seekTo(90 - step) },
                100 to { show(picture = true) },
                110 to { assertEquals("$megabits", listOf(0L), file.requests) },
            )
        }
    }

    @Test
    fun `a film that is stopped and prepared again holds the budget, too`() =
        show(Film(120, 2, 25.0), 48) {
            playToTheEnd(
                40 to {
                    // What the first one holds comes back only when the second loads already.
                    player.stop()
                    player.prepare()
                },
            )
        }

    @Test
    fun `a film of several periods holds the budget through all of them`() = screen(48) { parts ->
        val link = Link(11.0) { it % 60 in 50..54 }
        val films = List(4) { FilmSource(Film(60, 2, 10.0), link, clock) }
        val whole = ConcatenatingMediaSource2.Builder()
        films.forEach { whole.add(it, 60_000) }
        fill(parts.around(whole.build()))
        // With each seek Media3 throws away what it has loaded of the next period.
        playToTheEnd(55 to { seekTo(45) }, 175 to { seekTo(165) })
        // Each of the seeks makes one, and the periods make none.
        assertEquals(2, stalls)
        for (film in films) {
            val seen = film.period.seen
            assertTrue("${seen.behind.most}", seen.behind.most <= 16 * MIB + MIB / 2)
            assertTrue("${seen.held.most}", seen.held.most <= 49 * MIB)
            // A step back is kept in each of them.
            assertTrue("${seen.keptUs.most}", seen.keptUs.most >= 10_000_000)
            assertEquals(1, film.period.requests)
        }
    }

    @Test
    fun `segments of Media3's own chunk streams play to their end`() = screen(8) { parts ->
        // Two of the picture's segments may be kept: they have a MiB each.
        val sizes = FakeAdaptiveDataSet.Factory(4_000_000, 10.0, Random(0))
        val chunks = FakeChunkSource.Factory(sizes, FakeDataSource.Factory())
        fill(parts.around(segments(seconds = 180, megabits = 2, chunks)))
        playToTheEnd(100 to { seekTo(95) }, 120 to { seekTo(20) })
    }

    @Test
    fun `sound whose playlist comes late plays, though the picture has filled the buffer`() =
        screen(1) { parts ->
            fill(parts.around(segments(seconds = 60, megabits = 22, LateSound())))
            playToTheEnd(40 to { seekTo(31) }, 50 to { seekTo(8) })
        }

    private fun segments(seconds: Long, megabits: Int, chunks: FakeChunkSource.Factory) = FakeAdaptiveMediaSource(
        FakeTimeline(
            FakeTimeline.TimelineWindowDefinition.Builder()
                .setDurationUs(seconds * 1_000_000)
                .setWindowPositionInFirstPeriodUs(0)
                .build(),
        ),
        TrackGroupArray(
            TrackGroup(FilmPeriod.PICTURE.buildUpon().setAverageBitrate(megabits * 1_000_000).build()),
            TrackGroup(FilmPeriod.SOUND.buildUpon().setAverageBitrate(128_000).build()),
        ),
        chunks,
    )

    /**
     * As in HLS: a stream has no segment to load before its playlist is there. Each of the picture's has a MiB.
     *
     * They have one sample each, at their beginning, so they are shorter than what Media3 calls an empty
     * buffer. In longer ones the sound would stand still where, by their length, there is enough of it.
     */
    private class LateSound :
        FakeChunkSource.Factory(FakeAdaptiveDataSet.Factory(400_000, 10.0, Random(0)), FakeDataSource.Factory()) {
        private var isPictureThere = false

        override fun createChunkSource(
            selection: ExoTrackSelection,
            durationUs: Long,
            listener: TransferListener?,
        ): FakeChunkSource {
            val segments = dataSetFactory.createDataSet(selection.trackGroup, durationUs)
            return Chunks(selection, dataSourceFactory.setFakeDataSet(segments).createDataSource(), segments)
        }

        private inner class Chunks(selection: ExoTrackSelection, source: DataSource, segments: FakeAdaptiveDataSet) :
            FakeChunkSource(selection, source, segments) {
            private val isPicture = selection.selectedFormat.sampleMimeType == MimeTypes.VIDEO_H265

            override fun getNextChunk(
                info: LoadingInfo,
                loadPositionUs: Long,
                queue: List<MediaChunk>,
                out: ChunkHolder,
            ) {
                if (isPicture || isPictureThere) {
                    super.getNextChunk(info, loadPositionUs, queue, out)
                }
            }

            override fun onChunkLoadCompleted(chunk: Chunk) {
                super.onChunkLoadCompleted(chunk)
                isPictureThere = true
            }
        }
    }

    /** Those of the film that is shown. */
    private lateinit var parts: BufferParts

    /** How many steps back there were to where it says that it holds the film, and what has to be so after the last. */
    private var steps = 0
    private var seeks: () -> Unit = {}

    private fun Screening.seekTo(second: Int) = player.seekTo(second * 1000L)

    private fun Screening.show(picture: Boolean) {
        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, !picture)
            .build()
    }

    /** Shows a film as a file, and sees to it that the budget holds at each of its reads. */
    private fun show(film: Film, mib: Int, play: Screening.(FilmFile) -> Unit) {
        val most = AtomicLong()
        screen(mib) { parts ->
            this@BufferPlaybackTest.parts = parts
            val file = FilmFile(film) {
                most.accumulateAndGet(parts.loadControl.bufferedBytes, ::maxOf)
            }
            fill(parts.around(file.source()))
            play(file)
        }
        // The loader asks after each MiB, and has begun with a picture then.
        assertTrue("$most", most.get() in 1..(mib + 2) * MIB)
    }

    private fun screen(mib: Int, play: Screening.(BufferParts) -> Unit) {
        val budget = ByteBudget(mib shl 20, 40_000, 60_000, 1_000, 3_000, 30_000)
        val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
        val parts = bufferParts(budget, memory)
        Screening(parts.loadControl).use { it.play(parts) }
        // Media3 lets the last piece of each queue go on the loader's thread, after `release` has come back.
        val limit = System.nanoTime() + TimeUnit.SECONDS.toNanos(10)
        while (parts.loadControl.bufferedBytes > 0 && System.nanoTime() < limit) Thread.sleep(1)
        assertEquals("What a released player still holds", 0, parts.loadControl.bufferedBytes)
    }

    private companion object {
        const val MIB = 1L shl 20

        /** So many seconds are kept where there is room for them, and as many more that nobody hears of. */
        const val KEPT = 30.0
        const val SPARE = 2.0
    }
}
