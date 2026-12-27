package com.example.flutter_torrent_server

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

private const val MINUTE = 60_000L

/** When the service of an external player's hold runs, and when it ends. */
internal class ExternalHoldTest {
    /** What each look answers: the readers' pieces, or null for no answer. */
    private var readers: List<Int>? = emptyList()

    /** The hash that each look asked for. */
    private val looks = mutableListOf<String>()

    /** Looks that wait for their answer, while [slow]. */
    private val open = mutableListOf<(List<Int>?) -> Unit>()
    private var slow = false

    /** The engines whose server was stopped here, in Kotlin. */
    private val stopped = mutableListOf<Any>()

    /** The engines whose Dart side was told that the hold is over. */
    private val told = mutableListOf<Any>()

    /** Each hold's answer. */
    private val answers = mutableListOf<Boolean>()

    private val android = FakeAndroid(
        stopServerOf = { stopped += it },
        look = { hash, answer ->
            looks += hash
            if (slow) open.add(answer) else answer(readers)
        },
    )
    private val hold = android.hold

    private fun begin(engine: Any = "A", title: String = "Playing") = hold.begin(
        engine,
        HoldWords("Torrents", title, "It goes on", "Stop"),
        android::startService,
        tellDart = { told += engine },
        answer = { answers += it },
    )

    /** A hold that stands, with its torrent added. */
    private fun play(engine: Any = "A", hash: String = "film") {
        begin(engine)
        android.comeUp()
        hold.adding(engine)(hash)
    }

    /** Fails unless a hold is over and has left nothing. */
    private fun assertOver(told: List<Any> = emptyList(), stopped: List<Any> = emptyList()) {
        assertEquals("leave", android.log.last())
        assertEquals(0, android.waits, "no timer is left")
        assertEquals(told, this.told, "whose Dart side was told")
        assertEquals(stopped, this.stopped, "whose server was stopped here")

        // A new one works.
        val before = answers.size
        begin("later")
        android.comeUp()
        assertEquals(listOf(true), answers.drop(before))
    }

    private fun assertStands() {
        assertTrue(android.log.last().startsWith("show"), "${android.log}")
        assertEquals(1, android.waits)
    }

    @Test
    fun itStandsOnceTheServiceIsInTheForeground() {
        begin()
        assertEquals(listOf("start"), android.log)
        assertEquals(emptyList(), answers, "nobody knows yet")

        android.comeUp()
        assertEquals(listOf("start", "show Playing"), android.log)
        assertEquals(listOf(true), answers)
    }

    @Test
    fun aRefusedStartHoldsNothing() {
        android.refusesStart = true
        begin()
        assertEquals(listOf(false), answers)
        assertEquals(0, android.waits)
        assertEquals(emptyList(), told, "its answer tells it")

        android.refusesStart = false
        begin()
        android.comeUp()
        assertEquals(listOf(false, true), answers)
    }

    @Test
    fun aRefusedForegroundHoldsNothing() {
        android.refusesShow = true
        begin()
        android.comeUp()
        assertEquals(listOf("start", "show Playing", "leave"), android.log)
        assertEquals(listOf(false), answers)

        android.refusesShow = false
        assertOver()
    }

    @Test
    fun aRefusalAfterItsEngineWentStopsTheServer() {
        android.refusesShow = true
        begin()
        assertTrue(hold.keepsServerOf("A"))
        android.comeUp()
        assertEquals(listOf<Any>("A"), stopped)
    }

    @Test
    fun aReleaseBeforeTheServiceIsUpEndsItOnlyThen() {
        begin()
        hold.release("A")
        assertEquals(listOf("start"), android.log, "stopped now, it would end the app")
        assertEquals(listOf(false), answers)

        android.comeUp()
        assertEquals(listOf("start", "show Playing", "leave"), android.log)
        assertOver()
    }

    @Test
    fun aHoldAfterAReleaseTakesTheServiceThatIsOnItsWay() {
        begin()
        hold.release("A")
        begin(title = "Again")
        android.comeUp()
        assertEquals(listOf("start", "show Again"), android.log)
        assertEquals(listOf(false, true), answers)
    }

    @Test
    fun twoHoldsInARowAreOneService() {
        play(hash = "film")
        begin()
        assertEquals(listOf("start", "show Playing"), android.log)
        assertEquals(listOf(true, true), answers)

        // The second one's torrent is another.
        looks.clear()
        android.pass(MINUTE)
        assertEquals(emptyList(), looks)
        hold.adding("A")("next film")
        assertEquals(listOf("next film"), looks)

        hold.release("A")
        assertOver()
    }

    @Test
    fun aServiceNobodyAskedForShowsAndLeaves() {
        // Android may start it with no intent in a process that never held.
        android.comeUp()
        assertEquals(listOf("show null", "leave"), android.log)
    }

    @Test
    fun aReleaseEndsIt() {
        play()
        hold.release("A")
        assertOver()
    }

    @Test
    fun aReleaseByTheNextEngineEndsWhatTheLastOneLeft() {
        play("A")
        assertTrue(hold.keepsServerOf("A"))
        hold.release("B")
        assertOver(stopped = listOf("A"))
    }

    @Test
    fun aReleaseByTheNextEngineIsToldToOneThatIsStillThere() {
        play("A")
        hold.release("B")
        assertOver(told = listOf("A"))
    }

    @Test
    fun theButtonAndTheTimeLimitEndIt() {
        play()
        hold.stop()
        assertOver(told = listOf("A"))
    }

    @Test
    fun theButtonAndTheTimeLimitEndItWithoutAnEngine() {
        play()
        hold.keepsServerOf("A")
        hold.stop()
        assertOver(stopped = listOf("A"))
    }

    @Test
    fun aServiceThatAndroidEndsEndsIt() {
        play()
        hold.gone(android)
        assertOver(told = listOf("A"))
    }

    @Test
    fun anOldServicesEndLeavesTheNextHoldAlone() {
        play()
        hold.release("A")
        begin()
        // Android tells of the first one's end only now.
        hold.gone(android)
        android.comeUp()
        assertEquals(listOf(true, true), answers)
        assertStands()
    }

    @Test
    fun aHoldTakenOverStopsNoServerOfItsNewEngine() {
        play("A")
        hold.keepsServerOf("A")
        play("B")
        assertStands()

        hold.stop()
        // The server of A, unless B has started it since: SharedTorrServer
        // knows, and an engine that is there does it by its own rules.
        assertOver(told = listOf("B"), stopped = listOf("A"))
    }

    @Test
    fun anEngineThatHoldsNothingKeepsNothing() {
        assertFalse(hold.keepsServerOf("A"))
        play("A")
        assertFalse(hold.keepsServerOf("B"))
        hold.stop()
        assertFalse(hold.keepsServerOf("A"), "its hold ended without it")
    }

    @Test
    fun nobodyReadsForTenMinutes() {
        play()
        readers = listOf(3)
        android.pass(MINUTE)
        readers = emptyList()
        android.pass(9 * MINUTE)
        assertStands()
        android.pass(MINUTE)
        assertOver(told = listOf("A"))
    }

    @Test
    fun nobodyReadsForTenMinutesWithoutAnEngine() {
        play()
        hold.keepsServerOf("A")
        android.pass(10 * MINUTE)
        assertOver(stopped = listOf("A"))
    }

    @Test
    fun aReaderStartsTheTenMinutesAnew() {
        play()
        repeat(5) {
            readers = emptyList()
            android.pass(9 * MINUTE)
            readers = listOf(3)
            android.pass(MINUTE)
        }
        assertStands()
    }

    @Test
    fun aPauseOfThirtyMinutesEndsIt() {
        play()
        // One reader at the film's end, for its index: in any order.
        readers = listOf(3, 90)
        android.pass(15 * MINUTE)
        readers = listOf(90, 3)
        android.pass(14 * MINUTE)
        assertStands()
        android.pass(2 * MINUTE)
        assertOver(told = listOf("A"))
    }

    @Test
    fun aPauseOfThirtyMinutesEndsItWithoutAnEngine() {
        play()
        hold.keepsServerOf("A")
        readers = listOf(3)
        android.pass(31 * MINUTE)
        assertOver(stopped = listOf("A"))
    }

    @Test
    fun aPauseThatGoesOnEndsNothing() {
        play()
        for (piece in 3..8) {
            readers = listOf(piece)
            android.pass(29 * MINUTE)
        }
        assertStands()
    }

    @Test
    fun aPauseWhoseReaderCameAnewStartsAgain() {
        play()
        readers = listOf(3)
        android.pass(25 * MINUTE)
        readers = emptyList()
        android.pass(9 * MINUTE)
        // The person goes on where they were.
        readers = listOf(3)
        android.pass(5 * MINUTE)
        assertStands()
    }

    @Test
    fun theDevicesSleepCounts() {
        play()
        readers = listOf(3)
        android.pass(MINUTE)
        android.sleep(40 * MINUTE)
        android.pass(MINUTE)
        assertOver(told = listOf("A"))
    }

    @Test
    fun aFailedLookSaysNothingAboutReading() {
        play()
        readers = listOf(3)
        android.pass(MINUTE)
        // Of every three looks one is answered, and nobody reads.
        repeat(9) {
            readers = null
            android.pass(2 * LOOK_EVERY_MS)
            readers = emptyList()
            android.pass(LOOK_EVERY_MS)
        }
        android.pass(2 * LOOK_EVERY_MS)
        // Past the ten minutes, and somebody may read by now.
        readers = null
        android.pass(2 * LOOK_EVERY_MS)
        assertStands()
        readers = listOf(3)
        android.pass(LOOK_EVERY_MS)
        assertStands()
    }

    @Test
    fun aServerThatIsGoneEndsIt() {
        play()
        readers = listOf(3)
        android.pass(MINUTE)
        readers = null
        android.pass(9 * MINUTE)
        assertStands()
        android.pass(MINUTE)
        assertOver(told = listOf("A"))
    }

    @Test
    fun aServerThatIsGoneEndsItWithoutAnEngine() {
        play()
        hold.keepsServerOf("A")
        readers = null
        android.pass(10 * MINUTE)
        assertOver(stopped = listOf("A"))
    }

    @Test
    fun aHashThatComesLateIsLookedAtAtOnce() {
        begin()
        android.comeUp()
        val added = hold.adding("A")
        // A cold magnet, asked for a few times: nothing of it is quiet.
        android.pass(25 * MINUTE)
        assertStands()
        assertEquals(emptyList(), looks)

        added("film")
        assertEquals(listOf("film"), looks)
        android.pass(9 * MINUTE)
        assertStands()
        // Often enough that TorrServer never drops it.
        assertEquals(1 + 9 * 3, looks.size)
        android.pass(MINUTE)
        assertOver(told = listOf("A"))
    }

    @Test
    fun onlyTheNewestAddCounts() {
        begin()
        android.comeUp()
        val first = hold.adding("A")
        val second = hold.adding("A")
        second("second")
        first("first")
        android.pass(LOOK_EVERY_MS)
        assertEquals(setOf("second"), looks.toSet())
    }

    @Test
    fun anAddOfAnotherEngineIsNotTheHolds() {
        play("A", "film")
        hold.adding("B")("other")
        android.pass(LOOK_EVERY_MS)
        assertEquals(setOf("film"), looks.toSet())
    }

    @Test
    fun aHoldWithoutATorrentEndsToo() {
        // Its add failed, and its engine went before it could let go.
        begin()
        android.comeUp()
        hold.adding("A")(null)
        hold.keepsServerOf("A")
        android.pass(9 * MINUTE)
        assertStands()
        android.pass(MINUTE)
        assertOver(stopped = listOf("A"))
    }

    @Test
    fun aLookAnsweredAfterTheEndDoesNothing() {
        slow = true
        play()
        hold.release("A")
        play()
        android.pass(10 * MINUTE)
        open.first()(emptyList())
        assertStands()
    }

    @Test
    fun aDebugBuildLogsEachLookInOneLine() {
        play()
        readers = listOf(12, 3)
        android.pass(3 * LOOK_EVERY_MS)
        readers = null
        android.pass(LOOK_EVERY_MS)
        assertEquals(
            listOf(
                "look: readers 0, pieces [], quiet 0 s",
                "look: readers 2, pieces [3, 12], quiet 0 s",
                "look: readers 2, pieces [3, 12], quiet 20 s",
                "look: readers 2, pieces [3, 12], quiet 40 s",
                "look: no answer for 20 s",
            ),
            android.lines,
        )
    }
}
