package com.example.flutter_torrent_server

import java.io.File
import java.nio.file.Files
import java.util.concurrent.TimeUnit
import kotlin.system.measureTimeMillis
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import torrServer.TorrServer

/** The plugin's requests to TorrServer (PF-06), against a stand-in that can hang. */
internal class TorrServerCallsTest {
    private val cacheDir: File = Files.createTempDirectory("torrserver").toFile()
    private val torrents = FakeTorrents()
    private lateinit var engine: TestEngine

    @BeforeTest
    fun start() {
        TorrServer.reset()
        TorrServer.start = { torrents.port.toLong() }
        engine = TestEngine(cacheDir, SharedTorrServer(), MainThread())
        assertNull(engine.call("start").within(5).error)
    }

    @AfterTest
    fun close() {
        torrents.close()
        cacheDir.deleteRecursively()
    }

    private fun add(link: String) = engine.call("addTorrent", "link" to link)

    private fun status(hash: String) = engine.call("getTorrentStatus", "hash" to hash)

    @Test
    fun anAddAnswersWithTheHashAndAStatusWithItsMap() {
        assertEquals(Reply("hash of a", null, MAIN), add("a").within(5))
        assertEquals(
            Reply(
                mapOf(
                    "hash" to "b",
                    "active_peers" to 12,
                    "file_stats" to listOf(mapOf("path" to "Film.mp4", "length" to 1000)),
                ),
                null,
                MAIN,
            ),
            status("b").within(5),
        )
    }

    @Test
    fun anErrorOfTheServersIsAnErrorAnswer() {
        assertEquals(Reply(null, "ADD_ERROR", MAIN), add("refused").within(5))
        assertEquals(Reply(null, "STATUS_ERROR", MAIN), status("refused").within(5))
    }

    @Test
    fun addsThatHangNeverHoldUpAStatus() {
        val adds = List(4) { add("hangs $it") }
        torrents.awaitHanging(4)
        assertNull(status("a").within(2).error)

        // One that hangs is given up after 5 s, and holds up no other.
        val took = measureTimeMillis {
            val hanging = status("hangs")
            assertNull(status("b").within(2).error)
            assertEquals("STATUS_ERROR", hanging.within(9).error)
        }
        assertTrue(took in 4_500..8_500, "a status is given up after 5 s: it took $took ms")
        assertTrue(adds.all { it.isWaiting }, "an add waits on for its metadata")
    }

    @Test
    fun aFifthAddEndsTheOldestInsteadOfWaitingForIt() {
        val adds = List(4) { index -> add("hangs $index").also { torrents.awaitHanging(index + 1) } }

        // The viewer went from one dead source to the next: this one is alive.
        assertEquals("hash of a", add("a").within(5).value)

        assertEquals("ADD_ERROR", adds.first().within(5).error)
        assertTrue(adds.drop(1).all { it.isWaiting }, "the others wait on")
    }

    @Test
    fun anAddThatIsThroughEndsNoOther() {
        repeat(3) { assertNull(add("a").within(5).error) }
        val waits = add("hangs")
        torrents.awaitHanging(1)
        repeat(5) { assertNull(add("b").within(5).error) }
        TimeUnit.MILLISECONDS.sleep(200)
        assertTrue(waits.isWaiting, "one add waits, not five")
    }

    @Test
    fun itsThreadsAreFewAndKeepNoProcess() {
        repeat(4) { add("hangs $it") }
        repeat(3) { status("hangs") }
        torrents.awaitHanging(6)
        val ours = Thread.getAllStackTraces().keys.filter { it.name.startsWith("torrserver-") }
        assertTrue(ours.all { it.isDaemon }, "$ours")
        TimeUnit.MILLISECONDS.sleep(200)
        assertEquals(6, torrents.hanging, "four adds and two statuses at once")
    }
}
