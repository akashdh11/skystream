package com.example.flutter_torrent_server

import io.flutter.plugin.common.MethodCall
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail
import torrServer.TorrServer

/**
 * TorrServer's starts and stops (NP-05 Task 19): its start may meet a stop
 * (the next episode) and its stop a start (Back while it loads), and the
 * process outlives the Flutter engine that started it.
 */
internal class TorrServerLifeTest {
    private val cacheDir: File = Files.createTempDirectory("torrserver").toFile()
    private val torrents = FakeTorrents()
    private val shared = SharedTorrServer()
    private val main = MainThread()
    private val android = FakeAndroid(shared, main)

    /** What a test holds up in Go: let go after it. */
    private val held = CountDownLatch(1)

    /** What was thrown past the thread it was thrown on: that ends the app. */
    private val uncaught = CopyOnWriteArrayList<Throwable>()

    @BeforeTest
    fun aServerThatStarts() {
        Thread.setDefaultUncaughtExceptionHandler { _, error -> uncaught += error }
        TorrServer.reset()
        TorrServer.start = { torrents.port.toLong() }
    }

    @AfterTest
    fun close() {
        held.countDown()
        torrents.close()
        cacheDir.deleteRecursively()
        Thread.setDefaultUncaughtExceptionHandler(null)
        assertEquals(emptyList(), uncaught.toList())
    }

    private fun engine() = TestEngine(cacheDir, shared, main, android)

    private fun TestEngine.started(): TestEngine = apply {
        assertNull(call("start").within(5).error, "the server started")
    }

    private fun TestEngine.held() = call("externalPlayer", "holds" to true).within(5)

    private fun TestEngine.released() = call("externalPlayer", "holds" to false).within(5)

    /** Waits until Go has been asked for [calls], and a moment more for one too many. */
    private fun assertGo(vararg calls: String) {
        val until = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
        while (TorrServer.log.size < calls.size && System.nanoTime() < until) Thread.sleep(5)
        Thread.sleep(100)
        assertEquals(calls.toList(), TorrServer.log.toList())
    }

    @Test
    fun aStopReachesGoAndForgetsThePort() {
        val engine = engine().started()
        assertNull(engine.call("getTorrentStatus", "hash" to "a").within(5).error)

        val stopped = engine.call("stop").within(5)

        assertEquals(Reply(null, null, MAIN), stopped)
        assertGo("start", "start done", "stop", "stop done")
        assertTrue(TorrServer.threads.all { it == "torrserver-go" }, "${TorrServer.threads}")
        // Nothing is asked of a port that may be another app's by now.
        val asked = torrents.requests.size
        assertEquals("STATUS_ERROR", engine.call("getTorrentStatus", "hash" to "a").within(5).error)
        assertEquals("ADD_ERROR", engine.call("addTorrent", "link" to "a").within(5).error)
        assertEquals(asked, torrents.requests.size)
    }

    @Test
    fun aStartWaitsForAStop() {
        val engine = engine().started()
        TorrServer.stop = { held.await() }

        val stop = engine.call("stop")
        val start = engine.call("start")
        assertGo("start", "start done", "stop")
        assertTrue(stop.isWaiting && start.isWaiting)
        held.countDown()

        assertNull(stop.within(5).error)
        val reply = start.within(5).value as Map<*, *>
        assertEquals(torrents.port.toLong(), reply["port"])
        assertGo("start", "start done", "stop", "stop done", "start", "start done")
        assertNull(engine.call("getTorrentStatus", "hash" to "a").within(5).error)
    }

    @Test
    fun aStopDuringAStartEndsTheServerItStarts() {
        val engine = engine()
        TorrServer.start = { held.await(); torrents.port.toLong() }

        val start = engine.call("start")
        val stop = engine.call("stop")
        assertGo("start")
        held.countDown()

        assertNull(start.within(5).error)
        assertNull(stop.within(5).error)
        assertGo("start", "start done", "stop", "stop done")
        assertEquals("STATUS_ERROR", engine.call("getTorrentStatus", "hash" to "a").within(5).error)
    }

    @Test
    fun aStopIsWaitedForTenSecondsAtMostAndAnsweredOnce() {
        val engine = engine().started()
        TorrServer.stop = { held.await() }

        val stop = engine.call("stop")
        assertGo("start", "start done", "stop")
        assertEquals(listOf(10_000L), main.later.map { it.first })
        assertTrue(stop.isWaiting)
        main.passTime()
        assertEquals(Reply(null, null, MAIN), stop.within(5))

        held.countDown()
        assertGo("start", "start done", "stop", "stop done")
        assertEquals(1, stop.count.get())
    }

    @Test
    fun whatGoThrowsIsAnErrorAnswer() {
        // The library of another processor: an Error, not an Exception. One
        // that left its thread would end the app.
        val engine = engine()
        TorrServer.start = { throw UnsatisfiedLinkError("no gojni") }
        assertEquals(Reply(null, "START_ERROR", MAIN), engine.call("start").within(5))

        TorrServer.start = { torrents.port.toLong() }
        TorrServer.stop = { throw OutOfMemoryError("Go") }
        engine.started()
        assertEquals(Reply(null, "STOP_ERROR", MAIN), engine.call("stop").within(5))
        engine.started()
    }

    @Test
    fun whatIsThrownOnTheMainThreadIsAnErrorAnswerToo() {
        // As by a thread the system has no memory for.
        val arguments = object : AbstractMap<String, Any?>() {
            override val entries get() = emptySet<Map.Entry<String, Any?>>()
            override fun get(key: String) = throw OutOfMemoryError("no thread")
        }
        val answer = engine().call(MethodCall("addTorrent", arguments))
        assertEquals(Reply(null, "PLUGIN_ERROR", MAIN), answer.within(5))
    }

    @Test
    fun theEndOfItsEngineStopsTheServer() {
        val engine = engine().started()
        TorrServer.stop = { held.await() }
        // On Go's thread: the main thread has an activity to end.
        engine.detach()
        assertGo("start", "start done", "stop")
    }

    @Test
    fun theEndOfItsEngineStopsAServerStillStarting() {
        val engine = engine()
        TorrServer.start = { held.await(); torrents.port.toLong() }
        engine.call("start")
        engine.detach()
        assertGo("start")
        held.countDown()
        assertGo("start", "start done", "stop", "stop done")
    }

    @Test
    fun anErrorInAStopAtTheEndOfItsEngineEndsNothingElse() {
        TorrServer.stop = { throw OutOfMemoryError("Go") }
        engine().started().detach()
        assertGo("start", "start done", "stop")
        engine().started()
    }

    @Test
    fun theEndOfAnEngineThatStartedNothingLeavesGoAlone() {
        // The first call into Go loads its runtime.
        engine().detach()
        engine().call("stop").within(5)
        assertGo()
    }

    @Test
    fun anExternalPlayerKeepsTheServerPastItsEngine() {
        val engine = engine().started()
        assertEquals(Reply(true, null, MAIN), engine.held())
        engine.detach()
        assertGo("start", "start done")

        // The app comes back while the other one plays, and a torrent played
        // in it ends what the first engine left.
        val next = engine().started()
        next.detach()
        assertGo("start", "start done", "start", "start done", "stop", "stop done")
    }

    @Test
    fun anExternalPlayerThatIsDoneKeepsNothing() {
        val engine = engine().started()
        engine.held()
        assertEquals(Reply(true, null, MAIN), engine.released())
        engine.detach()
        assertGo("start", "start done", "stop", "stop done")
    }

    @Test
    fun aRefusedHoldKeepsNothing() {
        android.refusesStart = true
        val engine = engine().started()
        assertEquals(Reply(false, null, MAIN), engine.held())
        engine.detach()
        assertGo("start", "start done", "stop", "stop done")
    }

    @Test
    fun theNotificationHasTheWordsThatDartHandsOver() {
        engine().call(
            "externalPlayer",
            "holds" to true,
            "channel" to "Torrents",
            "title" to "Playing",
            "text" to "It goes on",
            "stop" to "Stop",
        ).within(5)
        assertEquals(listOf("start", "show Playing"), android.log)
    }

    @Test
    fun anEndHereIsToldToAnEngineThatIsThere() {
        val engine = engine().started()
        engine.held()
        main.run { android.hold.stop() }
        assertEquals(listOf("externalPlayerEnded"), engine.told.toList())
        // Our own player may play from it, which Dart knows.
        assertGo("start", "start done")
    }

    @Test
    fun anEndHereStopsTheServerOfAnEngineThatIsGone() {
        val engine = engine().started()
        engine.held()
        engine.detach()
        main.run { android.hold.stop() }
        assertGo("start", "start done", "stop", "stop done")
        assertEquals(emptyList(), engine.told.toList())
    }

    @Test
    fun anEndHereLeavesTheServerOfANewerEngineAlone() {
        val old = engine().started()
        old.held()
        old.detach()
        val new = engine().started()
        main.run { android.hold.stop() }
        assertGo("start", "start done", "start", "start done")
        assertNull(new.call("getTorrentStatus", "hash" to "a").within(5).error)
    }

    @Test
    fun aNewerEngineEndsTheHoldItKnowsNothingOf() {
        val old = engine().started()
        old.held()
        old.detach()
        engine().released()
        assertEquals("leave", android.log.last())
        assertGo("start", "start done", "stop", "stop done")
    }

    @Test
    fun theHeldTorrentIsLookedAtWithTheTokenTheServerTakes() {
        fun tokenOf(engine: TestEngine) =
            (engine.call("start").within(5).value as Map<*, *>)["token"]
        val old = engine()
        val first = tokenOf(old)
        old.held()
        assertEquals("hash of a", old.call("addTorrent", "link" to "a").within(5).value)
        awaitLooks(1)
        assertEquals(listOf("hash of a" to first), torrents.looks.toList())

        // The running server takes the newest start's token, and no other.
        old.detach()
        val second = tokenOf(engine())
        main.run { android.pass(LOOK_EVERY_MS) }
        awaitLooks(2)
        assertEquals("hash of a" to second, torrents.looks.last())
        main.run { android.hold.stop() }
    }

    private fun awaitLooks(count: Int) {
        repeat(1_000) {
            if (torrents.looks.size >= count) return
            Thread.sleep(5)
        }
        fail("${torrents.looks.size} looks came, not $count")
    }

    @Test
    fun aLookTellsWhereEachReaderStands() {
        val engine = engine().started()
        assertEquals(emptyList(), shared.readers("a"))
        torrents.readers = listOf(90, 4)
        assertEquals(listOf(90, 4), shared.readers("a"))
        // A torrent that TorrServer has dropped is read by nobody.
        torrents.dropped = true
        assertEquals(emptyList(), shared.readers("a"))

        // Nothing is asked of a port that may be another app's by now.
        engine.call("stop").within(5)
        val asked = torrents.looks.size
        assertFailsWith<IOException> { shared.readers("a") }
        assertEquals(asked, torrents.looks.size)
    }

    @Test
    fun aServerANewerEngineStartedIsItsOwn() {
        val old = engine().started()
        val new = engine().started()

        // Neither the old engine's end nor a minute that ran out in it.
        old.call("stop").within(5)
        old.detach()
        assertGo("start", "start done", "start", "start done")
        assertNull(new.call("getTorrentStatus", "hash" to "a").within(5).error)

        new.detach()
        assertGo("start", "start done", "start", "start done", "stop", "stop done")
    }
}
