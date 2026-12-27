package dev.akash.skyplayer

import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.test.utils.FakeRenderer
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.OPENING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** When it is `ready` and when it plays, with a real ExoPlayer and Media3's own renderer for pictures. */
@RunWith(RobolectricTestRunner::class)
internal class PictureTest {
    @get:Rule
    val player = RealPlayer()

    private val heard = Heard { player.nowMs }
    private val around = Surroundings()
    private lateinit var exo: ExoPlayer
    private lateinit var reports: Reports
    private var openId = 0L
    private var seekId = 0L

    /**
     * When the main thread last heard of a picture on the view, and of Media3 being ready. Zero is not yet:
     * not since the last open, seek or new view.
     */
    private var drawnAtMs = 0L
    private var media3AtMs = 0L

    private fun open(
        media: MediaSource = mediaOf(120_000),
        startMs: Long = 0,
        plays: Boolean = true,
        hasSurface: Boolean = true,
    ) {
        around.plays = plays
        drawnAtMs = 0
        media3AtMs = 0
        exo = player.build()
        exo.addListener(object : Player.Listener {
            override fun onRenderedFirstFrame() {
                drawnAtMs = player.nowMs
            }

            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_READY) media3AtMs = player.nowMs
            }
        })
        reports = Reports(++openId, Opened(isLocal = false, isLiveHint = null), startMs, seekId, heard, around, LooperClock())
        reports.follow(exo)
        if (hasSurface) exo.setVideoSurface(newSurface())
        exo.playWhenReady = plays
        exo.setMediaSource(media, startMs)
        exo.prepare()
        reports.tell()
    }

    private fun seek(targetMs: Long) {
        drawnAtMs = 0
        media3AtMs = 0
        exo.seekTo(targetMs)
        reports.seeking(++seekId, targetMs)
    }

    /** Runs until it is ready, and tells when that was. */
    private fun awaitReady(): Long {
        var at = 0L
        player.runUntil("it is ready") {
            val index = heard.snapshots.indexOfFirst { it.openId == openId && it.seekId == seekId && it.state == READY }
            if (index >= 0) at = heard.times[index]
            index >= 0
        }
        return at
    }

    /** It was ready at [atMs], and that is when both Media3 was and a new picture was there. */
    private fun assertReadyWithPicture(what: String, atMs: Long) {
        assertTrue("$what: no picture came", drawnAtMs > 0)
        assertEquals(what, maxOf(drawnAtMs, media3AtMs), atMs)
    }

    /** It was ready as soon as Media3 was, and [moreMs]. */
    private fun assertReadyWithMedia3(moreMs: Long = 0) {
        val atMs = awaitReady()
        assertEquals(moreMs, atMs - media3AtMs)
    }

    @Test
    fun `a film is ready with its first picture`() {
        for (plays in listOf(true, false)) {
            for (startMs in listOf(0L, 61_300L)) {
                open(startMs = startMs, plays = plays)
                assertReadyWithPicture("plays: $plays, from $startMs", awaitReady())
                assertEquals(startMs, heard.snapshots.first { it.openId == openId && it.state == READY }.positionMs)
            }
        }
    }

    @Test
    fun `a seek is over with the picture of the new place`() {
        for (plays in listOf(true, false)) {
            open(startMs = 60_000, plays = plays)
            awaitReady()
            player.run(300)
            // In what is there, behind it, far off, and a picture further.
            for (targetMs in listOf(65_000L, 90_000L, 5_000L, 5_050L)) {
                seek(targetMs)
                assertReadyWithPicture("plays: $plays, to $targetMs", awaitReady())
                assertTrue("to $targetMs: ${heard.now}", heard.now.positionMs in targetMs..targetMs + 1_000)
                player.run(300)
            }
        }
    }

    @Test
    fun `a seek to where it stands brings no picture, and is over at once`() {
        open(startMs = 60_000, plays = false)
        awaitReady()
        player.run(300)
        val from = player.nowMs
        seek(60_000)
        assertTrue("${awaitReady() - from} ms", awaitReady() - from < 500)
        assertEquals("Media3 drew one after all", 0, drawnAtMs)
        assertEquals(60_000, heard.now.positionMs)
    }

    @Test
    fun `nor does one back to the keyframe that it stands on`() {
        open(startMs = 60_000, plays = false)
        awaitReady()
        exo.setSeekParameters(SeekParameters.CLOSEST_SYNC)
        val from = player.nowMs
        seek(60_000 + KEYFRAME_MS / 2)
        val at = awaitReady()
        assertTrue("${at - from} ms", at - from < 500)
        assertEquals(60_000, heard.now.positionMs)

        // The next one does.
        seek(60_000 + KEYFRAME_MS * 3 / 2)
        assertReadyWithPicture("to the next keyframe", awaitReady())
        assertEquals(60_000 + KEYFRAME_MS, heard.now.positionMs)
    }

    @Test
    fun `of several seeks in a row the last is over with its picture`() {
        open(startMs = 60_000)
        awaitReady()
        val firstSeek = heard.snapshots.size
        for (targetMs in listOf(70_000L, 20_000L, 80_000L, 30_000L)) {
            seek(targetMs)
            player.run(7)
        }
        assertReadyWithPicture("the last", awaitReady())
        val positions = heard.snapshots.drop(firstSeek).filter { it.state != READY }.map { it.positionMs }.distinct()
        assertEquals(listOf(70_000L, 20_000L, 80_000L, 30_000L), positions)
        assertTrue("${heard.now}", heard.now.positionMs in 30_000..31_000)
    }

    @Test
    fun `two seeks to one keyframe are over with the picture that the first one brought`() {
        val sound = HeldSound()
        player.sound = { _, _ -> sound }
        open()
        awaitReady()
        exo.setSeekParameters(SeekParameters.CLOSEST_SYNC)
        // The picture comes at once, and the sound takes its time.
        sound.isThere = false
        for (part in listOf(4, 2)) {
            seek(60_000 + KEYFRAME_MS / part)
            player.run(600)
        }
        assertEquals("Media3 drew one for the second after all", 0, drawnAtMs)
        assertEquals(BUFFERING, heard.now.state)
        sound.isThere = true
        assertReadyWithMedia3()
        assertEquals(60_000, heard.snapshots.first { it.seekId == seekId && it.state == READY }.positionMs)
    }

    private class HeldSound : FakeRenderer(C.TRACK_TYPE_AUDIO) {
        @Volatile
        var isThere = true

        override fun isReady() = isThere && super.isReady()
    }

    @Test
    fun `it stays ready when its view goes and another comes`() {
        open()
        awaitReady()
        player.run(500)
        val before = heard.snapshots.size
        exo.clearVideoSurface()
        around.hasView = false
        reports.tell()
        player.run(1_000)
        exo.setVideoSurface(newSurface())
        around.hasView = true
        reports.tell()
        player.run(1_000)
        assertEquals(setOf(READY), heard.snapshots.drop(before).map { it.state }.toSet())
        assertEquals("a second, a message", 2.0, (heard.snapshots.size - before).toDouble(), 1.0)
    }

    @Test
    fun `without a view a seek is over with the sound`() {
        open()
        awaitReady()
        exo.clearVideoSurface()
        around.hasView = false
        seek(90_000)
        assertReadyWithMedia3()
    }

    @Test
    fun `a view that has yet to get its surface is waited for`() {
        open(hasSurface = false)
        player.runUntil("Media3 is ready") { exo.playbackState == Player.STATE_READY }
        player.run(1_000)
        assertEquals(OPENING, heard.now.state)
        exo.setVideoSurface(newSurface())
        assertReadyWithPicture("the surface came", awaitReady())
    }

    @Test
    fun `but not longer than two seconds`() {
        open(hasSurface = false)
        assertReadyWithMedia3(moreMs = 2_000)
    }

    @Test
    fun `behind the last picture it is ready with the sound, two seconds later`() {
        open(mediaOf(lengthMs = 120_000, pictureMs = 60_000), startMs = 50_000)
        awaitReady()
        seek(90_000)
        assertReadyWithMedia3(moreMs = 2_000)
    }

    @Test
    fun `with the picture switched off it is ready with the sound, and stays so when it comes back`() {
        fun picture(isOn: Boolean) {
            exo.trackSelectionParameters = exo.trackSelectionParameters.buildUpon()
                .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, !isOn)
                .build()
        }
        open()
        awaitReady()
        picture(isOn = false)
        player.run(300)
        seek(90_000)
        assertReadyWithMedia3()

        val before = heard.snapshots.size
        picture(isOn = true)
        player.runUntil("there is a picture again") { drawnAtMs > 0 }
        player.run(1_000)
        val states = heard.snapshots.drop(before).map { it.state }.toSet()
        assertTrue("$states", states.isEmpty() || states == setOf(READY))
    }

    @Test
    fun `only sound is ready with the sound`() {
        open(mediaOf(120_000, formats = listOf(SOUND)))
        assertReadyWithMedia3()
    }

    @Test
    fun `while the sound has yet to start it doesn't say that it plays, and its clock never goes back`() {
        player.sound = { _, _ -> LateSound(lateMs = 400) }
        open()
        awaitReady()
        player.run(200)
        assertEquals("the sound isn't on yet", listOf(false, 0L), heard.now.run { listOf(playing, positionMs) })
        player.runUntil("it plays") { heard.now.playing }
        player.run(1_500)
        exo.pause()
        player.run(300)
        exo.play()
        player.run(1_500)
        seek(60_000)
        player.run(2_000)
        assertTrue("${heard.now}", heard.now.playing)
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 30)
        assertTrue("on by ${heard.setOnMs} ms", heard.setOnMs <= 200)
        assertTrue("Dart is at ${heard.positionMs}, it at ${exo.currentPosition}", heard.isAt(exo.currentPosition))
    }

    @Test
    fun `where the data has run out it waits, and its clock stands where the film does`() {
        open(mediaOf(lengthMs = 120_000, arrivedMs = 3_000))
        awaitReady()
        player.runUntil("the data has run out") { heard.now.state == BUFFERING }
        player.run(1_000)
        assertEquals(listOf(OPENING, READY, BUFFERING), heard.snapshots.map { it.state }.distinct())
        assertEquals(listOf(false, false, exo.currentPosition), heard.now.run { listOf(playing, paused, positionMs) })
        assertTrue("back by ${heard.setBackMs} ms", heard.setBackMs <= 30)
    }
}
