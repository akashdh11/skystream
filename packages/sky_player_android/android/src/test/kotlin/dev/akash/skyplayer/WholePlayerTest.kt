package dev.akash.skyplayer

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.SubtitleMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import dev.akash.skyplayer.screen.SkyPlayerView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What only shows when all parts are together: the calls, the ExoPlayer, the reports and the tracks. */
@RunWith(RobolectricTestRunner::class)
internal class WholePlayerTest {
    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player

    private fun awaitPlaying(openId: Long = 1) =
        bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }

    private fun rebuild() = player.playback!!.rebuild()

    private fun states() = bench.snapshots.map { it.state }

    /** How often it came to its end, as the app counts. */
    private fun ends() = states().zipWithNext().count { (a, b) -> a != b && b == PlaybackStateMessage.ENDED }

    // Tracks.

    private fun sound(language: String) = PlayerBench.SOUND.buildUpon().setLanguage(language).build()

    private fun text(language: String): Format =
        Format.Builder().setSampleMimeType(MimeTypes.TEXT_VTT).setLanguage(language).build()

    /** A film with two sounds and two subtitles. Its first sound is the one that plays by itself. */
    private fun useManyTracks() {
        bench.tracks = listOf(PlayerBench.PICTURE, sound("en"), sound("fr"), text("en"), text("es"))
    }

    private val trackNews get() = bench.events.filter { it.kind == EventKindMessage.TRACKS_CHANGED }

    private fun selectedIn(event: EventMessage) = event.tracks!!.filter { it.selected }.map { it.id }

    private fun awaitSelected(vararg ids: String) =
        bench.runUntil("${ids.toList()} plays") { trackNews.lastOrNull()?.let(::selectedIn) == ids.toList() }

    /** The languages of what Media3 plays. */
    private fun playingLanguages() = bench.exo.currentTracks.groups
        .filter { it.isSelected && it.type != C.TRACK_TYPE_VIDEO }.map { it.getTrackFormat(0).language }

    @Test
    fun `the tracks are told with their ids, and a wish of the open counts from the first`() {
        useManyTracks()
        val file = SubtitleMessage(uri = "file:///film.srt", headers = emptyMap(), language = "de")
        val wishes = PlayerBench.NO_WISHES.copy(audioLanguages = listOf("fr"))
        player.open(bench.request(openId = 1, subtitles = listOf(file), preferences = wishes))
        awaitPlaying()
        assertEquals(listOf("v:0:0", "a:1:0", "a:2:0", "t:3:0", "t:4:0", "x:0"), trackNews.first().tracks!!.map { it.id })
        assertTrue("${trackNews.map(::selectedIn)}", trackNews.all { "a:1:0" !in selectedIn(it) })
        assertEquals("fr", playingLanguages().first())
        // Before the first `ready`, so that the page has them when it shows.
        val ready = bench.told.indexOfFirst { it is SnapshotMessage && it.state == PlaybackStateMessage.READY }
        assertTrue(bench.told.indexOf(trackNews.first()) in 0..<ready)
    }

    @Test
    fun `a new ExoPlayer in the middle keeps the picks, the ids, the length and the place`() {
        useManyTracks()
        bench.open(openId = 1, startMs = 10_000)
        awaitPlaying()
        player.selectTrack(TrackTypeMessage.AUDIO, "a:2:0")
        player.selectTrack(TrackTypeMessage.TEXT, "t:4:0")
        awaitSelected("v:0:0", "a:2:0", "t:4:0")
        val known = trackNews.last().tracks
        bench.runUntil("it plays on") { bench.now.playing }

        val said = bench.told.size
        rebuild()
        val at = bench.now.positionMs
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertEquals(listOf("fr", "es"), playingLanguages())
        assertEquals("nothing about them is new", known, trackNews.last().tracks)
        assertEquals(emptyList<Any>(), bench.told.drop(said).filterIsInstance<EventMessage>())
        for (snapshot in bench.told.drop(said).filterIsInstance<SnapshotMessage>()) {
            assertTrue("$snapshot", snapshot.positionMs in at..at + 2_000 && snapshot.durationMs == 60_000L)
        }
        // The ids still mean the same.
        player.selectTrack(TrackTypeMessage.AUDIO, "a:1:0")
        player.selectTrack(TrackTypeMessage.TEXT, "off")
        awaitSelected("v:0:0", "a:1:0")
    }

    @Test
    fun `a track that is picked between two ExoPlayers plays from the start of the next`() {
        useManyTracks()
        bench.open(openId = 1)
        awaitSelected("v:0:0", "a:1:0")
        awaitPlaying()
        val decoder = bench.hold()
        bench.builds.single().picture.letsGo = decoder::await
        rebuild()
        val before = trackNews.size
        player.selectTrack(TrackTypeMessage.AUDIO, "a:2:0")
        decoder.countDown()
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertEquals(listOf("fr"), playingLanguages())
        assertEquals(listOf(listOf("v:0:0", "a:2:0")), trackNews.drop(before).map(::selectedIn))
    }

    @Test
    fun `what is picked before anything is built counts as far as it can be known`() {
        useManyTracks()
        val network = bench.hold()
        bench.openNetwork = { source -> bench.networkTo(source).also { network.await() } }
        bench.open(openId = 1)
        player.selectTrack(TrackTypeMessage.TEXT, "t:4:0")
        player.selectTrack(TrackTypeMessage.AUDIO, "off")
        network.countDown()
        bench.runUntil(PlaybackStateMessage.READY)
        awaitSelected("v:0:0")
        assertEquals("no sound was ever chosen", setOf(listOf("v:0:0")), trackNews.map(::selectedIn).toSet())
        player.selectTrack(TrackTypeMessage.AUDIO, "auto")
        awaitSelected("v:0:0", "a:1:0")
    }

    @Test
    fun `a pick ends with its open, and where nothing is open it is none`() {
        useManyTracks()
        player.selectTrack(TrackTypeMessage.AUDIO, "off")
        bench.open(openId = 1)
        awaitSelected("v:0:0", "a:1:0")
        player.selectTrack(TrackTypeMessage.AUDIO, "a:2:0")
        awaitSelected("v:0:0", "a:2:0")
        bench.open(openId = 2)
        awaitPlaying(openId = 2)
        assertEquals(listOf(listOf("v:0:0", "a:1:0")), trackNews.filter { it.openId == 2L }.map(::selectedIn))
        player.stop()
        val said = bench.told.size
        player.selectTrack(TrackTypeMessage.AUDIO, "a:2:0")
        assertEquals(said, bench.told.size)
    }

    // One open after another.

    @Test
    fun `nothing of an open comes behind the next one, wherever it stood`() {
        useManyTracks()
        val moments = mapOf<String, () -> Boolean>(
            "just opened" to { true },
            "built" to { player.playback?.exo != null },
            "read" to { player.playback?.exo?.knowsSource == true },
            "ready" to { bench.now.state == PlaybackStateMessage.READY },
            "playing" to { bench.now.playing },
        )
        var openId = 0L
        for ((moment, isThere) in moments) {
            bench.open(++openId)
            bench.runUntil("it is $moment") { bench.now.openId == openId && isThere() }
            // All of this is still on its way when the next one comes.
            player.selectTrack(TrackTypeMessage.AUDIO, "a:2:0")
            player.seekTo(seekId = openId, positionMs = 20_000, keyframe = false)
            player.setRate(1.0 + openId / 10.0)
            val said = bench.told.size
            bench.open(++openId)
            awaitPlaying(openId)
            val of = bench.told.drop(said).map { (it as? SnapshotMessage)?.openId ?: (it as EventMessage).openId }
            assertEquals(moment, setOf(openId), of.toSet())
            assertEquals(moment, PlaybackStateMessage.OPENING, (bench.told[said] as SnapshotMessage).state)
            assertTrue(moment, bench.now.positionMs < 10_000)
        }
    }

    @Test
    fun `after a failure each call is still answered, and nothing starts by it`() {
        bench.open(openId = 1, startMs = 10_000)
        awaitPlaying()
        bench.failForGood(IllegalStateException("broken"))
        val at = bench.now.positionMs
        assertTrue("its place can still be saved: $at", at in 10_000..15_000)
        player.seekTo(seekId = 4, positionMs = 50_000, keyframe = false)
        player.setVolume(0.3)
        player.pause()
        player.selectTrack(TrackTypeMessage.AUDIO, "off")
        player.seekToLiveEdge()
        bench.now.run {
            assertEquals(listOf(1L, 4L, at, 0.3), listOf(openId, seekId, positionMs, volume))
            assertEquals(PlaybackStateMessage.FAILED, state)
        }
        assertEquals(2, bench.builds.size)
        player.stop()
        assertEquals(PlaybackStateMessage.IDLE, bench.now.state)
        assertEquals(listOf(4L, 0L), listOf(bench.now.seekId, bench.now.positionMs))
    }

    // What the app does by itself: it goes on to the next episode at the end, and shows the picture at `ready`.

    @Test
    fun `it ends once, whatever is done at the end`() {
        useManyTracks()
        bench.playShortFilm(lengthMs = 600)
        bench.open(openId = 1)
        awaitPlaying()
        rebuild()
        bench.runUntil(PlaybackStateMessage.ENDED)
        assertEquals(1, ends())
        player.selectTrack(TrackTypeMessage.AUDIO, "a:2:0")
        awaitSelected("v:0:0", "a:2:0")
        player.pause()
        player.play()
        player.setRate(2.0)
        rebuild()
        bench.pass(3_000)
        assertEquals(PlaybackStateMessage.ENDED, bench.now.state)
        assertEquals(1, ends())
    }

    @Test
    fun `where there is a view, ready waits for the picture`() {
        SkyPlayerView(bench.context, player.screen)
        bench.open(openId = 1)
        bench.runUntil("Media3 is ready") { player.playback?.exo?.playbackState == Player.STATE_READY }
        bench.idle()
        assertEquals(PlaybackStateMessage.OPENING, bench.now.state)
        // It has nothing to draw on and never will. The app may not wait for ever.
        bench.runUntil(PlaybackStateMessage.READY)
    }

    // A channel.

    /** Its window is a minute long, and one goes live at 40 s. */
    private fun openChannel(startMs: Long? = null) {
        bench.timeline = window(movedMs = 0)
        bench.open(openId = 1, startMs = startMs, isLocal = false)
    }

    @Test
    fun `in a window that slides, a place stays the same place for seeks, reports and a new ExoPlayer`() {
        openChannel()
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 40_000..41_000 && bench.now.atLiveEdge)
        player.seekTo(seekId = 1, positionMs = 10_000, keyframe = false)
        awaitPlaying()
        assertFalse("${bench.now}", bench.now.atLiveEdge)

        bench.builds.single().source.setNewSourceInfo(window(movedMs = 4_000))
        bench.runUntil("the window has moved") { bench.now.seekableStartMs == 4_000L }
        assertTrue("Media3 at ${bench.exo.currentPosition}", bench.exo.currentPosition in 6_000..8_000)
        assertTrue("${bench.now}", bench.now.positionMs in 10_000..12_000)

        player.seekTo(seekId = 2, positionMs = 30_000, keyframe = false)
        assertEquals(26_000L, bench.exo.currentPosition)
        assertEquals(30_000L, bench.now.positionMs)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 30_000..31_000)

        bench.timeline = window(movedMs = 4_000)
        rebuild()
        val at = bench.now.positionMs
        val said = bench.snapshots.size
        assertTrue("$at", at in 30_000..32_000)
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertTrue("Media3 at ${bench.exo.currentPosition}", bench.exo.currentPosition in at - 4_000..at - 2_000)
        // Without times, how far the new window is on is known by the clock, and that has gone on meanwhile.
        assertTrue(bench.snapshots.drop(said).all { it.positionMs in at..at + 3_000 })
    }

    @Test
    fun `going live is a seek, whose target shows when it is there`() {
        openChannel()
        awaitPlaying()
        player.seekTo(seekId = 1, positionMs = 10_000, keyframe = false)
        awaitPlaying()
        val said = bench.snapshots.size
        player.seekToLiveEdge()
        assertEquals(PlaybackStateMessage.BUFFERING, bench.now.state)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 40_000..42_000 && bench.now.atLiveEdge)
        val onItsWay = bench.snapshots.drop(said).takeWhile { it.state == PlaybackStateMessage.BUFFERING }
        assertTrue("$onItsWay", onItsWay.all { it.positionMs in 10_000..11_000 })
        assertEquals(1, states().distinct().count { it == PlaybackStateMessage.OPENING })
    }

    @Test
    fun `going live before anything is built starts there`() {
        openChannel(startMs = 5_000)
        player.seekToLiveEdge()
        assertEquals(PlaybackStateMessage.OPENING, bench.now.state)
        awaitPlaying()
        assertTrue("${bench.now}", bench.now.positionMs in 40_000..41_000)
    }

    @Test
    fun `where nothing can be sought, going live does nothing`() {
        player.seekToLiveEdge()
        assertEquals(emptyList<Any>(), bench.told)
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        bench.open(openId = 1)
        bench.runUntil("it has played a while") { bench.now.playing && bench.exo.currentPosition > 200 }
        val said = bench.told.size
        player.seekToLiveEdge()
        assertEquals(said, bench.told.size)
        assertTrue(bench.exo.currentPosition > 200)
    }
}
