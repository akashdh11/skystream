package dev.akash.skyplayer.previews

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.Player
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import androidx.media3.exoplayer.hls.playlist.DefaultHlsPlaylistParserFactory
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import dev.akash.skyplayer.PlayerBench.Companion.PICTURE
import dev.akash.skyplayer.RealPlayer
import dev.akash.skyplayer.decode.toPicture
import dev.akash.skyplayer.errors.longFilm
import dev.akash.skyplayer.errors.playlist
import dev.akash.skyplayer.errors.sound
import dev.akash.skyplayer.knowsSource
import dev.akash.skyplayer.net.FakeCronet
import dev.akash.skyplayer.net.NetworkBench
import dev.akash.skyplayer.net.NetworkStack
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.Role
import dev.akash.skyplayer.net.SourceFactory
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.net.StreamKind
import dev.akash.skyplayer.net.from
import dev.akash.skyplayer.net.one
import dev.akash.skyplayer.net.read
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.net.to
import dev.akash.skyplayer.net.waitUntil
import java.io.IOException
import java.util.concurrent.CompletableFuture
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import mockwebserver3.MockResponse
import okio.Buffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val FILM = "/film.mkv"

/** What is read of a film for its pictures: from a real server, over both stacks, and with an end at any time. */
@RunWith(RobolectricTestRunner::class)
internal class PreviewSourceTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val players = RealPlayer()

    private val tap = Tap()
    private val address = net.origin.at(FILM)

    private fun network(diskCacheBytes: Long = 0, headers: Map<String, String> = emptyMap()): SourceNetwork =
        net.open(sourceOf(address, headers = headers), diskCacheBytes = diskCacheBytes)

    private fun SourceNetwork.beside() = beside(tap, StreamKind.FILE)

    /** Reads until that ends, and tells how. */
    private fun DataSource.Factory.readApart() = CompletableFuture<Result<String>>().also { result ->
        thread { result.complete(runCatching { read(address) }) }
    }

    /** The server sends the first half of an answer, and then nothing any more. */
    private fun fallSilent(bytes: Int = 4_096) = net.origin.on(FILM) {
        MockResponse.Builder().body(Buffer().write(ByteArray(bytes))).throttleBody(bytes / 2L, 1, TimeUnit.HOURS).build()
    }

    private fun assertEndsInTheMiddle(network: SourceNetwork, stack: NetworkStack) {
        assertEquals(stack, network.stack)
        fallSilent()
        val source = network.beside().file().createDataSource()
        val hasRead = CountDownLatch(1)
        val ended = CompletableFuture<Throwable?>()
        thread {
            try {
                source.open(DataSpec(Uri.parse(address)))
                var count = 0
                while (count < 2_048) count += source.read(ByteArray(2_048), 0, 2_048 - count)
                hasRead.countDown()
                source.read(ByteArray(2_048), 0, 2_048)
                ended.complete(null)
            } catch (e: IOException) {
                ended.complete(e)
            } finally {
                DataSourceUtil.closeQuietly(source)
            }
        }
        assertTrue(hasRead.await(20, TimeUnit.SECONDS))
        // Now it waits for the rest. A timeout would come after 15 s.
        waitUntil("it reads on") { Thread.getAllStackTraces().values.any { it.any(::isInTap) } }
        val from = System.nanoTime()
        tap.shut()
        assertTrue(ended.get(20, TimeUnit.SECONDS) is IOException)
        val ms = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - from)
        assertTrue("after $ms ms", ms < 10_000)
        assertFalse("that was no fault of the server's", tap.hasFailed)
        assertThrows(TapShut::class.java) { source.open(DataSpec(Uri.parse(address))) }
        assertEquals("nothing is asked for any more", 1, net.origin.askedFor(FILM).size)
    }

    private fun isInTap(at: StackTraceElement) = at.className.startsWith(Tap::class.java.name) && at.methodName == "read"

    @Test
    fun `over OkHttp it ends in the middle of an answer`() {
        assertEndsInTheMiddle(network(), NetworkStack.OKHTTP)
        waitUntil("no connection is in use") { busyConnections == 0 }
    }

    private val busyConnections get() = net.appClient.connectionPool.run { connectionCount() - idleConnectionCount() }

    @Test
    fun `over Cronet it ends in the middle of an answer`() {
        val cronet = FakeCronet()
        net.cronet = { cronet }
        assertEndsInTheMiddle(network(), NetworkStack.CRONET)
        waitUntil("the request is over") { cronet.requests.all { it.isDone } }
    }

    @Test
    fun `it ends while the server hasn't answered yet`() {
        val isHeld = CountDownLatch(1)
        net.origin.on(FILM) {
            isHeld.await()
            MockResponse()
        }
        val result = network().beside().file().readApart()
        waitUntil("it is asked for") { net.origin.askedFor(FILM).isNotEmpty() }
        tap.shut()
        assertTrue(result.get(10, TimeUnit.SECONDS).exceptionOrNull() is IOException)
        isHeld.countDown()
    }

    @Test
    fun `a host that refuses is asked once`() {
        for (code in listOf(403, 404, 429, 503)) {
            val tap = Tap()
            net.origin.asked.clear()
            net.origin.on(FILM) { MockResponse(code = code) }
            val file = network().beside(tap, StreamKind.FILE).file()
            repeat(3) { assertThrows(IOException::class.java) { file.read(address) } }
            assertTrue("$code", tap.hasFailed)
            assertEquals("$code", 1, net.origin.askedFor(FILM).size)
        }
        val gone = Origin().run { at(FILM).also { close() } }
        val file = network().beside().file()
        assertThrows(IOException::class.java) { file.read(gone) }
        assertTrue("a refused connection", tap.hasFailed)
    }

    @Test
    fun `the pictures are asked for in the form that the film's server takes from the film`() {
        val film = "0123456789".toByteArray()
        net.origin.on(FILM) {
            if (it.from() != null && it.to() == null) MockResponse(code = 403) else Origin.part(film, it).build()
        }
        val network = network()
        assertEquals("56789", network.file().read(address, position = 5))
        net.origin.asked.clear()
        assertEquals("456789", network.beside().file().read(address, position = 4))
        assertEquals(listOf("bytes=4-9"), net.origin.askedFor(FILM).map { it.headers["Range"] })
    }

    /** Reads the beginning of an answer and lets go of it, as Media3 does at each picture of a film. */
    private fun DataSource.Factory.breakOff() {
        val source = createDataSource()
        source.open(DataSpec(Uri.parse(address)))
        assertTrue(source.read(ByteArray(10), 0, 10) > 0)
        source.close()
    }

    /**
     * It would have room for the pictures a moment later. But the film would be refused as well when the viewer lets go of
     * the bar, and wait for that.
     */
    @Test
    fun `a host that still counts what was broken off just before is asked once, too`() {
        for (code in listOf(429, 503)) {
            val tap = Tap()
            val file = network().beside(tap, StreamKind.FILE).file()
            net.origin.serve(FILM, ByteArray(1_000))
            file.breakOff()
            net.origin.asked.clear()
            net.origin.on(FILM) { MockResponse(code = code) }
            repeat(2) { assertThrows(IOException::class.java) { file.read(address) } }
            assertTrue("$code", tap.hasFailed)
            assertEquals("$code", 1, net.origin.askedFor(FILM).size)
        }
    }

    @Test
    fun `nobody reads through a film whose host only sends it from its start`() {
        net.origin.on(FILM) { MockResponse.Builder().body(Buffer().write(ByteArray(3 shl 20))).build() }
        val file = network().beside().file()
        assertThrows(IOException::class.java) { file.read(address, position = 2L shl 20) }
        assertTrue(tap.hasFailed)
    }

    @Test
    fun `a load that Media3 breaks off, or one behind the end, is no refusal`() {
        net.origin.serve(FILM, ByteArray(100))
        val file = network().beside().file()
        assertThrows(IOException::class.java) { file.read(address, position = 200) }
        fallSilent()
        val reader = CompletableFuture<Thread>()
        val ended = CountDownLatch(1)
        thread {
            reader.complete(Thread.currentThread())
            runCatching { file.createDataSource().open(DataSpec(Uri.parse(address), 0, 10)) }
            ended.countDown()
        }
        reader.get().interrupt()
        assertTrue(ended.await(20, TimeUnit.SECONDS))
        assertFalse(tap.hasFailed)
        net.origin.serve(FILM, "film".toByteArray())
        assertEquals("film", file.read(address))
    }

    @Test
    fun `it goes the film's way, with its headers and its cookies`() {
        net.origin.serve(FILM, "film".toByteArray(), "Set-Cookie" to "a=b")
        val network = network(headers = mapOf("Referer" to "https://films.example/", "User-Agent" to "TV"))
        network.file().read(address)
        network.beside().file().read(address)
        val (first, second) = net.origin.askedFor(FILM)
        for (name in listOf("Referer", "User-Agent")) assertEquals(name, first.one(name), second.one(name))
        assertEquals("a=b", second.one("Cookie"))
    }

    /** How much of the film whoever measures the link hears of. */
    private fun heardOf(file: DataSource.Factory): Int {
        var heard = 0
        val source = file.createDataSource()
        source.addTransferListener(object : TransferListener {
            override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit

            override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit

            override fun onBytesTransferred(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean, bytes: Int) {
                heard += bytes
            }

            override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
        })
        try {
            source.open(DataSpec(Uri.parse(address)))
            assertEquals(1_000, DataSourceUtil.readToEnd(source).size)
        } finally {
            DataSourceUtil.closeQuietly(source)
        }
        return heard
    }

    @Test
    fun `the bandwidth meter of the film hears nothing of it`() {
        net.origin.serve(FILM, ByteArray(1_000))
        val network = network()
        assertEquals("the film's own", 1_000, heardOf(network.file()))
        assertEquals("a file", 0, heardOf(network.beside().file()))
        assertEquals("a segment", 0, heardOf(network.beside().source(Role.MEDIA)))
    }

    @Test
    fun `it takes what the disk cache has, and neither puts anything in nor throws anything out`() {
        val bytes = ByteArray(300_000) { it.toByte() }
        net.origin.serve(FILM, bytes)
        val network = network(diskCacheBytes = 10_000_000)
        network.file().read(address, position = 0, length = 100_000)
        val cached = network.cachedBytes
        assertTrue("$cached", cached >= 100_000)
        val file = network.beside().file()
        file.read(address, position = 0, length = 50_000)
        assertEquals("the disk had that", 1, net.origin.askedFor(FILM).size)
        repeat(2) { file.read(address, position = 200_000, length = 50_000) }
        assertEquals(listOf(200_000, 200_000), net.origin.askedFor(FILM).drop(1).map { it.from() })
        assertEquals(cached, network.cachedBytes)
        // The pictures got an error page from the host. That says nothing of what the film has read.
        network.beside().forget(Uri.parse(address))
        assertEquals(cached, network.cachedBytes)
        network.forget(Uri.parse(address))
        assertEquals(0, network.cachedBytes)
        net.waiting.clear()
    }

    /** A player as `FrameExtractor` has one: it stands, and loads what it needs for a place. Here that is the sound. */
    private fun play(film: PreviewSource) = players.build().apply {
        setMediaSource(film.createMediaSource(film.item))
        prepare()
    }

    /** The threads that load for a player. */
    private fun loaders() = Thread.getAllStackTraces().keys.filter { it.isAlive && it.name.startsWith("ExoPlayer:Loader") }

    @Test
    fun `at its end a player that waits for it comes to its end too, and nothing stays`() {
        val before = loaders()
        val far = longFilm(clusters = 40, gap = 3 shl 20, gapAfter = 10)
        net.origin.on(FILM) {
            // Of what lies between the gap and the index nothing ever comes, whichever way it is asked for.
            val atOnce = when (it.from() ?: 0) {
                in 0 until far["cluster10"] -> (far["gap"] + 1_000 - (it.from() ?: 0)).coerceAtLeast(16)
                in far["cluster10"] until far["cues"] -> 16
                else -> far.bytes.size.toLong()
            }
            Origin.part(far.bytes, it).throttleBody(atOnce, 1, TimeUnit.HOURS).build()
        }
        val film = PreviewSource(sourceOf(address), network())
        val player = play(film)
        players.runUntil("it knows the film") { player.knowsSource && player.playbackState == Player.STATE_READY }
        assertEquals("one film for all pictures", film.item, player.currentMediaItem)
        val states = mutableListOf<Int>()
        player.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                states += state
            }
        })
        player.seekTo(60_000)
        players.run(1_000)
        assertEquals("it waits", listOf(Player.STATE_BUFFERING), states)
        film.end()
        players.runUntil("it is over") { player.playbackState == Player.STATE_ENDED }
        players.runUntil("nobody loads") { (loaders() - before.toSet()).isEmpty() }
        waitUntil("no connection is in use") { busyConnections == 0 }
        assertFalse(film.hasFailed)
    }

    @Test
    fun `an answer is let go of before the next one is asked for, so a film needs one connection for its pictures`() {
        val cronet = FakeCronet()
        net.cronet = { cronet }
        val far = longFilm(clusters = 60)
        // Ten seconds come at once, and the rest never does: each picture breaks its answer off.
        val some = far["cluster5"] - far["cluster0"]
        net.origin.on(FILM) {
            val atOnce = if ((it.from() ?: 0) < far["cues"]) some else far.bytes.size.toLong()
            Origin.part(far.bytes, it).throttleBody(atOnce, 1, TimeUnit.HOURS).build()
        }
        val underWay = CopyOnWriteArrayList<Int>()
        cronet.beforeStart = { next -> underWay += cronet.requests.count { it !== next && !it.isDone } }
        val player = play(PreviewSource(sourceOf(address), network()))
        players.runUntil("it knows the film") { player.knowsSource && player.playbackState == Player.STATE_READY }
        val before = underWay.size
        for (seconds in listOf(60, 30, 90)) {
            player.seekTo(seconds * 1_000L)
            players.runUntil("it is at $seconds s") {
                player.playbackState == Player.STATE_READY && player.totalBufferedDuration >= 5_000
            }
            assertTrue("it would load on", player.isLoading)
        }
        assertEquals("one request for each place", before + 3, underWay.size)
        assertEquals("none was open beside another", List(underWay.size) { 0 }, underWay)
    }

    private fun isWaiting() = Thread.getAllStackTraces().values.any { all ->
        all.any { it.className.startsWith(Tap::class.java.name) && "awaitPicture" in it.methodName }
    }

    @Test
    fun `while nobody waits for a picture nothing is read, and an end is one all the same`() {
        net.origin.serve(FILM, "a film".toByteArray())
        val file = network().beside().file()
        fun later() = file.readApart().also { waitUntil("it waits") { isWaiting() } }
        tap.picture(isWanted = false)
        val first = later()
        assertEquals(0, net.origin.askedFor(FILM).size)
        tap.picture(isWanted = true)
        assertEquals("a film", first.get(20, TimeUnit.SECONDS).getOrThrow())

        tap.picture(isWanted = false)
        val ended = CompletableFuture<Throwable?>()
        val loader = thread { ended.complete(runCatching { file.read(address) }.exceptionOrNull()) }
        waitUntil("it waits") { isWaiting() }
        loader.interrupt()
        assertTrue("Media3 breaks it off", ended.get(20, TimeUnit.SECONDS) is IOException)
        assertFalse(tap.hasFailed)

        val last = later()
        tap.shut()
        assertTrue(last.get(20, TimeUnit.SECONDS).exceptionOrNull() is TapShut)
        tap.picture(isWanted = false)
        assertThrows("nobody waits for good", TapShut::class.java) { file.read(address) }
        assertEquals(1, net.origin.askedFor(FILM).size)
    }

    private fun somebodyWaits() = tap.picture(isWanted = true)
    private fun nobodyWaits() = tap.picture(isWanted = false)

    /** With an answer under way and nobody at work on it, as when the player has enough for its picture. */
    private fun assertLetsGo(network: SourceNetwork, stack: NetworkStack, isFree: () -> Boolean) {
        assertEquals(stack, network.stack)
        val bytes = ByteArray(200_000) { (it / 7).toByte() }
        net.origin.on(FILM) { Origin.part(bytes, it).throttleBody(50_000, 100, TimeUnit.MILLISECONDS).build() }
        val source = network.beside().file().createDataSource()
        somebodyWaits()
        source.open(DataSpec(Uri.parse(address)))
        val first = ByteArray(60_000)
        var count = 0
        while (count < first.size) count += source.read(first, count, first.size - count)
        assertFalse(isFree())
        nobodyWaits()
        waitUntil("the server has its connection back") { isFree() }

        val rest = CompletableFuture<Result<ByteArray>>()
        thread { rest.complete(runCatching { DataSourceUtil.readToEnd(source) }) }
        waitUntil("it waits") { isWaiting() }
        val before = net.origin.askedFor(FILM).size
        somebodyWaits()
        assertArrayEquals(bytes, first + rest.get(20, TimeUnit.SECONDS).getOrThrow())
        assertEquals("only the rest", listOf(60_000), net.origin.askedFor(FILM).drop(before).map { it.from() })
        nobodyWaits()
        source.close()
        assertFalse(tap.hasFailed)
    }

    @Test
    fun `over OkHttp the answer ends when the picture is out, and goes on at its place if it is needed`() =
        assertLetsGo(network(), NetworkStack.OKHTTP) { busyConnections == 0 }

    @Test
    fun `over Cronet the answer ends when the picture is out, and goes on at its place if it is needed`() {
        val cronet = FakeCronet()
        net.cronet = { cronet }
        assertLetsGo(network(), NetworkStack.CRONET) { cronet.requests.all { it.isDone } }
    }

    @Test
    fun `nobody waits any more while the server is silent, and that is no fault of the server's`() {
        fallSilent()
        val result = network().beside().file().readApart()
        waitUntil("it reads on") { Thread.getAllStackTraces().values.any { it.any(::isInTap) } && busyConnections == 1 }
        nobodyWaits()
        waitUntil("the server has its connection back") { busyConnections == 0 && isWaiting() }
        net.origin.on(FILM) { Origin.part(ByteArray(4_096) { 'a'.code.toByte() }, it).build() }
        somebodyWaits()
        val read = result.get(20, TimeUnit.SECONDS).getOrThrow()
        assertEquals("nothing twice, and nothing left out", 4_096, read.length)
        assertFalse(tap.hasFailed)
    }

    /** As a file it is refused: such a film can't be sought in, and all of it would be read for every picture. */
    @Test
    fun `the rest of a segment is had too where its host only ever sends all of it`() {
        val bytes = ByteArray(3 shl 20) { (it / 7).toByte() }
        net.origin.on(FILM) { MockResponse.Builder().body(Buffer().write(bytes)).build() }
        val source = network().beside().source(Role.MEDIA).createDataSource()
        source.open(DataSpec(Uri.parse(address)))
        val first = ByteArray(2 shl 20)
        var count = 0
        while (count < first.size) count += source.read(first, count, first.size - count)
        nobodyWaits()
        waitUntil("it is let go of") { busyConnections == 0 }
        somebodyWaits()
        assertArrayEquals(bytes, first + DataSourceUtil.readToEnd(source))
        source.close()
        assertEquals(2, net.origin.askedFor(FILM).size)
        assertFalse(tap.hasFailed)
    }

    @Test
    fun `an answer that is cut off in the middle of a read is asked for anew, also where somebody waits again by then`() {
        val bytes = ByteArray(100) { it.toByte() }
        val asked = mutableListOf<Long>()
        val file = tap.over(DataSource.Factory {
            object : BaseDataSource(/* isNetwork= */ true) {
                private var at = 0
                private var isCut = false

                override fun open(dataSpec: DataSpec): Long {
                    asked += dataSpec.position
                    at = dataSpec.position.toInt()
                    isCut = false
                    return bytes.size - dataSpec.position
                }

                override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                    if (isCut) throw IOException("cancelled")
                    if (at == bytes.size) return C.RESULT_END_OF_INPUT
                    if (at == 40 && asked.size == 1) {
                        // This one still has what it asked for.
                        thread {
                            nobodyWaits()
                            somebodyWaits()
                        }.join()
                        isCut = true
                    }
                    val count = minOf(length, 10)
                    bytes.copyInto(buffer, offset, at, at + count)
                    at += count
                    return count
                }

                override fun getUri() = Uri.parse(address)

                override fun close() = Unit
            }
        })
        val source = file.createDataSource()
        source.open(DataSpec(Uri.parse(address)))
        assertArrayEquals(bytes, DataSourceUtil.readToEnd(source))
        source.close()
        assertEquals(listOf(0L, 50L), asked)
        assertFalse(tap.hasFailed)
    }

    @Test
    fun `a player that has shown its picture reads on for the next one only`() {
        val before = loaders()
        val far = longFilm(clusters = 60, gap = 8 shl 20, gapAfter = 5)
        // A megabyte in a second: it is in the gap for a while.
        net.origin.on(FILM) { Origin.part(far.bytes, it).throttleBody(10_000, 10, TimeUnit.MILLISECONDS).build() }
        val film = PreviewSource(sourceOf(address), network())
        val player = play(film)
        players.runUntil("it stands ready") { player.playbackState == Player.STATE_READY }
        film.picture(isWanted = false)
        waitUntil("it waits, and the server has its connection back") { isWaiting() && busyConnections == 0 }
        players.run(5_000)
        assertTrue("still", player.isLoading && isWaiting() && busyConnections == 0)

        val asked = net.origin.askedFor(FILM).size
        // In this order, as `FrameTaker` does it.
        film.picture(isWanted = true)
        player.seekTo(100_000)
        players.runUntil("it is at the next one") {
            player.playbackState == Player.STATE_READY && player.totalBufferedDuration >= 5_000
        }
        assertEquals(100_000L, player.currentPosition)
        assertEquals("nothing more of the last place", 1, net.origin.askedFor(FILM).size - asked)
        film.picture(isWanted = false)
        film.end()
        players.runUntil("it is over") { player.playbackState == Player.STATE_ENDED }
        players.runUntil("nobody loads") { (loaders() - before.toSet()).isEmpty() }
        assertFalse(film.hasFailed)
    }

    @Test
    fun `a player that waits for nothing ends as well, and one that comes too late has nothing`() {
        net.origin.serve(FILM, longFilm(clusters = 5).bytes)
        val film = PreviewSource(sourceOf(address), network())
        val player = play(film)
        players.runUntil("it stands ready") { player.playbackState == Player.STATE_READY && !player.isLoading }
        film.end()
        players.runUntil("it is over") { player.playbackState == Player.STATE_ENDED }
        val asked = net.origin.asked.size
        val late = play(film)
        players.runUntil("so is this") { late.playbackState == Player.STATE_ENDED }
        assertEquals(asked, net.origin.asked.size)
    }

    @Test
    fun `a player that has come to that end does so again at each seek`() {
        net.origin.serve(FILM, longFilm(clusters = 5).bytes)
        val film = PreviewSource(sourceOf(address), network())
        val player = play(film)
        players.runUntil("it stands ready") { player.playbackState == Player.STATE_READY && !player.isLoading }
        film.end()
        players.runUntil("it is over") { player.playbackState == Player.STATE_ENDED }
        // That one has nothing for sound.
        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, /* disabled= */ true)
            .build()
        val states = mutableListOf<Int>()
        player.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                states += state
            }
        })
        // Media3's own second step: it hasn't heard of the end yet.
        for (seek in 1..2) {
            player.seekTo(30_000)
            players.runUntil("it says so, seek $seek") { states.size == 2 * seek }
        }
        assertEquals(List(2) { listOf(Player.STATE_BUFFERING, Player.STATE_ENDED) }.flatten(), states)
    }

    @Test
    fun `where the host refuses, the player comes to its end, and nothing is asked for again`() {
        val film = PreviewSource(sourceOf(address), network())
        net.origin.on(FILM) { MockResponse(code = 429) }
        val player = play(film)
        players.runUntil("it is over") { player.playbackState == Player.STATE_ENDED }
        assertNull("a player with an error answers no seek", player.playerError)
        assertTrue(film.hasFailed)
        assertEquals(1, net.origin.askedFor(FILM).size)
    }

    @Test
    fun `of a stream of several qualities only the smallest is loaded, and no sound of its own`() {
        net.origin.serve("/main.m3u8", MASTER.toByteArray())
        for (quality in listOf("large", "small", "sound")) {
            net.origin.serve("/$quality/index.m3u8", playlist(segments = 6))
            for (number in 0 until 6) net.origin.serve("/$quality/$number.aac", sound(seconds = 10))
        }
        val source = sourceOf(net.origin.at("/main.m3u8"), StreamKind.HLS)
        val film = PreviewSource(source, net.open(source))
        val player = play(film)
        players.runUntil("it has loaded a part") { net.origin.askedFor("/small/0.aac").isNotEmpty() }
        players.runUntil("it knows the film") { player.knowsSource }
        assertEquals(film.item, player.currentMediaItem)
        assertEquals(emptySet<String>(), net.origin.asked.map { it.url.encodedPath }.filterNot {
            it.startsWith("/small/") || it == "/main.m3u8"
        }.toSet())
        film.end()
    }

    @Test
    fun `a playlist that wants to be begun later is read from its beginning`() {
        val start = "\n#EXT-X-START:TIME-OFFSET=25,PRECISE=YES\n"
        val text = playlist(segments = 6).decodeToString().replaceFirst("\n", start)
        net.origin.serve("/one/index.m3u8", text.toByteArray())
        net.origin.serve("/main.m3u8", MASTER.replace("small/", "one/").toByteArray())
        for (number in 0 until 6) net.origin.serve("/one/$number.aac", sound(seconds = 10))
        for (path in listOf("/one/index.m3u8", "/main.m3u8")) {
            val source = sourceOf(net.origin.at(path), StreamKind.HLS)
            val pictures = play(PreviewSource(source, net.open(source)))
            players.runUntil("$path is known") { pictures.knowsSource }
            assertEquals("a picture is counted from here", 0, pictures.currentPosition)
        }
        val source = sourceOf(net.origin.at("/one/index.m3u8"), StreamKind.HLS)
        val film = players.build().apply {
            setMediaSource(SourceFactory(source, net.open(source)).create())
            prepare()
        }
        players.runUntil("the film is known") { film.knowsSource }
        assertEquals("it does as it is told", 25_000, film.currentPosition)
    }

    private fun master(text: String) = DefaultHlsPlaylistParserFactory().createPlaylistParser()
        .parse(Uri.parse("https://films.example/main.m3u8"), text.byteInputStream()) as HlsMultivariantPlaylist

    @Test
    fun `the pictures are made of the smallest quality, whatever the film plays`() {
        fun Format.said() = listOf(sampleMimeType, codecs, width, height)
        val playing = Format.Builder().setSampleMimeType("video/hevc").setCodecs("hvc1.2.4.L153")
            .setWidth(3840).setHeight(2160).build()
        assertEquals("a file", playing, madeOf(playing, null))
        assertEquals(listOf<Any?>("video/avc", "avc1.64001f", 640, 360), madeOf(playing, master(MASTER)).said())
        val dolby = MASTER.replaceAfterLast("RESOLUTION", SMALL_IN_DOLBY.replace("dvh1.05", "dvh1.08"))
        assertTrue("its smallest is HDR", madeOf(PICTURE, master(dolby)).toPicture().hdr)
        val silent = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=900000\nsmall/index.m3u8\n"
        assertEquals("it says nothing of itself", playing.said(), madeOf(playing, master(silent)).said())
        val hlg = playing.buildUpon().setColorInfo(ColorInfo.Builder().setColorTransfer(C.COLOR_TRANSFER_HLG).build())
        assertEquals(C.COLOR_TRANSFER_HLG, madeOf(hlg.build(), master(MASTER)).colorInfo?.colorTransfer)
    }

    @Test
    fun `a playlist without a quality that can be shown stays as it is`() {
        val parser = SmallestPicture(DefaultHlsPlaylistParserFactory()).createPlaylistParser()
        fun variants(text: String) =
            (parser.parse(Uri.parse("https://films.example/main.m3u8"), text.byteInputStream()) as HlsMultivariantPlaylist)
                .variants.map { it.format.width }
        assertEquals(listOf(640), variants(MASTER))
        assertEquals(listOf(1920, 640), variants(MASTER.replace("avc1.64001f", "dvh1.05.06")))
        assertEquals("another one can", listOf(1920), variants(MASTER.replaceAfterLast("RESOLUTION", SMALL_IN_DOLBY)))
    }

    private companion object {
        const val SMALL_IN_DOLBY = "=640x360,CODECS=\"dvh1.05.06,mp4a.40.2\",AUDIO=\"a\"\nsmall/index.m3u8\n"

        val MASTER = """
            #EXTM3U
            #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",LANGUAGE="en",DEFAULT=YES,URI="sound/index.m3u8"
            #EXT-X-STREAM-INF:BANDWIDTH=6400000,RESOLUTION=1920x1080,CODECS="avc1.64001f,mp4a.40.2",AUDIO="a"
            large/index.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=640x360,CODECS="avc1.64001f,mp4a.40.2",AUDIO="a"
            small/index.m3u8

        """.trimIndent()
    }
}
