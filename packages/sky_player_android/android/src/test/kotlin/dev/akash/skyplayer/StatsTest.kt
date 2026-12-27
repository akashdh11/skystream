package dev.akash.skyplayer

import androidx.media3.common.C
import androidx.media3.common.util.Clock
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.test.utils.FakeAudioRenderer
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.read
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.net.waitUntil
import dev.akash.skyplayer.pigeon.StatsMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
internal class StatsTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val player = RealPlayer()

    /** What waits to be done off the main thread. */
    private val waiting = mutableListOf<Runnable>()
    private val stats = Stats(isHardware = { it == "NothingDecoder" }, offMain = { waiting += it })

    private fun read() = stats.read(network = null, heldBytes = null, budgetBytes = null, sizeBytes = null)

    private fun play(): ExoPlayer {
        player.sound = { main, listener ->
            FakeAudioRenderer(Clock.DEFAULT.createHandler(main.looper, null), listener)
        }
        val exo = player.build()
        stats.follow(exo, line = null)
        exo.setVideoSurface(newSurface())
        exo.setMediaSource(
            mediaOf(
                120_000,
                formats = listOf(
                    PICTURE.buildUpon().setAverageBitrate(5_000_000).build(),
                    SOUND.buildUpon().setAverageBitrate(128_000).build(),
                ),
            ),
        )
        exo.prepare()
        exo.play()
        return exo
    }

    private fun switchPicture(exo: ExoPlayer, isOn: Boolean) {
        exo.trackSelectionParameters = exo.trackSelectionParameters.buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, !isOn)
            .build()
    }

    /** Runs until so many pictures were drawn, and gives what the stats say then. */
    private fun awaitPictures(count: Long): StatsMessage {
        player.runUntil("$count pictures were drawn") { (read().renderedFrames ?: 0) >= count }
        return read()
    }

    @Test
    fun `before anything plays it says what there is`() {
        val expected = StatsMessage(droppedFrames = 0, route = "media3", extra = emptyMap())
        assertEquals(expected, read())
        assertEquals(
            expected.copy(bufferedBytes = 5, extra = mapOf("budget" to "96.0 MiB")),
            stats.read(network = null, heldBytes = 5, budgetBytes = 96L * 1024 * 1024, sizeBytes = null),
        )
    }

    @Test
    fun `it names the decoders and what comes through them`() {
        play()
        val said = awaitPictures(5)
        assertEquals(
            listOf("NothingDecoder", true, "fake.audio.decoder", 5_000_000L, 128_000L),
            said.run { listOf(videoDecoder, hardwareVideo, audioDecoder, videoBitrate, audioBitrate) },
        )
        assertEquals(mapOf("filmBitsPerSecond" to "5128000"), said.extra)
        val ofSize = stats.read(network = null, heldBytes = null, budgetBytes = null, sizeBytes = 45_000_000)
        assertEquals("over two minutes", "3000000", ofSize.extra["filmBitsPerSecond"])
    }

    @Test
    fun `pictures are counted over the whole open, whatever becomes of the decoder and the ExoPlayer`() {
        val first = play()
        var count = awaitPictures(5).renderedFrames!!
        switchPicture(first, isOn = false)
        player.runUntil("the decoder is gone") { read().videoDecoder == null }
        val without = read()
        assertTrue("$count, then ${without.renderedFrames}", without.renderedFrames!! >= count)
        assertEquals(listOf(null, null), without.run { listOf(hardwareVideo, videoBitrate) })
        assertEquals("the sound goes on", "fake.audio.decoder", without.audioDecoder)

        count = without.renderedFrames!!
        switchPicture(first, isOn = true)
        count = awaitPictures(count + 5).renderedFrames!!

        stats.leave()
        first.release()
        val between = read()
        assertTrue("$count, then ${between.renderedFrames}", between.renderedFrames!! >= count)
        assertEquals(listOf(null, null, null), between.run { listOf(videoDecoder, audioDecoder, audioBitrate) })
        play()
        awaitPictures(between.renderedFrames!! + 5)
    }

    @Test
    fun `the size of the disk cache is read elsewhere, and the last one is told`() {
        val address = net.origin.at("/film.mp4")
        net.origin.serve("/film.mp4", ByteArray(3 * 1024 * 1024))
        val network = net.open(sourceOf(address), diskCacheBytes = 50L * 1024 * 1024)
        network.file().read(address)
        waitUntil("it is in the cache") { network.cachedBytes > 0 }
        fun cache() = stats.read(network, null, null, null).extra["disk cache"]

        assertEquals(null, cache())
        assertEquals("one at a time", null, cache())
        assertEquals(1, waiting.size)
        waiting.removeAt(0).run()
        assertEquals("3.0 MiB", cache())
        assertEquals("a new look, since it changes", 1, waiting.size)
        assertEquals(network.stack.label, stats.read(network, null, null, null).extra["network"])
    }

    @Test
    fun `without a disk cache none is told of`() {
        val network = net.open(sourceOf(net.origin.at("/film.mp4")))
        assertEquals(mapOf("network" to network.stack.label), stats.read(network, null, null, null).extra)
        while (waiting.isNotEmpty()) waiting.removeAt(0).run()
        assertEquals(setOf("network"), stats.read(network, null, null, null).extra.keys)
    }
}
