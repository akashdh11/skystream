package dev.akash.skystream.downloads

import dev.akash.skystream.downloads.PlayedSystem.Companion.MINUTE
import dev.akash.skystream.downloads.PlayedSystem.Companion.SECOND
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val HOUR = 60 * MINUTE
private const val SEEDS = 600

/** Plan 5C, 5C-4: what is there for the downloads, with the system played. */
class KeeperTest {
    /** An app on the screen has asked for an engine, and has gone to the background since. */
    private fun atWork(isJob: Boolean = false, system: PlayedSystem = PlayedSystem()) =
        system.also {
            val keeper = it.keeper(isJob)
            keeper.looksAt(Look.app)
            keeper.open { }
            keeper.engineReady()
            keeper.engineNeeds(Need.AtWork)
            it.settle()
            keeper.looksAt(Look.elsewhere)
            it.pass(MINUTE)
        }

    /** A process that the system has started for what was left. */
    private fun broughtBack(
        system: PlayedSystem,
        isJob: Boolean = false,
    ) = system.also {
        it.keeper(isJob)
        if (isJob) it.hostComes() else it.keeper.broughtBack()
        it.settle()
    }

    private fun broughtBack(kept: Kept, isJob: Boolean = false, last: ProcessEnd? = null) =
        broughtBack(PlayedSystem(kept, last), isJob)

    private fun PlayedSystem.waits(minutes: Long, forNetwork: Boolean = false) =
        Need.AllWait(wallAt + minutes * MINUTE, forNetwork)

    // -- With nothing to load

    @Test fun withNothingToLoadThereIsNothing() {
        val system = PlayedSystem()
        val keeper = system.keeper()
        keeper.looksAt(Look.app)
        keeper.network(true)
        keeper.looksAt(Look.off)
        system.pass(HOUR)
        assertEquals(emptyList<String>(), system.orders)
        assertNull(system.wakeAt)
        assertEquals(0, system.writes)
        assertNull(system.back)
    }

    @Test fun aBootWithNothingToLoadPlansNothing() {
        val system = broughtBack(Kept())
        assertEquals(emptyList<String>(), system.orders)
        assertEquals(Back.Never, system.back)
        assertNull(system.wakeAt)
    }

    // -- R4's table

    @Test fun atWorkThereIsAHostAndTheDeviceStaysAwake() {
        val system = atWork()
        assertEquals(1, system.count("start"))
        assertTrue(system.host)
        assertEquals(true to true, system.awake)
        assertEquals(Back.WhenItEnds, system.back)
        assertTrue(system.kept.goesOn)
        system.pass(HOUR)
        assertTrue(system.isUp)
        assertEquals(1, system.count("host"))
    }

    @Test fun aShortWaitKeepsTheEngineWithoutTheWifi() {
        val system = atWork()
        system.keeper.engineNeeds(system.waits(9))
        system.pass(8 * MINUTE)
        assertTrue(system.isUp)
        assertTrue(system.host)
        assertEquals(true to false, system.awake)
    }

    @Test fun aLongWaitKeepsNothingAndIsBroughtBack() {
        val system = atWork()
        system.keeper.engineNeeds(system.waits(11))
        system.settle()
        assertFalse(system.isUp)
        assertFalse(system.host)
        assertEquals(false to false, system.awake)
        assertEquals(11L, system.backIn)
        assertNull("No timer is left to rely on.", system.wakeAt)
        system.pass(10 * MINUTE)
        assertEquals(1, system.count("start"))
        system.pass(MINUTE)
        assertEquals(2, system.count("start"))
    }

    /** On 12 and 13. What there is left without it: a job, ten minutes at a time and unseen. */
    @Test fun aLongWaitKeepsAServiceThatWouldNotComeAgain() {
        val system = atWork()
        system.isLastHost = true
        system.keeper.engineNeeds(system.waits(30))
        system.settle()
        assertFalse(system.isUp)
        assertTrue(system.host)
        assertEquals("Only the notification stays.", false to false, system.awake)
        assertEquals("The device may sleep meanwhile.", 30L, system.backIn)
        system.pass(29 * MINUTE)
        assertEquals(1, system.count("start"))
        system.pass(MINUTE)
        assertEquals(2, system.count("start"))
        assertEquals("It is still the same one.", 1, system.count("host"))
        // With nothing left it goes like any other.
        system.keeper.engineReady()
        system.keeper.engineNeeds(Need.NothingLeft)
        assertFalse(system.host)
    }

    @Test fun withoutANetworkTheServiceStaysAndTheEngineGoes() {
        val system = atWork()
        system.network(false)
        system.keeper.engineNeeds(Need.AllWait(null, true))
        system.settle()
        assertFalse(system.isUp)
        assertTrue(system.host)
        assertEquals(false to false, system.awake)
        assertEquals(Back.WithNetwork, system.back)
        system.keeper.network(true)
        assertEquals(2, system.count("start"))
        assertEquals(1, system.count("host"))
    }

    @Test fun withoutANetworkTheJobEndsAndTheSystemBringsItBack() {
        for (isEndedInTime in listOf(true, false)) {
            val system = atWork(isJob = true)
            system.network(false)
            system.keeper.engineNeeds(Need.AllWait(null, true))
            system.settle()
            assertFalse(system.isUp)
            // The pause that the system makes grows with each end that is our own.
            assertTrue("The system is to end it.", system.host)
            assertEquals(false to false, system.awake)
            if (isEndedInTime) assertTrue("It is to come again.", system.hostEnds())
            system.pass(MINUTE)
            assertFalse("One that nobody ends goes by itself.", system.host)
            assertEquals(if (isEndedInTime) 0 else 1, system.count("no host"))
            assertEquals(Back.WithNetwork, system.back)
            assertNull(system.wakeAt)
            system.keeper.network(true)
            assertEquals("The job comes first.", 1, system.count("start"))
            system.hostComes()
            assertEquals(2, system.count("start"))
        }
    }

    @Test fun aNetworkThatIsBackInAMomentFindsTheSameJob() {
        val system = atWork(isJob = true)
        system.network(false)
        system.keeper.engineNeeds(Need.AllWait(null, true))
        system.pass(20 * SECOND)
        system.says = { Need.AtWork }
        system.network(true)
        system.pass(2 * MINUTE)
        assertTrue(system.host)
        assertEquals(2, system.count("start"))
        assertEquals(1, system.count("host"))
    }

    @Test fun withNothingLeftTheHostGoesAtOnceAndTheEngineAfterHalfAMinute() {
        val system = atWork()
        system.keeper.engineNeeds(Need.NothingLeft)
        assertFalse(system.host)
        assertTrue(system.isUp)
        assertEquals(Back.Never, system.back)
        assertFalse(system.kept.goesOn)
        system.pass(29 * SECOND)
        assertTrue(system.isUp)
        system.pass(2 * SECOND)
        assertFalse(system.isUp)
        assertNull(system.wakeAt)
        assertEquals(listOf(true, false), system.told)
    }

    @Test fun workThatComesInThatHalfMinuteGoesOn() {
        val system = atWork()
        system.keeper.engineNeeds(Need.NothingLeft)
        system.pass(20 * SECOND)
        system.keeper.engineNeeds(Need.AtWork)
        system.pass(5 * MINUTE)
        assertTrue(system.isUp)
        assertTrue(system.host)
        assertEquals(1, system.count("start"))
    }

    @Test fun anEngineThatTheAppAskedForStaysForHalfAMinute() {
        for (need in listOf(Need.NothingLeft, Need.AllWait(null, true))) {
            val system = atWork()
            system.keeper.engineNeeds(Need.NothingLeft)
            system.pass(20 * SECOND)
            system.keeper.open { }
            system.network(false)
            system.keeper.engineNeeds(need)
            system.pass(20 * SECOND)
            assertTrue("$need", system.isUp)
            system.pass(12 * SECOND)
            assertFalse("$need", system.isUp)
        }
    }

    @Test fun whatOnlyTheAppCanDoIsNotWaitedFor() {
        val system = atWork()
        system.keeper.engineNeeds(Need.AllWait(null, false))
        system.pass(MINUTE)
        assertFalse(system.isUp)
        assertFalse(system.host)
        assertEquals(Back.Never, system.back)
    }

    @Test fun aNeedThatIsSaidOnAndOnMakesNoNewOrders() {
        val system = atWork()
        val (orders, writes) = system.orders.size to system.writes
        repeat(10) { system.keeper.engineNeeds(Need.AtWork) }
        assertEquals(orders, system.orders.size)
        assertEquals(writes, system.writes)
    }

    @Test fun aWaitIsPlannedAlsoWithoutAHost() {
        for ((minutes, isUp) in listOf(9L to true, 11L to false)) {
            val system = PlayedSystem()
            val keeper = system.keeper()
            keeper.looksAt(Look.app)
            keeper.open { }
            keeper.engineReady()
            keeper.engineNeeds(system.waits(minutes))
            assertEquals(minutes, system.backIn)
            system.pass(32 * SECOND)
            assertEquals(isUp, system.isUp)
            assertEquals(0, system.count("host"))
        }
    }

    @Test fun oneWaitIsPlannedOnce() {
        val system = broughtBack(Kept(goesOn = true, notBefore = PlayedSystem().wallAt + 9 * MINUTE))
        assertFalse("No host only to wait in.", system.host)
        system.hostComes()
        repeat(5) {
            system.pass(MINUTE + 7)
            system.wallAt += 3
            system.keeper.looksAt(if (it % 2 == 0) Look.off else Look.elsewhere)
        }
        assertTrue(system.host)
        assertEquals(1, system.plans)
        assertEquals(0, system.count("start"))
    }

    // -- The network

    @Test fun aNetworkThatChangesEndsTheWaitForASite() {
        for (leaves in listOf(true, false)) {
            val system = atWork()
            system.leaves = leaves
            system.keeper.engineNeeds(system.waits(30))
            if (leaves) system.settle()
            assertEquals(30L, system.backIn)
            system.keeper.network(true)
            if (!leaves) system.hasClosed()
            system.settle()
            assertEquals(2, system.count("start"))
        }
    }

    @Test fun aWifiWithoutInternetDoesNotStartOneAfterAnother() {
        for (isJob in listOf(true, false)) {
            val system = PlayedSystem()
            var minutes = 2L
            // The loader knocks by itself, and says each time when it does it next.
            system.says = { system.waits(minutes, forNetwork = true) }
            broughtBack(system.also { it.kept = Kept(goesOn = true) }, isJob)
            repeat(5) {
                system.pass(MINUTE)
                system.keeper.engineNeeds(system.waits(minutes, forNetwork = true))
            }
            assertEquals(1, system.count("start"))
            assertTrue(system.isUp)
            // From then on it waits for so long that nothing stays.
            minutes = 15
            system.keeper.engineNeeds(system.waits(minutes, forNetwork = true))
            system.settle()
            assertFalse(system.isUp)
            assertFalse(system.host)
            assertEquals(15L, system.backIn)
            system.pass(HOUR - MINUTE)
            assertEquals(1 + 3, system.count("start"))
        }
    }

    @Test fun noneBeginsByItselfWithinAMinuteOfTheLast() {
        for (isJob in listOf(true, false)) {
            val system = PlayedSystem(Kept(goesOn = true))
            // Whatever the reason: it can't stay, and says that it goes on at once.
            system.says = { Need.AllWait(null, true) }
            broughtBack(system, isJob)
            system.pass(10 * MINUTE)
            assertTrue("${system.orders}", system.count("start") in 2..11)
        }
    }

    @Test fun aNetworkThatChangesDoesNotEndTheWaitForMemory() {
        val wall = PlayedSystem().wallAt
        val system = broughtBack(
            Kept(goesOn = true, ends = 2, upSince = wall - MINUTE),
            last = ProcessEnd(wall, ProcessEnd.By.system),
        )
        // The system has started the service again by itself.
        system.hostComes()
        system.keeper.network(true)
        system.pass(3 * MINUTE)
        assertEquals(0, system.count("start"))
        system.keeper.looksAt(Look.app)
        assertEquals(0, system.kept.ends)
        system.pass(119 * SECOND)
        assertEquals("The app has the device while it starts.", 0, system.count("start"))
        system.pass(2 * SECOND)
        assertEquals(1, system.count("start"))
    }

    @Test fun anOldEndDoesNotMakeASitesWaitOneForMemory() {
        val system = broughtBack(
            Kept(goesOn = true, ends = 3, notBefore = PlayedSystem().wallAt + 9 * MINUTE),
        )
        system.hostComes()
        system.keeper.network(true)
        assertEquals(1, system.count("start"))
    }

    @Test fun aProcessThatStartsWithoutANetworkWaitsForIt() {
        val system = PlayedSystem(Kept(goesOn = true, forNetwork = true))
        system.isNetwork = false
        system.keeper()
        system.hostComes()
        system.pass(HOUR)
        assertEquals(0, system.count("start"))
        assertEquals(Back.WithNetwork, system.back)
        system.isNetwork = true
        system.keeper.network(true)
        assertEquals(1, system.count("start"))
    }

    /** Whether the last engine knew of it or not: there was a network then, and now there is none. */
    /** The system starts its service again whenever it likes, and nobody has listened since. */
    @Test fun aServiceThatComesByItselfLooksForTheNetworkFirst() {
        val system = PlayedSystem(Kept(goesOn = true, forNetwork = true))
        system.keeper()
        system.network(false)
        system.hostComes()
        system.settle()
        assertEquals(0, system.count("start"))
        assertEquals(Back.WithNetwork, system.back)
        system.network(true)
        system.settle()
        assertEquals(1, system.count("start"))
    }

    @Test fun aRestartWithoutANetworkShowsNothingBeforeThereIsOne() {
        for ((isHeard, wasKnown) in listOf(true to true, true to false, false to true, false to false)) {
            val system = PlayedSystem(Kept(goesOn = true, forNetwork = wasKnown))
            system.isNetwork = false
            broughtBack(system)
            system.pass(HOUR)
            assertEquals(emptyList<String>(), system.orders)
            // The job that waits for one comes, whether this process has heard of it or not.
            if (isHeard) system.network(true) else system.keeper.broughtBack(byNetwork = true)
            system.settle()
            assertEquals(1, system.count("start"))
        }
    }

    @Test fun anEngineIsToldOfTheNetworkThatIsMissing() {
        val system = PlayedSystem()
        system.isNetwork = false
        val keeper = system.keeper()
        keeper.looksAt(Look.app)
        keeper.open { }
        keeper.engineReady()
        assertEquals(listOf("start", "look app", "network false"), system.orders)
    }

    @Test fun aNetworkThatChangesWhileItStartsIsSaidOnceAndAfterReady() {
        val system = PlayedSystem()
        val keeper = system.keeper()
        keeper.looksAt(Look.app)
        keeper.open { }
        keeper.network(false)
        keeper.network(true)
        assertEquals(listOf("start"), system.orders)
        keeper.engineReady()
        assertEquals(listOf("start", "look app", "network true"), system.orders)
    }

    @Test fun withANetworkAnEngineIsToldNothing() {
        assertEquals(0, atWork().orders.count { it.startsWith("network") })
    }

    // -- The app asks

    @Test fun twoThatAskGetOneEngine() {
        val system = PlayedSystem()
        val answers = mutableListOf<Boolean>()
        val keeper = system.keeper()
        keeper.looksAt(Look.app)
        repeat(2) { keeper.open { answers += it } }
        assertEquals(emptyList<Boolean>(), answers)
        keeper.engineReady()
        assertEquals(listOf(true, true), answers)
        assertEquals(1, system.count("start"))
        keeper.open { answers += it }
        assertEquals(3, answers.size)
    }

    @Test fun whatThereIsToDoMayBeSaidBeforeReady() {
        for (isNeedFirst in listOf(true, false)) {
            val system = PlayedSystem()
            system.isNeedFirst = isNeedFirst
            system.says = { Need.AtWork }
            system.keeper().looksAt(Look.app)
            var opened: Boolean? = null
            system.keeper.open { opened = it }
            system.settle()
            assertEquals(true, opened)
            assertTrue(system.host)
            assertEquals(1, system.count("start"))
        }
    }

    @Test fun whoAsksWhileOneLeavesGetsTheNextAndNeverASecond() {
        val system = atWork()
        system.leaves = false
        system.keeper.looksAt(Look.app)
        system.keeper.engineNeeds(Need.NothingLeft)
        system.pass(31 * SECOND)
        assertEquals("leave", system.orders.last())
        val answers = mutableListOf<Boolean>()
        system.keeper.open { answers += it }
        system.pass(5 * SECOND)
        assertEquals(1, system.count("start"))
        system.hasClosed()
        assertEquals(2, system.count("start"))
        assertEquals("The old one is told of first.", listOf(true, false), system.told)
        system.keeper.engineReady()
        assertEquals(listOf(true), answers)
        assertEquals(listOf(true, false, true), system.told)
    }

    @Test fun anEngineThatDoesNotAnswerLeaveHasGoneTenSecondsAfterItsEnd() {
        val system = atWork()
        system.leaves = false
        system.keeper.looksAt(Look.app)
        system.keeper.engineNeeds(Need.NothingLeft)
        system.pass(30 * SECOND)
        assertEquals("leave", system.orders.last())
        assertEquals("The files close with the device awake.", true to false, system.awake)
        system.keeper.open { }
        system.pass(Keeper.LEAVE)
        assertEquals("destroy", system.orders.last())
        assertEquals(true to false, system.awake)
        system.pass(9 * SECOND)
        assertEquals(1, system.count("start"))
        system.pass(SECOND)
        assertEquals(2, system.count("start"))
    }

    @Test fun withoutABriefNoneStartsBeforeTheAppHasBeenThere() {
        val system = broughtBack(Kept(goesOn = true))
        assertEquals(1, system.count("start"))
        system.alive = 0
        system.keeper.engineHasNoBrief()
        assertFalse(system.isUp)
        assertFalse(system.host)
        system.keeper.broughtBack()
        system.pass(HOUR)
        assertEquals(1, system.count("start"))
        system.keeper.looksAt(Look.app)
        system.keeper.open { }
        assertEquals(2, system.count("start"))
    }

    @Test fun withoutABriefALeavingEngineHasGoneAtOnce() {
        val system = PlayedSystem()
        system.leaves = false
        system.keeper().looksAt(Look.app)
        system.keeper.open { }
        var hasGone: Boolean? = null
        system.keeper.stopAll { hasGone = it }
        system.alive = 0
        system.keeper.engineHasNoBrief()
        assertEquals(true, hasGone)
    }

    @Test fun theAppThatComesBackTriesAgainWhatWaitsForTheInternet() {
        for ((forNetwork, starts) in listOf(true to 2, false to 1)) {
            val system = atWork()
            system.keeper.engineNeeds(system.waits(30, forNetwork))
            system.settle()
            assertFalse(system.host)
            system.pass(MINUTE)
            system.keeper.looksAt(Look.app)
            system.settle()
            assertEquals("A site's own wait stays.", starts, system.count("start"))
            assertEquals(starts == 2, system.host)
        }
    }

    /**
     * Nobody listens to the network while there is neither an engine nor a host. And from 14 on a job
     * that is planned out of sight is refused, without a word.
     */
    @Test fun theAppThatComesBackAsksForTheNetworkAndPlansWhatWasRefused() {
        for (isBack in listOf(true, false)) {
            val system = PlayedSystem()
            system.isNetwork = false
            system.says = { Need.AtWork }
            val keeper = system.keeper(isJob = true)
            keeper.looksAt(Look.app)
            keeper.open { }
            keeper.looksAt(Look.elsewhere)
            system.pass(HOUR)
            assertTrue(system.kept.goesOn)
            assertFalse(system.isUp)
            assertNull("Refused out of sight.", system.back)

            system.network(isBack)
            keeper.looksAt(Look.app)
            system.settle()
            assertEquals(isBack, system.isUp && system.host)
            keeper.looksAt(Look.elsewhere)
            system.network(true)
            system.pass(MINUTE)
            assertTrue("Planned on the screen, it comes with the network.", system.isUp && system.host)
        }
    }

    @Test fun aHostThatNeverCameIsAskedForAMinuteLater() {
        val system = PlayedSystem(Kept(goesOn = true))
        system.says = { Need.AtWork }
        system.keeper().hostNeverCame()
        assertEquals(1L, system.backIn)
        system.pass(50 * SECOND)
        assertEquals(emptyList<String>(), system.orders)
        system.pass(15 * SECOND)
        assertTrue(system.isUp && system.host)

        val nothing = PlayedSystem()
        nothing.keeper().hostNeverCame()
        assertNull(nothing.back)
        val offline = PlayedSystem(Kept(goesOn = true))
        val keeper = offline.keeper()
        offline.isNetwork = false
        keeper.hostNeverCame()
        assertEquals(Back.WithNetwork, offline.back)
    }

    @Test fun theAppHasTheDeviceForItselfWhileItStarts() {
        val system = PlayedSystem(Kept(goesOn = true))
        system.keeper().looksAt(Look.app)
        assertTrue("It is planned at once, should the app end again.", system.back is Back.At)
        // It looks itself after half a minute, once nobody presses a key.
        system.pass(119 * SECOND)
        assertEquals(emptyList<String>(), system.orders)
        system.pass(2 * SECOND)
        assertEquals(listOf("host", "start"), system.orders)
    }

    // -- The host

    @Test fun aHostThatIsRefusedEndsTheEngineAndIsAskedForLaterEachTime() {
        val system = PlayedSystem(Kept(goesOn = true))
        system.hostIsRefused = true
        system.says = { Need.AtWork }
        system.keeper().open { }
        system.settle()
        assertFalse(system.isUp)
        assertEquals(1, system.count("host"))
        assertEquals(1L, system.backIn)
        system.pass(6 * HOUR)
        assertEquals("Nothing runs without one.", 1, system.count("start"))
        assertTrue("${system.count("host")}", system.count("host") in 5..10)
        assertTrue(system.back is Back.At)
        system.hostIsRefused = false
        system.pass(HOUR)
        assertTrue("Nobody had to open the app.", system.isUp)
        assertTrue(system.host)
    }

    @Test fun anAppInTheBackgroundIsTurnedAwayWhenTheHostIsRefused() {
        val system = PlayedSystem()
        system.hostIsRefused = true
        system.isNeedFirst = true
        system.says = { Need.AtWork }
        system.keeper()
        val answers = mutableListOf<Boolean>()
        // As the app does: it asks again half a second after each no.
        repeat(60) {
            system.keeper.open { answers += it }
            system.pass(SECOND / 2)
        }
        assertEquals(1, system.count("start"))
        assertEquals(60, answers.size)
        system.hostIsRefused = false
        system.keeper.looksAt(Look.app)
        system.keeper.open { }
        system.settle()
        assertTrue(system.host)
        assertTrue(system.isUp)
    }

    @Test fun theSystemEndsTheHostWhileTheEngineStarts() {
        val system = broughtBack(Kept(goesOn = true), isJob = true)
        assertEquals(listOf("start"), system.orders)
        assertTrue(system.hostEnds())
        system.settle()
        assertFalse(system.isUp)
        assertTrue(system.kept.goesOn)
        assertTrue("One that ends isn't asked for again at once.", system.backIn!! >= 1)
        system.pass(55 * SECOND)
        assertEquals(1, system.count("start"))
        system.pass(MINUTE)
        assertEquals(2, system.count("start"))
    }

    @Test fun withTheAppOnTheScreenTheEngineGoesOnWithoutAHost() {
        val system = atWork()
        system.keeper.looksAt(Look.app)
        system.hostEnds()
        system.pass(50 * SECOND)
        assertTrue(system.isUp)
        assertFalse(system.host)
        assertEquals(1, system.count("host"))
        system.pass(15 * SECOND)
        assertTrue(system.host)
        assertEquals(1, system.count("start"))
    }

    @Test fun nothingLeftWhileTheHostIsBeingMade() {
        val system = PlayedSystem()
        system.hostTakes = 5 * SECOND
        val keeper = system.keeper()
        keeper.looksAt(Look.app)
        keeper.open { }
        keeper.engineReady()
        keeper.engineNeeds(Need.AtWork)
        system.settle()
        assertTrue(system.isHostAsked)
        keeper.engineNeeds(Need.NothingLeft)
        system.settle()
        assertEquals("One that has not begun can't be ended.", 0, system.count("no host"))
        system.pass(5 * SECOND)
        assertFalse("One that comes late goes at once.", system.host)
        assertEquals("no host", system.orders.last())
    }

    @Test fun whatWasPlannedComesTooEarlyAndIsPlannedAgain() {
        val system = atWork()
        system.early = SECOND / 2
        system.keeper.engineNeeds(system.waits(30))
        system.pass(30 * MINUTE + 5 * SECOND)
        assertEquals(2, system.count("start"))
        assertTrue(system.host)
    }

    @Test fun whatWasPlannedComesWhileNoHostCanBeMade() {
        val system = atWork()
        system.says = { Need.AtWork }
        system.keeper.engineNeeds(system.waits(30))
        system.settle()
        system.hostIsRefused = true
        system.pass(31 * MINUTE)
        assertTrue("It is planned again.", system.back is Back.At && system.backIn!! >= 0)
        system.hostIsRefused = false
        system.pass(10 * MINUTE)
        assertEquals(2, system.count("start"))
    }

    // -- The watch

    @Test fun anEngineThatNeverGetsReadyIsEndedAndTheNextWaits() {
        val system = broughtBack(Kept(goesOn = true))
        system.pass(30 * SECOND)
        assertFalse(system.isUp)
        assertEquals(1, system.kept.ends)
        assertEquals(1, system.waitingShown)
        system.pass(50 * SECOND)
        assertEquals(1, system.count("start"))
        system.pass(20 * SECOND)
        assertEquals(2, system.count("start"))
    }

    @Test fun aLoaderThatFallsSilentIsEndedAndItsNumbersGo() {
        for (isJob in listOf(true, false)) {
            val system = atWork(isJob)
            system.pass(5 * MINUTE)
            assertTrue(system.isUp)
            system.answers = false
            system.pass(2 * MINUTE)
            assertFalse(system.isUp)
            assertEquals(1, system.kept.ends)
            assertTrue(system.kept.goesOn)
            assertEquals(1, system.waitingShown)
            assertEquals("A job has nothing to wait in for.", !isJob, system.host)
            system.answers = true
            system.pass(2 * MINUTE)
            assertEquals(2, system.count("start"))
        }
    }

    @Test fun aLoaderThatHangsWhileAllWaitsIsEndedToo() {
        for (need in listOf(null, 9L)) {
            val system = PlayedSystem()
            system.answers = false
            val keeper = system.keeper()
            keeper.looksAt(Look.app)
            keeper.open { }
            keeper.engineReady()
            need?.let { keeper.engineNeeds(system.waits(it)) }
            keeper.looksAt(Look.elsewhere)
            system.pass(2 * MINUTE + 5 * SECOND)
            assertFalse(system.isUp)
        }
    }

    @Test fun aProcessThatStoodStillAsksOnceMore() {
        val system = PlayedSystem()
        val keeper = system.keeper()
        keeper.looksAt(Look.app)
        keeper.open { }
        keeper.engineReady()
        keeper.engineNeeds(system.waits(9))
        system.answers = false
        system.pass(61 * SECOND)
        // Frozen for five minutes. The clock wakes the keeper before the loader can answer.
        system.now += 5 * MINUTE
        system.answers = true
        keeper.look()
        system.settle()
        assertTrue(system.isUp)
        assertEquals(2, system.count("ask"))
        assertEquals(0, system.kept.ends)
        system.answers = false
        system.pass(2 * MINUTE)
        assertEquals(1, system.kept.ends)
    }

    // -- What ended the process

    @Test fun afterStopNothingComesBackBeforeTheAppIsOpened() {
        val first = broughtBack(
            Kept(goesOn = true, upSince = 1),
            last = ProcessEnd(2, ProcessEnd.By.person),
        )
        first.pass(HOUR)
        assertEquals(emptyList<String>(), first.orders)
        assertEquals(Back.Never, first.back)
        // The idle process is ended, and a restart of the device brings another one.
        val second = broughtBack(first.next(ProcessEnd(3, ProcessEnd.By.system)))
        second.pass(HOUR)
        assertEquals(emptyList<String>(), second.orders)
        second.keeper.looksAt(Look.app)
        second.keeper.open { }
        assertEquals(1, second.count("start"))
    }

    @Test fun oneStopIsTakenUpOnce() {
        val stop = ProcessEnd(2, ProcessEnd.By.person)
        // Nothing was to go on then, so nothing is written down of it.
        val first = atWork(system = PlayedSystem(last = stop))
        // The device restarts, and Android has written down no end since.
        val second = broughtBack(first.next(stop))
        assertEquals(1, second.count("start"))
    }

    @Test fun anEngineThatTheSystemEndsWaitsLongerEachTime() {
        val waits = (0..6).map { ends ->
            val wall = PlayedSystem().wallAt
            val system = broughtBack(
                Kept(goesOn = true, ends = ends, upSince = wall - MINUTE),
                last = ProcessEnd(wall, ProcessEnd.By.system),
            )
            var minutes = 0
            while (system.count("start") == 0 && minutes < 60) {
                system.pass(MINUTE)
                minutes++
            }
            minutes
        }
        assertEquals(listOf(1, 2, 4, 8, 15, 15, 15), waits)
    }

    @Test fun oneThatHasWorkedForTenMinutesBeginsWithAMinuteAgain() {
        val wall = PlayedSystem().wallAt
        val system = broughtBack(
            Kept(goesOn = true, ends = 4, upSince = wall - 11 * MINUTE),
            last = ProcessEnd(wall, ProcessEnd.By.system),
        )
        assertEquals(1, system.kept.ends)
    }

    @Test fun aRestartOfTheDeviceIsNobodysFault() {
        val system = broughtBack(
            Kept(goesOn = true, upSince = 1),
            last = ProcessEnd(2, ProcessEnd.By.other),
        )
        assertEquals(1, system.count("start"))
        assertEquals(0, system.kept.ends)
    }

    @Test fun aClockThatIsSetBackKeepsNothingWaitingForYears() {
        val wall = PlayedSystem().wallAt
        val first = broughtBack(Kept(goesOn = true, notBefore = wall + 365L * 24 * HOUR))
        assertEquals(60L, first.backIn)
        // The idle process ends. The next one goes on with that hour, and doesn't begin a new one.
        first.pass(40 * MINUTE)
        val second = broughtBack(first.next(null))
        assertEquals(20L, second.backIn)
    }

    // -- The gate

    @Test fun theGateIsAtOneHundredAndTwentyMegabytes() {
        val mb = 1024L * 1024
        assertTrue(MemoryGate.isOpen(336 * mb, 216 * mb))
        assertFalse(MemoryGate.isOpen(336 * mb - 1, 216 * mb))
        assertFalse(MemoryGate.isOpen(100 * mb, 216 * mb))
    }

    private fun shut(isJob: Boolean = false) = PlayedSystem(Kept(goesOn = true)).also {
        it.isMemory = false
        it.keeper(isJob)
        it.hostComes()
    }

    @Test fun aShutGateSaysItOnceAndLooksEveryMinute() {
        val system = shut()
        system.pass(30 * MINUTE)
        assertEquals(0, system.count("start"))
        assertTrue(system.host)
        assertEquals(1, system.noMemoryShown)
        assertEquals(false to false, system.awake)
        system.isMemory = true
        system.pass(MINUTE)
        assertEquals(1, system.count("start"))
        assertFalse(system.isNoMemory)
    }

    @Test fun aShutGateIsAskedAtOnceWhenTheScreenGoesOff() {
        val system = shut()
        system.pass(10 * SECOND)
        system.isMemory = true
        system.keeper.looksAt(Look.off)
        assertEquals(1, system.count("start"))
    }

    @Test fun aDeviceThatSleepsAsksTheShutGateToo() {
        val system = shut()
        system.says = { Need.AtWork }
        system.keeper.looksAt(Look.off)
        system.isAsleep = true
        system.pass(25 * MINUTE)
        system.isMemory = true
        system.pass(11 * MINUTE)
        assertEquals(1, system.count("start"))
    }

    @Test fun withTheAppOnTheScreenThereIsNoGate() {
        val system = shut()
        system.keeper.looksAt(Look.app)
        system.pass(121 * SECOND)
        assertEquals(1, system.count("start"))
        assertFalse(system.isNoMemory)
    }

    @Test fun aJobWaitsTenMinutesAtAShutGateAndAsksToComeAgain() {
        val system = shut(isJob = true)
        system.pass(9 * MINUTE)
        assertTrue(system.host)
        system.pass(MINUTE)
        assertFalse(system.host)
        assertEquals(10L, system.backIn)
        assertFalse(system.isNoMemory)
        assertNull(system.wakeAt)
    }

    /** A job that runs keeps the device awake. By night nobody ends a film any more. */
    @Test fun byNightAJobAsksAShutGateForAMinuteAndGoes() {
        val system = shut(isJob = true)
        system.pass(5 * MINUTE)
        system.keeper.looksAt(Look.off)
        system.pass(50 * SECOND)
        assertTrue("What the film had may be free in a moment.", system.host)
        system.pass(15 * SECOND)
        assertFalse(system.host)
        assertTrue(system.back is Back.At)
        var awake = 0L
        repeat(8 * 60) {
            // The system's pause, as long as it is once a few have been.
            if (!system.host && it % 5 == 0) system.hostComes()
            system.pass(MINUTE)
            if (system.host) awake++
        }
        assertTrue("$awake of 480 minutes", awake <= 100)
        assertEquals(0, system.count("start"))
    }

    @Test fun whoAsksAtAShutGateLeavesNothingBehind() {
        val system = PlayedSystem(Kept(goesOn = true, notBefore = PlayedSystem().wallAt + 20 * MINUTE))
        system.isMemory = false
        system.keeper(isJob = true)
        var opened: Boolean? = null
        system.keeper.open { opened = it }
        system.pass(31 * SECOND)
        assertEquals(false, opened)
        assertEquals("The app says it itself.", 0, system.noMemoryShown)
        // The job comes while a few minutes are still to be waited.
        system.pass(12 * MINUTE)
        system.hostComes()
        system.pass(5 * MINUTE)
        assertTrue(system.host)
        assertEquals(0, system.noMemoryShown)
        system.pass(5 * MINUTE)
        assertTrue("Its ten minutes begin at the gate.", system.host)
        assertEquals(1, system.noMemoryShown)
        assertTrue(system.isNoMemory)
        system.hostEnds()
        assertFalse(system.isNoMemory)
    }

    @Test fun anEngineThatRunsIsLeftAloneByTheGate() {
        val system = atWork()
        system.isMemory = false
        system.pass(30 * MINUTE)
        assertTrue(system.isUp)
        assertEquals(0, system.noMemoryShown)
    }

    // -- Whatever comes

    /**
     * Events at random, in any order, with a new process now and then. The played system itself
     * looks for a second engine, one after another, a circle and a host that is ended too early.
     */
    @Test fun whateverHappensNothingIsForgottenAndInTheEndItGoesOn() {
        for (seed in 1..SEEDS) {
            val random = Random(seed)
            val isJob = seed % 2 == 0
            val asks = seed % 3 > 0
            var system = PlayedSystem(Kept(goesOn = true))
            val steps = mutableListOf<String>()
            fun need(): Need = when (random.nextInt(6)) {
                0 -> Need.NothingLeft
                1 -> Need.AllWait(null, true)
                2 -> system.waits(random.nextLong(40), random.nextBoolean())
                else -> Need.AtWork
            }
            fun begin(next: PlayedSystem) {
                system = next
                system.says = ::need
                system.startsMost = if (asks) 60 else 2
                system.keeper(isJob)
            }
            fun step(what: Int) = when (what) {
                0 -> system.keeper.looksAt(Look.entries.random(random))
                1 -> system.network(random.nextBoolean())
                2 -> if (asks) system.keeper.open { } else Unit
                3 -> system.keeper.engineNeeds(need())
                4 -> if (system.alive > 0) system.hasClosed() else Unit
                5 -> if (system.host) system.hostEnds() else Unit
                6 -> if (!system.host && !system.isHostAsked) system.hostComes() else Unit
                7 -> system.keeper.broughtBack()
                8 -> system.isMemory = random.nextBoolean()
                9 -> system.hostIsRefused = random.nextBoolean()
                10 -> system.answers = random.nextInt(4) > 0
                11 -> system.leaves = random.nextInt(4) > 0
                12 -> system.isAsleep = random.nextBoolean()
                13 -> system.wallAt += random.nextLong(-HOUR, HOUR)
                14 -> {
                    val by = ProcessEnd.By.entries.random(random)
                    val next = system.next(ProcessEnd(system.wallAt, by).takeIf { random.nextBoolean() })
                    next.isNetwork = system.isNetwork
                    // What was planned, or a restart of the device, brings it back, or the person.
                    val isPlanned = system.back != null && system.back != Back.Never
                    begin(next)
                    if (isPlanned) system.keeper.broughtBack() else system.keeper.looksAt(Look.app)
                }
                else -> {
                    system.pass(random.nextLong(if (random.nextBoolean()) MINUTE else 20 * MINUTE))
                }
            }
            fun isToGoOn() = system.kept.goesOn && !system.kept.needsApp
            try {
                begin(system)
                system.keeper.broughtBack()
                repeat(80) {
                    val what = random.nextInt(20)
                    steps += "$what"
                    step(what)
                    val isThere = system.host || system.isHostAsked || system.alive > 0
                    // Out of sight Android 14 plans none. Then it is the person who comes back.
                    val isPlanned = system.back != null || isJob && !system.keeper.isAppThere
                    assertTrue("Nothing brings it back.", !isToGoOn() || isThere || isPlanned)
                }
                // Now all is well again, and nobody opens the app, but where nothing else is left.
                system.isMemory = true
                system.hostIsRefused = false
                system.answers = true
                system.leaves = true
                system.isAsleep = false
                system.keeper.looksAt(Look.elsewhere)
                system.network(true)
                val goesOn = isToGoOn()
                system.says = { Need.AtWork }
                if (goesOn) system.keeper.engineNeeds(Need.AtWork)
                system.pass(3 * HOUR)
                if (isJob && goesOn && !system.isUp && system.back == null) {
                    system.keeper.looksAt(Look.app)
                    // At its start it has the device for itself.
                    system.pass(5 * MINUTE)
                }
                assertTrue("It never goes on.", !goesOn || system.isUp && system.host)
                assertTrue("It stays awake.", system.isUp || !system.awake.first)
            } catch (error: Throwable) {
                val end = "${system.orders.takeLast(12)}, ${system.kept}, ${system.back}, ${system.now}"
                throw AssertionError("Seed $seed, job: $isJob, ${steps.takeLast(12)}: $end", error)
            }
        }
    }

    // -- Pause

    @Test fun aPauseThatNoEngineHearsIsKeptForTheNextOne() {
        val system = atWork()
        system.network(false)
        system.keeper.engineNeeds(Need.AllWait(null, true))
        system.settle()
        system.keeper.pauseAll()
        assertFalse(system.host)
        assertEquals(1, system.count("app pause"))
        system.network(true)
        system.keeper.broughtBack()
        system.settle()
        assertEquals(1, system.count("start"))
        system.keeper.looksAt(Look.app)
        system.told.clear()
        system.keeper.open { }
        system.keeper.engineReady()
        assertEquals("pause", system.orders.last())
        assertEquals("Before the app hears of it.", listOf(true), system.told)
        system.settle()
        assertFalse(system.kept.isPauseDue)
    }

    /** Else it would be told of the same press later, and pause what was asked for since. */
    @Test fun aPauseThatAnAppHasHeardIsNotKept() {
        for (isDone in listOf(true, false)) {
            val system = atWork()
            system.network(false)
            system.keeper.engineNeeds(Need.AllWait(null, true))
            system.settle()
            system.pass(MINUTE)
            assertFalse(system.isUp)
            system.appPauses = isDone
            system.keeper.pauseAll()
            assertTrue("Until the app has answered.", system.kept.isPauseDue)
            system.settle()
            assertEquals(!isDone, system.kept.isPauseDue)
            assertFalse(system.kept.goesOn)
            system.keeper.looksAt(Look.app)
            system.keeper.open { }
            system.keeper.engineReady()
            assertEquals(if (isDone) 0 else 1, system.count("pause"))
        }
    }

    @Test fun aPauseThatALeavingEngineRefusesIsKeptToo() {
        val system = atWork()
        system.pauseWorks = false
        system.keeper.pauseAll()
        system.settle()
        assertTrue(system.kept.isPauseDue)
        assertFalse(system.kept.goesOn)
        assertEquals("app pause", system.orders.last { it != "leave" && it != "no host" })
    }

    // -- Factory Reset

    @Test fun stopAllAnswersWhenTheEngineHasGoneAndNothingBeginsAgain() {
        val system = atWork()
        system.leaves = false
        val answers = mutableListOf<Boolean>()
        system.keeper.stopAll { answers += it }
        assertFalse(system.host)
        assertEquals(emptyList<Boolean>(), answers)
        system.hasClosed()
        assertEquals(listOf(true), answers)
        assertEquals(Back.Never, system.back)
        assertEquals(Kept(), system.kept)
        var opened: Boolean? = null
        system.keeper.open { opened = it }
        assertEquals(false, opened)
        system.keeper.broughtBack()
        system.hostComes()
        assertFalse(system.host)
        system.pass(HOUR)
        assertEquals(1, system.count("start"))
    }

    @Test fun stopAllSaysSoWhenTheEngineDoesNotGo() {
        val system = atWork()
        system.leaves = false
        val answers = mutableListOf<Boolean>()
        system.keeper.stopAll { answers += it }
        system.pass(14 * SECOND)
        assertEquals(listOf(false), answers)
        assertFalse(system.isUp)
    }

    @Test fun stopAllWithNoEngineAndWhileOneStarts() {
        val answers = mutableListOf<Boolean>()
        PlayedSystem().keeper().stopAll { answers += it }
        assertEquals(listOf(true), answers)
        val system = PlayedSystem()
        val keeper = system.keeper()
        keeper.looksAt(Look.app)
        var opened: Boolean? = null
        keeper.open { opened = it }
        keeper.stopAll { answers += it }
        assertEquals(false, opened)
        system.settle()
        assertEquals(listOf(true, true), answers)
        assertFalse(system.isUp)
    }

    @Test fun anEngineThatLeavesByItselfIsFollowedByTheNext() {
        val system = atWork()
        system.hasClosed()
        assertEquals(2, system.count("start"))
        assertEquals(1, system.count("host"))
        assertEquals(listOf(true, false), system.told)
    }
}
