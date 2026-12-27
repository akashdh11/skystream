package dev.akash.skyplayer

import android.os.SystemClock
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.pigeon.DrmSchemeMessage
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.BUFFERING
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.ENDED
import dev.akash.skyplayer.pigeon.SourceMessage
import dev.akash.skyplayer.store.NEW
import dev.akash.skyplayer.store.OLD
import dev.akash.skyplayer.store.RunsOut
import java.util.concurrent.CountDownLatch
import mockwebserver3.MockResponse
import mockwebserver3.MockResponseBody
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okio.Buffer
import okio.BufferedSink
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val SILENT = "/silent"

/** A link runs out while the film plays, and the app has another one: the film goes on from there, and nobody sees it. */
@RunWith(RobolectricTestRunner::class)
internal class NewLinkTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player
    private val origin get() = net.origin
    private val links = RunsOut(net, bench)
    private val end = links.end
    private val answers = mutableListOf<Boolean>()

    /** One that nobody has closed counts for good. */
    private val openNow get() = net.appClient.connectionPool.run { connectionCount() - idleConnectionCount() }

    private val refusals: List<EventMessage> get() = bench.events.filter { it.kind == EventKindMessage.FAILED }

    private fun link(path: String, change: SourceMessage.() -> SourceMessage = { this }) =
        bench.request(1, isLocal = false, uri = origin.at(path)).source.change()

    /** Plays until the old link has been refused, and the app has heard of that. */
    private fun runsOut() {
        links.open(openId = 1, OLD)
        bench.runUntil("the link has run out") { refusals.isNotEmpty() }
        assertEquals(FailureKindMessage.EXPIRED to true, refusals.single().run { failureKind to recoverable })
        assertTrue("there is film left: ${bench.now}", bench.now.positionMs < 30_000)
    }

    /** The film, of which no more comes than what it is known by, until [saysMore]. */
    private fun showsItself(request: RecordedRequest, saysMore: CountDownLatch): MockResponse {
        val from = request.from() ?: 0
        return Origin.part(links.film.bytes, request).body(object : MockResponseBody {
            override val contentLength = links.film.bytes.size - from.toLong()

            override fun writeTo(sink: BufferedSink) {
                sink.write(links.film.bytes, from, links.telling).flush()
                saysMore.await()
                sink.write(links.film.bytes, from + links.telling, contentLength.toInt() - links.telling)
            }
        }).build()
    }

    /** The clock stands still meanwhile: the ten seconds that a link has are half a real one here, too few on a busy Mac. */
    private fun goesOnFrom(link: SourceMessage) {
        player.goOnFrom(link, answers::add)
        bench.idleUntil("it is answered") { answers.isNotEmpty() }
    }

    /** The old link gives the film again, and it plays on from there. */
    private fun playsOnFromTheOldOne() {
        links.hasRunOut.set(false)
        bench.runUntil(ENDED)
        assertEquals(end, links.asked(OLD).last())
    }

    @Test
    fun `the film goes on from another link over one connection, and stands for no moment`() {
        runsOut()
        val toldBefore = bench.snapshots.size
        val saysMore = bench.hold()
        origin.on(NEW) { showsItself(it, saysMore) }
        goesOnFrom(link(NEW))
        assertEquals(listOf(true), answers)
        assertTrue("the old one's refusal is over at once", player.playback!!.recovering.outage.isCalm)
        saysMore.countDown()
        val asked = links.asked(OLD).size
        bench.runUntil(ENDED)
        assertTrue("${bench.now}", bench.now.positionMs > 58_000)
        assertEquals("a piece of what is here, and what is missing", listOf(end - links.telling), links.asked(NEW))
        assertEquals("the old one is left alone", asked, links.asked(OLD).size)
        assertEquals("the same ExoPlayer", 1, bench.builds.size)
        assertTrue(bench.snapshots.drop(toldBefore).none { it.state == BUFFERING })
        assertEquals("nobody hears of a failure", 1, refusals.size)
        assertEquals(1, links.films.size)
    }

    @Test
    fun `whatever asks for the film after that asks the new link`() {
        runsOut()
        goesOnFrom(link(NEW))
        val asked = links.asked(OLD).size
        bench.builds.last().picture.error = IllegalStateException("Media3's own")
        bench.runUntil("another ExoPlayer plays") { bench.builds.size == 2 && bench.now.playing }
        player.seekTo(seekId = 1, positionMs = 50_000, keyframe = false)
        bench.runUntil(ENDED)
        assertEquals(asked, links.asked(OLD).size)
        player.stop()
        assertEquals("the ways to both links are closed", 1, net.waiting.size)
    }

    @Test
    fun `a refusal of the new link is told as after an open, and the app may bring one more`() {
        runsOut()
        val broken = links.film["cluster25"].toInt()
        origin.on(NEW) {
            val from = it.from() ?: 0
            if (from < broken) ErrorBench.brokenAt(broken, links.film.bytes, it, pace = 100_000) else ErrorBench.status(403)
        }
        goesOnFrom(link(NEW))
        bench.runUntil("that one has run out too") { refusals.size == 2 }
        assertEquals(true, refusals.last().recoverable)
        origin.serve(SILENT, links.film.bytes)
        answers.clear()
        goesOnFrom(link(SILENT))
        assertEquals(listOf(true), answers)
        bench.runUntil(ENDED)
        assertEquals(listOf(broken - links.telling), links.asked(SILENT))
    }

    @Test
    fun `another film is no help, and neither is a link that gives none, and the film has what it had`() {
        runsOut()
        val piece = links.film.bytes.copyOf().also { it[end - 7] = (it[end - 7] + 1).toByte() }
        val others = mapOf<String, (RecordedRequest) -> MockResponse>(
            "as large" to { Origin.part(piece, it).build() },
            "larger" to { Origin.part(links.film.bytes + 7, it).build() },
            "refused" to { ErrorBench.status(403) },
            "a page" to { MockResponse.Builder().addHeader("Content-Type", "text/html").body("<html></html>").build() },
            "only from its start" to { MockResponse.Builder().body(Buffer().write(links.film.bytes)).build() },
            "hangs up" to { MockResponse.Builder().onResponseStart(SocketEffect.ShutdownConnection).build() },
        )
        for ((what, answer) in others) {
            origin.on(NEW, answer)
            answers.clear()
            goesOnFrom(link(NEW))
            assertEquals(what, listOf(false), answers)
        }
        assertEquals("nobody hears of it", 1, refusals.size)
        playsOnFromTheOldOne()
        player.stop()
        assertEquals("nor are its ways left open", 1, net.waiting.size)
        bench.idleUntil("nor is any connection") { openNow == 0 }
    }

    @Test
    fun `the link that is refused isn't asked for while another is tried`() {
        runsOut()
        origin.on(SILENT) { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        player.goOnFrom(link(SILENT), answers::add)
        bench.idleUntil("it is asked") {
            assertEquals("nobody has said no before that", emptyList<Boolean>(), answers)
            links.asked(SILENT).isNotEmpty()
        }
        val asked = links.asked(OLD).size
        // Three turns of the old one.
        Thread.sleep(1_500)
        assertTrue("one may have been on its way", links.asked(OLD).size <= asked + 1)
        val sinceMs = SystemClock.elapsedRealtime()
        bench.runUntil("it is answered") { answers.isNotEmpty() }
        assertEquals(listOf(false), answers)
        assertTrue("in time", SystemClock.elapsedRealtime() - sinceMs < 10_000)
        playsOnFromTheOldOne()
    }

    @Test
    fun `a newer link, a stop and another open end the one that is tried`() {
        runsOut()
        origin.on(SILENT) { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        val silent = mutableListOf<Boolean>()
        player.goOnFrom(link(SILENT), silent::add)
        bench.idleUntil("it is asked") { links.asked(SILENT).isNotEmpty() }
        // Two turns of the old one: it is due as soon as it may.
        Thread.sleep(1_000)
        val asked = links.asked(OLD).size
        player.goOnFrom(link(NEW), answers::add)
        assertEquals("at once", listOf(false), silent)
        bench.idleUntil("it is answered") { answers.isNotEmpty() }
        assertEquals(listOf(true), answers)
        assertEquals("the old one isn't asked in between", asked, links.asked(OLD).size)

        player.goOnFrom(link(SILENT), silent::add)
        links.open(openId = 2, NEW)
        assertEquals(listOf(false, false), silent)
        bench.runUntil("it plays") { bench.now.openId == 2L && bench.now.playing }
        player.goOnFrom(link(SILENT), silent::add)
        player.stop()
        assertEquals(List(3) { false }, silent)
        bench.idleUntil("all ways are closed") { net.waiting.isNotEmpty() && openNow == 0 }
    }

    @Test
    fun `what can't be such a link is answered at once, and asked for nothing`() {
        player.goOnFrom(link(NEW), answers::add)
        assertEquals("nothing is open", listOf(false), answers)
        runsOut()
        for (other in listOf(
            link(NEW) { copy(mediaType = MediaTypeMessage.HLS) },
            link(NEW) { copy(isLiveHint = true) },
            link(NEW) { copy(drm = DrmSchemeMessage.CLEAR_KEY) },
            link(NEW) { copy(licenseUri = origin.at("/licence")) },
            bench.request(1).source,
        )) {
            answers.clear()
            player.goOnFrom(other, answers::add)
            assertEquals("$other", listOf(false), answers)
        }
        assertEquals(emptyList<Int>(), links.asked(NEW))
        playsOnFromTheOldOne()
    }
}
