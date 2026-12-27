package dev.akash.skystream.downloads

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import dev.akash.skystream.MainActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

private const val MINUTE = 60_000L

/** What stands in the notifications, who takes it away, and "Pause" (plan 5C, R9). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28, 31, 34, 36], application = PlayedApp::class, shadows = [SeenJob::class, SeenJobs::class, SeenService::class])
class DownloadNoticeTest {
    private lateinit var android: PlayedAndroid
    private val isJob = Build.VERSION.SDK_INT >= 34
    private val loading = words("loading", text = "43 %", share = 43, button = "Pause")

    @Before fun begin() {
        android = PlayedAndroid()
        android.sentences("""{"waiting":"It goes on","noMemory":"For memory","paused":"Paused"}""")
    }

    private fun words(
        kind: String, title: String = "Film", text: String, share: Int? = null, button: String? = null,
    ) = mapOf("kind" to kind, "title" to title, "text" to text, "share" to share, "button" to button)
        .filterValues { it != null }

    private fun say(vararg notices: Pair<String, Map<String, Any?>>) = android.engine.words.notice(mapOf(*notices))

    /** The app has given an engine work and is out of sight. A host shows it. */
    private fun loadOutOfSight() {
        android.load()
        if (isJob) android.jobStarts() else android.serviceComes()
        android.goHome()
        say("now" to loading)
    }

    /**
     * The played Android has none of the app's manifest, so it knows no receiver of ours. That it is there and closed
     * to others is in [DownloadsManifestTest], and that the button names it in a test below.
     */
    private fun press() {
        val pressed = android.shown!!.actions.single().actionIntent
        PausePressed().onReceive(android.app, shadowOf(pressed).savedIntent)
        android.pass(0)
    }

    /** What stands there while nobody knows a film's name. */
    private val label get() = DownloadNotice.channelNameIn(android.app)

    private val Notification.title get() = extras.getString(Notification.EXTRA_TITLE)
    private val Notification.said get() = extras.getString(Notification.EXTRA_TEXT)
    private val Notification.bar get() =
        extras.getInt(Notification.EXTRA_PROGRESS) to extras.getInt(Notification.EXTRA_PROGRESS_MAX)
    private val Notification.isOngoing get() = flags and Notification.FLAG_ONGOING_EVENT != 0
    private val Notification.goesWithATap get() = flags and Notification.FLAG_AUTO_CANCEL != 0

    private fun assertPaused(title: String = "Film") {
        val shown = android.shown!!
        assertEquals(listOf(title, "Paused"), listOf(shown.title, shown.said))
        assertNull("The button is off.", shown.actions)
        assertEquals(0 to 0, shown.bar)
        assertFalse("It can be swiped away.", shown.isOngoing)
        assertTrue(shown.goesWithATap)
    }

    // -- What stands there

    @Test fun whatLoadsHasItsNameABarAndAButton() {
        loadOutOfSight()
        val shown = android.shown!!
        assertEquals(listOf("Film", "43 %"), listOf(shown.title, shown.said))
        assertEquals(43 to 100, shown.bar)
        assertEquals("Pause", shown.actions.single().title)
        assertTrue(shown.isOngoing)
        assertFalse(shown.goesWithATap)
        assertTrue(shown.flags and Notification.FLAG_ONLY_ALERT_ONCE != 0)
        say("now" to words("loading", "3 downloads", "One · Two · Three", button = "Pause all"))
        assertEquals("3 downloads", android.shown!!.title)
        assertEquals("Without a share there is no bar.", 0 to 0, android.shown!!.bar)
    }

    /** The engine says first that nothing loads any more, and then that nothing is left. */
    @Test fun theHostsNoticeIsNeverEmptyBeforeItGoes() {
        loadOutOfSight()
        say("finished" to words("finished", text = "Finished"))
        assertEquals(listOf("Film", "43 %"), listOf(android.shown!!.title, android.shown!!.said))
        assertNotNull(android.shown(DownloadNotice.FINISHED))
        android.engine.words.needs(Need.NothingLeft)
        assertNull(android.shown)
    }

    /** The film came to its end in the moment of the press. */
    @Test fun aPauseThatComesTooLateDoesNotStandBesideTheEnd() {
        loadOutOfSight()
        PausePressed().onReceive(android.app, Intent())
        assertPaused()
        say("finished" to words("finished", text = "Finished"))
        assertEquals("For the moment until the host goes.", "It goes on", android.text)
        android.engine.words.needs(Need.NothingLeft)
        android.pass(MINUTE)
        assertNull(android.shown)
        assertNotNull(android.shown(DownloadNotice.FINISHED))
    }

    @Test fun whatHasEndedStaysWhenALaterNoticeDoesNotKnowIt() {
        loadOutOfSight()
        say("finished" to words("finished", text = "Finished"), "stopped" to words("stopped", "Other", "No access"))
        say("now" to loading)
        android.engine.words.needs(Need.NothingLeft)
        android.pass(MINUTE)
        assertNull("It went with its host.", android.shown)
        val finished = android.shown(DownloadNotice.FINISHED)!!
        val stopped = android.shown(DownloadNotice.STOPPED)!!
        assertEquals(listOf("Film", "Finished"), listOf(finished.title, finished.said))
        assertEquals(listOf("Other", "No access"), listOf(stopped.title, stopped.said))
        for (one in listOf(finished, stopped)) {
            assertFalse(one.isOngoing)
            assertTrue(one.goesWithATap)
            assertNull(one.actions)
        }
    }

    @Test fun withoutAHostOnlyAPauseStands() {
        android.load()
        say("now" to loading)
        assertNull("The host shows it when it is there.", android.shown)
        say("now" to words("paused", text = "Paused"))
        assertPaused()
        say()
        assertNull(android.shown)
    }

    /** Whose films they are is still right without an engine. How far they are isn't. */
    @Test fun aWaitWithoutAnEngineKeepsTheNameAndTheButton() {
        android.left(Kept(goesOn = true))
        android.memory(free = 0)
        if (isJob) android.jobStarts() else android.serviceComes()
        assertEquals("For memory", android.text)
        assertNotNull("The app's own name.", android.shown!!.title)
        android.memory(free = 1000)
        android.pass(MINUTE)
        assertEquals("It goes on", android.text)
        android.engine.words.ready()
        say("now" to loading)
        // It has fallen silent, and is told to leave after two minutes.
        android.engine.isSilent = true
        android.pass(2 * MINUTE + 1000)
        assertEquals("leave", orders.last())
        assertEquals(listOf("Film", "It goes on"), listOf(android.shown!!.title, android.text))
        assertEquals(0 to 0, android.shown!!.bar)
        assertEquals("Pause", android.shown!!.actions.single().title)
    }

    /** From 14 on the system starts the job again and again while there is something to wait for. */
    @Test fun aJobThatComesTooEarlyShowsNothing() {
        if (!isJob) return
        android.left(Kept(goesOn = true, notBefore = System.currentTimeMillis() + 30 * MINUTE))
        val early = android.jobStarts()
        assertEquals("It comes again.", true, early.again)
        assertEquals(0, SeenJob.shows)
        assertNull(android.shown)
        android.pass(31 * MINUTE)
        val inTime = android.jobStarts()
        assertNull("It stays.", inTime.again)
        assertEquals(1, SeenJob.shows)
        assertEquals("It is seen before the engine starts.", "engine", orders.last())
        assertEquals("It goes on", android.text)
    }

    /** Its last words are from before it was told to leave, and nothing loads after them. */
    @Test fun anEngineThatLeavesDoesNotSayHowFarItIs() {
        android.load()
        val job = if (isJob) android.jobStarts() else null
        if (job == null) android.serviceComes()
        android.goHome()
        say("now" to loading)
        android.engine.isSilent = true
        if (job != null) {
            // The network is lost, and the system ends the job.
            job.service.onStopJob(job.params)
        } else {
            // It hangs, and is given up.
            android.pass(2 * MINUTE + 1000)
        }
        assertEquals("leave", orders.last())
        val last = words("loading", "Next", "44 %", share = 44, button = "Pause")
        say("now" to last, "finished" to words("finished", text = "Finished"))
        assertEquals("Finished", android.shown(DownloadNotice.FINISHED)!!.said)
        if (isJob) {
            assertNull(android.shown)
            android.engine.words.left()
            android.jobStarts()
        }
        repeat(2) {
            assertEquals(listOf("Next", "It goes on"), listOf(android.shown!!.title, android.text))
            assertEquals(0 to 0, android.shown!!.bar)
            assertEquals("Pause", android.shown!!.actions.single().title)
            android.pass(20_000)
        }
    }

    /** It has said why all waits, and that isn't so any more when the system has the job come back. */
    @Test fun aHostWithoutAnEngineBeginsWithTheAppsOwnSentence() {
        if (!isJob) return
        loadOutOfSight()
        say("now" to words("waiting", text = "No internet", button = "Pause"))
        android.networkGoes()
        android.engine.words.needs(Need.AllWait(until = null, forNetwork = true))
        android.pass(MINUTE)
        assertNull("The job has ended.", android.shown)
        android.networkIsBack(isSaid = false)
        android.jobStarts()
        assertEquals("It goes on", android.text)
    }

    // -- The app comes on the screen

    /** The engine hears of the app a moment later than Android does. */
    @Test fun nothingThatHasEndedIsShownOverTheApp() {
        android.load()
        say("finished" to words("finished", text = "Finished"), "stopped" to words("stopped", text = "No access"))
        android.goHome()
        assertNull(android.shown(DownloadNotice.FINISHED))
        assertNull(android.shown(DownloadNotice.STOPPED))
    }

    @Test fun aFactoryResetTakesAllAwayForGood() {
        for (isPressed in listOf(false, true)) {
            begin()
            loadOutOfSight()
            say(
                "now" to loading,
                "finished" to words("finished", text = "Finished"),
                "stopped" to words("stopped", text = "No access"),
            )
            if (isPressed) press()
            var hasGone: Any? = null
            android.stopAll { hasGone = it }
            say("now" to words("paused", text = "Paused"), "finished" to words("finished", text = "Finished"))
            android.engine.words.left()
            android.pass(MINUTE)
            assertEquals(true, hasGone)
            for (id in listOf(DownloadNotice.NOW, DownloadNotice.FINISHED, DownloadNotice.STOPPED)) {
                assertNull("$id", android.shown(id))
            }
        }
    }

    @Test fun theAppTakesAwayWhatItSaysItself() {
        loadOutOfSight()
        say(
            "now" to loading,
            "finished" to words("finished", text = "Finished"),
            "stopped" to words("stopped", text = "No access"),
        )
        android.screen!!.start().resume()
        assertNull(android.shown(DownloadNotice.FINISHED))
        assertNull(android.shown(DownloadNotice.STOPPED))
        assertEquals("The host's stays.", "43 %", android.text)
    }

    /** The one that has told it may have gone long ago, and the process with it. */
    @Test fun theAppTakesThemAwayWithoutAnEngineToo() {
        loadOutOfSight()
        press()
        android.engine.words.needs(Need.NothingLeft)
        say("now" to words("paused", text = "Paused"), "finished" to words("finished", text = "Finished"))
        android.pass(MINUTE)
        assertPaused()
        AndroidSystem.forget()
        assertPaused()
        android.openApp()
        assertNull(android.shown)
        assertNull(android.shown(DownloadNotice.FINISHED))
    }

    // -- Pause

    @Test fun aPauseIsSeenAtOnceAndOutlivesItsHost() {
        loadOutOfSight()
        android.engine.isSilent = true
        press()
        assertEquals("pauseAll", orders.last())
        assertPaused()
        say("now" to loading)
        assertPaused()
        android.engine.words.needs(Need.NothingLeft)
        assertPaused()
        say("now" to words("paused", text = "Paused"))
        android.pass(MINUTE)
        assertPaused()
    }

    /** Pressed in the shade over the open app. As soon as that closes, the app is there and says it. */
    @Test fun overTheAppAPauseStandsUntilTheShadeCloses() {
        android.load()
        if (isJob) android.jobStarts() else android.serviceComes()
        android.focus(true)
        say("now" to loading)
        android.focus(false)
        press()
        assertPaused()
        say("now" to words("paused", text = "Paused"))
        android.engine.words.needs(Need.NothingLeft)
        assertPaused()
        android.focus(true)
        assertNull(android.shown)
        android.focus(false)
        android.goHome()
        assertNull("The app has said it.", android.shown)
    }

    @Test fun aPauseThatIsHeardOnlyByTheOpenAppsEngineDoesNotStandOverIt() {
        android.left(Kept(goesOn = true))
        PausePressed().onReceive(android.app, Intent())
        assertPaused(label)
        android.openApp()
        android.focus(true)
        android.open()
        android.engine.words.ready()
        assertEquals("pauseAll", orders.last { it != "answers" })
        say("now" to words("paused", text = "Paused"))
        android.engine.words.needs(Need.NothingLeft)
        assertNull(android.shown)
        android.focus(false)
        android.goHome()
        assertNull(android.shown)
    }

    /** The engine hasn't answered yet, so the host is still there and has to say something. */
    @Test fun theAppThatOpensRightAfterAPauseLeavesItToItsHost() {
        loadOutOfSight()
        android.engine.isSilent = true
        press()
        android.screen!!.start().resume()
        android.focus(true)
        assertEquals(listOf("Film", "Paused"), listOf(android.shown!!.title, android.text))
        android.engine.words.needs(Need.NothingLeft)
        assertNull("It goes with its host.", android.shown)
    }

    /** What the engine says next has the same pause in it once more. */
    @Test fun aPauseThatWasSwipedAwayStaysAway() {
        loadOutOfSight()
        press()
        say("now" to words("paused", text = "Paused"))
        android.engine.words.needs(Need.NothingLeft)
        assertPaused()
        android.swipe(DownloadNotice.NOW)
        say("now" to words("paused", text = "Paused"), "finished" to words("finished", text = "Finished"))
        assertNull(android.shown)
        assertNotNull(android.shown(DownloadNotice.FINISHED))
    }

    /** Android takes a service's notification away with it. Then nobody would know why nothing loads. */
    @Test fun aPauseStaysWhenAndroidEndsItsHost() {
        android.load()
        val job = if (isJob) android.jobStarts() else null
        if (job == null) android.serviceComes()
        android.goHome()
        say("now" to loading)
        android.engine.isSilent = true
        press()
        if (job != null) job.service.onStopJob(job.params) else android.serviceGoes()
        assertPaused()
        android.pass(MINUTE)
        assertPaused()
    }

    @Test fun aPauseThatNoEngineHearsIsSeenToo() {
        android.left(Kept(goesOn = true))
        android.memory(free = 0)
        if (isJob) android.jobStarts() else android.serviceComes()
        // As if an engine had told of the film before it was ended.
        AndroidSystem.of(android.app).notice
            .hear(
                mapOf("now" to loading),
                hasHost = false,
                isPauseDue = false,
                isLeaving = false,
                isAppThere = false,
            )
        AndroidSystem.of(android.app).hosts.renew()
        press()
        assertPaused()
        android.pass(30 * MINUTE)
        assertPaused()
        assertEquals("Nothing begins by itself.", emptyList<String>(), orders.filter { it.startsWith("engine") })
        assertTrue(KeptFile.of(android.app).read().isPauseDue)
    }

    /**
     * The network has gone and with it the engine, and the app lives behind another one. Its rows
     * would say for good that they wait for a network.
     */
    @Test fun aPauseWithoutAnEngineReachesTheAppThatLives() {
        loadOutOfSight()
        android.engine.words.needs(Need.AllWait(System.currentTimeMillis() + 60 * MINUTE, false))
        android.pass(MINUTE)
        assertEquals("no engine", orders.last())
        PausePressed().onReceive(android.app, Intent())
        assertEquals(listOf("pauseAll"), android.appHeard)
        assertFalse("It has heard it.", KeptFile.of(android.app).read().isPauseDue)
        assertPaused()
    }

    /** The process ended in the moment of the press. Nobody knows the film's name any more. */
    @Test fun aPauseInANewProcessIsSeenToo() {
        android.left(Kept(goesOn = true))
        PausePressed().onReceive(android.app, Intent())
        assertPaused(label)
        assertTrue(KeptFile.of(android.app).read().isPauseDue)
    }

    /** The process ended before the engine had answered. The next one starts an engine to tell it. */
    @Test fun aHostThatComesForAPauseSaysSo() {
        android.left(Kept(goesOn = true, isPauseDue = true))
        if (isJob) android.jobStarts() else android.serviceComes()
        assertPaused(label)
        android.engine.isSilent = true
        android.engine.words.ready()
        assertEquals("pauseAll", orders.last())
        say("now" to loading)
        assertPaused(label)
    }

    @Test fun afterAPauseTheNextFilmIsShown() {
        loadOutOfSight()
        press()
        say("now" to words("loading", "Next", "Starting", button = "Pause"))
        assertEquals(listOf("Next", "Starting"), listOf(android.shown!!.title, android.text))
        assertTrue(android.shown!!.isOngoing)
        assertEquals("Pause", android.shown!!.actions.single().title)
    }

    // -- What anybody with a cable can read, and what another app could get hold of

    @Test fun theIntentsAreOursAndTellNothing() {
        loadOutOfSight()
        say("now" to loading, "finished" to words("finished", text = "Finished"))
        for (one in listOf(android.shown!!, android.shown(DownloadNotice.FINISHED)!!)) {
            val tap = shadowOf(one.contentIntent)
            assertTrue(tap.isActivityIntent)
            assertFixed(one.contentIntent)
            assertEquals(MainActivity::class.java.name, tap.savedIntent.component!!.className)
            assertEquals("skystreamapp://open/library?tab=downloads", tap.savedIntent.dataString)
            assertNull(tap.savedIntent.extras)
        }
        val pressed = android.shown!!.actions.single().actionIntent
        assertTrue(shadowOf(pressed).isBroadcastIntent)
        assertFixed(pressed)
        val intent = shadowOf(pressed).savedIntent
        assertEquals(PausePressed::class.java.name, intent.component!!.className)
        assertNull(intent.data)
        assertNull(intent.extras)
        assertTrue("The finger is answered at once.", intent.flags and Intent.FLAG_RECEIVER_FOREGROUND != 0)
    }

    private fun assertFixed(it: PendingIntent) =
        assertTrue(shadowOf(it).flags and PendingIntent.FLAG_IMMUTABLE != 0)

    // -- The channel

    @Test fun theChannelIsQuiet() {
        loadOutOfSight()
        val channel = channel()
        assertEquals("Downloads", channel.name)
        assertEquals(NotificationManager.IMPORTANCE_LOW, channel.importance)
        assertFalse(channel.canShowBadge())
        assertFalse(channel.shouldVibrate())
    }

    /** A person can change the phone's language while the app lives. */
    @Test fun theChannelTakesANewName() {
        loadOutOfSight()
        DownloadNotice.channelNameIn = { "डाउनलोड" }
        AndroidSystem.of(android.app).notice.ofNow()
        assertEquals("डाउनलोड", channel().name)
    }

    private fun channel() = android.app.getSystemService(NotificationManager::class.java)
        .getNotificationChannel(DownloadNotice.CHANNEL)
}
