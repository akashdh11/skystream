package dev.akash.skyplayer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The cases are those of the engine for Apple's devices, so that both say the same of a stream. */
internal class LiveProofTest {
    private val proof = LiveProof()
    private var nowMs = 0L

    /**
     * Looks four times a second for [seconds]. The stream ends at [endS] by then. The answer: after how many seconds it
     * was called live for the first time.
     */
    private fun watch(
        seconds: Double,
        segment: Double? = null,
        of: LiveProof = proof,
        endS: (Double) -> Double?,
    ): Double? {
        val beganMs = nowMs
        while (nowMs <= beganMs + seconds * 1_000) {
            val passed = (nowMs - beganMs) / 1_000.0
            val endMs = endS(passed)?.times(1_000)?.toLong()
            of.look(endMs, segment?.times(1_000)?.toLong(), nowMs)
            nowMs += 250
            if (of.isLive) return passed
        }
        return null
    }

    private fun whole(parts: Double) = kotlin.math.floor(parts)

    @Test
    fun `a channel is found out by its pace`() {
        for (segment in listOf(2.0, 4.0, 6.0, 10.0)) for (before in listOf(0.0, 1.0, 5.0)) {
            val proof = LiveProof()
            val found = watch(130.0, segment, proof) { 30 + whole((it + before) / segment) * segment }
            assertNotNull("$segment", found)
            assertTrue("$segment: after $found s", found!! in 60.0..maxOf(64.0, 12 * segment))
            assertNull(proof.lengthMs)
        }
    }

    @Test
    fun `a known film is none by its pace, but one that is certain`() {
        for (segment in listOf(2.0, 6.0, null)) {
            val film = LiveProof(isKnownFilm = true)
            val end = { it: Double -> 30 + if (segment == null) it else whole(it / segment) * segment }
            assertNull("$segment", watch(900.0, segment, film, end))
            assertFalse(film.isByPace)
            assertNull(film.lengthMs)
            // Its maker is done.
            if (segment != null) {
                watch(60.0, segment, film) { 930.0 }
                assertEquals(930_000L, film.lengthMs)
            }
            film.isCertain()
            assertTrue(film.isLive)
        }
    }

    /**
     * A playlist that announces segments of up to [announced] seconds and has some of [real]. Its end is only seen when
     * Media3 asks for it again: after so many seconds, and after half of them where nothing was new. It grows [pace] times
     * as fast as the time passes.
     */
    private fun asks(seconds: Double, announced: Double, real: Double, before: Double, pace: Double = 1.0): Double? {
        var seen = 60.0
        var asksAt = 0.0
        return watch(seconds, announced, LiveProof()) {
            if (it >= asksAt) {
                val end = 60 + whole((it * pace + before) / real) * real
                asksAt = it + if (end > seen) announced else announced / 2
                seen = end
            }
            seen
        }
    }

    @Test
    fun `also where its segments are shorter than its playlist says`() {
        for ((real, announced) in listOf(4.0 to 6.0, 5.0 to 6.0, 4.0 to 10.0, 8.0 to 10.0, 9.0 to 12.0, 5.76 to 6.0)) {
            for (before in listOf(0.0, 1.0, 3.5)) {
                assertNotNull("$real of $announced", asks(240.0, announced, real, before))
            }
        }
    }

    @Test
    fun `also where they are so long that two at a time make a step of half a minute`() {
        for ((real, announced) in listOf(11.0 to 12.0, 12.0 to 15.0, 13.0 to 15.0, 14.0 to 15.0, 15.0 to 15.0)) {
            for (before in listOf(0.0, 1.0, 3.5, 9.0)) {
                assertNotNull("$real of $announced", asks(400.0, announced, real, before))
                for (pace in listOf(0.8, 1.2)) {
                    assertNull("$real of $announced at $pace", asks(900.0, announced, real, before, pace))
                }
            }
        }
    }

    @Test
    fun `a film that is made a little faster than it plays, or slower, is none`() {
        // One segment for each answer, and only at times two: at first it looks like a channel.
        for (pace in listOf(0.8, 1.2, 1.3, 1.5, 2.0)) {
            for ((real, announced) in listOf(6.0 to 6.0, 4.0 to 6.0, 2.0 to 2.0, 10.0 to 10.0)) {
                for (before in listOf(0.0, 1.0, 3.5)) {
                    assertNull("$real of $announced at $pace", asks(600.0, announced, real, before, pace))
                }
            }
        }
    }

    @Test
    fun `one in a single piece is found out behind its first rush`() {
        // A server begins with what it has of the last seconds.
        val found = watch(70.0) { if (it < 1) it * 12 else 12 + it }
        assertEquals(62.0, found!!, 2.0)
    }

    @Test
    fun `a film that came far ahead of the time and waits for its viewer then is none, however long it keeps pace`() {
        for (aheadS in listOf(30, 120, 180)) {
            fun end(passed: Double) = 10 + minOf(2.5 * passed, passed + aheadS)
            val file = LiveProof()
            assertNull("$aheadS s", watch(900.0, of = file) { end(it) })
            // Nor when it is read anew.
            file.loadBegan()
            assertNull("$aheadS s, anew", watch(300.0, of = file) { 1_000 + it })
            assertNull("$aheadS s in a playlist", watch(900.0, segment = 6.0, of = LiveProof()) { whole(end(it) / 6) * 6 })
        }
        // Ten minutes of it come at once, and more of it is made as fast as it plays.
        assertNull(watch(900.0, segment = 6.0) { (if (it < 20) 60 else 660) + whole(it / 6) * 6 })
        proof.isCertain()
        assertTrue("its playlist has dropped its beginning since", proof.isLive)
    }

    @Test
    fun `a channel makes up for a gap, and is found out all the same`() {
        // It stands for three quarters of a minute, and has caught up ten seconds later.
        val found = watch(330.0, segment = 6.0) {
            val sent = if (it < 20 || it > 76) it else if (it < 66) 20.0 else 26 + (it - 66) * 5
            60 + whole(sent / 6) * 6
        }
        assertTrue("after $found s", found != null && found > 200)
    }

    @Test
    fun `nor one of which a server sends minutes within a second or two, and then no more than is played`() {
        for (pace in listOf(5, 20, 30, 40)) for (aheadS in listOf(60, 120)) {
            assertNull("$pace times, $aheadS s", watch(900.0, of = LiveProof()) { it + minOf(pace * it, aheadS.toDouble()) })
        }
    }

    @Test
    fun `a channel whose server begins with twenty seconds is found out over any line`() {
        for (pace in listOf(1.5, 2.0, 3.0, 5.0, 20.0)) {
            val found = watch(120.0, of = LiveProof()) { minOf(pace * it, it + 20) }
            assertTrue("$pace times: after $found s", found != null && found in 60.0..105.0)
        }
    }

    @Test
    fun `where it is read anew the first end that is seen is no step, and a film keeps its length`() {
        watch(50.0, segment = 2.0) { 30 + whole(it / 2) * 2 }
        proof.loadBegan()
        assertNull(watch(50.0, segment = 2.0) { 90 + whole(it / 2) * 2 })
        val film = LiveProof()
        watch(20.0, segment = 6.0, of = film) { 90.0 }
        film.loadBegan()
        watch(5.0, segment = 6.0, of = film) { 90.0 }
        assertEquals(90_000L, film.lengthMs)
        film.loadBegan()
        watch(5.0, segment = 6.0, of = film) { 120.0 }
        assertNull("it has grown", film.lengthMs)
    }

    @Test
    fun `a film that comes as fast as it can is none`() {
        for (pace in listOf(0.0, 0.3, 0.8, 1.2, 3.0, 20.0)) {
            val proof = LiveProof()
            assertNull("$pace", watch(600.0, of = proof) { 10 + it * pace })
            assertNull("nobody lists it", proof.lengthMs)
        }
    }

    @Test
    fun `nor one that is still being made`() {
        // Parts of six seconds, and three of them in the time of one.
        assertNull(watch(300.0, segment = 6.0) { 60 + whole(it / 2) * 6 })
        assertNull(proof.lengthMs)
        assertNull(watch(20.0, segment = 6.0) { 960.0 })
        assertEquals("it is made", 960_000L, proof.lengthMs)
    }

    @Test
    fun `a playlist that stands still is a film's`() {
        assertNull(watch(17.0, segment = 6.0) { 90.0 })
        assertNull("the next segment may be late", proof.lengthMs)
        assertNull(watch(1.5, segment = 6.0) { 90.0 })
        assertEquals(90_000L, proof.lengthMs)
        // Its encoder was only away.
        assertNotNull(watch(90.0, segment = 6.0) { 96 + whole(it / 6) * 6 })
        assertNull(proof.lengthMs)
    }

    @Test
    fun `it is found out also where a player gives it up again and again and reads it anew`() {
        // Media3 does so after three and a half segments, and fifteen seconds are never over in one go.
        repeat(2) {
            assertNull(watch(7.0, segment = 2.0) { 8.0 })
            assertNull(proof.lengthMs)
            proof.loadBegan()
        }
        watch(2.0, segment = 2.0) { 8.0 }
        assertEquals(8_000L, proof.lengthMs)
        // Behind that it has grown, a little and unseen.
        proof.loadBegan()
        watch(14.0, segment = 2.0) { 10.0 }
        assertNull(proof.lengthMs)
    }

    @Test
    fun `a playlist that is another one all at once has no length from before`() {
        watch(20.0, segment = 6.0) { 90.0 }
        assertEquals(90_000L, proof.lengthMs)
        watch(1.0, segment = 6.0) { 30.0 }
        assertNull(proof.lengthMs)
    }

    @Test
    fun `what nobody sees counts for nothing`() {
        assertNull(watch(50.0, segment = 2.0) { 30 + whole(it / 2) * 2 })
        assertNull(watch(60.0) { null })
        assertNull(proof.lengthMs)
        assertNull(watch(50.0, segment = 2.0) { 140 + whole(it / 2) * 2 })
    }

    @Test
    fun `what is known is known`() {
        assertFalse(proof.isLive)
        proof.isCertain()
        proof.look(null, null, 0)
        assertTrue(proof.isLive)
    }
}
