package dev.akash.skyplayer.errors

import androidx.media3.common.C
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.source.SampleStream
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val FILM_MS = 6_000_000L

/** The plan's decision 13. */
class SourceEndTest {
    private fun facts(length: Boolean = false, durationMs: Long? = FILM_MS, reachedMs: Long = 0, tracks: Boolean = true) =
        SourceFacts().apply {
            sizeBytes = 1_000_000L.takeIf { length }
            hasTracks = tracks
            this.durationMs = durationMs
            this.reachedMs = reachedMs
        }

    /** Whether its first bytes are a film's, and whether it is known to be live. */
    private var beginsAsFilm = false
    private var isLive = false

    private fun end(facts: SourceFacts, isLiveHint: Boolean?) = SourceEnd(isLiveHint, facts, { beginsAsFilm }, { isLive })

    private fun answer(facts: SourceFacts, isLiveHint: Boolean? = null, position: Long = 500, received: Long = 500) =
        end(facts, isLiveHint).at(position, received)

    private fun data(facts: SourceFacts, isLiveHint: Boolean? = null, hasShown: Boolean = true) =
        end(facts, isLiveHint).ofData(hasShown)

    @Test
    fun `we hang up only where the rest can be asked for, and on a channel where another network takes it anyway`() {
        fun mayHangUp(facts: SourceFacts, hint: Boolean? = null) =
            listOf(false, true).map { end(facts, hint).mayHangUp(isOtherNetwork = it) }
        val always = listOf(true, true)
        val never = listOf(false, false)
        for (film in listOf(facts(length = true), facts(length = true, durationMs = null), facts())) {
            assertEquals("its server hasn't said that it sends parts", never, mayHangUp(film))
            assertEquals(always, mayHangUp(film.apply { beginsAnywhere = true }))
        }
        val channel = facts(durationMs = null, reachedMs = 9_000)
        for (hint in listOf(null, true)) assertEquals(listOf(false, true), mayHangUp(channel, hint))
        assertEquals("a film whose rest nobody has promised", never, mayHangUp(channel, hint = false))
        assertEquals(always, mayHangUp(facts(durationMs = null).apply { beginsAnywhere = true }, hint = false))
        assertEquals("nothing of it is there yet", always, mayHangUp(facts(tracks = false)))
    }

    @Test
    fun `neither a length nor a duration is a channel whose server hung up`() {
        val channel = facts(durationMs = null, reachedMs = 9_000)
        for (hint in listOf(null, true)) {
            assertNotNull(answer(channel, hint))
            assertEquals(End.BROKEN, data(channel, hint))
        }
        assertNull("a film, as the app knows", answer(channel, isLiveHint = false))
        assertEquals(End.END, data(channel, isLiveHint = false))
    }

    @Test
    fun `one that is a film in any case ends there, unless somebody says that it is a channel`() {
        for (isByHost in listOf(true, false)) {
            val film = facts(durationMs = null, reachedMs = 9_000).apply { sendsParts = isByHost }
            beginsAsFilm = !isByHost
            assertNull(answer(film))
            assertEquals(End.END, data(film))
            assertNotNull(answer(film, isLiveHint = true))
            assertEquals(End.BROKEN, data(film, isLiveHint = true))
            isLive = true
            assertNotNull("what is proven counts more", answer(film))
            assertEquals(End.BROKEN, data(film))
            isLive = false
        }
    }

    @Test
    fun `where nobody knows what it is, it ends if its server says so and has sent it far in advance`() {
        fun some(inAdvanceMs: Long, isSaid: Boolean) = facts(durationMs = null, reachedMs = 90_000).apply {
            this.inAdvanceMs = inAdvanceMs
            endsWithConnection = !isSaid
        }
        assertNull(answer(some(45_000, isSaid = true)))
        assertEquals(End.END, data(some(45_000, isSaid = true)))
        // Many a server of channels sends half a minute at once, and then as fast as it is played.
        for (channel in listOf(some(44_999, isSaid = true), some(60_000, isSaid = false))) {
            assertNotNull(answer(channel))
            assertEquals(End.BROKEN, data(channel))
        }
        isLive = true
        assertNotNull("one that is known to have no end", answer(some(45_000, isSaid = true)))
        assertEquals(End.BROKEN, data(some(45_000, isSaid = true)))
    }

    @Test
    fun `where the buffer holds less, six tenths of what it holds are far enough in advance`() {
        // A megabyte a second. The last answer may be all of the file, or only the end of it.
        fun end(inAdvanceMs: Long, capBytes: Int, received: Long = 90_000_000): End {
            val facts = facts(durationMs = null, reachedMs = 90_000).apply { this.inAdvanceMs = inAdvanceMs }
            val end = SourceEnd(isLiveHint = null, facts, capBytes = { capBytes })
            val isBroken = end.at(position = 90_000_000, received) != null
            return end.ofData(hasShown = true).also { assertEquals(it == End.BROKEN, isBroken) }
        }
        for (received in listOf(90_000_000L, 10_000_000L)) {
            assertEquals(End.END, end(inAdvanceMs = 14_400, capBytes = 24_000_000, received))
            assertEquals("a channel's rush", End.BROKEN, end(inAdvanceMs = 14_399, capBytes = 24_000_000, received))
        }
        assertEquals("a very small one", End.END, end(inAdvanceMs = 3_600, capBytes = 6_000_000))
        assertEquals(End.BROKEN, end(inAdvanceMs = 3_599, capBytes = 6_000_000))
        assertEquals("a large one", End.BROKEN, end(inAdvanceMs = 44_999, capBytes = 96_000_000))
        assertEquals(End.END, end(inAdvanceMs = 45_000, capBytes = 96_000_000))
    }

    @Test
    fun `how far in advance it comes counts from its first picture, and a pause takes nothing away`() {
        var nowMs = 5_000L
        val facts = SourceFacts { nowMs }
        val beganMs = 3_600_000L
        facts.read(beganMs)
        nowMs += 1_000
        for (seconds in 1..31) facts.read(beganMs + seconds * 1_000)
        assertEquals(30_000L, facts.inAdvanceMs)
        nowMs += 600_000
        facts.read(beganMs + 32_000)
        assertEquals(30_000L to beganMs + 32_000, facts.run { inAdvanceMs to reachedMs })
    }

    @Test
    fun `a clock that jumps in the stream is nothing that came in advance`() {
        var nowMs = 5_000L
        val facts = SourceFacts { nowMs }
        for (seconds in 0..60) {
            facts.read(seconds * 1_000L + if (seconds < 30) 0 else 3_600_000)
            nowMs += 1_000
        }
        assertEquals(0L to 3_660_000L, facts.run { inAdvanceMs to reachedMs })
        assertEquals("and what it has is a minute", 3_601_000L to 59_000L, facts.run { jumpedMs(reachedMs) to readMs })
        assertEquals("the sound may not have jumped yet", 0L, facts.jumpedMs(29_900))
        assertEquals("and then it has", 3_601_000L, facts.jumpedMs(3_630_000))
    }

    @Test
    fun `nobody can say it is the end where the connection was only closed and nothing names a length`() {
        fun closed(length: Boolean, durationMs: Long?) = facts(length, durationMs).apply { endsWithConnection = true }
        assertTrue(closed(length = false, durationMs = null).isEndUnsure)
        assertFalse(closed(length = true, durationMs = null).isEndUnsure)
        assertFalse(closed(length = false, durationMs = FILM_MS).isEndUnsure)
        assertFalse(facts(durationMs = null).isEndUnsure)
        val end = end(facts(durationMs = null), isLiveHint = null)
        end.answered(0, mapOf("Connection" to listOf("close")))
        assertTrue(end.facts.isEndUnsure)
        end.answered(0, mapOf("transfer-encoding" to listOf("chunked")))
        assertFalse(end.facts.isEndUnsure)
        // The rest of it, behind a break.
        end.answered(500, mapOf("Connection" to listOf("close"), "content-length" to listOf("500")))
        assertFalse(end.facts.isEndUnsure)
    }

    @Test
    fun `only a film that names neither its length nor its duration has to go on by itself`() {
        val nameless = facts(durationMs = null)
        assertTrue(end(nameless, isLiveHint = false).goesOnByItself)
        assertFalse("it may be a channel", end(nameless, isLiveHint = null).goesOnByItself)
        beginsAsFilm = true
        assertTrue(end(nameless, isLiveHint = null).goesOnByItself)
        // Media3 goes on with these, or has read nothing yet.
        val others = listOf(facts(length = true, durationMs = null), facts(), facts(tracks = false, durationMs = null))
        for (other in others) assertFalse(end(other, isLiveHint = false).goesOnByItself)
    }

    @Test
    fun `read from its start again, only what the host has said of itself still counts`() {
        val before = facts(length = true, reachedMs = 9_000).apply {
            beginsAnywhere = true
            sendsParts = true
            endsWithConnection = true
        }
        val anew = before.anew()
        assertEquals(listOf(true, true), anew.run { listOf(beginsAnywhere, sendsParts) })
        assertEquals(listOf(false, false, false), anew.run { listOf(knowsLength, hasTracks, endsWithConnection) })
        assertEquals(null to 0L, anew.run { durationMs to reachedMs })
    }

    @Test
    fun `without a length, more than five missing seconds are a broken connection`() {
        assertNotNull(answer(facts(reachedMs = FILM_MS - 5_001)))
        assertNull(answer(facts(reachedMs = FILM_MS - 5_000)))
        assertNull(answer(facts(reachedMs = FILM_MS + 90_000)))
        assertNotNull("whatever the app thinks", answer(facts(), isLiveHint = false))
    }

    @Test
    fun `where the server named a length, an answer ends where it does`() {
        assertNull(answer(facts(length = true)))
        assertNull(answer(facts(length = true, durationMs = null)))
    }

    @Test
    fun `when nothing more comes, the connection isn't to blame`() =
        assertNull(answer(facts(reachedMs = 1_000), received = 0))

    @Test
    fun `an empty film is a broken connection`() {
        assertNotNull(answer(facts(tracks = false, durationMs = null), position = 0, received = 0))
        assertNotNull(answer(facts(length = true), isLiveHint = false, position = 0, received = 0))
    }

    @Test
    fun `while it isn't known what it is, an answer just ends`() =
        assertNull(answer(facts(tracks = false, durationMs = null)))

    @Test
    fun `a tenth may be missing at the end, more is a file that was cut off`() {
        for (length in listOf(true, false)) {
            assertEquals(End.END, data(facts(length, reachedMs = FILM_MS)))
            assertEquals(End.END, data(facts(length, reachedMs = FILM_MS + 60_000)))
            assertEquals(End.END, data(facts(length, reachedMs = FILM_MS * 9 / 10)))
            assertEquals(End.CUT_OFF, data(facts(length, reachedMs = FILM_MS * 9 / 10 - 1)))
        }
    }

    @Test
    fun `a file with a length but without a duration ends where it ends`() =
        assertEquals(End.END, data(facts(length = true, durationMs = null)))

    @Test
    fun `an end before anything was shown is no end`() {
        assertEquals(End.CUT_OFF, data(facts(reachedMs = FILM_MS), hasShown = false))
        assertEquals(End.CUT_OFF, data(facts(durationMs = null), isLiveHint = false, hasShown = false))
    }

    private inline fun <reified T> saying(vararg answers: Pair<String, Any?>): T =
        Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, method, _ ->
            answers.toMap().getValue(method.name)
        } as T

    private fun renderer(type: Int, hasMore: Boolean, state: Int = Renderer.STATE_STARTED, isReady: Boolean = false) =
        saying<Renderer>(
            "getTrackType" to type,
            "getState" to state,
            "isReady" to isReady,
            "isEnded" to false,
            "getStream" to saying<SampleStream>("isReady" to hasMore),
        )

    @Test
    fun `an outage is no sound that never gets ready`() {
        val sound = C.TRACK_TYPE_AUDIO
        assertTrue(isSoundDue(listOf(renderer(sound, hasMore = true))))
        assertFalse("nothing has come", isSoundDue(listOf(renderer(sound, hasMore = false))))
        assertFalse(isSoundDue(listOf(renderer(sound, hasMore = true, isReady = true))))
        assertFalse(isSoundDue(listOf(renderer(sound, hasMore = true, state = Renderer.STATE_DISABLED))))
        assertFalse(isSoundDue(listOf(renderer(C.TRACK_TYPE_VIDEO, hasMore = true))))
    }
}
