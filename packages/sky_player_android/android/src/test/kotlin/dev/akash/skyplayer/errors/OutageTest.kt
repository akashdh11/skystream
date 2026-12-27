package dev.akash.skyplayer.errors

import androidx.media3.common.C
import dev.akash.skyplayer.Alarms
import dev.akash.skyplayer.net.WholeFileInstead
import dev.akash.skyplayer.net.brokenConnection
import dev.akash.skyplayer.pigeon.FailureKindMessage
import java.util.concurrent.CountDownLatch
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

private const val PICTURE = "picture"
private const val SOUND = "sound"
private const val PLAYLIST = "playlist"

/** The rules for a broken connection, on a clock of the test's own. */
class OutageTest {
    private var nowMs = 1_000_000L
    private var outage = Outage(isTorrent = false, { nowMs })
    private val broken = Failure(FailureKindMessage.NETWORK, "The connection broke")

    private fun fails(
        address: String = PICTURE,
        fault: LoadFault = LoadFault.CONNECTION,
        retryAfterMs: Long? = null,
        place: Long = 0,
        isFile: Boolean = false,
        failure: Failure = broken,
        isText: Boolean = false,
        followsGap: Boolean = false,
        isSilent: Boolean = false,
        endedAgoMs: Long? = null,
    ) = outage.failed(
        FailedLoad(
            address, place, fault, failure, retryAfterMs, isFile, isText = isText, followsGap = followsGap, isSilent = isSilent,
            endedAgoMs = endedAgoMs,
        ),
    )

    private fun busy() = Failure(FailureKindMessage.NETWORK, "The server answered with an error", httpStatus = 429)

    private fun pass(seconds: Int) {
        nowMs += seconds * 1_000L
    }

    private fun torrent() {
        outage = Outage(isTorrent = true, { nowMs })
    }

    private fun play() = outage.pictures(areThere = true)

    private fun stand() = outage.pictures(areThere = false)

    private fun isOver() = outage.look().over != null

    // Before the first picture.

    @Test
    fun `before the first picture a connection is tried once more after a second`() {
        assertEquals(1_000L, fails())
        assertNull(fails())
    }

    @Test
    fun `each load has that try of its own`() {
        fails(PLAYLIST)
        outage.concluded(PLAYLIST)
        assertEquals(1_000L, fails(PICTURE))
        assertEquals(1_000L, fails(SOUND))
        assertNull(fails(PICTURE))
    }

    @Test
    fun `before the first picture a server is waited for as long as it says, but five seconds at most`() {
        for ((says, waits) in mapOf(0L to 1_000L, 3_000L to 3_000L, 90_000L to 5_000L)) {
            outage = Outage(isTorrent = false, { nowMs })
            assertEquals(waits, fails(retryAfterMs = says))
            assertNull(fails(retryAfterMs = says))
        }
    }

    @Test
    fun `before the first picture everything else counts at once`() {
        assertNull(fails(fault = LoadFault.ANSWER))
        assertNull(fails(fault = LoadFault.FINAL))
    }

    @Test
    fun `before the first picture a file has three tries at each place but its start`() {
        assertEquals(1_000L, fails(place = 0, isFile = true))
        assertNull(fails(place = 0, isFile = true))
        for (place in listOf(500L, 900L)) {
            // The way there reads something, which doesn't count: the reader comes no further.
            outage.received(PICTURE, place + 4)
            repeat(2) { assertEquals(1_000L, fails(place = place, isFile = true)) }
            assertNull(fails(place = place, isFile = true))
        }
    }

    @Test
    fun `before the first picture nothing is told, and no minute runs`() {
        fails()
        pass(seconds = 100)
        val look = outage.look()
        assertNull(look.tell)
        assertNull(look.over)
        assertNull(look.againInMs)
    }

    @Test
    fun `where media has come already, a load has four more tries before the first picture`() {
        // All is calm when it comes.
        outage.received(PICTURE, 1)
        assertEquals(listOf(1_000L, 1_000, 2_000, 4_000, null), List(5) { fails(SOUND) })
        assertEquals("each load for itself", 1_000L, fails(PLAYLIST))
        // The app waits 25 s for the first picture.
        val waits = List(4) { checkNotNull(fails("text", retryAfterMs = 90_000)) }
        assertEquals(List(4) { 5_000L }, waits)
        assertNull(fails("text", retryAfterMs = 90_000))
        assertEquals("a 0", listOf(1_000L, 1_000, 2_000, 4_000, null), List(5) { fails("other", retryAfterMs = 0) })
    }

    @Test
    fun `it counts from the moment that media has come`() {
        assertEquals(1_000L, fails(SOUND))
        outage.received(PICTURE, 1)
        assertEquals(listOf(1_000L, 2_000, 4_000, null), List(4) { fails(SOUND) })
    }

    @Test
    fun `media that has come changes nothing for another answer, nor for a file on its way to its index`() {
        outage.received(PICTURE, 1)
        assertNull(fails(fault = LoadFault.ANSWER))
        assertNull(fails(fault = LoadFault.FINAL))
        assertEquals(listOf(1_000L, null), List(2) { fails(place = 0, isFile = true) })
        assertEquals(listOf(1_000L, 1_000, null), List(3) { fails(place = 500, isFile = true) })
    }

    @Test
    fun `what the last ExoPlayer got says nothing about the next one, and what came before a break still counts`() {
        outage.received(PICTURE, 1)
        outage.builtAnew()
        assertEquals(listOf(1_000L, null), List(2) { fails(SOUND) })
        outage.received(PICTURE, 1)
        outage.forget()
        assertEquals(listOf(1_000L, 1_000, 2_000, 4_000, null), List(5) { fails(SOUND) })
    }

    // After it.

    @Test
    fun `after the first picture it is tried again and again, at longer and longer intervals`() {
        play()
        assertEquals(listOf(0L, 1_000, 2_000, 4_000, 5_000, 5_000), List(6) { fails() })
    }

    @Test
    fun `while the picture stands and somebody waits, it is tried every two seconds at least`() {
        play()
        stand()
        assertEquals(listOf(0L, 1_000, 2_000, 2_000, 2_000), List(5) { fails() })
        assertEquals("the server's word comes first", 12_000L, fails(retryAfterMs = 12_000))
        play()
        assertEquals("the buffer plays again", 5_000L, fails())
        stand()
        outage.wanted(false)
        assertEquals("nobody waits", 3_000L, fails())
        outage.wanted(true)
        assertEquals(listOf(0L, 1_000, 2_000, 2_000, 2_000), List(5) { outage.restartAfterMs() })
    }

    @Test
    fun `then a server is waited for as long as it says, but thirty seconds at most`() {
        play()
        assertEquals(12_000L, fails(retryAfterMs = 12_000))
        assertEquals(30_000L, fails(retryAfterMs = 3_600_000))
    }

    @Test
    fun `a server that says that it is busy isn't asked every two seconds, nor without a pause because it says 0`() {
        val busy = busy()
        play()
        stand()
        assertEquals(listOf(1_000L, 2_000, 4_000, 8_000, 8_000), List(5) { fails(failure = busy) })
        assertEquals(listOf(1_000L, 2_000, 4_000), List(3) { fails(SOUND, retryAfterMs = 0, failure = busy) })
        assertEquals(12_000L, fails(retryAfterMs = 12_000, failure = busy))
    }

    @Test
    fun `any other answer has three more tries within five seconds`() {
        play()
        val waits = List(3) { checkNotNull(fails(fault = LoadFault.ANSWER)) }
        assertTrue("$waits", waits.sum() <= 5_000)
        assertNull(fails(fault = LoadFault.ANSWER))
    }

    // A server that refuses, by the table that all engines share.

    @Test
    fun `while more than ten seconds of the film are left, a refused link is asked for less and less often`() {
        for (isFile in listOf(true, false)) {
            begin()
            assertEquals("$isFile", listOf(500L, 1_000, 5_000, 10_000, 15_000, 20_000, 20_000), turns(7, isFile, 25_000))
        }
    }

    @Test
    fun `with ten seconds left it is asked for at once, and then every five`() {
        begin()
        assertEquals(listOf(0L, 5_000, 5_000, 5_000), turns(4, aheadMs = 10_000))
        assertEquals("the viewer has gone back", listOf(15_000L, 20_000), turns(2, aheadMs = 12_000))
    }

    @Test
    fun `where the picture stands too, and from twenty seconds on every ten`() {
        begin()
        stand()
        assertEquals(listOf(0L, 5_000, 5_000), turns(3))
        pass(seconds = 19)
        assertEquals(listOf(5_000L), turns(1))
        pass(seconds = 1)
        assertEquals(listOf(10_000L, 10_000), turns(2))
        play()
        assertEquals("it plays a little further", listOf(20_000L), turns(1, aheadMs = 15_000))
    }

    @Test
    fun `while it is paused it isn't asked for at all, however little is left`() {
        begin()
        outage.wanted(false)
        assertEquals(listOf(null, null), turns(2, aheadMs = 2_000))
        stand()
        assertEquals(listOf(null), turns(1))
        outage.wanted(true)
        outage.look(aheadMs = 0)
        assertEquals(5_000L, outage.turnMs(PICTURE))
    }

    @Test
    fun `while another link is tried what is refused has no turn, and when that has the film nothing is wrong any more`() {
        play()
        turns(3, aheadMs = 60_000)
        assertNotNull(outage.turnMs(PICTURE))
        outage.holds(true)
        assertNull(outage.turnMs(PICTURE))
        // One more is tried in its place.
        outage.holds(true)
        outage.holds(false)
        assertNull(outage.turnMs(PICTURE))
        outage.holds(false)
        assertNotNull(outage.turnMs(PICTURE))
        outage.goesOnFrom("another", 1_000)
        assertTrue(outage.isCalm)
        assertFalse(outage.isRefused)
        assertNull(outage.look(aheadMs = 0).tell)
        assertEquals("a refusal of that one is another", listOf(500L), turns(1, aheadMs = 60_000))
    }

    @Test
    fun `nothing else waits for a turn`() {
        begin()
        repeat(4) { refuses() }
        fails(SOUND)
        assertEquals(listOf(0L, 0L), listOf(SOUND, PLAYLIST).map(outage::turnMs))
        outage.received(PICTURE, 1)
        assertEquals("nor what has come", 0L, outage.turnMs(PICTURE))
    }

    @Test
    fun `a connection that breaks after a refusal has its own waits only`() {
        begin()
        repeat(4) { refuses() }
        assertEquals(0L, fails())
        assertEquals(0L, outage.turnMs(PICTURE))
        refuses()
        assertEquals("and the server's count goes on", 15_000L, outage.turnMs(PICTURE))
        outage.received(PICTURE, 1)
        refuses()
        assertEquals("another time", 500L, outage.turnMs(PICTURE))
    }

    @Test
    fun `picture and sound that are refused have one row of waits between them`() {
        begin()
        val waits = List(6) { turn ->
            val address = if (turn % 2 == 0) PICTURE else SOUND
            assertNotNull(fails(address, LoadFault.ANSWER, failure = refusal))
            outage.look(aheadMs = 25_000)
            outage.turnMs(address)
        }
        assertEquals(listOf(500L, 1_000, 5_000, 10_000, 15_000, 20_000), waits)
    }

    @Test
    fun `they ask one after the other, and when one is let in the other goes at once`() {
        val times = OutageTimes(refusedMs = listOf(1_000))
        outage = Outage(isTorrent = false, { nowMs }, times)
        play()
        for (address in listOf(PICTURE, SOUND)) fails(address, LoadFault.ANSWER, failure = refusal)
        val asked = LinkedBlockingQueue<String>()
        for (address in listOf(PICTURE, SOUND)) thread { outage.awaitTurn(address).also { asked += address } }
        val first = asked.poll(5, TimeUnit.SECONDS)!!
        assertNull("it has a turn of its own", asked.poll(250, TimeUnit.MILLISECONDS))
        assertNotNull(asked.poll(5, TimeUnit.SECONDS))

        thread { outage.awaitTurn(PICTURE).also { asked += PICTURE } }
        assertNotNull(asked.poll(5, TimeUnit.SECONDS))
        val waits = thread { outage.awaitTurn(SOUND).also { asked += SOUND } }
        waits.join(100)
        val sinceNs = System.nanoTime()
        outage.letIn(PICTURE)
        assertEquals(SOUND, asked.poll(5, TimeUnit.SECONDS))
        assertTrue("$first", System.nanoTime() - sinceNs < 800_000_000)
    }

    @Test
    fun `a text whose server is away is given up after a while, and is no outage`() {
        fun fails(followsGap: Boolean = false) = fails("text", isText = true, followsGap = followsGap)
        begin()
        outage.received(PICTURE, 1)
        assertEquals(listOf(1_000L, 1_000, 2_000, 4_000, null), List(5) { fails() })
        stand()
        assertNull(outage.look(aheadMs = 0).tell)
        pass(100)
        assertFalse(isOver())
        outage.concluded("text")

        // One that says nothing takes its time for each answer.
        assertNotNull(fails())
        pass(15)
        assertNull(fails())
        outage.concluded("text")
        assertNull("nor does anybody wait for the one after it", fails(followsGap = true))
        outage.concluded("text")

        // Where the film is away too, or there is no network, the text waits as that does.
        assertNotNull(fails(PICTURE))
        assertTrue(List(20) { fails(followsGap = true) }.none { it == null })
        outage.concluded("text")
        outage.received(PICTURE, 2)
        outage.network(isThere = false)
        assertTrue(List(20) { fails(followsGap = true) }.none { it == null })
    }

    @Test
    fun `before the first picture a text holds nobody up`() {
        outage.received(PICTURE, 1)
        assertEquals(listOf(1_000L, null), List(2) { fails("text", isText = true) })
        assertNull(fails("other", LoadFault.ANSWER, failure = refusal, isText = true))
        play()
        stand()
        assertNull("and it isn't the film that is refused", outage.look(aheadMs = 0).tell)
    }

    @Test
    fun `what comes after a gap is asked for once, but where the film is refused it waits for its turn`() {
        fun fails(isText: Boolean) =
            fails("other", LoadFault.ANSWER, failure = refusal, isText = isText, followsGap = true)
        begin()
        assertNull(fails(isText = true))
        outage.concluded("other")
        refuses()
        assertEquals(0L, fails(isText = true))
    }

    @Test
    fun `a text whose server says nothing costs the film one wait, and less and less often`() {
        val silent = FailedLoad("text", 0, LoadFault.CONNECTION, broken, isText = true, isSilent = true)
        /** For how many seconds no text is asked for, once this one has been left out. */
        fun rest(): Int {
            assertNull("it isn't asked twice", fails("text", isText = true, isSilent = true))
            outage.leaveOut(silent, brokenConnection())
            outage.concluded("text")
            return generateSequence(0, Int::inc).takeWhile { outage.restsText.also { pass(1) } }.count()
        }
        begin()
        assertEquals(listOf(30, 60, 120, 240, 240), List(5) { rest() })
        assertNull("nor one that hangs up at once by then", fails("text", isText = true))
        outage.arrived(C.TRACK_TYPE_TEXT)
        outage.concluded("text")
        assertEquals("it has its tries again when some has come", 1_000L, fails("text", isText = true))
        assertEquals(30, rest())
        fails("text", isText = true, isSilent = true)
        outage.leaveOut(silent, brokenConnection())
        outage.network(isThere = false)
        assertTrue(outage.restsText)
        outage.network(isThere = true)
        assertFalse("it may only have been the network", outage.restsText)
    }

    @Test
    fun `behind a channel's gap the next part has its tries, but not while the picture stands`() {
        val missing = Failure(FailureKindMessage.NETWORK, "The server answered with an error", httpStatus = 404)
        fun row(address: String) = List(4) { fails(address, LoadFault.ANSWER, failure = missing, followsGap = true) }
        begin()
        assertEquals(listOf(0L, 1_000, 3_000, null), row("5.ts"))
        stand()
        assertEquals(List(4) { null }, row("6.ts"))
    }

    @Test
    fun `what is left out is so until its load is over, or everything is asked for anew`() {
        fun load(address: String, followsGap: Boolean = false, fault: LoadFault = LoadFault.ANSWER) =
            FailedLoad(address, 0, fault, refusal, isText = true, followsGap = followsGap)
        begin()
        val error = brokenConnection()
        for (ends in listOf({ outage.concluded("text") }, outage::builtAnew, outage::forget)) {
            outage.leaveOut(load("text"), error)
            assertSame(error, outage.gapAt("text", 0)?.cause)
            assertNull(outage.gapAt("text", 5))
            ends()
            assertNull(outage.gapAt("text", 0))
        }
        outage.leaveOut(load("1", followsGap = true), error)
        outage.leaveOut(load("2", fault = LoadFault.CONNECTION), error)
        assertFalse("one that is there and has no text answers at once", outage.restsText)
        outage.leaveOut(load("3", followsGap = true, LoadFault.CONNECTION), error)
        assertTrue(outage.restsText)
        pass(60)
        assertFalse(outage.restsText)
    }

    @Test
    fun `a text that the server doesn't have is given up, and nobody hears of it`() {
        fun fails() = fails("text", LoadFault.ANSWER, failure = refusal, isText = true)
        begin()
        assertEquals(listOf(0L, 1_000, 3_000, null), List(4) { fails() })
        assertEquals(0L, outage.turnMs("text"))
        assertFalse(outage.isRefused)
        assertNull(outage.look(aheadMs = 0).tell)
        outage.concluded("text")

        // Where the film is refused, too, it waits with that, and doesn't hold it up when it is there again.
        refuses()
        assertEquals(0L, fails())
        assertEquals(1_000L, outage.turnMs("text"))
        assertTrue(outage.isRefused)
        outage.received(PICTURE, 1)
        assertFalse(outage.isRefused)
        fails(PICTURE)
        assertEquals("the film has another trouble now", 500L, outage.turnMs("text"))
    }

    @Test
    fun `a refusal is told once and at once, and is over with the next byte`() {
        begin()
        repeat(2) {
            refuses()
            assertEquals(refusal, outage.look(aheadMs = 25_000).tell)
            refuses()
            assertNull("while it plays", outage.look(aheadMs = 20_000).tell)
            stand()
            assertNull("when it stands", outage.look(aheadMs = 0).tell)
            play()
            outage.received(PICTURE, it + 1L)
            assertNull(outage.look(aheadMs = 0).againInMs)
        }
    }

    @Test
    fun `a refusal is told where the connection had broken before, and its minute began then`() {
        begin()
        stand()
        fails()
        assertEquals(broken, outage.look().tell)
        pass(seconds = 50)
        refuses()
        assertEquals(refusal, outage.look().tell)
        fails()
        assertNull("it stays one", outage.look().tell)
        pass(seconds = 9)
        assertNull(outage.look().over)
        pass(seconds = 1)
        assertEquals(refusal, outage.look().over)
        assertNull(refuses())
    }

    @Test
    fun `as long as the film plays nothing is over, and it is looked every second at what is left of it`() {
        begin()
        refuses()
        assertEquals(1_000L, outage.look(aheadMs = 25_000).againInMs)
        pass(seconds = 300)
        assertNotNull(refuses())
        assertNull("little is left", outage.look(aheadMs = 9_000).againInMs)
        outage.wanted(false)
        assertNull("it is paused", outage.look(aheadMs = 25_000).againInMs)
    }

    @Test
    fun `before the first picture a refusal counts at once, also for a torrent`() {
        assertNull(refuses())
        torrent()
        assertNotNull("its server is our own", refuses())
        assertEquals(0L, outage.turnMs(PICTURE))
    }

    // One that allows a connection, and counts for a while the one that has just ended.

    @Test
    fun `right after a connection of ours has ended a refusal counts only three seconds after that end`() {
        assertEquals(listOf(900L, 1_950L, null), listOf(100L, 1_050L, 3_050L).map { refuses(endedAgoMs = it) })
        assertNull("nor is anybody told", outage.look().tell)
        assertNull("it has counted at that place", refuses(endedAgoMs = 100))
        assertEquals("and at no other", 900L, refuses(place = 700, endedAgoMs = 100))
        assertNull("a playlist's part has rules of its own", refuses(isFile = false, endedAgoMs = 100))
        assertEquals("so has a server without time", 1_000L, fails(place = 900, isFile = true, failure = busy(), endedAgoMs = 100))
    }

    @Test
    fun `in the middle of a film it is told at once, and asked for a second and three seconds after that end, however little is left`() {
        for (aheadMs in listOf(0L, 25_000L)) {
            begin()
            val turns = listOf(100L, 1_050L, 3_050L).mapIndexed { turn, agoMs ->
                assertEquals(0L, refuses(endedAgoMs = agoMs))
                assertEquals(refusal.takeIf { turn == 0 }, outage.look(aheadMs).tell)
                outage.turnMs(PICTURE)
            }
            assertEquals("$aheadMs", listOf(900L, 1_950L, 5_000L), turns)
        }
    }

    @Test
    fun `a jump meanwhile doesn't use up its turns, and little that is left doesn't bring them forward`() {
        begin()
        for (agoMs in listOf(100L, 200L, 300L, 400L)) {
            refuses(endedAgoMs = agoMs)
            outage.look(aheadMs = 25_000)
            assertEquals(1_000 - agoMs, outage.turnMs(PICTURE))
            outage.concluded(PICTURE)
        }
        refuses(endedAgoMs = 1_000)
        assertFalse(goesOnAfter { outage.look(aheadMs = 5_000) })
    }

    @Test
    fun `where something has come already, a refusal before the first picture is told with that`() {
        outage.received(PICTURE, 1_000)
        assertNull(refuses())
        assertNull(outage.look(aheadMs = 9_000).tell)
        outage.pictures(areThere = true)
        assertEquals(refusal, outage.look(aheadMs = 9_000).tell)
    }

    @Test
    fun `a part of a film that is refused before the first picture is tried until that is there`() {
        outage.received(SOUND, 1_000)
        assertEquals(listOf(1_000L, 1_000, 2_000, 4_000, null), List(5) { refuses(isFile = false) })

        outage = Outage(isTorrent = false, { nowMs })
        outage.received(SOUND, 1_000)
        assertEquals(1_000L, refuses(isFile = false))
        play()
        assertEquals("from now on it has its turns", 0L, refuses(isFile = false))
        assertEquals(500L, outage.turnMs(PICTURE))
    }

    @Test
    fun `where the open before has left something of the film, its server may fail before the first picture as after it`() {
        var hasFilm = true
        outage.hasFilm = { hasFilm }
        repeat(8) { assertNotNull("try $it", fails(isFile = true)) }
        assertEquals(0L, refuses())
        assertEquals("it has its turns", 500L, outage.turnMs(PICTURE))
        assertNull("nobody hears of it as yet", outage.look(aheadMs = 60_000).tell)
        play()
        assertEquals(refusal, outage.look(aheadMs = 60_000).tell)

        outage = Outage(isTorrent = false, { nowMs })
        outage.hasFilm = { hasFilm }
        assertEquals(0L, refuses())
        hasFilm = false
        assertNull("Media3 has read all of it, and the error counts", refuses())
        play()
        assertEquals("the app hears of it with the picture", refusal, outage.look(aheadMs = 5_000).tell)
        assertEquals("when that has played out it is prepared anew", 5_000L, outage.restartAfterMs(isRefused = true))
    }

    @Test
    fun `what passes on the way back to a place is a sign of life, but not a second time`() {
        begin()
        stand()
        fails()
        pass(50)
        outage.passes(1_000)
        pass(50)
        assertFalse("ten seconds are left", isOver())
        outage.passes(1_000)
        pass(10)
        assertTrue("that came before", isOver())

        outage = Outage(isTorrent = false, { nowMs })
        play()
        stand()
        fails()
        outage.passes(500)
        outage.received(PICTURE, 1_000)
        fails()
        pass(50)
        outage.passes(400)
        pass(50)
        assertFalse("another outage counts anew", isOver())
    }

    @Test
    fun `before the first picture no more of a film is read through than from a server that sends all of it`() {
        outage.readsThrough(4_000_000)
        val error = assertThrows(WholeFileInstead::class.java) { outage.readsThrough(4_000_001) }
        assertSame("the rules know it again", error, outage.hasCounted)
        play()
        stand()
        outage.readsThrough(Long.MAX_VALUE)
    }

    @Test
    fun `a text that is refused before the first picture isn't the film`() {
        outage.received(PICTURE, 1_000)
        assertNull(fails("text", LoadFault.ANSWER, failure = refusal, isText = true))
        play()
        assertNull(outage.look(aheadMs = 0).tell)
        assertFalse(outage.isRefused)
    }

    @Test
    fun `a part of a channel may be gone, and only what doesn't come by a new playlist either is refused`() {
        fun fails() = outage.failed(
            FailedLoad(PICTURE, 0, LoadFault.ANSWER, refusal, retryAfterMs = null, isFile = false, mayBePast = true),
        )
        begin()
        assertEquals(listOf(0L, 1_000, 3_000, null), List(4) { fails() })
        assertNull(outage.look(aheadMs = 0).tell)
        outage.concluded(PICTURE)
        assertEquals("another part", 0L, fails())
        outage.noted(refusal)
        assertEquals(refusal, outage.look(aheadMs = 0).tell)
        assertNull("the player asks by its playlist", fails())
        assertEquals(List(3) { 5_000L }, List(3) { outage.restartAfterMs(isRefused = true) })
        stand()
        pass(seconds = 20)
        assertEquals("as with a film", 10_000L, outage.restartAfterMs(isRefused = true))
    }

    @Test
    fun `a channel's refusal is over with a whole part of what was refused, or with the picture, and not before`() {
        fun fails() = outage.failed(
            FailedLoad(
                PICTURE, 0, LoadFault.ANSWER, refusal, isFile = false, mayBePast = true, trackType = C.TRACK_TYPE_VIDEO,
            ),
        )
        for (end in listOf({ outage.arrived(C.TRACK_TYPE_VIDEO) }, { play() })) {
            begin()
            stand()
            repeat(4) { fails() }
            outage.concluded(PICTURE)
            outage.noted(refusal)
            assertEquals(refusal, outage.look(aheadMs = 0).tell)
            outage.builtAnew()
            outage.received(SOUND, 1_000)
            outage.received("front", 1_000)
            outage.arrived(C.TRACK_TYPE_AUDIO)
            assertNull("one ask for each playlist", fails())
            outage.concluded(PICTURE)
            outage.noted(refusal)
            assertNull("it is told once", outage.look(aheadMs = 0).tell)
            end()
            assertFalse(outage.isRefused)
            assertTrue(outage.isCalm)
        }
    }

    /** Runs [change] while a loader waits for its turn, and says whether it went on by itself after it. */
    private fun goesOnAfter(change: () -> Unit): Boolean {
        val loader = thread { runCatching { outage.awaitTurn(PICTURE) } }
        loader.join(200)
        assertTrue("it waits", loader.isAlive)
        change()
        loader.join(1_000)
        return !loader.isAlive.also { if (it) loader.interrupt() }
    }

    private fun refusedLongAgo(aheadMs: Long = 25_000) {
        begin()
        turns(6, aheadMs = aheadMs)
    }

    @Test
    fun `whoever waits for its turn goes on when little is left, when the picture stands, and when the network is back`() {
        refusedLongAgo()
        assertFalse(goesOnAfter { outage.look(aheadMs = 11_000) })
        assertTrue(goesOnAfter { outage.look(aheadMs = 10_000) })
        assertFalse("only once", goesOnAfter { outage.look(aheadMs = 9_000) })
        refusedLongAgo()
        assertTrue(goesOnAfter { stand().also { outage.look() } })
        refusedLongAgo()
        outage.network(false)
        assertTrue(goesOnAfter { outage.network(true) })
        refusedLongAgo()
        assertTrue("somebody is back", goesOnAfter { outage.forget() })
    }

    /** With each jump the picture stands for a moment, and then it is there again. */
    @Test
    fun `a jump inside of what is loaded asks for nothing, and a picture that stands for a second does`() {
        refusedLongAgo()
        repeat(3) {
            assertFalse(goesOnAfter { stand().also { outage.look(aheadMs = 25_000) } })
            play()
            outage.look(aheadMs = 25_000)
        }
        stand()
        assertEquals("it is looked at again", 1_000L, outage.look(aheadMs = 25_000).againInMs)
        assertTrue(goesOnAfter { pass(seconds = 1).also { outage.look(aheadMs = 25_000) } })
    }

    @Test
    fun `when the open is over nobody asks once more`() {
        for (waits in listOf<() -> Unit>({ outage.awaitTurn(PICTURE) }, { outage.pause(20_000) })) {
            refusedLongAgo()
            var error: Throwable? = null
            val loader = thread { error = runCatching(waits).exceptionOrNull() }
            loader.join(100)
            assertTrue(loader.isAlive)
            outage.close()
            loader.join(5_000)
            assertEquals(InterruptedException::class.java, error?.javaClass)
        }
    }

    @Test
    fun `in a pause it waits until somebody plays, and then asks at once`() {
        refusedLongAgo()
        assertFalse(goesOnAfter { outage.wanted(false) })
        assertFalse(goesOnAfter { stand().also { outage.look() } })
        assertTrue(goesOnAfter { outage.wanted(true) })
    }

    @Test
    fun `a load that is cancelled doesn't wait for its turn any longer`() {
        refusedLongAgo()
        var error: Throwable? = null
        val loader = thread { error = runCatching { outage.awaitTurn(PICTURE) }.exceptionOrNull() }
        loader.interrupt()
        loader.join(5_000)
        assertEquals(InterruptedException::class.java, error?.javaClass)
    }

    /** A film that plays, in an open of its own. */
    private fun begin() {
        outage = Outage(isTorrent = false, { nowMs })
        play()
    }

    private val refusal = Failure(FailureKindMessage.EXPIRED, "The server said no", httpStatus = 403)

    private fun refuses(isFile: Boolean = true, place: Long = 0, endedAgoMs: Long? = null) =
        fails(fault = LoadFault.ANSWER, place = place, isFile = isFile, failure = refusal, endedAgoMs = endedAgoMs)

    /** So many refusals, and how long it waits after each. */
    private fun turns(count: Int, isFile: Boolean = true, aheadMs: Long = 0) = List(count) {
        assertNotNull(refuses(isFile))
        outage.look(aheadMs)
        outage.turnMs(PICTURE)
    }

    @Test
    fun `a film that is gone, or wants a login, counts at once, and a part of a stream has its three tries`() {
        for (status in listOf(401, 404, 410)) {
            play()
            assertNull("$status", fails(fault = LoadFault.ANSWER, isFile = true, failure = answer(status)))
            repeat(3) { assertNotNull("$status", fails(SOUND, LoadFault.ANSWER, failure = answer(status))) }
            assertNull("$status", fails(SOUND, LoadFault.ANSWER, failure = answer(status)))
            outage = Outage(isTorrent = false, { nowMs })
        }
    }

    private fun answer(status: Int) = Failure(FailureKindMessage.EXPIRED, "The server said no", status)

    @Test
    fun `an answer after errors of the connection still has its three tries`() {
        play()
        repeat(5) { fails() }
        repeat(3) { assertNotNull(fails(fault = LoadFault.ANSWER)) }
        assertNull(fails(fault = LoadFault.ANSWER))
    }

    @Test
    fun `what has nothing to do with the connection counts at once`() {
        play()
        assertNull(fails(fault = LoadFault.FINAL))
        assertNull("no outage", outage.look().againInMs)
    }

    // The minute.

    @Test
    fun `it is over when the picture has stood still for a minute`() {
        play()
        fails()
        stand()
        pass(seconds = 59)
        assertEquals(1_000L, outage.look().againInMs)
        assertFalse(isOver())
        pass(seconds = 1)
        assertEquals(broken, outage.look().over)
        assertNull("nothing is tried any more", fails())
        assertNull(outage.restartAfterMs())
    }

    @Test
    fun `seventy seconds of errors under a full buffer stop nothing`() {
        play()
        repeat(7) {
            assertNotNull(fails())
            pass(seconds = 10)
            val look = outage.look()
            assertNull(look.tell)
            assertNull(look.over)
        }
        stand()
        pass(seconds = 59)
        assertFalse(isOver())
        assertNotNull(fails())
        pass(seconds = 1)
        assertTrue(isOver())
    }

    @Test
    fun `where the picture stood already, the minute begins with the error`() {
        play()
        stand()
        pass(seconds = 50)
        fails()
        pass(seconds = 59)
        assertFalse(isOver())
        pass(seconds = 1)
        assertTrue(isOver())
    }

    @Test
    fun `the first error after two minutes of a pause or a full buffer is tried again`() {
        play()
        outage.wanted(false)
        pass(seconds = 120)
        outage.wanted(true)
        assertEquals(0L, fails())
        stand()
        assertFalse(isOver())
    }

    @Test
    fun `a byte of media starts the minute anew, and the tries`() {
        play()
        repeat(4) { fails() }
        stand()
        pass(seconds = 50)
        outage.received(PICTURE, 1)
        assertNull(outage.look().againInMs)
        assertEquals(0L, fails())
        pass(seconds = 50)
        assertFalse(isOver())
        pass(seconds = 10)
        assertTrue(isOver())
    }

    @Test
    fun `a playlist that keeps coming doesn't start it anew`() {
        play()
        stand()
        repeat(10) {
            assertNotNull(fails(PICTURE))
            fails(PLAYLIST)
            outage.concluded(PLAYLIST)
            pass(seconds = 6)
        }
        assertTrue(isOver())
    }

    @Test
    fun `a picture that keeps coming doesn't help a sound that fails`() {
        play()
        fails(SOUND)
        stand()
        repeat(6) {
            outage.received(PICTURE, it + 1L)
            fails(SOUND)
            pass(seconds = 10)
        }
        assertTrue(isOver())
    }

    @Test
    fun `two loads that fail at the same moment are one outage, and end it together`() {
        play()
        stand()
        assertEquals(0L, fails(PICTURE))
        assertEquals(0L, fails(SOUND))
        outage.look()
        outage.received(PICTURE, 1)
        assertNotNull("the sound is still out", outage.look().againInMs)
        outage.received(SOUND, 1)
        assertNull(outage.look().againInMs)
    }

    @Test
    fun `a load that a seek cancels starts again at once, but the minute goes on until something comes`() {
        play()
        stand()
        repeat(4) { fails("one") }
        pass(seconds = 40)
        outage.concluded("one")
        assertEquals(0L, fails("two"))
        pass(seconds = 19)
        assertFalse(isOver())
        outage.concluded("two")
        outage.received("three", 1)
        pass(seconds = 1)
        assertFalse(isOver())
        assertNull(outage.look().againInMs)
    }

    @Test
    fun `the same bytes once more are no progress`() {
        play()
        stand()
        // An encrypted segment that always breaks at one place is read from its start each time.
        val waits = List(13) {
            for (place in listOf(500L, 1_000L)) outage.received(PICTURE, place)
            outage.isAt(PICTURE, 1_000)
            fails().also { pass(seconds = 5) }
        }
        assertEquals(listOf(0L, 1_000, 2_000, 2_000, 2_000, 2_000), waits.take(6))
        assertNull(waits.last())
        assertTrue(isOver())
    }

    @Test
    fun `after a seek back the first byte from there is progress`() {
        play()
        outage.isAt(PICTURE, 5_000)
        outage.isAt(PICTURE, 1_000)
        fails(place = 1_000, isFile = true)
        outage.received(PICTURE, 1_001)
        stand()
        assertNull(outage.look().tell)
        assertNull(outage.look().againInMs)
    }

    @Test
    fun `a new ExoPlayer reads from the start, and any byte of it counts`() {
        play()
        outage.isAt(PICTURE, 5_000)
        fails()
        outage.builtAnew()
        outage.received(PICTURE, 10)
        stand()
        assertNull(outage.look().againInMs)
    }

    // Who waits, and the network.

    @Test
    fun `while nobody waits it is tried every three seconds, and never over`() {
        play()
        outage.wanted(false)
        assertEquals(List(5) { 3_000L }, List(5) { fails() })
        stand()
        pass(seconds = 600)
        assertFalse(isOver())
        outage.wanted(true)
        pass(seconds = 59)
        assertFalse("the minute begins when somebody waits again", isOver())
        pass(seconds = 1)
        assertTrue(isOver())
    }

    @Test
    fun `nor is one that is busy asked more often while nobody waits`() {
        play()
        outage.wanted(false)
        assertEquals(listOf(3_000L, 3_000, 4_000, 8_000, 8_000), List(5) { fails(failure = busy()) })
    }

    @Test
    fun `a server that asks for more time gets it, also while nobody waits`() {
        play()
        outage.wanted(false)
        assertEquals(listOf(12_000L, 30_000L), listOf(12_000L, 3_600_000L).map { fails(retryAfterMs = it) })
        assertEquals("never sooner than without its word", 3_000L, fails(retryAfterMs = 0))
    }

    @Test
    fun `without a network it is tried every two seconds, and never over`() {
        play()
        outage.network(false)
        assertEquals(List(5) { 2_000L }, List(5) { fails() })
        outage.wanted(false)
        assertEquals("also while nobody waits", 2_000L, fails())
        outage.wanted(true)
        stand()
        pass(seconds = 600)
        assertFalse(isOver())
        outage.network(true)
        pass(seconds = 59)
        assertFalse("the minute begins with the network", isOver())
        pass(seconds = 1)
        assertTrue(isOver())
    }

    @Test
    fun `a file is read through to a place near its start, further on after a break, and else as far as it takes`() {
        assertEquals("before the first picture", 4_000_000, outage.readsThroughBytes)
        outage.begins(PICTURE, 0)
        assertEquals("behind what the disk had of the start", Long.MAX_VALUE, outage.readsThroughBytes)
        outage.begins(PICTURE, 4_000_001)
        assertEquals("for a start further in", 4_000_000, outage.readsThroughBytes)
        play()
        stand()
        assertEquals("a viewer's seek", Long.MAX_VALUE, outage.readsThroughBytes)
        outage.isAt(PICTURE, 500)
        fails()
        assertEquals("the rest after a break", 100_000_000, outage.readsThroughBytes)
        outage.builtAnew()
        assertEquals("also for another ExoPlayer", 100_000_000, outage.readsThroughBytes)
        outage.received(PICTURE, 501)
        assertEquals("it goes on", Long.MAX_VALUE, outage.readsThroughBytes)
        outage.builtAnew()
        assertEquals("one that the engine wanted", Long.MAX_VALUE, outage.readsThroughBytes)
    }

    @Test
    fun `an outage is told once, when the picture stops for it`() {
        play()
        fails()
        assertNull("the buffer still plays", outage.look().tell)
        stand()
        assertEquals(broken, outage.look().tell)
        repeat(3) {
            fails()
            pass(seconds = 5)
            assertNull(outage.look().tell)
        }
        outage.received(PICTURE, 1)
        play()
        fails()
        stand()
        assertEquals("the next one", broken, outage.look().tell)
    }

    @Test
    fun `it is told again with each minute that begins, since the app counts from there`() {
        play()
        outage.network(false)
        fails()
        stand()
        assertNotNull("without a network too", outage.look().tell)
        pass(seconds = 30)
        outage.network(true)
        assertNotNull(outage.look().tell)
        pass(seconds = 30)
        outage.network(false)
        assertNull("nothing begins here", outage.look().tell)
        outage.wanted(false)
        pass(seconds = 1)
        assertNull(outage.look().tell)
    }

    // A torrent.

    @Test
    fun `a torrent is tried for three minutes, before its first picture too`() {
        torrent()
        assertEquals(listOf(0L, 1_000, 2_000, 2_000, 2_000, 2_000), List(6) { fails(isFile = true) })
        assertNotNull("the app has to know", outage.look().tell)
        pass(seconds = 179)
        assertFalse(isOver())
        assertNotNull(fails(isFile = true))
        pass(seconds = 1)
        assertTrue(isOver())
    }

    @Test
    fun `a torrent that says nothing for 170 seconds and then sends plays`() {
        torrent()
        repeat(17) {
            assertNotNull(fails(isFile = true))
            pass(seconds = 10)
        }
        outage.received(PICTURE, 1)
        pass(seconds = 100)
        assertFalse(isOver())
        play()
        stand()
        fails(isFile = true)
        pass(seconds = 179)
        assertFalse("after its first picture too", isOver())
    }

    // Preparing anew.

    @Test
    fun `a stream that breaks after its first picture is prepared anew, at once the first time`() {
        assertNull("not before it", outage.restartAfterMs())
        play()
        stand()
        assertEquals(listOf(0L, 1_000L, 2_000L), List(3) { outage.restartAfterMs() })
        play()
        assertEquals("a picture came in between", 0L, outage.restartAfterMs())
    }

    // Waiting on a loading thread.

    private fun waiting(ms: Long, ends: () -> Unit) {
        val begins = CountDownLatch(1)
        val waiter = thread {
            begins.countDown()
            runCatching { outage.pause(ms) }
        }
        begins.await()
        while (waiter.state != Thread.State.TIMED_WAITING) Thread.onSpinWait()
        ends()
        waiter.join(TimeUnit.SECONDS.toMillis(10))
        assertFalse("it still waits", waiter.isAlive)
    }

    @Test
    fun `a wait ends with the network's return, with somebody who waits again, and with the open`() {
        play()
        outage.network(false)
        waiting(60_000) { outage.network(true) }
        outage.wanted(false)
        waiting(60_000) { outage.wanted(true) }
        waiting(60_000) { outage.close() }
        assertNull("nothing is tried after the end", fails())
    }

    @Test
    fun `a wait ends when its load is cancelled`() {
        val done = CountDownLatch(1)
        val waiter = thread {
            try {
                outage.pause(60_000)
            } catch (_: InterruptedException) {
                done.countDown()
            }
        }
        waiter.interrupt()
        assertTrue(done.await(10, TimeUnit.SECONDS))
    }

    // The timer.

    private inner class Timer : Alarms {
        val due = sortedMapOf<Long, Runnable>()
        val told = mutableListOf<String>()

        /** What another thread does just then, once. */
        var whileItCancels = {}

        override fun later(delayMs: Long, what: Runnable) {
            due[nowMs + delayMs] = what
        }

        override fun cancel(what: Runnable) {
            whileItCancels.also { whileItCancels = {} }()
            due.values.removeAll { it === what }
        }

        fun runTo(endMs: Long) {
            while (due.isNotEmpty() && due.firstKey() <= endMs) {
                nowMs = maxOf(nowMs, due.firstKey())
                checkNotNull(due.remove(due.firstKey())).run()
            }
            nowMs = endMs
        }
    }

    @Test
    fun `the timer tells of the outage and ends it, on time and once`() {
        val timer = Timer()
        OutageTimer(outage, timer, { null }, { timer.told += "stands" }, { timer.told += "over" })
        play()
        fails()
        val fromMs = nowMs
        timer.runTo(fromMs + 30_000)
        assertEquals(emptyList<String>(), timer.told)
        stand()
        timer.runTo(fromMs + 30_000)
        assertEquals(listOf("stands"), timer.told)
        timer.runTo(fromMs + 89_999)
        assertEquals(listOf("stands"), timer.told)
        timer.runTo(fromMs + 90_000)
        assertEquals(listOf("stands", "over"), timer.told)
        timer.runTo(fromMs + 900_000)
        assertEquals(listOf("stands", "over"), timer.told)
    }

    @Test
    fun `a change that comes while the timer looks leaves it awake for the next one`() {
        val timer = Timer()
        OutageTimer(outage, timer, { null }, { timer.told += "stands" }, { timer.told += "over" })
        play()
        timer.runTo(nowMs)
        timer.whileItCancels = { outage.network(false) }
        stand()
        timer.runTo(nowMs)
        outage.network(true)
        fails()
        timer.runTo(nowMs)
        assertEquals(listOf("stands"), timer.told)
        timer.runTo(nowMs + 60_000)
        assertEquals(listOf("stands", "over"), timer.told)
    }

    @Test
    fun `after its end the timer says nothing`() {
        val timer = Timer()
        val watch = OutageTimer(outage, timer, { null }, { timer.told += "stands" }, { timer.told += "over" })
        play()
        stand()
        fails()
        watch.end()
        timer.runTo(nowMs + 100_000)
        assertEquals(emptyList<String>(), timer.told)
        assertTrue(timer.due.isEmpty())
    }
}
