package dev.akash.skyplayer.decode

import dev.akash.skyplayer.pigeon.DecoderModeMessage
import dev.akash.skyplayer.pigeon.DecoderModeMessage.AUTO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_ONLY
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PLUS_SW
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_HW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.HW_PREFER_SW_AUDIO
import dev.akash.skyplayer.pigeon.DecoderModeMessage.SW_PLUS_HW
import dev.akash.skyplayer.pigeon.DeinterlaceModeMessage
import dev.akash.skyplayer.pigeon.PassthroughModeMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DecoderPlanTest {
    private val sdr1080 = Picture(1920, 1080, 24f, hdr = false)
    private val hdr1080 = sdr1080.copy(hdr = true)
    private val sdr4k = Picture(3840, 2160, 24f, hdr = false)
    private val hdr4k = sdr4k.copy(hdr = true)

    private fun pictureFailure(picture: Picture = sdr1080, ffmpeg: Boolean = false) =
        Trouble.Decoder("video/avc", picture, ffmpeg)

    private fun soundFailure(ffmpeg: Boolean = false) =
        Trouble.Decoder("audio/ac3", picture = null, ffmpeg = ffmpeg)

    private val asItIs = Trouble.Output(decoded = false)
    private val decoded = Trouble.Output(decoded = true)

    /** What is next where FFmpeg is there and knows every codec. */
    private fun DecoderPlan.next(trouble: Trouble, playedMs: Long = 0) = after(trouble, playedMs) { true }

    // Which decoders there are

    @Test
    fun `each mode puts FFmpeg where its name says`() {
        fun places(mode: DecoderModeMessage, isTv: Boolean) =
            planFor(mode, isTv).let { "${it.picture} ${it.sound}" }
        for (isTv in listOf(false, true)) {
            assertEquals("BEHIND BEHIND", places(HW_PLUS_SW, isTv))
            assertEquals("BEFORE BEFORE", places(SW_PLUS_HW, isTv))
            assertEquals("NONE NONE", places(HW_ONLY, isTv))
            assertEquals("NONE BEFORE", places(HW_PREFER_SW_AUDIO, isTv))
            assertEquals("NONE BEHIND", places(HW_PREFER_HW_AUDIO, isTv))
        }
        assertEquals("BEHIND BEHIND", places(AUTO, isTv = false))
        assertEquals("a TV's auto has FFmpeg for sound only", "NONE BEHIND", places(AUTO, isTv = true))
    }

    @Test
    fun `before Dart has configured anything it is as with the defaults`() {
        for (isTv in listOf(false, true)) assertEquals(planFor(isTv = isTv), decoderPlanOf(null, isTv))
    }

    @Test
    fun `sound goes out as it is in the file unless somebody has to work on it`() {
        assertTrue(planFor().encodedSound)
        assertFalse(planFor(passthrough = PassthroughModeMessage.OFF).encodedSound)
        assertFalse(planFor(compressor = COMPRESSOR).encodedSound)
    }

    @Test
    fun `the other wishes are passed on`() {
        val plan = planFor(tunneling = true, compressor = COMPRESSOR)
        assertTrue(plan.tunneling)
        assertEquals(COMPRESSOR, plan.compressor)
        assertFalse(planFor().tunneling)
        assertTrue("nobody has to ask for whole pictures", planFor().deinterlaces)
        for (mode in DeinterlaceModeMessage.entries) {
            val asked = optionsWith().copy(deinterlace = mode)
            assertEquals("$mode", mode != DeinterlaceModeMessage.OFF, decoderPlanOf(asked, isTv = false).deinterlaces)
        }
    }

    @Test
    fun `old formats have decoders of ours on every device, unless the viewer wants the device's alone`() {
        for (isTv in listOf(false, true)) {
            for (mode in DecoderModeMessage.entries) {
                val place = when (mode) {
                    HW_ONLY -> Place.NONE
                    SW_PLUS_HW -> Place.BEFORE
                    else -> Place.BEHIND
                }
                assertEquals("$mode $isTv", place, planFor(mode, isTv).old)
            }
        }
    }

    // What FFmpeg takes by itself

    @Test
    fun `FFmpeg takes 1080p on a phone, whatever its rate`() {
        val phone = planFor()
        for (rate in listOf(0f, 24f, 30f, 60f)) {
            assertEquals(Takes.YES, phone.ffmpegTakes(Picture(1920, 1080, rate, hdr = false)))
        }
        val padded = Picture(1920, 1088, 24f, hdr = false)
        assertEquals("padded to whole blocks", Takes.YES, phone.ffmpegTakes(padded))
        assertEquals("upright", Takes.YES, phone.ffmpegTakes(Picture(1080, 1920, 24f, hdr = false)))
        assertEquals("nobody says how big", Takes.YES, phone.ffmpegTakes(Picture(-1, -1, -1f, hdr = false)))
        assertEquals(Takes.TOO_MUCH, phone.ffmpegTakes(Picture(2560, 1440, 24f, hdr = false)))
        assertEquals(Takes.TOO_MUCH, phone.ffmpegTakes(sdr4k))
    }

    @Test
    fun `on a TV it takes 1080p up to 30 pictures a second, or as much in another shape`() {
        val tv = planFor(HW_PLUS_SW, isTv = true)
        for (rate in listOf(-1f, 0f, 23.976f, 25f, 30f, 30.0003f, 30.303f)) {
            assertEquals("$rate", Takes.YES, tv.ffmpegTakes(Picture(1920, 1080, rate, hdr = false)))
        }
        for (rate in listOf(48f, 50f, 59.94f, 60f)) {
            assertEquals("$rate", Takes.TOO_MUCH, tv.ffmpegTakes(Picture(1920, 1080, rate, hdr = false)))
        }
        assertEquals(Takes.YES, tv.ffmpegTakes(Picture(1280, 720, 60f, hdr = false)))
        assertEquals(Takes.TOO_MUCH, tv.ffmpegTakes(sdr4k))
    }

    @Test
    fun `it never takes HDR by itself, however small`() {
        for (plan in listOf(planFor(), planFor(HW_PLUS_SW, isTv = true))) {
            assertEquals(Takes.NO, plan.ffmpegTakes(hdr1080))
            assertEquals(Takes.NO, plan.ffmpegTakes(Picture(640, 360, 24f, hdr = true)))
            assertEquals(Takes.NO, plan.ffmpegTakes(sdr4k.copy(hdr = true)))
        }
    }

    @Test
    fun `it takes everything where the viewer chose it`() {
        for (isTv in listOf(false, true)) {
            val plan = planFor(SW_PLUS_HW, isTv)
            for (picture in listOf(sdr1080, sdr1080.copy(rate = 60f), sdr4k, hdr1080, hdr4k)) {
                assertEquals(Takes.YES, plan.ffmpegTakes(picture))
            }
        }
    }

    // What comes after a failure

    @Test
    fun `a sound decoder that fails gives way to FFmpeg's, on a phone and a TV`() {
        for (mode in listOf(HW_PLUS_SW, HW_PREFER_HW_AUDIO)) {
            for (isTv in listOf(false, true)) {
                val plan = planFor(mode, isTv)
                val next = plan.next(soundFailure())!!
                assertEquals(Place.BEFORE, next.plan.sound)
                assertEquals("the picture stays where it is", plan.picture, next.plan.picture)
                assertEquals("at once", 0L, next.delayMs)
            }
        }
    }

    @Test
    fun `a picture decoder that fails gives way to FFmpeg's on a phone`() {
        for (mode in listOf(AUTO, HW_PLUS_SW, HW_PREFER_SW_AUDIO, HW_PREFER_HW_AUDIO)) {
            val plan = planFor(mode)
            val next = plan.next(pictureFailure())!!
            assertEquals(Place.BEFORE, next.plan.picture)
            assertEquals("the sound stays where it is", plan.sound, next.plan.sound)
            assertEquals(0L, next.delayMs)
            assertEquals("still only what it can", Takes.TOO_MUCH, next.plan.ffmpegTakes(sdr4k))
        }
    }

    @Test
    fun `a video failure never retries on a TV or above 1080p`() {
        for (mode in DecoderModeMessage.entries) {
            assertNull("$mode on a TV", planFor(mode, isTv = true).next(pictureFailure()))
            assertNull("$mode with 4K", planFor(mode).next(pictureFailure(sdr4k)))
        }
    }

    @Test
    fun `but an old film goes on with our decoder, on a TV too`() {
        val dvd = Picture(720, 576, 25f, hdr = false)
        for (isTv in listOf(false, true)) {
            for (mode in DecoderModeMessage.entries) {
                val plan = planFor(mode, isTv)
                val next = plan.next(Trouble.Decoder("video/mpeg2", dvd, ffmpeg = false))?.plan
                if (mode == HW_ONLY || mode == SW_PLUS_HW) {
                    assertNull("$mode $isTv", next)
                } else {
                    assertEquals("$mode $isTv", Place.BEFORE, next!!.old)
                    assertEquals("nothing else moves", plan.picture to plan.sound, next.picture to next.sound)
                    assertNull("once", next.next(Trouble.Decoder("video/mpeg2", dvd, ffmpeg = false)))
                }
            }
        }
        val tooMuch = Trouble.Decoder("video/mpeg2", Picture(1920, 1080, 50f, hdr = false), ffmpeg = false)
        assertNull("too much for a TV", planFor(isTv = true).next(tooMuch))
        val tooWide = Trouble.Decoder("video/mp4v-es", Picture(2048, 858, 24f, hdr = false), ffmpeg = false)
        assertNull("too wide for ours", planFor().next(tooWide))
    }

    @Test
    fun `nor does one of an HDR picture`() {
        for (mode in DecoderModeMessage.entries) {
            assertNull("$mode", planFor(mode).next(pictureFailure(hdr1080)))
        }
    }

    @Test
    fun `hardware only stays hardware only`() {
        for (isTv in listOf(false, true)) {
            assertNull(planFor(HW_ONLY, isTv).next(soundFailure()))
            assertNull(planFor(HW_ONLY, isTv).next(pictureFailure()))
        }
    }

    @Test
    fun `when FFmpeg itself fails, nothing is left`() {
        for (mode in DecoderModeMessage.entries) {
            assertNull("$mode", planFor(mode).next(soundFailure(ffmpeg = true)))
            assertNull("$mode", planFor(mode).next(pictureFailure(ffmpeg = true)))
            val opening = Trouble.Decoder("video/avc", sdr1080, ffmpeg = true, unavailable = true)
            assertNull("$mode, not even opened", planFor(mode).next(opening))
        }
    }

    @Test
    fun `where FFmpeg was asked first and passed, a second try would end the same`() {
        assertNull(planFor(SW_PLUS_HW).next(pictureFailure()))
        assertNull(planFor(SW_PLUS_HW).next(soundFailure()))
        assertNull(planFor(HW_PREFER_SW_AUDIO).next(soundFailure()))
    }

    @Test
    fun `an FFmpeg that isn't there, or doesn't know the codec, is no way out`() {
        assertNull(planFor().after(soundFailure(), 0) { false })
        assertNull(planFor().after(pictureFailure(), 0) { false })
        val asked = mutableListOf<String>()
        planFor().after(soundFailure(), 0) { asked.add(it) }
        assertEquals(listOf("audio/ac3"), asked)
    }

    @Test
    fun `hardware only doesn't even load FFmpeg to ask it`() {
        planFor(HW_ONLY).after(soundFailure(), 0) { throw AssertionError("asked for $it") }
    }

    @Test
    fun `there is one retry per open`() {
        val sound = planFor().next(soundFailure())!!.plan
        assertNull("the picture after the sound", sound.next(pictureFailure()))
        val picture = planFor().next(pictureFailure())!!.plan
        assertNull("the sound after the picture", picture.next(soundFailure()))
        assertNull("the output after the picture", picture.next(asItIs))
        val output = planFor().next(asItIs)!!.plan
        assertNull("the picture after the output", output.next(pictureFailure()))
        assertNull("the output again", output.next(asItIs))
    }

    @Test
    fun `a decoder that can't be had is asked for once more, half a second later`() {
        for (isTv in listOf(false, true)) {
            for (mode in DecoderModeMessage.entries) {
                val plan = planFor(mode, isTv)
                for (trouble in listOf(pictureFailure(hdr1080), pictureFailure(), soundFailure())) {
                    val again = plan.next(trouble.copy(unavailable = true))!!
                    assertEquals(500L, again.delayMs)
                    assertEquals(plan.picture to plan.sound, again.plan.picture to again.plan.sound)
                    assertEquals(plan.encodedSound, again.plan.encodedSound)
                }
            }
        }
        // Still not: from here on it has failed like any other.
        val again = planFor().next(soundFailure().copy(unavailable = true))!!.plan
        val ffmpeg = again.next(soundFailure().copy(unavailable = true))!!
        assertEquals(Place.BEFORE, ffmpeg.plan.sound)
        assertEquals(0L, ffmpeg.delayMs)
        val tv = planFor(isTv = true).next(pictureFailure().copy(unavailable = true))!!.plan
        assertNull(tv.next(pictureFailure().copy(unavailable = true)))
    }

    /** The device says that it can decode it, and yet it has failed. */
    private fun Trouble.Decoder.ofAPromise() = copy(listed = true)

    @Test
    fun `where nobody else can step in, a decoder gets one more start for what the device says that it can decode`() {
        for (mode in DecoderModeMessage.entries) {
            val cases = listOf(
                planFor(mode, isTv = true) to pictureFailure(),
                planFor(mode) to pictureFailure(sdr4k),
                planFor(mode) to pictureFailure(hdr1080),
                planFor(HW_ONLY) to soundFailure(),
                planFor(SW_PLUS_HW) to soundFailure(),
            )
            for ((plan, failure) in cases) {
                assertNull("it never said so", plan.next(failure))
                val failed = failure.ofAPromise()
                val again = plan.next(failed)!!
                assertEquals("$mode $failure", 500L, again.delayMs)
                assertEquals(plan.picture to plan.sound, again.plan.picture to again.plan.sound)
                assertEquals(plan.encodedSound, again.plan.encodedSound)
                assertNull("then it is the film", again.plan.next(failed, 59_999))
                assertNotNull("an hour later it is something else", again.plan.next(failed, 3_600_000))
                // It may not be back that soon, and a slow one step in for it.
                assertEquals(500L, again.plan.next(failed.copy(unavailable = true))!!.delayMs)
                assertNotNull(again.plan.next(Trouble.StandIn))
            }
        }
    }

    @Test
    fun `where FFmpeg can step in it does so at once, and the device's decoder isn't tried again`() {
        for (failure in listOf(soundFailure(), pictureFailure())) {
            val next = planFor().next(failure.ofAPromise())!!
            assertEquals(planFor().next(failure), next)
            assertNull(next.plan.next(failure.copy(ffmpeg = true).ofAPromise()))
        }
        // One that isn't there leaves the device's.
        val again = planFor().after(pictureFailure().ofAPromise(), 0) { false }!!
        assertEquals(500L, again.delayMs)
        assertEquals(planFor().picture, again.plan.picture)
    }

    @Test
    fun `with a key it is about the key`() {
        assertNull(planFor(isTv = true).next(pictureFailure().ofAPromise().copy(encrypted = true)))
    }

    @Test
    fun `a clock that stands still gets one more start, with the sound the plainest way`() {
        for (mode in DecoderModeMessage.entries) {
            val plan = planFor(mode, isTv = true, tunneling = true)
            val next = plan.next(Trouble.Clock)!!
            assertFalse(next.plan.encodedSound)
            assertFalse(next.plan.tunneling)
            assertEquals(plan.picture to plan.sound, next.plan.picture to next.plan.sound)
            assertEquals(0L, next.delayMs)
            assertNull(next.plan.next(Trouble.Clock, 59_999))
            assertNotNull("a TV may do that each morning", next.plan.next(Trouble.Clock, 60_000))
        }
        val plain = planFor(passthrough = PassthroughModeMessage.OFF)
        assertNotNull("also where it was plain already", plain.next(Trouble.Clock))
    }

    @Test
    fun `the clock's start and the retry don't use each other up`() {
        assertNotNull(planFor().next(Trouble.Clock)!!.plan.next(soundFailure()))
        assertNotNull(planFor().next(soundFailure())!!.plan.next(Trouble.Clock))
        val opened = planFor().next(soundFailure().copy(unavailable = true))!!.plan
        assertNotNull(opened.next(Trouble.Clock)!!.plan.next(soundFailure()))
    }

    @Test
    fun `sound that finds no way out is decoded in the app instead`() {
        for (mode in DecoderModeMessage.entries) {
            val next = planFor(mode, tunneling = true).next(asItIs)!!
            assertFalse(next.plan.encodedSound)
            assertFalse(next.plan.tunneling)
            assertEquals(planFor(mode).sound, next.plan.sound)
        }
    }

    @Test
    fun `sound that was decoded already is tried once more as it is, half a second later`() {
        for (mode in DecoderModeMessage.entries) {
            for (passthrough in listOf(PassthroughModeMessage.AUTO, PassthroughModeMessage.OFF)) {
                val plan = planFor(mode, passthrough = passthrough)
                val again = plan.next(decoded)!!
                assertEquals("outputs come and go", 500L, again.delayMs)
                assertEquals(plan.encodedSound, again.plan.encodedSound)
                assertEquals(plan.picture to plan.sound, again.plan.picture to again.plan.sound)
                assertNull("once", again.plan.next(decoded))
                assertNull("it is the open's one retry", again.plan.next(asItIs))
                assertNull(again.plan.next(soundFailure()))
            }
        }
        val tunneled = planFor(tunneling = true).next(decoded)!!
        assertFalse("where the device kept it in time, the app does", tunneled.plan.tunneling)
        assertEquals(0L, tunneled.delayMs)
    }

    @Test
    fun `an encrypted stream never goes to FFmpeg, which has no way to its key`() {
        for (failure in listOf(soundFailure(), pictureFailure())) {
            assertNotNull(planFor().next(failure))
            val locked = failure.copy(encrypted = true)
            assertNull(planFor().next(locked))
            val again = planFor().next(locked.copy(unavailable = true))!!
            assertEquals("the device's may still have been busy", 500L, again.delayMs)
            assertNull(again.plan.next(locked.copy(unavailable = true)))
        }
    }

    @Test
    fun `a slow decoder that has stepped in for a busy one makes room for it once`() {
        for (isTv in listOf(false, true)) {
            for (mode in DecoderModeMessage.entries) {
                val plan = planFor(mode, isTv)
                val again = plan.next(Trouble.StandIn)!!
                assertEquals(500L, again.delayMs)
                assertEquals(plan.picture to plan.sound, again.plan.picture to again.plan.sound)
                assertNull("then the film goes on with it", again.plan.next(Trouble.StandIn))
            }
        }
        val busy = pictureFailure().copy(unavailable = true)
        assertNull("it is the same one try", planFor().next(busy)!!.plan.next(Trouble.StandIn))
        val picture = planFor().next(Trouble.StandIn)!!.plan.next(busy)!!.plan.picture
        assertEquals("and FFmpeg still has its turn", Place.BEFORE, picture)
    }

    @Test
    fun `what was busy at the start and what is taken away an hour later are two things`() {
        val busy = pictureFailure(hdr4k).copy(unavailable = true)
        for (trouble in listOf(busy, Trouble.StandIn)) {
            val asked = planFor(isTv = true).next(trouble)!!.plan
            assertNull("too soon: two apps could take it from each other for ever", asked.next(trouble, 59_999))
            val again = asked.next(trouble, 60_000)!!
            assertEquals(500L, again.delayMs)
            assertNull("the next build begins to count anew", again.plan.next(trouble, 0))
        }
        val failed = planFor().next(soundFailure())!!.plan
        assertNull("the one retry stays the one of the open", failed.next(soundFailure(), 3_600_000))
    }

    @Test
    fun `after a decoder that hung the same is built once more, and then no more`() {
        for (isTv in listOf(true, false)) {
            val plan = planFor(isTv = isTv)
            val again = plan.next(Trouble.Hang)!!
            assertEquals("another one takes its time already", 0L, again.delayMs)
            assertEquals(plan.picture to plan.sound, again.plan.picture to again.plan.sound)
            assertNull("an hour later neither", again.plan.next(Trouble.Hang, 3_600_000))
            assertNotNull("which leaves the sound its retry", again.plan.next(soundFailure()))
        }
    }

    @Test
    fun `a decoder that stops in mid-film gets a new start, and another once it has played well`() {
        for (isTv in listOf(true, false)) {
            val plan = planFor(isTv = isTv)
            val again = plan.next(Trouble.Freeze)!!
            assertEquals(0L, again.delayMs)
            assertEquals(plan.picture to plan.sound, again.plan.picture to again.plan.sound)
            assertEquals("it is no matter of the sound", plan.encodedSound, again.plan.encodedSound)
            assertNull("not on and on", again.plan.next(Trouble.Freeze, 59_999))
            assertNotNull(again.plan.next(Trouble.Freeze, 60_000))
            assertNotNull("which leaves the sound its retry", again.plan.next(soundFailure()))
        }
    }

    @Test
    fun `a decoder that refuses a new surface makes room for another at once, at each return to the app`() {
        val plan = planFor(isTv = true)
        val again = plan.next(Trouble.Refusal)!!
        assertEquals(0L, again.delayMs)
        assertEquals(plan.picture to plan.sound, again.plan.picture to again.plan.sound)
        assertNull("not on and on", again.plan.next(Trouble.Refusal, 59_999))
        assertNotNull(again.plan.next(Trouble.Refusal, 60_000))
    }

    @Test
    fun `whatever goes wrong one after the other, it comes to an end`() {
        val failures = listOf(soundFailure(), pictureFailure())
        val troubles = failures + failures.map { it.copy(unavailable = true) } + failures.map { it.ofAPromise() } +
            listOf(Trouble.Clock, Trouble.StandIn, Trouble.Colours, Trouble.Hang, Trouble.Freeze, Trouble.Refusal) +
            listOf(asItIs, decoded)
        fun longest(plan: DecoderPlan, built: Int): Int {
            assertTrue("$plan", built <= 8)
            return troubles.mapNotNull { plan.next(it) }.maxOfOrNull { longest(it.plan, built + 1) } ?: built
        }
        for (mode in DecoderModeMessage.entries) longest(planFor(mode, tunneling = true), built = 0)
    }

    @Test
    fun `a picture that turns out to be HDR leaves FFmpeg for good`() {
        val next = planFor().next(Trouble.Colours)!!
        assertEquals(Place.NONE, next.plan.picture)
        assertEquals(Place.BEHIND, next.plan.sound)
        assertEquals(0L, next.delayMs)
        assertNull(next.plan.next(Trouble.Colours))
        assertNull("the device's decoder is its last", next.plan.next(pictureFailure(hdr1080)))
        assertNotNull("which leaves the sound its retry", next.plan.next(soundFailure()))
        // Even if it was FFmpeg's turn because the device's had failed.
        val retried = planFor().next(pictureFailure())!!.plan
        assertEquals(Place.NONE, retried.next(Trouble.Colours)!!.plan.picture)
    }

    // Speed and volume

    @Test
    fun `another speed needs sound that the app times itself`() {
        val plan = planFor(tunneling = true)
        for (sound in listOf(SoundOut.ENCODED, SoundOut.TUNNELED)) {
            for (rate in listOf(0.5, 1.5)) {
                val next = plan.forRate(rate, sound)!!
                assertFalse(next.encodedSound)
                assertFalse(next.tunneling)
                assertEquals(plan.picture to plan.sound, next.picture to next.sound)
                // What goes out is told only later. A second change in between builds nothing.
                assertNull(next.forRate(2.0, sound))
                assertNull("for the rest of the open", next.forRate(1.0, SoundOut.PLAIN))
            }
            assertNull(plan.forRate(1.0, sound))
        }
        assertNull(plan.forRate(1.5, SoundOut.PLAIN))
        val used = plan.next(soundFailure())!!.plan.forRate(1.5, SoundOut.ENCODED)!!
        assertNull("the retry stays used up", used.next(pictureFailure()))
    }

    @Test
    fun `tunneling can be switched while it plays, and counts from then on`() {
        val plan = planFor(passthrough = PassthroughModeMessage.OFF)
        val tunneled = plan.withTunneling(true)
        assertTrue(tunneled.tunneling)
        assertEquals("nothing else changes", plan, tunneled.withTunneling(false))
        assertFalse(tunneled.forRate(1.5, SoundOut.TUNNELED)!!.tunneling)
        assertFalse(tunneled.next(asItIs)!!.plan.tunneling)
        val retried = plan.next(soundFailure())!!.plan.withTunneling(true)
        assertNull("nor does it give a retry back", retried.next(asItIs))
    }

    @Test
    fun `but not where it was given up for this open`() {
        val plan = planFor(tunneling = true)
        val givenUp = mapOf(
            "for a speed" to plan.forRate(1.5, SoundOut.TUNNELED)!!,
            "after a clock that stood still" to plan.next(Trouble.Clock)!!.plan,
            "after sound that found no way out" to plan.next(asItIs)!!.plan,
        )
        for ((why, next) in givenUp) assertFalse(why, next.withTunneling(true).tunneling)
    }

    @Test
    fun `only decoded sound can be made louder`() {
        for (sound in listOf(SoundOut.PLAIN, SoundOut.TUNNELED)) {
            for (volume in listOf(0.0, 0.5, 1.0, 1.7)) assertEquals(volume, sound.heard(volume), 0.0)
        }
        assertEquals(1.0, SoundOut.ENCODED.heard(1.7), 0.0)
        assertEquals(0.5, SoundOut.ENCODED.heard(0.5), 0.0)
    }
}
