package dev.akash.skyplayer.buffer

import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * Films whose picture and sound are loaded by themselves, as in most of HLS and DASH: the one may fill the
 * buffer while the other has nothing. Media3's own player, allocator, sample queues and order of loading.
 */
@RunWith(RobolectricTestRunner::class)
class SeparateSoundTest {
    @Test
    fun `sound whose playlist comes late starts the film`() {
        for (mib in listOf(16, 32, 48)) {
            val run = show(Show(60, 25.0, 10, 10, 200.0, 200, soundLateMs = 3_000), mib)
            assertNull("$mib MiB: $run", run.error)
        }
    }

    @Test
    fun `segments of different lengths never stop the film, and the budget holds to within 16 MiB`() {
        val networks = listOf(800L to 128, 800L to 48, 800L to 32, 800L to 16, 200L to 32, 200L to 16)
        for ((latency, mib) in networks) {
            for ((pictures, sounds) in listOf(6 to 6, 6 to 2, 10 to 10, 10 to 2, 4 to 10)) {
                val run = show(Show(120, 25.0, pictures, sounds, 50.0, latency), mib)
                val what = "$latency ms, $mib MiB, picture $pictures s, sound $sounds s: $run"
                assertNull(what, run.error)
                assertEquals(what, 0, run.stalls)
                // Half of the budget may be used in any case, and then a whole segment comes.
                val segment = pictures * 25 / 8.389
                assertTrue(what, run.held <= maxOf(mib + 16.0, mib / 2 + segment) + ROUGHLY)
            }
        }
    }

    @Test
    fun `another language in a full buffer stops the film once at the most`() {
        for (latency in listOf(200L, 800L)) for (mib in listOf(48, 32, 16)) for (sounds in listOf(6, 2)) {
            val show = Show(120, 25.0, 6, sounds, 50.0, latency, soundLateMs = latency)
            val run = show(show, mib, changesAt = 50)
            val what = "$latency ms, $mib MiB, sound $sounds s: $run"
            assertNull(what, run.error)
            assertTrue(what, run.stalls <= 1)
        }
    }

    @Test
    fun `sound that needs three requests starts beside a large segment of the picture`() {
        val run = show(Show(60, 50.0, 10, 10, 200.0, 700, soundLateMs = 1_500, small = 2), 32)
        assertNull("$run", run.error)
    }

    @Test
    fun `a film that never has anything to play leaves a small heap nearly its half`() {
        // 5 MiB of picture in ten seconds, and all of its sound lies before its start, whatever the playlist says.
        val run = show(Show(120, 4.3, 10, 10, 50.0, 200, earlyUs = 200_000_000), 16, playsAtOnce = true)
        assertTrue("$run", "StuckPlayerException" in run.error.orEmpty())
        assertTrue("$run", run.held <= 24 + 5.2 + ROUGHLY)
    }

    @Test
    fun `a file whose sound falls further and further behind doesn't fill the memory`() {
        val run = show(Show(700, 8.0, 0, 0, 40.0, 100, falls = 0.1), 32)
        // Four requests more than the 16 MiB, for a key or an index: of one file they are a MiB each.
        assertTrue("$run", run.held <= 32 + 16 + 4 + ROUGHLY)
    }

    @Test
    fun `sound that ends a little before its segment does doesn't stop the film for ever`() {
        /** The cap, how early in ms, the picture's and the sound's segments, and when the language changes. */
        val rows = listOf(
            listOf(16, 700, 10, 10, 0),
            listOf(32, 700, 10, 2, 0),
            listOf(16, 1_500, 10, 2, 0),
            listOf(48, 700, 6, 6, 50),
            listOf(48, 700, 10, 2, 0),
            listOf(48, 700, 10, 2, 50),
            listOf(48, 700, 6, 2, 50),
            listOf(32, 700, 6, 2, 50),
            listOf(32, 700, 6, 6, 50),
            listOf(32, 700, 6, 2, 0),
            // More than what counts as little: here only the player that stands still tells.
            listOf(48, 4_500, 10, 10, 50),
            // And here the sound has lost its lead of a segment, so the film stands at the end of each one.
            listOf(16, 4_500, 10, 10, 35),
            listOf(32, 4_500, 10, 10, 35),
            listOf(48, 4_500, 10, 10, 35),
        )
        for ((mib, early, pictures, sounds, changes) in rows) {
            val show =
                Show(120, 25.0, pictures, sounds, 50.0, 200, soundLateMs = 200, earlyUs = early * 1_000L)
            val run = show(show, mib, changesAt = changes.takeIf { it > 0 })
            val what = "$early ms, $mib MiB, picture $pictures s, sound $sounds s, language at $changes: $run"
            assertNull(what, run.error)
        }
    }

    @Test
    fun `a seek to where the segment has no sound any more goes on`() {
        for (mib in listOf(16, 48)) {
            val run = show(Show(120, 25.0, 10, 10, 50.0, 200, earlyUs = 1_500_000), mib, seeksAt = 40)
            assertNull("$mib MiB: $run", run.error)
        }
    }

    /** The least that lay ahead in seconds, and the most that was held in MiB. */
    private class Run(
        val stalls: Int,
        val sound: Double,
        val picture: Double,
        val held: Double,
        val error: String?,
    ) {
        override fun toString() = "%d stalls, least ahead: sound %.1f s, picture %.1f s, %.1f MiB held, %s"
            .format(stalls, sound, picture, held, error ?: "to the end")
    }

    private fun show(
        show: Show,
        mib: Int,
        changesAt: Int? = null,
        seeksAt: Int? = null,
        playsAtOnce: Boolean = false,
    ): Run {
        // The budget is a third of the heap where that is the limit.
        val budget = ByteBudget(mib shl 20, 40_000, 60_000, 1_000, 3_000, 30_000, heapBytes = 3L * mib shl 20)
        val memory = MemoryWatch(ApplicationProvider.getApplicationContext(), budget)
        val parts = bufferParts(budget, memory)
        return Screening(parts.loadControl).use { screening ->
            val source = ShowSource(show, screening.clock)
            screening.language("de")
            screening.player.playWhenReady = playsAtOnce
            val error = runCatching {
                screening.fill(parts.around(source))
                source.period.clear()
                val steps = mutableListOf<Pair<Int, () -> Unit>>()
                if (changesAt != null) steps += changesAt to { screening.language("fr") }
                if (seeksAt != null) steps += seeksAt to { screening.player.seekTo(99_000) }
                screening.playToTheEnd(*steps.toTypedArray())
            }.exceptionOrNull()
            val period = source.period
            Run(
                screening.stalls,
                period.soundAheadUs / 1e6,
                period.pictureAheadUs / 1e6,
                period.held / 1048576.0,
                error?.let { "${it.cause ?: it}, at ${screening.player.currentPosition} ms" },
            )
        }
    }

    private fun Screening.language(code: String) {
        player.trackSelectionParameters =
            player.trackSelectionParameters.buildUpon().setPreferredAudioLanguage(code).build()
    }

    private companion object {
        /** A segment of the sound and what the queues hold beyond their samples, in MiB. */
        const val ROUGHLY = 1.5
    }
}
