package dev.akash.skystream.downloads

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.ForegroundServiceStartNotAllowedException
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.Network
import android.os.PowerManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowActivityManager.ApplicationExitInfoBuilder
import org.robolectric.shadows.ShadowJobScheduler
import org.robolectric.shadows.ShadowNetwork

private const val MINUTE = 60_000L

/** What only one of the hosts does, and where Android says no. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31], application = PlayedApp::class, shadows = [SeenJob::class, SeenJobs::class, SeenService::class])
class DownloadHostsTest {
    private lateinit var android: PlayedAndroid

    @Before fun begin() {
        android = PlayedAndroid()
    }

    private val engines get() = orders.count { it.startsWith("engine") }
    private val scheduler: ShadowJobScheduler get() = Shadow.extract(android.jobs)

    // -- The service

    /** Android brings an app down whose service goes before it was seen. */
    @Config(sdk = [28, 31])
    @Test fun aServiceThatIsStillOnItsWayIsSeenBeforeItGoes() {
        android.load()
        android.engine.words.needs(Need.NothingLeft)
        assertNull("Nobody stops it.", shadowOf(android.app).nextStoppedService)
        var isSeen = false
        val service = android.serviceComes { isSeen = android.shown != null }
        assertFalse(isSeen)
        assertEquals(DownloadNotice.NOW, shadowOf(service).lastForegroundNotificationId)
        assertTrue(shadowOf(service).isStoppedBySelf)
        assertNull(android.shown)
    }

    @Test fun theServiceSaysWhatItIsFor() {
        android.load()
        val service = android.serviceComes()
        assertEquals(ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC, service.foregroundServiceType)
    }

    @Config(sdk = [28, 31])
    @Test fun aServiceThatTheSystemEndsIsAskedForAgain() {
        android.load()
        android.serviceComes()
        android.serviceGoes()
        assertEquals(1, orders.count { it == "service" })
        android.pass(MINUTE + 1000)
        assertEquals(2, orders.count { it == "service" })
        assertEquals("With the app on the screen the engine stays.", 1, engines)
    }

    /** We have ended it ourselves. The word that it has gone comes when the next is asked for. */
    @Config(sdk = [28, 31])
    @Test fun theEndOfAServiceThatWeHaveEndedIsNoNews() {
        android.load()
        android.serviceComes()
        android.engine.words.needs(Need.NothingLeft)
        android.engine.words.needs(Need.AtWork)
        android.serviceGoes()
        android.pass(3 * MINUTE)
        assertEquals("It would be asked for once more.", 2, orders.count { it == "service" })
    }

    /** Android has started it again after it has ended the process. */
    @Config(sdk = [28, 31])
    @Test fun aServiceThatComesByItselfSaysThatAllWaits() {
        android.left(Kept(goesOn = true))
        for ((left, said) in listOf(
            """{"waiting":"Waiting","noMemory":"For memory"}""" to "Waiting",
            // Of an app that never had a download, or that was killed at its first.
            "{" to null,
        )) {
            AndroidSystem.forget()
            android.sentences(left)
            android.serviceComes(byItself = true)
            assertNotNull(android.shown)
            assertEquals(said, android.text)
        }
    }

    /** The job and the callback tell of the same one. Twice would mean that there is another. */
    @Config(sdk = [28, 31])
    @Test fun aNetworkThatAJobHasBroughtIsSaidOnce() {
        android.load()
        android.serviceComes()
        android.networkGoes()
        android.engine.words.needs(Need.AllWait(null, forNetwork = true))
        android.networkIsBack(isSaid = false)
        android.jobStarts()
        android.networkIsBack()
        assertEquals(
            listOf("network false", "network true"),
            orders.filter { it.startsWith("network") },
        )
    }

    /**
     * Android starts such a job only with a network, and hands it over. To the app itself it can still count as blocked
     * in that moment: the job is what lets it past the battery saver.
     */
    @Config(sdk = [34, 36])
    @Test fun aJobGoesOnWithTheNetworkThatItWasHanded() {
        android.left(Kept(goesOn = true, forNetwork = true))
        android.networkGoes()
        assertEquals("There is none.", true, android.jobStarts().again)
        assertEquals(0, engines)
        val handed = ShadowNetwork.newInstance(7)
        val job = android.jobStarts(with = handed)
        assertNull("It stays.", job.again)
        assertEquals(1, engines)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        orders.clear()
        android.networkComes(7)
        assertEquals("That is no news.", emptyList<String>(), orders)
        android.network.networkCallbacks.toList().forEach { it.onLost(handed) }
        assertEquals(listOf("network false"), orders)
        android.engine.words.needs(Need.AllWait(null, forNetwork = true))
        job.service.onStopJob(job.params)
        android.engine.words.left()
        assertEquals("It counts no more.", true, android.jobStarts().again)
    }

    /** From the Wi-Fi to mobile data, say. The first is lost after the job has the second, and that is no lost network. */
    @Config(sdk = [34, 36])
    @Test fun aJobGoesByTheNetworkThatItIsChangedTo() {
        android.left(Kept(goesOn = true, forNetwork = true))
        android.networkGoes()
        val (first, second) = listOf(ShadowNetwork.newInstance(7), ShadowNetwork.newInstance(8))
        val job = android.jobStarts(with = first)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        fun isLost(network: Network) = android.network.networkCallbacks.toList().forEach { it.onLost(network) }
        orders.clear()
        job.changesTo(second)
        assertEquals("The first still counts.", emptyList<String>(), orders)
        isLost(first)
        assertEquals("There is another one.", listOf("network true"), orders)
        assertNull("It stays.", job.again)
        isLost(second)
        assertEquals(listOf("network true", "network false"), orders)
    }

    // -- 12 and 13: no service without the app

    /** The job that looks for the service is the host itself, for as long as it is let. */
    @Test fun aJobThatMayStartNoServiceIsTheHost() {
        android.left(Kept(goesOn = true))
        android.app.isRefused = true
        // By night, in a process that has just begun.
        shadowOf(android.app.getSystemService(PowerManager::class.java)).setIsInteractive(false)
        val job = android.jobStarts(id = TransferJob.LOOKS_ID)
        assertTrue(job.goesOn)
        assertEquals(1, engines)
        assertNull("One would stay when the process is killed.", android.shown)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        assertNull("To plan it anew would end it.", android.looks)
        assertTrue("Android ends it after ten minutes.", job.stops())
        assertEquals("no engine", orders.last())
        assertNull("It has ended it itself.", job.again)
        assertTrue("The next one is planned.", android.job!!.minLatencyMillis > 0)
    }

    /** An alarm may start no service, and has no job that could be the host. */
    @Test fun aTimeIsAJobThatIsTheHost() {
        android.left(Kept(goesOn = true, notBefore = System.currentTimeMillis() + 30 * MINUTE))
        android.app.isRefused = true
        BringsBack().onReceive(android.app, Intent())
        assertEquals(0, android.alarms.size)
        assertTrue(android.job!!.minLatencyMillis in 30 * MINUTE - 1000..30 * MINUTE)
        android.pass(30 * MINUTE)
        assertEquals("Without the job nothing begins.", 0, engines)
        assertTrue(android.jobStarts().goesOn)
        assertEquals(1, engines)
    }

    /** The device may have slept, and the keeper's own clock with it. */
    @Test fun theJobOfAShutGateHasItAskedAgain() {
        android.left(Kept(goesOn = true))
        android.memory(free = 0)
        android.serviceComes()
        assertEquals(10 * MINUTE, android.job!!.minLatencyMillis)
        android.memory(free = 1000)
        assertFalse("The service is the host.", android.jobStarts().goesOn)
        assertEquals(1, engines)
    }

    /** Android can also say no when the service is there already, and to a restricted app it says nothing. */
    @Test fun aServiceThatMayNotStayGivesItsWorkToAJob() {
        for (isSilent in listOf(false, true)) {
            android = PlayedAndroid()
            android.left(Kept(goesOn = true))
            android.app.isRefused = true
            SeenService.isIgnored = isSilent
            val service = android.serviceComes {
                if (!isSilent) {
                    shadowOf(it).setThrowInStartForeground(ForegroundServiceStartNotAllowedException("no"))
                }
            }
            assertTrue(shadowOf(service).isStoppedBySelf)
            assertEquals(0, engines)
            assertEquals(MINUTE, android.job!!.minLatencyMillis)
            android.pass(MINUTE)
            assertTrue(android.jobStarts().goesOn)
            assertEquals(1, engines)
        }
    }

    /** Else the keeper would wait for it for good. */
    @Test fun aServiceThatIsNotFoundIsRefused() {
        android.app.isMissing = true
        android.load()
        android.goHome()
        assertEquals("no engine", orders.last())
        assertNotNull(android.job)
    }

    @Config(sdk = [31, 34, 36])
    @Test fun whenNothingMayRunTheEngineLeavesOnceTheAppIsAway() {
        if (DownloadHosts.isJob) SeenJobs.isForbidden = true else scheduler.failOnJob(TransferJob.ID)
        android.app.isRefused = true
        android.load()
        android.goHome()
        assertEquals("no engine", orders.last())
        BringsBack().onReceive(android.app, Intent())
        android.pass(60 * MINUTE)
        assertEquals("Nothing turns in a circle.", 1, engines)
        assertFalse(android.isAwake)
    }

    /** The person opens the app while the job is the host. */
    @Test fun aServiceTakesTheWorkOverFromTheJob() {
        android.left(Kept(goesOn = true))
        android.app.isRefused = true
        val job = android.jobStarts(id = TransferJob.LOOKS_ID)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        android.serviceComes()
        assertEquals(false, job.again)
        assertNotNull(android.shown)
        assertEquals(1, engines)
        assertNotNull("Now it looks again.", android.looks)
        assertFalse("The job was let go before.", job.service.onStopJob(job.params))
        assertFalse("no engine" in orders)
    }

    /** The time of a wait comes while the job that looks is the host. */
    @Test fun aSecondJobLeavesTheHostItsNetwork() {
        android.left(Kept(goesOn = true))
        android.app.isRefused = true
        android.networkGoes()
        val (first, second) = listOf(ShadowNetwork.newInstance(7), ShadowNetwork.newInstance(8))
        val host = android.jobStarts(id = TransferJob.LOOKS_ID, with = first)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        orders.clear()
        assertFalse(android.jobStarts(beside = host, with = second).goesOn)
        android.networkComes(7)
        assertEquals("That is no news.", emptyList<String>(), orders)
        android.network.networkCallbacks.toList().forEach { it.onLost(first) }
        assertEquals("The other job's helps nobody.", listOf("network false"), orders)
        assertNull("It works on.", host.again)
        assertTrue(host.stops())
        assertEquals("no engine", orders.last())
    }

    // -- What looks from time to time

    /**
     * Android 9 with 1 GB, 24 December 2026: the alarm had come, and the system ended the process
     * before it had planned the next one. Then there was nothing of ours any more.
     */
    @Config(sdk = [28, 31, 34])
    @Test fun oneLooksForAsLongAsSomethingIsToGoOn() {
        android.load()
        val looks = android.looks!!
        fun isAsBefore() = assertSame("Planned anew it would be put off.", looks, android.looks)
        if (DownloadHosts.isJob) android.jobStarts() else android.serviceComes()
        android.goHome()
        android.engine.words.needs(Need.AllWait(System.currentTimeMillis() + 30 * MINUTE, forNetwork = false))
        android.pass(MINUTE)
        assertEquals("no engine", orders.last())
        isAsBefore()
        // The system ends the process, and takes what the wait had planned with it.
        AndroidSystem.forget()
        BringsBack.plan(android.app, Back.WhenItEnds)
        if (DownloadHosts.isJob) SeenJobs.isAway = true else android.jobs.cancel(TransferJob.ID)
        android.left(Kept(goesOn = true))
        orders.clear()
        android.jobStarts(id = TransferJob.LOOKS_ID)
        if (DownloadHosts.isJob) assertNotNull(android.standIn) else assertEquals(listOf("service"), orders)
        isAsBefore()
    }

    @Config(sdk = [28, 31, 34])
    @Test fun nothingLooksWhenNothingIsLeft() {
        android.load()
        if (DownloadHosts.isJob) android.jobStarts() else android.serviceComes()
        assertNotNull(android.looks)
        android.engine.words.needs(Need.NothingLeft)
        assertNull(android.looks)
    }

    // -- From 14 on

    /** The app has planned the person's job, and the system has ended the process. */
    private fun forgotten() {
        TransferJob.planTransfer(android.app)
        TransferJob.planLooking(android.app)
        SeenJobs.isAway = true
        android.left(Kept(goesOn = true))
    }

    private fun ended(reason: Int, says: String) =
        shadowOf(android.app.getSystemService(ActivityManager::class.java)).addApplicationExitInfo(
            ApplicationExitInfoBuilder.newBuilder().setProcessName(android.app.packageName)
                .setReason(reason).setDescription(says).setTimestamp(System.currentTimeMillis() + MINUTE).build()
        )

    /**
     * Android 16 on a cable, 24 December 2026: the system plans the job anew when it has ended the
     * process, and doesn't look whether it can start. A quiet device never looked again.
     */
    @Config(sdk = [34, 36])
    @Test fun aJobThatAndroidHasForgottenHasAStandIn() {
        forgotten()
        val looks = android.jobStarts(id = TransferJob.LOOKS_ID)
        assertFalse("It is over at once.", looks.goesOn)
        assertEquals(0, engines)
        assertNull("It has nothing to say.", android.shown)
        assertFalse(android.standIn!!.isUserInitiated)
        assertNotNull("The person's own can still come.", android.job)
        val standIn = android.jobStarts(id = TransferJob.STAND_IN_ID)
        assertTrue(standIn.goesOn)
        assertNotNull(android.shown)
        assertEquals(1, engines)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        assertTrue("Android ends it after ten minutes, and has it come again.", standIn.stops())
        assertEquals("no engine", orders.last())
    }

    @Config(sdk = [34, 36])
    @Test fun thePersonsJobTakesTheWorkOverFromItsStandIn() {
        forgotten()
        // For the app itself there is none, as with the battery saver. Each job is handed one.
        android.networkGoes()
        val (first, second) = listOf(ShadowNetwork.newInstance(7), ShadowNetwork.newInstance(8))
        android.jobStarts(id = TransferJob.LOOKS_ID, with = first)
        assertNotNull(android.standIn)
        val standIn = android.jobStarts(id = TransferJob.STAND_IN_ID, with = first)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        orders.clear()
        val job = android.jobStarts(beside = standIn, with = second)
        assertTrue(job.goesOn)
        android.network.networkCallbacks.toList().forEach { it.onLost(first) }
        assertFalse("It has one of its own.", "network false" in orders)
        assertEquals("It has gone for good.", false, standIn.again)
        assertNull(android.standIn)
        assertFalse(standIn.stops())
        assertNull("It works on.", job.again)
        assertFalse(orders.any { "engine" in it })
        assertNotNull(android.shown)
        // A stand-in that comes late has nothing to do.
        TransferJob.planStandIn(android.app)
        assertFalse(android.jobStarts(id = TransferJob.STAND_IN_ID, beside = job).goesOn)
        assertNull(job.again)
        assertTrue(job.stops())
    }

    /** Android gives both to one service. */
    @Config(sdk = [34, 36])
    @Test fun aLookBesideTheHostChangesNothing() {
        android.left(Kept(goesOn = true, forNetwork = true))
        android.networkGoes()
        val (first, second) = listOf(ShadowNetwork.newInstance(7), ShadowNetwork.newInstance(8))
        val job = android.jobStarts(with = first)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        val shows = SeenJob.shows
        orders.clear()
        assertFalse(android.jobStarts(id = TransferJob.LOOKS_ID, beside = job, with = first).goesOn)
        android.networkComes(7)
        assertEquals("That is no news.", emptyList<String>(), orders)
        job.changesTo(second)
        android.network.networkCallbacks.toList().forEach { it.onLost(first) }
        assertEquals("The host is still told of another one.", listOf("network true"), orders)
        assertEquals(shows, SeenJob.shows)
        assertNull(android.standIn)
        assertNull(job.again)
        assertTrue("With a no it would be gone for good.", job.stops())
        assertEquals("no engine", orders.last())
    }

    @Config(sdk = [34, 36])
    @Test fun theLastFilmOfAStandInTakesThePersonsJobWithIt() {
        forgotten()
        android.jobStarts(id = TransferJob.LOOKS_ID)
        val standIn = android.jobStarts(id = TransferJob.STAND_IN_ID)
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        android.engine.words.needs(Need.NothingLeft)
        assertEquals(false, standIn.again)
        assertNull(android.job)
        assertNull(android.looks)
        assertNull(android.shown)
    }

    /** With "Stop" in its list Android takes only a job away that runs. Nothing goes on without the person. */
    @Config(sdk = [34, 36])
    @Test fun nothingStandsInAfterThePersonHasStoppedTheApp() {
        for ((hasRun, first) in listOf(false, true).flatMap { ran ->
            listOf(TransferJob.LOOKS_ID, TransferJob.STAND_IN_ID).map { ran to it }
        }) {
            android = PlayedAndroid()
            forgotten()
            if (hasRun) android.jobs.cancel(TransferJob.ID)
            TransferJob.planStandIn(android.app)
            ended(ApplicationExitInfo.REASON_USER_REQUESTED, "fully stop ${android.app.packageName}/0 by user request")
            android.jobStarts(id = first)
            assertEquals("Nothing looks for good.", listOf("file"), android.things())
            assertEquals(0, engines)
        }
        SeenJobs.isAway = false
        android.openApp()
        android.pass(0)
        assertNotNull("The person is back, and so is the work.", android.job)
    }

    /** Between two films at Home: the first host has gone with its film, and only the app on the screen may plan one. */
    @Config(sdk = [34, 36])
    @Test fun aFilmThatComesWhileTheAppIsAwayHasAStandIn() {
        android.load()
        val job = android.jobStarts()
        android.goHome()
        SeenJobs.isAway = true
        android.engine.words.needs(Need.NothingLeft)
        assertEquals(false, job.again)
        assertNull(android.job)
        android.engine.words.needs(Need.AtWork)
        val standIn = android.jobStarts(id = TransferJob.STAND_IN_ID)
        assertTrue(standIn.goesOn)
        assertNotNull(android.shown)
        assertEquals("The engine was still there.", 1, engines)
        // The app is opened, and the person's own takes over.
        SeenJobs.isAway = false
        android.comeBack()
        assertTrue(android.job!!.isUserInitiated)
        assertNull("Until it comes the other works on.", standIn.again)
        assertTrue(android.jobStarts(beside = standIn).goesOn)
        assertEquals(false, standIn.again)
        assertEquals(1, engines)
        assertFalse("no engine" in orders)
    }

    /** The app comes to the screen while the job of an earlier process runs. */
    @Config(sdk = [34, 36])
    @Test fun aHostThatRunsIsNotPlannedAnew() {
        android.left(Kept(goesOn = true))
        val job = android.jobStarts()
        android.engine.words.ready()
        android.engine.words.needs(Need.AtWork)
        android.openApp()
        android.pass(MINUTE)
        assertNull("That would end it.", android.job)
        assertNull(job.again)
        assertEquals(1, engines)
    }

    /** The process hadn't answered within eight seconds. Then Android drops the job for good. */
    @Config(sdk = [34, 36])
    @Test fun aJobThatAndroidHasDroppedHasAStandIn() {
        forgotten()
        android.jobs.cancel(TransferJob.ID)
        ended(ApplicationExitInfo.REASON_ANR, "bg anr: No response to onStartJob")
        android.jobStarts(id = TransferJob.LOOKS_ID)
        assertNotNull(android.standIn)
        assertNotNull(android.looks)
    }

    /** An ordinary job in the place of one that the person has forbidden would go round what they have set. */
    @Config(sdk = [34, 36])
    @Test fun nothingStandsInForWhatThePersonHasForbidden() {
        forgotten()
        SeenJobs.isForbidden = true
        android.jobStarts(id = TransferJob.LOOKS_ID)
        android.pass(60 * MINUTE)
        assertNull(android.standIn)
        assertEquals(0, engines)
        android.openApp()
        android.open()
        assertEquals("With the app on the screen it goes on.", 1, engines)
    }

    /** A site has us wait. The next time is the system's own back-off, or a later look. */
    @Config(sdk = [34, 36])
    @Test fun nothingStandsInBeforeItsTime() {
        forgotten()
        android.left(Kept(goesOn = true, notBefore = System.currentTimeMillis() + 30 * MINUTE))
        android.jobStarts(id = TransferJob.LOOKS_ID)
        assertNull(android.standIn)
        assertNotNull(android.job)
        android.pass(30 * MINUTE)
        android.jobStarts(id = TransferJob.LOOKS_ID)
        assertNotNull(android.standIn)
    }

    /**
     * A lost network ends the work and the job at once, and the system's word can come second. It
     * takes the last answer it gets, and with a "no" the job would be gone.
     */
    @Config(sdk = [34, 36])
    @Test fun aStopThatCrossesTheEndHearsTheSameAnswer() {
        android.load()
        val job = android.jobStarts()
        android.goHome()
        android.networkGoes()
        android.engine.words.needs(Need.AllWait(null, forNetwork = true))
        android.pass(MINUTE)
        assertEquals(true, job.again)
        assertTrue(job.service.onStopJob(job.params))
        assertEquals(1, engines)
    }

    @Config(sdk = [34, 36])
    @Test fun aJobThatTheSystemEndsComesBackAndTheEngineCloses() {
        android.load()
        val job = android.jobStarts()
        android.goHome()
        assertTrue(job.service.onStopJob(job.params))
        assertEquals("no engine", orders.last())
        assertNull(job.again)
        assertTrue(android.jobStarts().goesOn)
        android.pass(MINUTE)
        assertEquals(2, engines)
    }

    /** The phone has got a new Android with a film under way. The switch is one of the old one's. */
    @Config(sdk = [34, 36])
    @Test fun theReceiverOfAnOlderAndroidIsTurnedOff() {
        BringsBack.plan(android.app, Back.WhenItEnds)
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_ENABLED, android.receiver)
        android.left(Kept(goesOn = true))
        BringsBack().onReceive(android.app, Intent())
        assertEquals(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT, android.receiver)
    }

    /** Without a network it can wait for long, and the work be gone before it begins. */
    @Config(sdk = [34, 36])
    @Test fun aJobThatIsTakenBackBeforeItBeginsCanBeAskedForAgain() {
        android.load()
        android.engine.words.needs(Need.NothingLeft)
        assertNull(android.job)
        android.engine.words.needs(Need.AtWork)
        assertTrue(android.job!!.isUserInitiated)
    }

    @Config(sdk = [34, 36])
    @Test fun factoryResetTakesTheJobAway() {
        android.load()
        var hasGone: Any? = null
        android.stopAll { hasGone = it }
        assertEquals(true, hasGone)
        assertNull(android.job)
        assertFalse(android.file.exists())
        assertEquals(false, android.jobStarts().again)
        assertEquals(1, engines)
    }
}
