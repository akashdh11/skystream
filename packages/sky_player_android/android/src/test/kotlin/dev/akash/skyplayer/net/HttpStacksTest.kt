package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.PlaybackException
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.cache.NoOpCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import java.io.File
import java.io.RandomAccessFile
import java.net.InetAddress
import java.net.UnknownHostException
import java.time.Duration
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import okhttp3.Dns
import okhttp3.Interceptor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLog
import org.robolectric.shadows.ShadowLooper
import org.robolectric.shadows.ShadowSystemClock
import org.robolectric.util.ReflectionHelpers

/** What the players of a process share, how long it lives, and what happens when a part of it fails. */
@RunWith(RobolectricTestRunner::class)
internal class HttpStacksTest {
    @get:Rule
    val bench = NetworkBench()

    private val origin get() = bench.origin
    private val cacheFolder get() = File(bench.context.cacheDir, DiskCache.FOLDER)

    private fun source(host: String = "films.example") = sourceOf(origin.at("/film", host))

    private fun serveFilm() = origin.serve("/film", "film".toByteArray())

    @Test
    fun `a process has one of it, whoever asks first`() {
        val threads = Executors.newFixedThreadPool(4)
        val found = threads.invokeAll(List(4) { Callable { HttpStacks.of(bench.context) } }).map { it.get() }
        threads.shutdown()
        assertEquals(1, found.distinct().size)
    }

    @Test
    fun `there is one Cronet for all players, and none before it is needed`() {
        val built = mutableListOf<FakeCronet>()
        bench.cronet = { FakeCronet().also { built += it } }
        bench.interceptBy { Interceptor { it.proceed(it.request()) } }
        bench.open(sourceOf(origin.at("/film"), handle = "x:1"))
        assertEquals(0, built.size)

        val threads = Executors.newFixedThreadPool(4)
        val networks = threads.invokeAll(List(4) { Callable { bench.open(source()) } }).map { it.get() }
        threads.shutdown()
        assertEquals(listOf(NetworkStack.CRONET), networks.map { it.stack }.distinct())
        assertEquals(1, built.size)
    }

    @Test
    fun `it goes a minute after the last player, and a new one makes a new one`() {
        val built = mutableListOf<FakeCronet>()
        bench.cronet = { FakeCronet().also { built += it } }
        serveFilm()
        val first = bench.open(source())
        val second = bench.open(source())
        first.close()
        assertEquals(0, bench.waiting.size)
        second.close()
        assertEquals(1, bench.waiting.size)
        assertFalse(built.single().isShutDown)
        bench.passIdleTime()
        assertTrue(built.single().isShutDown)

        assertEquals("film", bench.open(source()).file().read(origin.at("/film")))
        assertEquals(2, built.size)
    }

    @Test
    fun `the minute passes by itself`() {
        val engine = FakeCronet()
        val stacks = HttpStacks(bench.context, { engine })
        stacks.open(source(), doh = null, diskCacheBytes = 0).close()
        ShadowLooper.idleMainLooper(59, TimeUnit.SECONDS)
        assertFalse(engine.shutDown.await(200, TimeUnit.MILLISECONDS))
        ShadowLooper.idleMainLooper(1, TimeUnit.SECONDS)
        assertTrue(engine.shutDown.await(10, TimeUnit.SECONDS))
    }

    @Test
    fun `the next episode keeps it, and has a minute of its own`() {
        val engine = FakeCronet()
        bench.cronet = { engine }
        bench.open(source()).close()
        val next = bench.open(source())
        bench.passIdleTime()
        assertFalse("while it plays", engine.isShutDown)

        next.close()
        bench.open(source()).close()
        val (minuteBefore, itsOwn) = bench.waiting
        minuteBefore()
        assertFalse("in the last one's minute", engine.isShutDown)
        itsOwn()
        assertTrue(engine.isShutDown)
    }

    @Test
    fun `closing twice closes once`() {
        val engine = FakeCronet()
        bench.cronet = { engine }
        val first = bench.open(source())
        bench.open(source())
        first.close()
        first.close()
        bench.passIdleTime()
        assertFalse(engine.isShutDown)
    }

    @Test
    fun `a Cronet that still has something to end is let go of the next time`() {
        val engine = FakeCronet()
        bench.cronet = { engine }
        serveFilm()
        val network = bench.open(source())
        val reading = network.file().createDataSource()
        reading.open(DataSpec(Uri.parse(origin.at("/film"))))
        network.close()
        bench.passIdleTime()
        assertFalse(engine.isShutDown)
        reading.close()
        bench.open(source()).close()
        bench.passIdleTime()
        assertTrue(engine.isShutDown)
    }

    @Test
    fun `a device without Cronet is asked once`() {
        var asked = 0
        bench.cronet = {
            asked++
            null
        }
        serveFilm()
        repeat(3) {
            val network = bench.open(source())
            assertEquals(NetworkStack.OKHTTP, network.stack)
            assertEquals("film", network.file().read(origin.at("/film")))
        }
        assertEquals(1, asked)
    }

    @Test
    fun `where Cronet can't be built there is none`() {
        // This JVM lacks the native half of Android's.
        assertEquals(null, buildCronet(bench.context))
    }

    @Test
    @Config(sdk = [28])
    fun `an Android without a Cronet of its own has none`() {
        assertEquals(null, buildCronet(bench.context))
        assertEquals(emptyList<String>(), ShadowLog.getLogsForTag("SkyPlayer").map { it.msg })
    }

    @Test
    fun `no module of Google's Play services comes into the app`() {
        // When they update themselves they end every app that has loaded one, also in the middle of a film.
        assertThrows(ClassNotFoundException::class.java) {
            Class.forName("com.google.android.gms.dynamite.DynamiteModule")
        }
    }

    @Test
    fun `a source without an extension behind it doesn't ask the app`() {
        serveFilm()
        bench.interceptBy { throw AssertionError("Asked for $it") }
        assertEquals("film", bench.open(source()).file().read(origin.at("/film")))
    }

    @Test
    fun `a film on this device may need a licence from the net`() {
        origin.serve("/licence", "licence".toByteArray())
        val headers = mapOf("X-Kept" to "1")
        val film = sourceOf("/storage/film.mpd", StreamKind.DASH, headers, isLocal = true, drm = DrmKind.WIDEVINE)
        assertEquals("licence", bench.open(film).source(Role.LICENCE).read(origin.at("/licence")))
        assertEquals("1", origin.asked.single().one("X-Kept"))
    }

    @Test
    fun `a server has fifteen seconds to begin, after a redirect anew, and as long between two pieces`() {
        serveFilm()
        origin.redirect("/moved", "/film")
        val limits = mutableListOf<Int>()
        bench.interceptBy {
            Interceptor {
                limits += listOf(it.connectTimeoutMillis(), it.readTimeoutMillis())
                it.proceed(it.request())
            }
        }
        bench.open(sourceOf(origin.at("/film"), handle = "x:1")).file().read(origin.at("/film"))
        assertEquals("OkHttp", listOf(15_000, 15_000), limits)

        // Over Cronet it is Media3 that looks at the clock. That stands still here until somebody moves it,
        // and the server takes a moment, or the film would be there before Media3 looks.
        origin.on("/film") { Origin.part("film".toByteArray(), it).headersDelay(100, TimeUnit.MILLISECONDS).build() }
        val engine = FakeCronet()
        bench.cronet = { engine }
        val network = bench.open(source())
        engine.beforeStart = { ShadowSystemClock.advanceBy(Duration.ofMillis(14_999)) }
        assertEquals("film", network.file().read(origin.at("/moved")))
        engine.beforeStart = { ShadowSystemClock.advanceBy(Duration.ofMillis(15_000)) }
        val late = assertThrows(HttpDataSource.HttpDataSourceException::class.java) {
            network.file().read(origin.at("/film"))
        }
        assertEquals(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT, late.reason)
        // Between two pieces it really waits, and nothing can hurry that: so only the number.
        val playlist = network.source(Role.PLAYLIST).createDataSource()
        val cronet = ReflectionHelpers.getField<HttpDataSource>(playlist, "http")
        assertEquals(15_000, ReflectionHelpers.getField<Int>(cronet, "readTimeoutMs"))
    }

    @Test
    fun `an extension that takes its time holds up only its own open`() {
        serveFilm()
        val isAsked = CountDownLatch(1)
        val answers = CountDownLatch(1)
        bench.interceptBy {
            isAsked.countDown()
            answers.await()
            null
        }
        val threads = Executors.newCachedThreadPool()
        val slow = threads.submit { bench.open(sourceOf(origin.at("/film"), handle = "x:1")) }
        try {
            assertTrue(isAsked.await(10, TimeUnit.SECONDS))
            val other = threads.submit(Callable { bench.open(source()).file().read(origin.at("/film")) })
            assertEquals("film", other.get(10, TimeUnit.SECONDS))
        } finally {
            answers.countDown()
        }
        val gone = assertThrows(ExecutionException::class.java) { slow.get(10, TimeUnit.SECONDS) }
        assertTrue(gone.cause is InterceptorGone)
        threads.shutdown()
    }

    @Test
    fun `requests that hang hold up no others`() {
        origin.on("/hangs") { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        serveFilm()
        val file = bench.open(source()).file()
        val threads = Executors.newCachedThreadPool()
        repeat(10) { threads.submit { file.read(origin.at("/hangs")) } }
        waitUntil("five of them hang") { origin.askedFor("/hangs").size >= 5 }
        assertEquals("film", threads.submit(Callable { file.read(origin.at("/film")) }).get(5, TimeUnit.SECONDS))
        threads.shutdownNow()
    }

    @Test
    fun `the disk is wiped once in a process, then kept between players`() {
        val left = File(cacheFolder, "0/0.0.1.v3.exo")
        left.parentFile!!.mkdirs()
        left.writeText("from the last run")
        serveFilm()

        val first = bench.open(source(), diskCacheBytes = 1_000_000)
        assertFalse(left.exists())
        first.file().read(origin.at("/film"))
        assertEquals(4, first.cachedBytes)
        first.close()
        assertTrue(SimpleCache.isCacheFolderLocked(cacheFolder))
        bench.passIdleTime()
        assertFalse(SimpleCache.isCacheFolderLocked(cacheFolder))

        // What is in it is still there.
        val second = bench.open(source(), diskCacheBytes = 1_000_000)
        assertEquals("film", second.file().read(origin.at("/film")))
        assertEquals(1, origin.asked.size)
    }

    // The app's own proxy hands out films too. What must not be kept from there the app says with no bytes.
    @Test
    fun `a film from this device's own address is kept like any other`() {
        serveFilm()
        val film = origin.at("/film", host = "127.0.0.1")
        val network = bench.open(sourceOf(film), diskCacheBytes = 1_000_000)
        repeat(2) { assertEquals("film", network.file().read(film)) }
        assertEquals(1, origin.asked.size)
        assertEquals(4, network.cachedBytes)
    }

    @Test
    fun `the last run's index goes too, also where Android has cleared the folder`() {
        serveFilm()
        val last = bench.open(source(), diskCacheBytes = 1_000_000)
        last.file().read(origin.at("/film"))
        last.close()
        bench.passIdleTime()
        cacheFolder.deleteRecursively()
        // The addresses are in it, with all that is in them.
        assertTrue(StandaloneDatabaseProvider.DATABASE_NAME in bench.context.databaseList())

        val nextRun = HttpStacks(bench.context, { null }, Origin.names) { _, _ -> }
        nextRun.open(source(), doh = null, diskCacheBytes = 0)
        assertEquals(emptyList<String>(), bench.context.databaseList().toList())
    }

    @Test
    fun `zero bytes makes none, and still clears what the last run left`() {
        File(cacheFolder, "0").mkdirs()
        val network = bench.open(source(), diskCacheBytes = 0)
        assertFalse(cacheFolder.exists())
        assertEquals(0, network.cachedBytes)
        // Another player's cache isn't this one's either.
        bench.open(source(), diskCacheBytes = 1_000_000)
        serveFilm()
        repeat(2) { network.file().read(origin.at("/film")) }
        assertEquals(2, origin.asked.size)
    }

    // A film may lie on the disk with a gibibyte, in its own store. This cache is there for the next stream too, whatever is free.
    @Test
    fun `it stays small, however much a film may take`() {
        val disk = DiskCache(bench.context)
        val cache = disk.get(1024L * 1024 * 1024)!!
        val part = 100L * 1024 * 1024
        for (n in 1..4) {
            val hole = cache.startReadWrite("part $n", 0, part)
            // It is all zeros, which take no room.
            val file = cache.startFile("part $n", 0, part)
            RandomAccessFile(file, "rw").use { it.setLength(part) }
            cache.commitFile(file, part)
            cache.releaseHoleSpan(hole)
        }
        assertEquals(2 * part, cache.cacheSpace)
        disk.close()
    }

    @Test
    fun `the settings see what is on the disk, and can empty it beside a film that plays`() {
        // What the last run left, before anything is opened in this one.
        val left = File(cacheFolder, "0/0.0.1.v3.exo")
        left.parentFile!!.mkdirs()
        left.writeText("from the last run")
        assertEquals(17, bench.stacks.diskCacheBytes())
        bench.stacks.clearDiskCache()
        assertFalse(cacheFolder.exists())
        assertEquals(0, bench.stacks.diskCacheBytes())

        serveFilm()
        val plays = bench.open(source(), diskCacheBytes = 1_000_000)
        plays.file().read(origin.at("/film"))
        assertEquals(4, bench.stacks.diskCacheBytes())
        bench.stacks.clearDiskCache()
        assertEquals(0, bench.stacks.diskCacheBytes())
        // It fetches that again, and keeps it as before.
        repeat(2) { assertEquals("film", plays.file().read(origin.at("/film"))) }
        assertEquals(2, origin.asked.size)

        // Nobody plays any more, and the cache is let go of.
        plays.close()
        bench.passIdleTime()
        assertTrue(bench.stacks.diskCacheBytes() >= 4)
        bench.stacks.clearDiskCache()
        assertEquals(0, bench.stacks.diskCacheBytes())
        assertEquals("film", bench.open(source(), diskCacheBytes = 1_000_000).file().read(origin.at("/film")))
        assertEquals(3, origin.asked.size)
    }

    @Test
    fun `right after a film its address goes with it, and doesn't wait for the cache to be let go of`() {
        serveFilm()
        val played = bench.open(source(), diskCacheBytes = 1_000_000)
        played.file().read(origin.at("/film"))
        played.close()
        assertTrue(StandaloneDatabaseProvider.DATABASE_NAME in bench.context.databaseList())
        bench.stacks.clearDiskCache()
        assertEquals(emptyList<String>(), bench.context.databaseList().toList())
        assertFalse(cacheFolder.exists())
        assertEquals("the statistics may ask late", 0, played.cachedBytes)

        assertEquals("film", bench.open(source(), diskCacheBytes = 1_000_000).file().read(origin.at("/film")))
        assertEquals(2, origin.asked.size)
        assertEquals(4, bench.stacks.diskCacheBytes())
    }

    @Test
    fun `without a place for it there is no disk cache, and the stream plays`() {
        cacheFolder.parentFile!!.mkdirs()
        val other = SimpleCache(cacheFolder, NoOpCacheEvictor(), StandaloneDatabaseProvider(bench.context))
        serveFilm()
        val network = bench.open(source(), diskCacheBytes = 1_000_000)
        assertEquals("film", network.file().read(origin.at("/film")))
        assertEquals(0, network.cachedBytes)
        other.release()
    }

    @Test
    fun `a disk cache that can't be made for one player may be for the next`() {
        val place = cacheFolder.parentFile!!
        place.deleteRecursively()
        place.writeText("in the way")
        serveFilm()
        val without = bench.open(source(), diskCacheBytes = 1_000_000).file()
        place.delete()
        repeat(2) { assertEquals("film", without.read(origin.at("/film"))) }
        assertEquals(2, origin.asked.size)

        val next = bench.open(source(), diskCacheBytes = 1_000_000).file()
        repeat(2) { assertEquals("film", next.read(origin.at("/film"))) }
        assertEquals(3, origin.asked.size)
    }

    @Test
    fun `a viewer's resolver answers for every host of a stream`() {
        val service = DohService(origin)
        service.knows("films.example", "127.0.0.1")
        service.knows("cdn.example", "127.0.0.1")
        bench.systemDns = Dns { throw UnknownHostException(it) }
        origin.redirect("/film", origin.at("/film.ts", host = "cdn.example"))
        origin.serve("/film.ts", "film".toByteArray())
        val doh = DohServer.of(service.address, listOf("127.0.0.1"))

        val network = bench.open(source(), doh)
        assertEquals(NetworkStack.OKHTTP, network.stack)
        assertEquals("film", network.file().read(origin.at("/film")))
        assertEquals(listOf("films.example", "cdn.example"), service.asked)
    }

    @Test
    fun `a dead resolver doesn't stop a stream, and the next player knows of it`() {
        val service = DohService(origin)
        service.answer = { MockResponse(code = 503) }
        service.answerIpv6 = { MockResponse(code = 503) }
        val systemAsked = mutableListOf<String>()
        bench.systemDns = Dns {
            systemAsked += it
            listOf(InetAddress.getByName("127.0.0.1"))
        }
        serveFilm()
        val doh = DohServer.of(service.address, listOf("127.0.0.1"))
        repeat(2) { assertEquals("film", bench.open(source(), doh).file().read(origin.at("/film"))) }
        assertTrue("films.example" in systemAsked)
        // One resolver for both, and with it the connection it leads to.
        assertEquals(1, origin.askedFor("/film").map { it.connectionIndex }.distinct().size)
    }

    @Test
    fun `a dead resolver is still known after the idle minute`() {
        val service = DohService(origin)
        service.answer = { MockResponse(code = 503) }
        service.answerIpv6 = service.answer
        bench.systemDns = Origin.names
        serveFilm()
        val doh = DohServer.of(service.address, listOf("127.0.0.1"))
        val first = bench.open(source(), doh)
        assertEquals("film", first.file().read(origin.at("/film")))
        first.close()
        bench.passIdleTime()

        // Who trusted it now would wait for it.
        service.fallSilent()
        val start = System.nanoTime()
        val next = source(host = "other.example")
        assertEquals("film", bench.open(next, doh).file().read(next.uri))
        val taken = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - start)
        assertTrue("$taken ms", taken < 2_000)
    }

    @Test
    fun `an address that is no service's changes nothing`() {
        bench.cronet = { FakeCronet() }
        serveFilm()
        val network = bench.open(source(), DohServer.of("tls://doh.example", emptyList()))
        assertEquals(NetworkStack.CRONET, network.stack)
        assertEquals("film", network.file().read(origin.at("/film")))
    }

    @Test
    fun `a file on the device is read from there`() {
        val film = File(bench.context.filesDir, "film.mkv").apply { writeText("local") }
        val network = bench.open(sourceOf(film.path, isLocal = true), diskCacheBytes = 1_000_000)
        assertEquals(NetworkStack.NONE, network.stack)
        assertEquals("local", network.file().read(film.path))
        assertEquals("local", network.source(Role.MEDIA).read(film.path))
        assertEquals(0, network.cachedBytes)

        val subtitle = File(bench.context.filesDir, "film.srt").apply { writeText("subs") }
        val beside = SkySubtitle(subtitle.path, requestHeaders(), null, null, null, null)
        assertEquals("subs", network.subtitle(beside).read(subtitle.path))
    }
}
