package dev.akash.skyplayer.previews

import android.app.ActivityManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Timeline
import androidx.media3.datasource.DataSpec
import androidx.media3.exoplayer.analytics.AnalyticsListener.EventTime
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import dev.akash.skyplayer.Gates
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.decode.optionsWith
import dev.akash.skyplayer.errors.Errors
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.extract.CUES
import dev.akash.skyplayer.extract.MatroskaFile
import dev.akash.skyplayer.extract.at
import dev.akash.skyplayer.extract.cuesOf
import dev.akash.skyplayer.extract.info
import dev.akash.skyplayer.extract.seconds
import dev.akash.skyplayer.extract.seekHead
import dev.akash.skyplayer.extract.tracks
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.one
import dev.akash.skyplayer.net.read
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.OpenRequest
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.pigeon.SourceKindMessage
import dev.akash.skyplayer.pigeon.TrackTypeMessage
import java.io.IOException
import java.io.InterruptedIOException
import java.util.concurrent.atomic.AtomicInteger
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import okio.Buffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** The pictures on the seek bar in the whole player, beside a film that really plays. Only what takes them pretends. */
@RunWith(RobolectricTestRunner::class)
internal class PreviewsInPlayerTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    private val player = bench.player

    private inner class Taker : PictureTaker {
        var isOver = false
        override val isHopeless = false

        override fun take(placeMs: Long, done: (Shot?) -> Unit) {
            asked += placeMs
            if (!isHeld) Handler(Looper.getMainLooper()).post { done(Shot(placeMs, JPEG)) }
        }

        override fun end() {
            isOver = true
        }
    }

    private val takers = mutableListOf<Taker>()
    private val asked = mutableListOf<Long>()

    /** Whether no picture ever comes. */
    private var isHeld = false

    @Before
    fun openGate() {
        bench.tools.gates = Gates(seekPreviews = true)
        bench.prepare = { it.hardware = HARDWARE }
    }

    private fun configure(seekPreviews: Boolean) = player.configure(optionsWith().copy(seekPreviews = seekPreviews))

    private var openId = 0L

    /**
     * A film of ten minutes that stands: so its buffer is full and stays so. It is a playlist to the engine: nobody asks
     * its host for anything, so of a file it would never be known whether that sends it from any place.
     */
    private fun open(decoder: String = HARDWARE, change: OpenRequest.() -> OpenRequest = { this }) {
        openId++
        bench.timeline = PlayerBench.film(lengthMs = 600_000)
        bench.tools.newPictureTaker = { _, _, _ -> Taker().also { takers += it } }
        player.open(bench.request(openId, autoPlay = false, type = MediaTypeMessage.HLS).change())
        bench.runUntil("film $openId is ready") {
            bench.now.openId == openId && bench.now.state == PlaybackStateMessage.READY
        }
        bench.builds.last().picture.listener.onVideoDecoderInitialized(decoder, 0, 0)
    }

    private fun assertNoneComes(why: String) {
        val before = takers.size
        bench.pass(5_000)
        assertNull(why, ask(300_000).single())
        assertEquals(why, before, takers.size)
    }

    /** Android's own word, of which nobody is told. */
    private fun sayMemoryIsLow(isLow: Boolean) =
        shadowOf(bench.context.getSystemService(ActivityManager::class.java))
            .setMemoryInfo(ActivityManager.MemoryInfo().apply { lowMemory = isLow })

    private fun openWithRow() {
        isHeld = false
        val before = asked.size
        open()
        bench.runUntil("the row is there") { asked.size == before + 12 }
        bench.idle()
    }

    private fun ask(positionMs: Long) = mutableListOf<ByteArray?>().also { answers ->
        player.seekPreview(positionMs, maxWidth = 480) { answers += it.getOrThrow() }
    }

    @Test
    fun `the row is made beside a film that stands, and what the finger asks for`() {
        configure(seekPreviews = true)
        openWithRow()
        assertEquals(1, takers.size)
        assertArrayEquals("one of the row", JPEG, ask(275_000).single())
        val other = ask(BETWEEN_MS)
        assertEquals("it waits for its own", 0, other.size)
        bench.runUntil("it is answered") { other.isNotEmpty() }
        assertArrayEquals(JPEG, other.single())
        assertEquals("the film stands as it stood", PlaybackStateMessage.READY, bench.now.state)
        assertFalse(bench.now.playing)
    }

    @Test
    fun `without the wish there are none, and the wish may come later`() {
        open()
        assertNull(ask(300_000).single())
        configure(seekPreviews = true)
        bench.runUntil("some are made") { asked.isNotEmpty() }
        configure(seekPreviews = false)
        assertTrue(takers.last().isOver)
        assertNull(ask(asked.first()).single())
    }

    @Test
    fun `whatever ends the film answers with nothing, and like all that leaves it alone lets go of them`() {
        configure(seekPreviews = true)
        // A picture that is near enough is there each time. Of a film that has gone it is no answer.
        val leavesFilm = setOf("little memory", "nobody there")
        val ways = listOf<Pair<String, () -> Unit>>(
            "another film" to { player.open(bench.request(++openId, autoPlay = false)) },
            "a stop" to { player.stop() },
            "little memory" to { player.trim(15) },
            "nobody there" to { player.setOnScreen(isOnScreen = false) },
            "the end" to { player.release() },
        )
        for ((what, happens) in ways) {
            player.setOnScreen(isOnScreen = true)
            openWithRow()
            isHeld = true
            val answers = ask(BETWEEN_MS)
            assertEquals("$what: it waits for its own", 0, answers.size)
            assertFalse(takers.last().isOver)
            happens()
            assertEquals(what, 1, answers.size)
            val expected = JPEG.takeIf { what in leavesFilm }
            assertArrayEquals(what, expected, answers.single())
            assertTrue(what, takers.last().isOver)
        }
    }

    @Test
    fun `a source that nobody may read here and there has none`() {
        configure(seekPreviews = true)
        for (change in listOf<OpenRequest.() -> OpenRequest>(
            { copy(source = source.copy(kind = SourceKindMessage.TORRENT)) },
            { copy(source = source.copy(isLiveHint = true)) },
            { copy(source = source.copy(interceptorHandle = "a")) },
        )) {
            open(change = change)
            assertNoneComes("a source")
        }
        assertEquals(0, takers.size)
    }

    @Test
    fun `behind the gate there are none, and Dart hears so`() {
        bench.tools.gates = Gates(seekPreviews = false)
        assertFalse(player.capabilities().seekPreviews)
        configure(seekPreviews = true)
        open()
        assertNoneComes("the gate is shut")
        bench.tools.openSeekPreviews(true)
        assertTrue(player.capabilities().seekPreviews)
        openWithRow()
    }

    @Test
    fun `three jumps of the viewer while the row is made don't end it`() {
        configure(seekPreviews = true)
        isHeld = true
        open()
        for (jump in 1..4) {
            bench.runUntil("number $jump is begun") { takers.size == jump }
            if (jump == 4) break
            if (jump == 3) isHeld = false
            player.seekTo(seekId = jump.toLong(), positionMs = jump * 500L, keyframe = false)
            assertTrue("the film comes first", takers.last().isOver)
        }
        bench.runUntil("the row is there") { asked.distinct().size == 12 }
    }

    @Test
    fun `a film that stands by itself with enough ahead has no more of them, and a jump or another track isn't that`() {
        configure(seekPreviews = true)
        isHeld = true
        bench.tracks = listOf(PlayerBench.PICTURE, PlayerBench.SOUND, PlayerBench.SOUND.buildUpon().setLanguage("fr").build())
        open { copy(budget = budget.copy(minBufferMs = 15_000, maxBufferMs = 60_000)) }
        bench.runUntil("one is begun") { takers.size == 1 }
        player.seekTo(seekId = 1, positionMs = 2_000, keyframe = false)
        bench.runUntil("they come back after a jump") { takers.size == 2 && !takers.last().isOver }
        player.selectTrack(TrackTypeMessage.AUDIO, "a:2:0")
        bench.runUntil("the other sound plays") {
            val tracks = bench.events.last { it.kind == EventKindMessage.TRACKS_CHANGED }.tracks!!
            tracks.any { it.id == "a:2:0" && it.selected }
        }
        bench.runUntil("they are there with it") {
            bench.now.state == PlaybackStateMessage.READY && !takers.last().isOver
        }
        // It didn't stand for that. What comes later has another reason.
        bench.pass(3_000)
        val before = takers.size
        val sound = bench.builds.last().sound
        sound.isSilent = true
        bench.runUntil("the film stands") { bench.now.state == PlaybackStateMessage.BUFFERING }
        sound.isSilent = false
        bench.runUntil("it goes on") { bench.now.state == PlaybackStateMessage.READY }
        assertTrue(takers.last().isOver)
        bench.pass(5_000)
        assertEquals(before, takers.size)
    }

    @Test
    fun `none beside a film that is decoded in software`() {
        configure(seekPreviews = true)
        open(decoder = "c2.android.avc.decoder")
        assertNoneComes("the processor has enough to do")
        bench.builds.last().picture.listener.onVideoDecoderInitialized(HARDWARE, 0, 0)
        bench.runUntil("it has got the device's own") { takers.isNotEmpty() }
    }

    @Test
    fun `none of a film in 4K, and none of one in HDR`() {
        configure(seekPreviews = true)
        val pq = ColorInfo.Builder().setColorTransfer(C.COLOR_TRANSFER_ST2084).build()
        for (picture in listOf(
            PlayerBench.PICTURE.buildUpon().setWidth(3840).setHeight(2160).build(),
            PlayerBench.PICTURE.buildUpon().setColorInfo(pq).build(),
        )) {
            bench.tracks = listOf(picture, PlayerBench.SOUND)
            open()
            assertNoneComes("$picture")
        }
    }

    @Test
    fun `while memory is low nobody begins, and once the film's buffer had to shrink they end`() {
        open { copy(budget = budget.copy(maxBytes = 64_000_000)) }
        sayMemoryIsLow(true)
        configure(seekPreviews = true)
        assertNoneComes("memory is low")
        sayMemoryIsLow(false)
        bench.runUntil("some are made") { asked.isNotEmpty() }
        assertFalse(takers.last().isOver)
        // As a sign that memory runs short does, but nobody tells the pictures of it.
        player.playback!!.lostBuffer()
        bench.runUntil("they are over") { takers.last().isOver }
        val before = takers.size
        ask(BETWEEN_MS)
        bench.pass(5_000)
        assertEquals(before, takers.size)
    }

    @Test
    fun `who only listens has none, until they look again`() {
        configure(seekPreviews = true)
        player.setBackgroundPlayback(true)
        val long: OpenRequest.() -> OpenRequest =
            { copy(autoPlay = true, budget = budget.copy(minBufferMs = 15_000, maxBufferMs = 60_000)) }
        isHeld = true
        open(change = long)
        bench.runUntil("one is begun") { takers.isNotEmpty() }
        player.setOnScreen(isOnScreen = false)
        assertTrue(takers.last().isOver)
        assertNoneComes("a dark phone")
        // On a busy computer it may wait for its data just now.
        bench.runUntil("it plays on") { bench.now.playing }
        open(change = long)
        assertNoneComes("the next film, behind it")
        val before = takers.size
        player.setOnScreen(isOnScreen = true)
        bench.runUntil("they are back") { takers.size > before }
    }

    /** The film really comes from a server, which answers as [host] does. It stands. */
    private fun openReal(
        diskCacheBytes: Long = 0,
        change: OpenRequest.() -> OpenRequest = { this },
        host: (RecordedRequest) -> MockResponse,
    ) {
        net.origin.on(FILM) { if (refusals.getAndDecrement() > 0) MockResponse(code = 503) else host(it) }
        bench.isReal = true
        bench.openNetwork = { net.open(it, diskCacheBytes = diskCacheBytes) }
        bench.tools.newPictureTaker = { _, _, _ -> Taker().also { takers += it } }
        asked.clear()
        player.open(bench.request(++openId, autoPlay = false, isLocal = false, uri = net.origin.at(FILM, site)).change())
        awaitReal("film $openId is ready") { bench.now.openId == openId }
    }

    private fun awaitReal(what: String, isSo: () -> Boolean) {
        bench.runUntil(what) { isSo() && bench.now.state == PlaybackStateMessage.READY }
        // Beside a film that loads there would be none, whatever its host is like.
        bench.runUntil("it has all that it wants") { player.playback!!.canSpare }
        bench.builds.last().picture.listener.onVideoDecoderInitialized(HARDWARE, 0, 0)
        bench.idle()
    }

    /** Ten minutes. Only the first two are loaded at the start: behind them there is more than one load reads ahead. */
    private val matroska = longFilm(clusters = 300, gap = 5_000_000, gapAfter = 60)
    private val film = matroska.bytes
    private val short = longFilm(clusters = 300).bytes
    private val refusals = AtomicInteger()

    /** Which host the film comes from. */
    private var site = "films.example"
    private var seeks = 0L

    private fun seek(positionMs: Long) {
        player.seekTo(seekId = ++seeks, positionMs = positionMs, keyframe = false)
        awaitReal("it is at $positionMs") { bench.now.seekId == seeks }
    }

    /** The film itself is tried again and plays. But whoever asks for pictures there has it refused each time. */
    @Test
    fun `none of a film without an index, for each would take reading through it`() {
        configure(seekPreviews = true)
        val seconds = seconds(0 until 600) { it % 4 == 0 }
        val indexed = MatroskaFile(
            seekHead("front", CUES at "cues"), info(600_000.0), tracks(), *seconds, cuesOf(0 until 600) { it % 4 == 0 },
        )
        openReal { Origin.part(indexed.bytes, it).addHeader("Accept-Ranges", "bytes").build() }
        bench.runUntil("one with an index has them") { asked.isNotEmpty() }
        val before = takers.size
        val film = MatroskaFile(info(600_000.0), tracks(), *seconds).bytes
        // Its host says so, for nobody asks it for a part.
        openReal { Origin.part(film, it).addHeader("Accept-Ranges", "bytes").build() }
        assertTrue(bench.now.isSeekable)
        assertNoneComes("each would read through it")
        assertEquals("nor since it was opened", before, takers.size)
    }

    @Test
    fun `a host that refuses the film once while there are pictures gets no more requests for them`() {
        configure(seekPreviews = true)
        for (isRefused in listOf(false, true)) {
            openReal { Origin.part(film, it).build() }
            bench.runUntil("some are made") { asked.isNotEmpty() }
            val before = takers.size
            val requests = net.origin.askedFor(FILM).size
            if (isRefused) refusals.set(1)
            seek(400_000)
            assertTrue("the film asked for it", net.origin.askedFor(FILM).size > requests)
            assertTrue("the film was refused", refusals.get() <= 0)
            asked.clear()
            ask(BETWEEN_MS)
            if (isRefused) bench.pass(5_000) else bench.runUntil("they go on") { asked.isNotEmpty() }
            assertEquals("refused: $isRefused", isRefused, takers.size == before && asked.isEmpty())
            assertEquals(emptyList<Any>(), bench.events.filter { it.kind == EventKindMessage.FAILED })
        }
    }

    @Test
    fun `a file has them only where its host sends it from any place, and the disk cache is no host`() {
        configure(seekPreviews = true)
        isHeld = true
        for (from in listOf("the host", "the disk")) {
            val before = net.origin.askedFor(FILM).size
            // So short that the first open has read all of it.
            openReal(diskCacheBytes = 50_000_000) { MockResponse.Builder().body(Buffer().write(short)).build() }
            assertEquals(from, from == "the disk", net.origin.askedFor(FILM).size == before)
            assertNoneComes("a second connection would be for nothing, from $from")
        }
    }

    /**
     * As where somebody goes on with a film: all that Media3 begins with is there, and its host is asked in the middle of a
     * load, while the film plays. Nothing else happens then that would wake the pictures.
     */
    @Test
    fun `a film that begins in the disk cache has them once its host has said that it sends parts`() {
        configure(seekPreviews = true)
        isHeld = true
        val missing = (matroska["gap"] + 5_001_000).let { it until it + 100 }
        for (sendsParts in listOf(true, false)) {
            net.origin.serve(FILM, film)
            // Another host is another film to the cache.
            site = if (sendsParts) "parts.example" else "whole.example"
            val disk = net.open(sourceOf(net.origin.at(FILM, site), StreamKind.FILE), diskCacheBytes = 50_000_000).file()
            disk.read(net.origin.at(FILM, site), length = missing.first)
            disk.read(net.origin.at(FILM, site), position = missing.last + 1)
            val before = net.origin.askedFor(FILM).size
            val takersBefore = takers.size
            openReal(diskCacheBytes = 50_000_000, change = { withBuffer(30_000L..60_000L) }) {
                if (sendsParts) Origin.part(film, it).build() else MockResponse.Builder().body(Buffer().write(film)).build()
            }
            // Two minutes are loaded, and more than the minute that it wants is left there.
            seek(50_000)
            assertNoneComes("its host hasn't said anything yet")
            assertEquals("nor was it asked", before, net.origin.askedFor(FILM).size)
            player.play()
            bench.speed = 10
            bench.runUntil("the host is asked") { net.origin.askedFor(FILM).size > before }
            bench.speed = 1
            val ranges = net.origin.askedFor(FILM).drop(before).map { it.one("Range") }
            assertEquals("all else was there", listOf("bytes=${missing.first}-${missing.last}"), ranges)
            if (sendsParts) bench.runUntil("one is begun") { takers.size == takersBefore + 1 }
            else assertNoneComes("a second connection would be for nothing")
        }
    }

    private fun OpenRequest.withBuffer(ms: LongRange) =
        copy(budget = budget.copy(minBufferMs = ms.first, maxBufferMs = ms.last))

    @Test
    fun `a host that names its ranges only further on is known by that from then on`() {
        configure(seekPreviews = true)
        isHeld = true
        for (disk in listOf(0L, 50_000_000L)) {
            val before = takers.size
            val builds = bench.builds.size
            openReal(diskCacheBytes = disk) { Origin.part(film, it).build() }
            bench.runUntil("one is begun") { takers.size == before + 1 }
            seek(400_000)
            bench.runUntil("also there") { takers.size == before + 2 }
            seek(0)
            bench.runUntil("also back at the first picture") { takers.size == before + 3 }
            player.playback!!.rebuild()
            awaitReal("there is another ExoPlayer") { bench.builds.size == builds + 2 }
            bench.runUntil("also with that") { takers.size == before + 4 }
        }
    }

    private val at = EventTime(0, Timeline.EMPTY, 0, null, 0, Timeline.EMPTY, 0, null, 0, 0)
    private val load = LoadEventInfo(1, DataSpec(Uri.EMPTY), 0)
    private val media = MediaLoadData(C.DATA_TYPE_MEDIA)

    /** Its host has hung up on a connection that rested. The film goes on over the next one, and nobody notices. */
    @Test
    fun `a connection that breaks after a long pause doesn't end them, and one that is refused does`() {
        configure(seekPreviews = true)
        openWithRow()
        val previews = player.playback!!.previews!!
        fun goOn(): Boolean {
            val before = asked.size
            ask(listOf(300_000L, 200_000L, 400_000L).first { it !in asked })
            bench.pass(2_000)
            return asked.size > before
        }
        for (restMs in listOf(60_000L, 1_000L)) {
            bench.pass(restMs)
            previews.onIsLoadingChanged(at, true)
            previews.onIsLoadingChanged(at, false)
        }
        previews.filmFailed(isAnswered = false)
        assertTrue("a pause of a minute, and a short one behind it", goOn())
        previews.onLoadStarted(at, load, media, /* retryCount= */ 1)
        previews.filmFailed(isAnswered = false)
        assertFalse("the next connection has hardly rested", goOn())
        openWithRow()
        bench.pass(60_000)
        player.playback!!.previews!!.filmFailed(isAnswered = true)
        assertFalse("the host refuses", goOn())
    }

    @Test
    fun `Media3's word that a load isn't tried again doesn't make it none`() {
        configure(seekPreviews = true)
        for ((what, error, ends) in listOf<Triple<String, IOException, Boolean>>(
            Triple("a cancelled one", InterruptedIOException(), false),
            Triple("the end of the file", Errors.status(416), false),
            Triple("we have hung up ourselves", HungUp(), false),
            Triple("another quality is taken", Errors.status(403), true),
        )) {
            openWithRow()
            isHeld = true
            ask(BETWEEN_MS)
            assertFalse(what, takers.last().isOver)
            player.playback!!.previews!!.onLoadError(at, load, media, error, wasCanceled = true)
            assertEquals(what, ends, takers.last().isOver)
        }
    }

    private companion object {
        const val FILM = "/film.mkv"
        val JPEG = byteArrayOf(1, 2, 3)
        const val HARDWARE = "c2.box.avc.decoder"

        /** The row has pictures at 275 and 325 s. */
        const val BETWEEN_MS = 300_000L
    }
}
