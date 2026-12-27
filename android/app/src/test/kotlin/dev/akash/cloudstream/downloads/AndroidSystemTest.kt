package dev.akash.skystream.downloads

import android.app.AlarmManager
import android.app.job.JobInfo
import android.content.Intent
import android.content.pm.PackageManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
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

/** Android 9, 12, 14 and 16: the hosts differ from 14 on, and what may start one from 12 on. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28, 31, 34, 36], application = PlayedApp::class, shadows = [SeenJob::class, SeenJobs::class, SeenService::class])
class AndroidSystemTest {
    private lateinit var android: PlayedAndroid
    private val isJob = Build.VERSION.SDK_INT >= 34
    private val hasAlarm = Build.VERSION.SDK_INT < 31

    @Before fun begin() {
        android = PlayedAndroid()
    }

    // -- With nothing to load

    @Test fun withNothingToLoadThereIsNothing() {
        val threads = Thread.getAllStackTraces().keys.map { it.name }.toSet()
        android.openApp()
        android.goHome()
        assertEquals(emptyList<String>(), android.things())
        // What the system would start if a switch had been left on.
        BringsBack().onReceive(android.app, Intent())
        android.pass(60 * MINUTE)
        assertEquals(emptyList<String>(), android.things())
        assertEquals(emptyList<String>(), orders)
        val now = Thread.getAllStackTraces().keys.map { it.name }.toSet()
        assertEquals(emptySet<String>(), now - threads)
    }

    @Test fun afterTheLastFilmAllIsGone() {
        android.load()
        if (isJob) android.jobStarts() else android.serviceComes()
        android.goHome()
        assertTrue("$orders", android.things().containsAll(listOf("engine", "looks", "network", "screen", "awake", "file")))
        android.engine.words.needs(Need.NothingLeft)
        assertNull("The host goes at once.", android.shown)
        android.pass(MINUTE)
        // Robolectric keeps the job that has ended, and the service that was asked for.
        if (isJob) android.jobs.cancel(TransferJob.ID)
        shadowOf(android.app).clearStartedServices()
        assertEquals(emptyList<String>(), android.things())
        assertEquals("no engine", orders.last())
    }

    // -- The host

    @Test fun workHasTheHostOfItsAndroid() {
        android.load()
        val looks = android.looks!!
        assertTrue("On every Android one looks whether something works.", looks.isPeriodic)
        assertEquals(15 * MINUTE, looks.intervalMillis)
        assertEquals("Not at once each time that it is planned.", 5 * MINUTE, looks.flexMillis)
        val job = android.job ?: looks
        assertTrue(job.isPersisted)
        assertTrue("A job tells nothing of a film.", job.extras.isEmpty && looks.extras.isEmpty)
        val network = job.requiredNetwork!!
        assertTrue(network.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET))
        assertFalse("No check at Google.", network.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED))
        assertFalse("A VPN too.", network.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN))
        assertEquals(JobInfo.BACKOFF_POLICY_LINEAR, job.backoffPolicy)
        if (isJob) {
            assertTrue(job.isUserInitiated)
            assertFalse(job.isPeriodic)
            assertFalse("service" in orders)
            assertEquals(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT, android.receiver)
        } else {
            assertNull("The service is the host.", android.job)
            assertEquals(1, orders.count { it == "service" })
            assertEquals(PackageManager.COMPONENT_ENABLED_STATE_ENABLED, android.receiver)
        }
    }

    @Test fun theSystemStartsTheHostAndTheEngineComesAfterItIsSeen() {
        android.left(Kept(goesOn = true))
        if (isJob) assertTrue(android.jobStarts().goesOn) else android.serviceComes()
        assertEquals(listOf("engine"), orders)
        assertNotNull(android.shown)
    }

    /** Android gives a job eight seconds to say that it goes on, and Flutter can need them all. */
    @Test fun theSystemHasItsAnswerBeforeFlutterStarts() {
        if (!isJob) return
        android.left(Kept(goesOn = true))
        val job = android.jobStarts(follows = false)
        assertTrue(job.goesOn)
        assertNotNull(android.shown)
        assertEquals(emptyList<String>(), orders)
        assertTrue("It may sleep as little as with an engine.", android.isAwake)
        android.pass(0)
        assertEquals(listOf("engine"), orders)
    }

    @Test fun anEngineThatIsNotMadeYetIsNotMadeForAHostThatHasGone() {
        if (!isJob) return
        android.left(Kept(goesOn = true))
        val job = android.jobStarts(follows = false)
        assertTrue(job.service.onStopJob(job.params))
        android.pass(1000)
        assertFalse("engine" in orders)
        assertFalse(android.isAwake)
        assertEquals("Nobody listens to it any more.", 0, android.network.networkCallbacks.size)
        // Nor does it stand in the way of the next one.
        android.pass(MINUTE)
        android.jobStarts()
        assertEquals("engine", orders.last())
    }

    /**
     * Android 9 with 1 GB, 24 December 2026: the system ended the process for a film in front,
     * started the service again after a second, and took it back before it began, since it counted
     * the app as idle. Nothing else would have come for a quarter of an hour.
     */
    @Test fun aServiceThatIsTakenBackBeforeItsStartComesAgain() {
        if (isJob) return
        android.left(Kept(goesOn = true, upSince = System.currentTimeMillis()))
        android.serviceFallsThrough()
        assertEquals("Not at once: the memory was short.", emptyList<String>(), orders)
        assertNull(android.shown)
        if (hasAlarm) {
            val left = android.alarms.single().triggerAtMs - SystemClock.elapsedRealtime()
            assertTrue("$left", left in 1..MINUTE)
        } else {
            assertNotNull("A job in the alarm's place.", android.job)
        }
        android.pass(MINUTE)
        if (!hasAlarm) return
        BringsBack().onReceive(android.app, Intent())
        android.serviceComes()
        assertEquals(listOf("service", "engine"), orders)
        assertNotNull(android.shown)
    }

    @Test fun oneThatComesWithNothingToDoEndsAtOnce() {
        if (isJob) {
            val job = android.jobStarts()
            assertTrue("It has said itself that it is over.", job.goesOn)
            assertEquals(false, job.again)
        } else {
            val service = android.serviceComes()
            assertTrue(shadowOf(service).isStoppedBySelf)
            assertTrue(shadowOf(service).isForegroundStopped)
        }
        assertNull(android.shown)
        assertEquals(emptyList<String>(), orders)
    }

    /** Five things happen to a phone, and none of them is a second host or a second engine. */
    @Test fun whatComesTwiceIsThereOnce() {
        android.load()
        if (isJob) android.jobStarts() else android.serviceComes()
        BringsBack().onReceive(android.app, Intent())
        if (!isJob) {
            assertFalse("The service is there.", android.jobStarts(id = TransferJob.LOOKS_ID).goesOn)
            android.serviceComes()
        }
        android.open()
        assertEquals(1, orders.count { it.startsWith("engine") })
        assertEquals(if (isJob) 0 else 1, orders.count { it == "service" })
    }

    // -- Waits

    @Test fun aLongWaitHasNoHostAndComesBack() {
        android.load()
        val job = if (isJob) android.jobStarts() else null
        val service = if (isJob) null else android.serviceComes()
        android.goHome()
        val dueAt = SystemClock.elapsedRealtime() + 30 * MINUTE
        android.engine.words.needs(Need.AllWait(System.currentTimeMillis() + 30 * MINUTE, forNetwork = false))
        // An engine that the app has asked for stays half a minute.
        android.pass(MINUTE)
        assertEquals("no engine", orders.last())
        assertFalse(android.isAwake)
        assertEquals("An alarm may start a service below 12.", if (hasAlarm) 1 else 0, android.alarms.size)
        if (isJob) {
            assertEquals(true, job!!.again)
            return
        }
        assertEquals("On 12 and 13 nobody could start another.", hasAlarm, shadowOf(service).isStoppedBySelf)
        assertEquals(!hasAlarm, android.shown != null)
        if (hasAlarm) {
            val alarm = android.alarms.single()
            assertEquals(AlarmManager.ELAPSED_REALTIME_WAKEUP, alarm.type)
            assertTrue(alarm.triggerAtMs in (dueAt - 1000)..(dueAt + 1000))
            assertNull("Only the alarm.", android.job)
        } else {
            assertTrue("From when it was planned.", android.job!!.minLatencyMillis in 30 * MINUTE - 1000..30 * MINUTE)
        }
        assertNotNull("The alarm can be used up in vain.", android.looks)
        // It comes in time, and the service with it.
        android.pass(30 * MINUTE)
        if (hasAlarm) BringsBack().onReceive(android.app, Intent()) else android.jobStarts()
        assertEquals(if (hasAlarm) 2 else 1, orders.count { it == "service" })
        if (!hasAlarm) assertEquals("The same one has a new engine.", 2, orders.count { it.startsWith("engine") })
    }

    @Test fun oneThatComesTooEarlyGoesAgain() {
        android.left(Kept(goesOn = true, notBefore = System.currentTimeMillis() + 30 * MINUTE))
        if (isJob) {
            val job = android.jobStarts()
            assertTrue(job.goesOn)
            assertEquals("Else it would be gone for good.", true, job.again)
        } else {
            BringsBack().onReceive(android.app, Intent())
            assertEquals(hasAlarm, android.alarms.isNotEmpty())
            assertEquals(hasAlarm, android.job == null)
        }
        assertEquals(emptyList<String>(), orders)
        assertNull(android.shown)
    }

    /** Nobody has opened Library yet, so the app itself asks for nothing. */
    @Test fun theAppOnTheScreenIsEnoughToGoOn() {
        android.left(Kept(goesOn = true))
        android.openApp()
        android.pass(119_000)
        assertEquals("The app has the device for itself while it starts.", listOf<String>(), orders)
        if (isJob) assertNotNull("Later the app may be gone.", android.job)
        android.pass(2_000)
        if (isJob) android.jobStarts() else android.serviceComes()
        assertEquals(if (isJob) listOf("engine") else listOf("service", "engine"), orders)
    }

    @Test fun aNetworkThatIsThereAgainStartsWhatHasWaitedForIt() {
        android.left(Kept(goesOn = true, forNetwork = true))
        android.networkGoes()
        if (isJob) {
            assertEquals(true, android.jobStarts().again)
        } else {
            BringsBack().onReceive(android.app, Intent())
            assertEquals("It doesn't have to wait.", 0, android.job!!.minLatencyMillis)
        }
        android.pass(30 * MINUTE)
        assertEquals(emptyList<String>(), orders)
        android.networkIsBack()
        android.jobStarts()
        if (!isJob) android.serviceComes()
        android.engine.words.ready()
        assertEquals(1, orders.count { it == "engine" })
        assertEquals("It has started with this one.", 0, orders.count { it.startsWith("network") })
    }

    // -- The gate, the locks, the clock

    @Test fun withoutMemoryItSaysSoAndLooksAgain() {
        android.sentences("""{"version":1,"noMemory":"Waiting for memory"}""")
        android.left(Kept(goesOn = true))
        android.memory(free = 119)
        if (isJob) android.jobStarts() else android.serviceComes()
        assertEquals(0, orders.count { it.startsWith("engine") })
        assertEquals("Waiting for memory", android.text)
        android.memory(free = 120)
        android.pass(MINUTE)
        assertEquals("engine", orders.last())
        assertNotNull(android.shown)
        assertNull(android.text)
    }

    /** What it said last isn't true any more, and the host stays. */
    @Test fun anEngineThatHangsLeavesTheWordThatAllWaits() {
        android.sentences("""{"version":1,"waiting":"Waiting","noMemory":"Waiting for memory"}""")
        android.load()
        if (isJob) android.jobStarts() else android.serviceComes()
        assertEquals("No engine has said anything yet.", "Waiting", android.text)
        android.engine.words.notice(mapOf("now" to mapOf("kind" to "loading", "text" to "43 %")))
        assertEquals("43 %", android.text)
        android.engine.isSilent = true
        // It is asked after a minute, and has another one to answer.
        android.pass(2 * MINUTE + 1000)
        assertEquals("leave", orders.last())
        assertEquals("Waiting", android.text)
        android.pass(MINUTE + 1000)
        if (isJob) return assertNull("It doesn't stay only to wait.", android.shown)
        assertEquals("The next one.", "engine", orders.last())
        assertEquals("Waiting", android.text)
        android.engine.words.notice(mapOf<String, Any>())
        assertEquals("It is never empty.", "Waiting", android.text)
    }

    @Test fun aShortWaitGivesTheWifiBackAndStaysAwake() {
        android.load()
        val wifi = shadowOf(android.app.getSystemService(WifiManager::class.java))
        assertTrue(android.isAwake)
        assertEquals("From 14 on that lock is none.", if (isJob) 0 else 1, wifi.activeLockCount)
        android.engine.words.needs(Need.AllWait(System.currentTimeMillis() + 5 * MINUTE, forNetwork = false))
        assertTrue(android.isAwake)
        assertEquals(0, wifi.activeLockCount)
        android.engine.words.needs(Need.AtWork)
        assertEquals(if (isJob) 0 else 1, wifi.activeLockCount)
    }

    /** Without a clock nobody would notice a loader that has fallen silent. */
    @Test fun theClockAsksTheLoaderEachMinute() {
        android.load()
        android.pass(3 * MINUTE + 1000)
        assertEquals(3, orders.count { it == "answers" })
    }

    // -- The network

    /** An engine that isn't ready doesn't hear yet. */
    @Test fun anEngineHearsOfTheNetworkOnlyWhatHasChanged() {
        android.openApp()
        android.open()
        android.networkGoes()
        android.engine.words.ready()
        android.networkComes(7)
        android.networkComes(7)
        android.networkComes(8)
        assertEquals(
            listOf("network false", "network true", "network true"),
            orders.filter { it.startsWith("network") },
        )
    }

    @Test fun withoutAChangeItHearsNothingOfTheNetwork() {
        android.openApp()
        android.open()
        // What Android says right after somebody has begun to listen.
        android.network.networkCallbacks.single().onAvailable(android.connectivity.activeNetwork!!)
        android.engine.words.ready()
        assertEquals(0, orders.count { it.startsWith("network") })
    }

    // -- What the person has before them

    @Test fun theEngineHearsWhatTheScreenShows() {
        android.load()
        if (isJob) android.jobStarts() else android.serviceComes()
        android.goHome()
        val power = shadowOf(android.app.getSystemService(PowerManager::class.java))
        for ((isOn, action) in listOf(false to Intent.ACTION_SCREEN_OFF, true to Intent.ACTION_SCREEN_ON)) {
            power.setIsInteractive(isOn)
            android.app.sendBroadcast(Intent(action))
            android.pass(0)
        }
        android.screen!!.start().resume()
        assertEquals(
            listOf("looks app", "looks elsewhere", "looks off", "looks elsewhere", "looks app"),
            orders.filter { it.startsWith("looks") },
        )
    }

    @Test fun anAppOnTheScreenIsKnownFromTheStart() {
        // The gate would be shut, and with the app on the screen there is none.
        android.memory(free = 0)
        android.openApp()
        android.open()
        assertEquals("engine unseen", orders.last())
    }
}
