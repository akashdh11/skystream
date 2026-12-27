package dev.akash.skyplayer

import android.os.Handler
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.DrmInitData
import androidx.media3.common.DrmInitData.SchemeData
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException.ERROR_CODE_AUDIO_TRACK_WRITE_FAILED
import androidx.media3.common.PlaybackException.ERROR_CODE_DECODER_INIT_FAILED
import androidx.media3.common.PlaybackException.ERROR_CODE_DECODING_FAILED
import androidx.media3.common.PlaybackException.ERROR_CODE_DRM_SYSTEM_ERROR
import androidx.media3.common.PlaybackException.ERROR_CODE_TIMEOUT
import androidx.media3.common.util.Clock
import androidx.media3.common.util.StuckPlayerException
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.AudioSink.AudioTrackConfig
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecRenderer.DecoderInitializationException
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import dev.akash.skyplayer.FakePicture.Flow
import dev.akash.skyplayer.PlayerBench.Companion.PICTURE
import dev.akash.skyplayer.PlayerBench.Companion.SOUND
import dev.akash.skyplayer.buffer.Show
import dev.akash.skyplayer.buffer.ShowSource
import dev.akash.skyplayer.decode.Place
import dev.akash.skyplayer.decode.optionsWith
import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SnapshotMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What the player does when a decoder fails, isn't to be had, or turns out to be the wrong one. */
@RunWith(RobolectricTestRunner::class)
internal class DecodingTest {
    @get:Rule
    val bench = PlayerBench()
    private val player = bench.player

    /** The ExoPlayer that was built last, by what it is built from. */
    private val build get() = bench.builds.last()
    private val plan get() = build.needs.plan
    private val failures get() = bench.events.filter { it.kind == EventKindMessage.FAILED }

    @After
    fun `no failure ends in silence, and none is final twice`() = bench.assertFailuresEndWell()

    private fun play(openId: Long = 1, startMs: Long? = null) {
        bench.open(openId, startMs)
        bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }
    }

    /** Waits until the [number]th ExoPlayer of all plays. */
    private fun playsAgain(number: Int) = bench.runUntil("number $number plays") {
        assertTrue("one too many", bench.builds.size <= number)
        bench.builds.size == number && bench.now.playing
    }

    private fun failure(
        format: Format,
        code: Int = ERROR_CODE_DECODING_FAILED,
        renderer: String = "MediaCodecRenderer",
        cause: Exception = IllegalStateException("https://host.test/secret"),
        support: Int = C.FORMAT_HANDLED,
    ) = ExoPlaybackException.createForRenderer(cause, renderer, 0, format, support, null, false, code)

    private val busy = failure(PICTURE, ERROR_CODE_DECODER_INIT_FAILED)

    /** Waits until it has told of a failure that it helps itself out of, and the ExoPlayer has let go. */
    private fun failsForNow() {
        val number = bench.builds.size
        val known = failures.size
        bench.runUntil("it fails for now") { failures.size > known }
        assertEquals(true, failures.last().recoverable)
        bench.idleUntil("number $number has let go") { "$number has let go" in bench.happened }
    }

    /** What was told since then, where nothing may have jumped. */
    private fun assertNothingJumped(before: SnapshotMessage, since: Int) {
        val told = bench.told.drop(since).filterIsInstance<SnapshotMessage>()
        assertTrue(told.isNotEmpty())
        for (it in told) {
            val places = before.positionMs - 300..before.positionMs + 10_000
            assertTrue("${it.positionMs} after ${before.positionMs}", it.positionMs in places)
            assertEquals(before.durationMs, it.durationMs)
            assertEquals(before.volume, it.volume, 0.0)
            assertEquals(before.rate, it.rate, 0.0)
            assertEquals(before.videoWidth, it.videoWidth)
            assertFalse(it.paused)
            assertTrue("$it", it.state == PlaybackStateMessage.READY || it.state == PlaybackStateMessage.BUFFERING)
        }
    }

    // A decoder that fails.

    @Test
    fun `a sound decoder that fails gives way to FFmpeg's, at the same place`() {
        play(startMs = 20_000)
        player.setVolume(1.7)
        player.setRate(1.5)
        bench.runUntil("it is 2 s further") { bench.now.positionMs >= 22_000 }
        val before = bench.now
        val since = bench.told.size
        build.sound.error = failure(SOUND)
        playsAgain(number = 2)

        assertEquals(Place.BEFORE, plan.sound)
        assertNothingJumped(before, since)
        assertEquals(1.7f, build.parts.renderers.boost.gain)
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
        val failed = failures.single()
        assertEquals(FailureKindMessage.DECODER to true, failed.failureKind to failed.recoverable)
        assertTrue(failed.message, "audio/mp4a-latm" in failed.message!!)
        assertFalse(failed.message, "host" in failed.message!!)
        val last = bench.told[bench.told.indexOf(failed) - 1] as SnapshotMessage
        assertEquals("the snapshot comes first", PlaybackStateMessage.BUFFERING, last.state)
    }

    @Test
    fun `a decoder that refuses the next surface gives way to one that is made for it`() {
        play(startMs = 10_000)
        bench.builds.single().picture.changesSurface = {
            // As it comes out of the device.
            throw IllegalArgumentException("The surface has been released").apply {
                stackTrace = arrayOf(StackTraceElement("android.media.MediaCodec", "native_setSurface", null, -1))
            }
        }
        bench.exo.setVideoSurface(newSurface())
        bench.runUntil("it plays again") { bench.builds.size == 2 && bench.now.playing }
        assertEquals("A decoder has broken off (error 1004)" to true, failures.single().run { message to recoverable })
        assertTrue("${bench.now}", bench.now.positionMs in 10_000..12_000)
    }

    @Test
    fun `a decoder that hangs in the middle gives its place to a new ExoPlayer once, and then the film fails`() {
        player.open(bench.request(openId = 1, startMs = 20_000, maxBytes = 64_000_000))
        bench.runUntil("it plays") { bench.now.playing }
        val decoders = List(2) { bench.hold() }
        val hung = bench.exo.playbackLooper
        fun budget() = player.stats().extra.getValue("budget").removeSuffix(" MiB").toDouble()
        val whole = budget()
        Handler(hung).post(decoders[0]::await)
        bench.pass(15_000)
        assertEquals("the lost one keeps its buffer", whole / 2, budget(), 0.1)
        assertEquals(HANGS, failures.single().run { Triple(failureKind, recoverable, message) })
        playsAgain(number = 2)
        // Media3 saw the clock stand still at the same time, and would have blamed the sound.
        assertTrue(plan.encodedSound)
        assertNotSame(hung, bench.exo.playbackLooper)
        assertTrue("it is back at ${bench.now.positionMs}", bench.now.positionMs in 20_000..40_000)

        val second = bench.exo.playbackLooper
        Handler(second).post(decoders[1]::await)
        bench.pass(15_000)
        assertEquals(HANGS.copy(second = false), failures.last().run { Triple(failureKind, recoverable, message) })
        assertEquals(PlaybackStateMessage.FAILED, bench.now.state)
        assertEquals("nobody builds a third", 2, bench.builds.size)

        fun next(openId: Long): Double {
            player.open(bench.request(openId, maxBytes = 64_000_000))
            bench.runUntil("$openId plays") { bench.now.openId == openId && bench.now.playing }
            return budget()
        }
        assertEquals("both are still there beside the next mirror", whole / 2, next(openId = 2), 0.1)
        decoders.forEach { it.countDown() }
        for (looper in listOf(hung, second)) looper.thread.join(10_000)
        assertEquals("they have let go after all", whole, next(openId = 3), 0.1)
    }

    @Test
    fun `one that is only slow is stopped by Media3's clock in mid-film, and the sound has no part in it`() {
        play(startMs = 20_000)
        bench.tools.threads.stepsOf = { SystemClock.uptimeMillis() }
        Handler(bench.exo.playbackLooper).post(bench.hold()::await)
        bench.pass(27_000)
        assertEquals(HANGS, failures.single().run { Triple(failureKind, recoverable, message) })
        playsAgain(number = 2)
        assertTrue(plan.encodedSound)
    }

    @Test
    fun `a decoder that hangs before the film plays gives its place to a new ExoPlayer, too`() {
        val decoder = bench.hold()
        bench.prepare = {
            if (bench.builds.isEmpty()) it.picture.getsDecoder = {
                bench.happened += "it hangs"
                decoder.await()
            }
        }
        bench.open(1, startMs = 20_000)
        bench.runUntil("it hangs") { "it hangs" in bench.happened }
        bench.pass(15_000)
        assertEquals(HANGS, failures.single().run { Triple(failureKind, recoverable, message) })
        playsAgain(number = 2)
        assertTrue("it begins at ${bench.now.positionMs}", bench.now.positionMs in 20_000..40_000)
    }

    @Test
    fun `a decoder that breaks off in a stream with a key fails about the key, and FFmpeg isn't tried`() {
        play()
        build.picture.error = failure(PICTURE.buildUpon().setCryptoType(C.CRYPTO_TYPE_FRAMEWORK).build())
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(FailureKindMessage.DRM to false, failures.single().let { it.failureKind to it.recoverable })
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `a decoder that fails for a moment, where FFmpeg can't step in, plays on with a new one`() {
        bench.tracks = listOf(uhd, SOUND)
        play(startMs = 20_000)
        build.picture.error = failure(uhd)
        playsAgain(number = 2)
        assertEquals(Place.BEHIND, plan.picture)
        assertTrue("it is back at ${bench.now.positionMs}", bench.now.positionMs in 20_000..40_000)
        assertEquals(listOf(FailureKindMessage.DECODER to true), failures.map { it.failureKind to it.recoverable })

        // At the same place again: it is the film, or the device.
        build.picture.error = failure(uhd)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(FailureKindMessage.DECODER to false, failures.last().let { it.failureKind to it.recoverable })
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `a picture that is more than the device says it can take fails at once`() {
        bench.tracks = listOf(uhd, SOUND)
        play()
        build.picture.error = failure(uhd, support = C.FORMAT_EXCEEDS_CAPABILITIES)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `where the film would begin at its start again it fails at once, for another source goes on at the place`() {
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        bench.tracks = listOf(uhd, SOUND)
        play()
        bench.runUntil("it is well on its way") { bench.now.playing && bench.exo.currentPosition > 1_500 }
        build.picture.error = failure(uhd)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `when nothing is left to try, it fails and names the codec`() {
        play()
        build.sound.error = failure(SOUND)
        playsAgain(number = 2)
        build.sound.error = failure(SOUND, renderer = "FfmpegAudioRenderer")
        bench.runUntil(PlaybackStateMessage.FAILED)
        val failed = failures.last()
        assertEquals(FailureKindMessage.DECODER to false, failed.failureKind to failed.recoverable)
        assertTrue(failed.message, "audio/mp4a-latm" in failed.message!!)
        assertFalse(failed.message, "host" in failed.message!!)
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `whoever builds anew, what was tried counts for the whole open, and not for the next`() {
        play()
        build.sound.error = failure(SOUND)
        playsAgain(number = 2)
        player.playback!!.rebuild()
        playsAgain(number = 3)
        assertEquals(Place.BEFORE, plan.sound)
        build.picture.error = failure(PICTURE)
        playsAgain(number = 4)
        assertEquals("FFmpeg has had its turn", Place.BEHIND, plan.picture)
        build.picture.error = failure(PICTURE)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals("the device's gets one more start", 4, bench.builds.size)

        play(openId = 2)
        assertEquals(Place.BEHIND, plan.sound)
        build.picture.error = failure(PICTURE)
        playsAgain(number = 6)
        assertEquals(Place.BEFORE, plan.picture)
    }

    @Test
    fun `an error that isn't about decoding gets one new start, and then it ends the film`() {
        play()
        bench.failForGood(ExoPlaybackException.createForUnexpected(IllegalStateException("https://host.test/secret")))
        assertEquals(FailureKindMessage.UNKNOWN to false, failures.single().let { it.failureKind to it.recoverable })
        assertEquals(2, bench.builds.size)
    }

    // What the viewer has picked.

    /** A film in two qualities, with two sounds. */
    private fun playTwoOfEach() {
        bench.tracks = listOf(PICTURE, uhd, SOUND, SOUND.buildUpon().setLanguage("fr").build())
        play()
    }

    private val uhd = PICTURE.buildUpon().setWidth(3840).setHeight(2160).build()

    /** The pictures and sounds that Dart was told of last as those that play. */
    private val told get() = bench.events.last { it.kind == EventKindMessage.TRACKS_CHANGED }.tracks!!
        .filter { it.selected }.map { it.id }

    private fun picks(type: TrackTypeMessage, id: String) {
        player.selectTrack(type, id)
        bench.runUntil("$id plays") { id in told && bench.now.playing }
    }

    @Test
    fun `a quality that the viewer has picked and nobody can decode goes back to the one before it`() {
        playTwoOfEach()
        val before = told
        picks(TrackTypeMessage.VIDEO, "v:1:0")
        val at = bench.now.positionMs
        build.picture.error = failure(uhd, support = C.FORMAT_EXCEEDS_CAPABILITIES)
        playsAgain(number = 2)
        bench.runUntil("the tracks are told again") { told == before }
        assertEquals(listOf(FailureKindMessage.DECODER to true), failures.map { it.failureKind to it.recoverable })
        assertTrue("${bench.now}", bench.now.positionMs in at - 300..at + 5_000)
        assertEquals("the plan of the open", Place.BEHIND, plan.picture)

        // Now nothing is picked any more. FFmpeg may try, and then it is over.
        build.picture.error = failure(PICTURE)
        playsAgain(number = 3)
        assertEquals(before, told)
        build.picture.error = failure(PICTURE, renderer = "FfmpegVideoRenderer")
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(listOf(true, true, false), failures.map { it.recoverable })
        assertEquals(3, bench.builds.size)
    }

    @Test
    fun `one that the device says it can decode gets another start first`() {
        playTwoOfEach()
        val before = told
        picks(TrackTypeMessage.VIDEO, "v:1:0")
        build.picture.error = failure(uhd)
        playsAgain(number = 2)
        assertTrue("$told", "v:1:0" in told)
        build.picture.error = failure(uhd)
        playsAgain(number = 3)
        bench.runUntil("the tracks are told again") { told == before }
        assertEquals(listOf(true, true), failures.map { it.recoverable })
    }

    @Test
    fun `so does a sound, once FFmpeg has tried it, and the decoders are as before`() {
        playTwoOfEach()
        val before = told
        picks(TrackTypeMessage.AUDIO, "a:3:0")
        build.sound.error = failure(SOUND)
        playsAgain(number = 2)
        assertTrue("$told", "a:3:0" in told)
        assertEquals(Place.BEFORE, plan.sound)
        build.sound.error = failure(SOUND, renderer = "FfmpegAudioRenderer")
        playsAgain(number = 3)
        bench.runUntil("the tracks are told again") { told == before }
        assertEquals(Place.BEHIND, plan.sound)
        assertEquals(listOf(true, true), failures.map { it.recoverable })
    }

    @Test
    fun `a sound whose key is missing goes back to the one before it, and without a pick it is over`() {
        val noKey = { failure(SOUND, ERROR_CODE_DRM_SYSTEM_ERROR) }
        playTwoOfEach()
        val before = told
        picks(TrackTypeMessage.AUDIO, "a:3:0")
        build.sound.error = noKey()
        playsAgain(number = 2)
        bench.runUntil("the tracks are told again") { told == before }
        assertEquals(listOf(FailureKindMessage.DRM to true), failures.map { it.failureKind to it.recoverable })

        build.sound.error = noKey()
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(FailureKindMessage.DRM to false, failures.last().let { it.failureKind to it.recoverable })
        assertEquals(2, bench.builds.size)
    }

    // One that isn't to be had.

    @Test
    fun `a decoder that can't be had is asked for again, half a second later`() {
        play()
        val first = plan
        build.picture.error = busy
        failsForNow()
        // The clock was less than 20 ms further when the failure was seen.
        bench.pass(470)
        assertEquals(1, bench.builds.size)
        playsAgain(number = 2)
        assertEquals(first.picture to first.sound, plan.picture to plan.sound)
        assertEquals(first.encodedSound, plan.encodedSound)
    }

    @Test
    fun `a stop within that time is the end of it`() {
        play()
        build.picture.error = busy
        failsForNow()
        player.stop()
        bench.runUntil("no thread is left") { bench.threads.isEmpty() }
        val told = bench.told.size
        bench.pass(5_000)
        assertEquals(1, bench.builds.size)
        assertEquals(told, bench.told.size)
        assertEquals(0, bench.openNetworks)
        assertTrue(bench.isMainIdle)
    }

    @Test
    fun `a pause and a seek within that time hold`() {
        play()
        build.picture.error = busy
        failsForNow()
        player.pause()
        player.seekTo(seekId = 7, positionMs = 30_000, keyframe = false)
        bench.runUntil("it is ready again") { bench.builds.size == 2 && bench.now.state == PlaybackStateMessage.READY }
        assertTrue(bench.now.paused)
        assertFalse(bench.exo.playWhenReady)
        assertEquals(30_000.0, bench.now.positionMs.toDouble(), 100.0)
    }

    @Test
    fun `an open within that time takes its place, and waits for nothing`() {
        play()
        build.picture.error = busy
        failsForNow()
        bench.open(openId = 2)
        bench.idleUntil("the second is built") { bench.builds.size == 2 }
        playsAgain(number = 2)
        bench.pass(1_000)
        assertEquals(2, bench.builds.size)
        build.picture.error = busy
        failsForNow()
        assertEquals("the second has a try of its own", listOf(1L, 2L), failures.map { it.openId })
    }

    @Test
    fun `after a minute it is asked for once more, before that FFmpeg gets its turn`() {
        for (waits in listOf(false, true)) {
            val built = bench.builds.size
            play(openId = built + 1L)
            build.picture.error = busy
            playsAgain(number = built + 2)
            assertEquals(Place.BEHIND, plan.picture)
            // The time counts from the first picture on. The film stands still meanwhile, or it would end.
            build.picture.listener.onRenderedFirstFrame(Any(), 0)
            player.pause()
            bench.runUntil("the player knows") { !bench.exo.isPlaying && bench.isMainIdleNow }
            if (waits) bench.pass(61_000)
            build.picture.error = busy
            player.play()
            playsAgain(number = built + 3)
            assertEquals(if (waits) Place.BEHIND else Place.BEFORE, plan.picture)
        }
    }

    private val taken = DecoderInitializationException(
        PICTURE, IllegalStateException(), /* secureDecoderRequired= */ false,
        MediaCodecInfo.newInstance(
            "c2.box.avc.decoder", MimeTypes.VIDEO_H264, MimeTypes.VIDEO_H264, /* capabilities= */ null,
            /* hardwareAccelerated= */ true, /* softwareOnly= */ false, /* vendor= */ true, false, false,
        ),
    )

    /** What Media3 tells when it has opened the device's next decoder instead. */
    private fun softwareStepsIn() = build.picture.listener.run {
        onVideoCodecError(taken)
        onVideoDecoderInitialized("c2.android.avc.decoder", 0, 0)
    }

    @Test
    fun `where a slow decoder has stepped in, the fast one is asked for once more`() {
        play()
        softwareStepsIn()
        bench.idleUntil("it has let go") { "1 has let go" in bench.happened }
        bench.pass(490)
        assertEquals(1, bench.builds.size)
        playsAgain(number = 2)
        assertEquals(Place.BEHIND, plan.picture)

        softwareStepsIn()
        bench.runUntil("it is 2 s further") { bench.now.positionMs >= 3_000 }
        assertEquals("the film goes on with what it has", 2, bench.builds.size)
        assertEquals("the film has never failed", emptyList<Any>(), failures)
    }

    @Test
    fun `a slow decoder that was the first choice stays`() {
        play()
        build.picture.listener.onVideoDecoderInitialized("c2.android.avc.decoder", 0, 0)
        // An error while it decodes is no sign either.
        build.picture.listener.onVideoCodecError(IllegalStateException())
        build.picture.listener.onVideoDecoderInitialized("c2.android.avc.decoder", 0, 0)
        bench.runUntil("it is 2 s further") { bench.now.positionMs >= 2_000 }
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `a clock that stands still gets one new start, with the plainest sound`() {
        val stuck = StuckPlayerException(StuckPlayerException.STUCK_PLAYING_NO_PROGRESS, 10_000)
        play()
        assertTrue(plan.encodedSound)
        build.picture.error = ExoPlaybackException.createForUnexpected(stuck, ERROR_CODE_TIMEOUT)
        playsAgain(number = 2)
        assertFalse(plan.encodedSound)
        build.picture.error = ExoPlaybackException.createForUnexpected(stuck, ERROR_CODE_TIMEOUT)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(2, bench.builds.size)
    }

    // One that gives nothing back.

    /** Opens a film whose first decoder has begun with [picture] and never has anything to show. */
    private fun waitInVain(picture: Format = PICTURE) {
        bench.prepare = { if (bench.builds.isEmpty()) it.picture.isSilent = true }
        bench.open(1)
        bench.runUntil("there is enough to decode") { bench.now.bufferedMs > 10_000 }
        bench.speed = 10
        build.picture.listener.onVideoInputFormatChanged(picture, null)
        build.picture.listener.onVideoDecoderInitialized("c2.box.avc.decoder", 0, 0)
    }

    private fun letPass(ms: Long) {
        val endMs = SystemClock.elapsedRealtime() + ms
        bench.runUntil("$ms ms are over") { SystemClock.elapsedRealtime() >= endMs }
    }

    @Test
    fun `a decoder that takes everything and gives no picture back is left for FFmpeg`() {
        waitInVain()
        letPass(6_000)
        assertEquals("one may be slow", 1, bench.builds.size)
        playsAgain(number = 2)
        assertEquals(Place.BEFORE, plan.picture)
        assertEquals(listOf(FailureKindMessage.DECODER to true), failures.map { it.failureKind to it.recoverable })
    }

    @Test
    fun `one that is on its way to a far place isn't`() {
        waitInVain()
        repeat(15) {
            build.picture.counters.skippedOutputBufferCount++
            letPass(1_000)
        }
        assertEquals(1, bench.builds.size)
        assertEquals(PlaybackStateMessage.OPENING, bench.now.state)
    }

    /** Opens a film with all of its pictures but those of the first [blind] seconds. It loads at twice its speed. */
    private fun openShow(blind: Int, seconds: Int = 60, isSeekable: Boolean = true) {
        val film = Show(
            seconds, megabits = 8.0, pictures = 0, sounds = 0, link = 16.0, latencyMs = 0, blind = blind,
            isSeekable = isSeekable,
        )
        bench.speed = 10
        bench.newParts = { needs ->
            val parts = bench.newBuild(needs).parts
            val show = needs.buffers.around(ShowSource(film, Clock.DEFAULT))
            PlayerParts(parts.renderers, parts.loadControl, parts.trackSelector) { show }
        }
        player.open(bench.request(1, maxBufferMs = 60_000))
        bench.runUntil("it is built") { bench.builds.isNotEmpty() }
    }

    /** Opens a film of which only the sound is there for its first half minute. */
    private fun waitForTheFirstPicture() {
        openShow(blind = 30)
        bench.runUntil("the sound is ahead") { bench.now.bufferedMs > 2_500 }
        build.picture.listener.onVideoInputFormatChanged(PICTURE, null)
        build.picture.listener.onVideoDecoderInitialized("c2.box.avc.decoder", 0, 0)
    }

    @Test
    fun `one that waits for the first picture itself isn't either`() {
        waitForTheFirstPicture()
        // What it holds on to is lost in a seek, and it takes as much again.
        build.picture.counters.queuedInputBufferCount = 30
        letPass(1_500)
        player.seekTo(seekId = 1, positionMs = 1_000, keyframe = false)
        bench.idleUntil("the seek is over") { bench.now.positionMs == 1_000L }
        build.picture.counters.queuedInputBufferCount += 30
        letPass(9_500)
        assertFalse("${bench.now}", bench.now.playing)
        assertEquals(1, bench.builds.size)
        bench.runUntil("it plays") { bench.now.playing }
        assertEquals(1, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `one that has swallowed all there is of the picture is left as well`() {
        waitForTheFirstPicture()
        build.picture.counters.queuedInputBufferCount = 50
        playsAgain(number = 2)
        assertEquals(Place.BEFORE, plan.picture)
        assertEquals(listOf(FailureKindMessage.DECODER to true), failures.map { it.failureKind to it.recoverable })
    }

    /** The newest decoder shows its pictures for a second. From then on their [flow] is another. */
    private fun stopsInMidFilm(flow: Flow) {
        build.picture.listener.onVideoInputFormatChanged(PICTURE, null)
        build.picture.listener.onVideoDecoderInitialized("c2.box.avc.decoder", 0, 0)
        build.picture.listener.onRenderedFirstFrame(Any(), 0)
        bench.runUntil("it plays") { bench.now.playing }
        letPass(1_000)
        build.picture.flow = flow
    }

    private fun stopsTwice(flow: Flow) {
        bench.prepare = { it.picture.flow = Flow.SHOWN }
        openShow(blind = 0)
        stopsInMidFilm(flow)
        letPass(6_000)
        assertTrue("the sound goes on, ${bench.now}", bench.now.playing)
        assertEquals("one may be slow", 1, bench.builds.size)
        val first = plan.picture
        playsAgain(number = 2)
        assertEquals("it can decode it", first, plan.picture)
        stopsInMidFilm(flow)
        playsAgain(number = 3)
        assertEquals(Place.BEFORE, plan.picture)
        val expected = FailureKindMessage.DECODER to true
        assertEquals(listOf(expected, expected), failures.map { it.failureKind to it.recoverable })
    }

    @Test
    fun `one that swallows the rest of a film is begun anew, and left for FFmpeg if that is no help`() =
        stopsTwice(Flow.SWALLOWED)

    @Test
    fun `so is one that takes nothing any more`() = stopsTwice(Flow.REFUSED)

    @Test
    fun `where FFmpeg may not step in the sound goes on, and the picture gets a new start once a minute`() {
        player.configure(optionsWith(mode = DecoderModeMessage.HW_ONLY))
        bench.prepare = { it.picture.flow = Flow.SHOWN }
        openShow(blind = 0, seconds = 180)
        stopsInMidFilm(Flow.SWALLOWED)
        playsAgain(number = 2)
        stopsInMidFilm(Flow.SWALLOWED)
        letPass(40_000)
        assertTrue("${bench.now}", bench.now.playing)
        assertEquals(2, bench.builds.size)
        playsAgain(number = 3)
        val expected = FailureKindMessage.DECODER to true
        assertEquals(listOf(expected, expected), failures.map { it.failureKind to it.recoverable })
    }

    @Test
    fun `a film that could only begin at its start again goes on with its sound`() {
        bench.prepare = { it.picture.flow = Flow.SHOWN }
        openShow(blind = 0, isSeekable = false)
        stopsInMidFilm(Flow.SWALLOWED)
        letPass(20_000)
        assertTrue("${bench.now}", bench.now.playing && bench.now.positionMs > 20_000)
        assertEquals(1, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `one that shows its pictures is left alone, and so is one that is paused`() {
        bench.prepare = { it.picture.flow = Flow.SHOWN }
        openShow(blind = 0)
        stopsInMidFilm(Flow.SHOWN)
        letPass(12_000)
        player.pause()
        build.picture.flow = Flow.REFUSED
        letPass(20_000)
        assertEquals(1, bench.builds.size)
        player.play()
        letPass(6_000)
        assertEquals("the pause doesn't count", 1, bench.builds.size)
        playsAgain(number = 2)
    }

    @Test
    fun `in tunnel mode nobody counts the pictures, for the device shows them by itself`() {
        player.configure(optionsWith(tunneling = true))
        bench.prepare = { it.picture.flow = Flow.SHOWN }
        openShow(blind = 0)
        stopsInMidFilm(Flow.SWALLOWED)
        assertTrue(plan.tunneling)
        letPass(12_000)
        assertEquals(1, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
    }

    /** From now on the sound isn't ready, and it has [given] so much back so far. */
    private fun soundStands(given: Int) {
        build.sound.counters.renderedOutputBufferCount = given
        build.sound.listener.onAudioInputFormatChanged(SOUND, null)
        build.sound.isSilent = true
    }

    @Test
    fun `sound that never gets ready is made anew, then goes through FFmpeg, and then the film has failed`() {
        play()
        bench.prepare = { it.sound.isSilent = true }
        val first = plan
        bench.speed = 10
        soundStands(given = 100)
        letPass(6_000)
        assertEquals("one may be slow", 1, bench.builds.size)
        bench.runUntil("a new start") { bench.builds.size == 2 }
        assertEquals(false to first.sound, plan.encodedSound to plan.sound)
        bench.runUntil("it is there") { player.playback!!.exo?.totalBufferedDuration?.let { it > 0 } == true }
        soundStands(given = 0)
        bench.runUntil("FFmpeg") { bench.builds.size == 3 }
        assertEquals(Place.BEFORE, plan.sound)
        bench.runUntil("that is there") { player.playback!!.exo?.totalBufferedDuration?.let { it > 0 } == true }
        soundStands(given = 0)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(3, bench.builds.size)
        assertEquals(listOf(true, true, false), failures.map { it.recoverable })
        assertTrue("$failures", failures.all { it.failureKind == FailureKindMessage.DECODER && "audio/" in it.message!! })
    }

    @Test
    fun `sound that isn't ready while it is paused is nobody's trouble`() {
        play()
        player.pause()
        bench.speed = 10
        soundStands(given = 100)
        letPass(20_000)
        assertEquals(1, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `off the screen no decoder is judged`() {
        play()
        build.picture.listener.onVideoInputFormatChanged(PICTURE, null)
        build.picture.listener.onVideoDecoderInitialized("c2.box.avc.decoder", 0, 0)
        player.setOnScreen(false)
        build.picture.isSilent = true
        bench.speed = 10
        letPass(20_000)
        assertEquals(1, bench.builds.size)
        build.picture.isSilent = false
        player.setOnScreen(true)
        playsAgain(number = 1)
        assertEquals(Place.BEHIND, plan.picture)
        assertEquals(emptyList<Any>(), failures)
    }

    /** Opens a film whose first decoder is through with the picture at once: it [took] so many, and has [given] so many back. */
    private fun swallowAtOnce(given: Int, took: Int = 100) {
        bench.prepare = { if (bench.builds.isEmpty()) it.picture.run { hasSwallowed = true; draws = false } }
        bench.open(1)
        bench.runUntil("the sound plays") { player.playback!!.exo?.isPlaying == true }
        build.picture.counters.renderedOutputBufferCount = given
        build.picture.counters.queuedInputBufferCount = took
        build.picture.listener.onVideoInputFormatChanged(PICTURE, null)
        build.picture.listener.onVideoDecoderInitialized("c2.box.avc.decoder", 0, 0)
    }

    @Test
    fun `one that takes a short picture to its end and gives none of it back is left as well`() {
        swallowAtOnce(given = 0)
        playsAgain(number = 2)
        assertEquals(Place.BEFORE, plan.picture)
        assertEquals(listOf(FailureKindMessage.DECODER to true), failures.map { it.failureKind to it.recoverable })
    }

    @Test
    fun `where nobody else can decode them, a film has failed, and radio plays on without its cover`() {
        player.configure(optionsWith(mode = DecoderModeMessage.HW_ONLY))
        swallowAtOnce(given = 0, took = 1)
        letPass(5_000)
        assertTrue(bench.now.playing)
        assertEquals(emptyList<Any>(), failures)
        build.picture.counters.queuedInputBufferCount = 2
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(1, bench.builds.size)
    }

    @Test
    fun `a picture that is shorter than its film is no failure`() {
        swallowAtOnce(given = 1)
        letPass(5_000)
        assertEquals(1, bench.builds.size)
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `a locked picture gets the time that its licence may take, and then it is about the key`() {
        val lock = DrmInitData(SchemeData(C.CLEARKEY_UUID, MimeTypes.VIDEO_MP4, ByteArray(1)))
        waitInVain(PICTURE.buildUpon().setDrmInitData(lock).build())
        // As on a phone at each open, until there is a picture. The missing one isn't that hurry's fault.
        val pace = build.parts.renderers.pace.apply {
            newDecoder("c2.box.avc.decoder")
            setOut()
            assertTrue(rate(25f, 1f, 1_000)!! > 25f)
        }
        letPass(31_000)
        assertEquals(PlaybackStateMessage.OPENING, bench.now.state)
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(FailureKindMessage.DRM to false, failures.single().let { it.failureKind to it.recoverable })
        assertEquals(1, bench.builds.size)
        assertTrue("the next film's jumps are as fast as ever", pace.rate(25f, 1f, 1_000)!! > 25f)
    }

    // One that is the wrong one, or missing.

    @Test
    fun `an HDR picture that nobody has named leaves FFmpeg, and it is no failure`() {
        val hdr = PICTURE.buildUpon()
            .setColorInfo(ColorInfo.Builder().setColorTransfer(C.COLOR_TRANSFER_ST2084).build()).build()
        val orders = listOf<PlayerBench.Build.() -> Unit>(
            {
                picture.listener.onVideoDecoderInitialized("ffmpeg8.0-hevc", 0, 0)
                picture.listener.onVideoInputFormatChanged(hdr, null)
            },
            {
                picture.listener.onVideoInputFormatChanged(hdr, null)
                picture.listener.onVideoDecoderInitialized("ffmpeg8.0-hevc", 0, 0)
            },
        )
        for ((index, tells) in orders.withIndex()) {
            play(openId = index + 1L)
            build.picture.listener.onVideoInputFormatChanged(PICTURE, null)
            assertEquals(Place.BEHIND, plan.picture)
            build.tells()
            playsAgain(number = 2 * index + 2)
            assertEquals(Place.NONE, plan.picture)
        }
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `a picture or a sound that nobody can decode fails at once`() {
        val dolbyVision =
            Format.Builder().setSampleMimeType(MimeTypes.VIDEO_DOLBY_VISION).setCodecs("dvhe.05.06").build()
        val ac4 = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_AC4).build()
        val cases = listOf(
            Triple(dolbyVision, C.FORMAT_UNSUPPORTED_SUBTYPE, FailureKindMessage.DECODER to "dvhe.05.06"),
            Triple(ac4, C.FORMAT_UNSUPPORTED_SUBTYPE, FailureKindMessage.DECODER to "audio/ac4"),
            Triple(dolbyVision, C.FORMAT_UNSUPPORTED_DRM, FailureKindMessage.DRM to "dvhe.05.06"),
        )
        for ((index, case) in cases.withIndex()) {
            val (lost, support, expected) = case
            val openId = index + 1L
            bench.tracks = if (lost === ac4) listOf(PICTURE, lost) else listOf(lost, SOUND)
            bench.prepare = {
                if (lost === ac4) {
                    it.sound.support = support
                } else {
                    it.picture.support = support
                }
            }
            bench.open(openId)
            bench.runUntil("$openId has failed") {
                bench.now.openId == openId && bench.now.state == PlaybackStateMessage.FAILED
            }
            val (kind, codec) = expected
            assertEquals(kind to false, failures.last().let { it.failureKind to it.recoverable })
            assertTrue(failures.last().message, codec in failures.last().message!!)
        }
        assertTrue("it never played black or silent", bench.snapshots.none { it.state == PlaybackStateMessage.READY })
        assertEquals(3, bench.builds.size)
    }

    // The way of the sound.

    private fun soundLeaves(encoding: Int, tunneling: Boolean = false) = build.sound.listener.run {
        onAudioInputFormatChanged(SOUND, null)
        onAudioTrackInitialized(AudioTrackConfig(encoding, 48_000, 12, tunneling, false, 10_000))
    }

    @Test
    fun `another speed needs decoded sound, so it is built again without passthrough`() {
        play()
        soundLeaves(C.ENCODING_AC3)
        assertEquals("not for nothing", 1, bench.builds.size)
        player.setRate(1.5)
        val before = bench.now
        val since = bench.told.size
        playsAgain(number = 2)
        assertFalse(plan.encodedSound)
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
        assertEquals(1.5, bench.now.rate, 0.0)
        assertNothingJumped(before, since)
        soundLeaves(C.ENCODING_PCM_16BIT)
        player.setRate(1.0)
        player.setRate(2.0)
        assertEquals(2f, bench.exo.playbackParameters.speed)
        assertEquals(emptyList<Any>(), failures)
    }

    @Test
    fun `a speed that was wished for between two ExoPlayers counts for the next`() {
        play()
        soundLeaves(C.ENCODING_PCM_16BIT, tunneling = true)
        player.playback!!.rebuild()
        player.setRate(1.5)
        playsAgain(number = 2)
        assertFalse(plan.encodedSound)
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
    }

    @Test
    fun `where only the amplifier can decode the sound, a speed changes nothing, and it says so`() {
        bench.prepare = { it.canDecodeSound = false }
        play()
        soundLeaves(C.ENCODING_DTS)
        player.setRate(1.5)
        assertEquals(1.0, bench.now.rate, 0.0)
        assertEquals(1f, bench.exo.playbackParameters.speed)
        val before = bench.now
        val since = bench.told.size
        player.playback!!.rebuild()
        playsAgain(number = 2)
        assertTrue("it still goes to the amplifier", plan.encodedSound)
        assertNothingJumped(before, since)
        assertEquals(1f, bench.exo.playbackParameters.speed)
        // The viewer picks another sound.
        soundLeaves(C.ENCODING_PCM_16BIT)
        assertEquals(1.5, bench.now.rate, 0.0)
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
        assertEquals(2, bench.builds.size)
    }

    @Test
    fun `another speed doesn't take a film without an index back to its start`() {
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        play()
        soundLeaves(C.ENCODING_AC3)
        bench.runUntil("it is 2 s further") { bench.now.positionMs >= 2_000 }
        player.setRate(1.5)
        assertEquals(1.0, bench.now.rate, 0.0)
        assertEquals(1f, bench.exo.playbackParameters.speed)
        bench.runUntil("it is another further") { bench.now.positionMs >= 3_000 }
        assertEquals(1, bench.builds.size)
        // Something else needs another ExoPlayer. That one decodes the sound.
        player.playback!!.rebuild()
        playsAgain(number = 2)
        assertFalse(plan.encodedSound)
        assertEquals(1.5, bench.now.rate, 0.0)
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
    }

    @Test
    fun `where that is still the start, it may`() {
        bench.timeline = PlayerBench.film(lengthMs = 60_000, isSeekable = false)
        player.setRate(1.5)
        play()
        soundLeaves(C.ENCODING_AC3)
        playsAgain(number = 2)
        assertFalse(plan.encodedSound)
        assertEquals(1.5, bench.now.rate, 0.0)
    }

    @Test
    fun `a speed that is wished for at the end counts when the film is seen again`() {
        bench.playShortFilm(3_000)
        play()
        soundLeaves(C.ENCODING_AC3)
        bench.runUntil(PlaybackStateMessage.ENDED)
        player.setRate(1.5)
        bench.pass(1_000)
        assertEquals("nothing is built at the end", 1, bench.builds.size)
        val said = bench.snapshots.size
        player.seekTo(seekId = 1, positionMs = 500, keyframe = false)
        playsAgain(number = 2)
        assertFalse(plan.encodedSound)
        assertEquals(1.5f, bench.exo.playbackParameters.speed)
        val since = bench.snapshots.drop(said)
        assertEquals("one end is enough", emptyList<Any>(), since.filter { it.state == PlaybackStateMessage.ENDED })
        assertTrue("$since", since.all { it.positionMs in 500..3_000 })
    }

    @Test
    fun `a speed kept from the film before ends no film that only the amplifier can decode`() {
        player.setRate(1.5)
        bench.prepare = { it.canDecodeSound = false }
        play()
        assertTrue("nobody knows the sound yet", plan.encodedSound)
        soundLeaves(C.ENCODING_DTS)
        assertEquals(1.0, bench.now.rate, 0.0)
        bench.runUntil("it is 2 s further") { bench.now.positionMs >= 2_000 }
        assertEquals(1, bench.builds.size)
        // The next one can be decoded.
        bench.prepare = {}
        play(openId = 2)
        assertEquals(1.5, bench.now.rate, 0.0)
        soundLeaves(C.ENCODING_AC3)
        playsAgain(number = 3)
        assertFalse(plan.encodedSound)
        assertEquals(1.5, bench.now.rate, 0.0)
    }

    @Test
    fun `sound that was decoded and found no way out is tried once more as it is`() {
        play()
        val raw = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_RAW).build()
        val cause = AudioSink.WriteException(-6, raw, false)
        val unplugged = failure(SOUND, ERROR_CODE_AUDIO_TRACK_WRITE_FAILED, cause = cause)
        build.sound.error = unplugged
        playsAgain(number = 2)
        assertTrue(plan.encodedSound)
        build.sound.error = unplugged
        bench.runUntil(PlaybackStateMessage.FAILED)
        // Another source would sound no better.
        assertEquals(
            listOf(FailureKindMessage.UNKNOWN to true, FailureKindMessage.UNKNOWN to false),
            failures.map { it.failureKind to it.recoverable },
        )
    }

    @Test
    fun `louder than the file is told as it is heard`() {
        play()
        player.setVolume(1.7)
        assertEquals(1.7, bench.now.volume, 0.0)
        assertEquals("Media3's own ends at 100 percent", 1f, bench.exo.volume)
        assertEquals(1.7f, build.parts.renderers.boost.gain)
        soundLeaves(C.ENCODING_AC3)
        assertEquals("nobody here can make it louder", 1.0, bench.now.volume, 0.0)
        val before = bench.now
        val since = bench.told.size
        player.playback!!.rebuild()
        playsAgain(number = 2)
        assertNothingJumped(before, since)
        soundLeaves(C.ENCODING_PCM_16BIT)
        assertEquals(1.7, bench.now.volume, 0.0)
        player.setVolume(0.4)
        assertEquals(0.4f, bench.exo.volume)
        assertEquals(1f, build.parts.renderers.boost.gain)
    }

    @Test
    fun `tunneling can be switched while it plays, and goes on in the next ExoPlayer`() {
        fun isTunneling() = (bench.exo.trackSelectionParameters as DefaultTrackSelector.Parameters).tunnelingEnabled
        play()
        assertFalse(isTunneling())
        player.configure(optionsWith(tunneling = true))
        assertTrue(isTunneling())
        player.playback!!.rebuild()
        playsAgain(number = 2)
        assertTrue(isTunneling())
        // One speed only, so the app has to keep time itself.
        soundLeaves(C.ENCODING_PCM_16BIT, tunneling = true)
        player.setRate(1.5)
        playsAgain(number = 3)
        assertFalse(isTunneling())
        player.configure(optionsWith(tunneling = true))
        assertFalse("not again in this open", isTunneling())
    }

    // Who decodes.

    @Test
    fun `who decodes is told once, and stands in the stats`() {
        fun told() = bench.events.filter { it.kind == EventKindMessage.DECODER_SELECTED }
            .map { Triple(it.decoderTrackType, it.decoderName, it.decoderHardware) }
        bench.prepare = { it.hardware = "c2.box.avc.decoder" }
        play()
        repeat(2) { build.picture.listener.onVideoDecoderInitialized("c2.box.avc.decoder", 0, 0) }
        build.sound.listener.onAudioDecoderInitialized("ffmpeg8.0-ac3", 0, 0)
        val expected = listOf(
            Triple(TrackTypeMessage.VIDEO, "c2.box.avc.decoder", true),
            Triple(TrackTypeMessage.AUDIO, "ffmpeg8.0-ac3", false),
        )
        assertEquals(expected, told())
        val stats = player.stats()
        assertEquals("c2.box.avc.decoder" to true, stats.videoDecoder to stats.hardwareVideo)
        assertEquals("ffmpeg8.0-ac3", stats.audioDecoder)
        soundLeaves(C.ENCODING_AC3)
        assertEquals("the amplifier's has no name here", null, player.stats().audioDecoder)

        play(openId = 2)
        assertEquals(null, player.stats().videoDecoder)
        build.picture.listener.onVideoDecoderInitialized("c2.box.avc.decoder", 0, 0)
        assertEquals("each open tells anew", 3, told().size)
    }

    private companion object {
        val HANGS = Triple(FailureKindMessage.DECODER, true, "A decoder hangs")
    }
}
