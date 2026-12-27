package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.CacheDataSink
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.NoOpCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.test.utils.TestUtil
import java.io.File
import java.io.IOException
import mockwebserver3.MockResponse
import mockwebserver3.RecordedRequest
import mockwebserver3.SocketEffect
import okhttp3.Interceptor
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What goes to the disk cache and what doesn't, and what the end of an answer means there. */
@RunWith(RobolectricTestRunner::class)
internal class MediaDataSourceTest {
    @get:Rule
    val bench = NetworkBench()

    private val origin get() = bench.origin

    private fun open(
        kind: StreamKind = StreamKind.FILE,
        isLiveHint: Boolean? = null,
        host: String = "films.example",
        handle: String? = null,
        diskCacheBytes: Long = CACHE_BYTES,
    ) = bench.open(
        sourceOf(origin.at("/film", host), kind, isLiveHint = isLiveHint, handle = handle),
        diskCacheBytes = diskCacheBytes,
    )

    private fun spec(address: String, position: Long = 0, length: Long = C.LENGTH_UNSET.toLong()) =
        DataSpec.Builder().setUri(address).setPosition(position).setLength(length).build()

    /** How often the server is asked for [path] when it is read twice. */
    private fun DataSource.Factory.asksFor(path: String, host: String = "films.example"): Int {
        origin.serve(path, FILM.toByteArray())
        val before = origin.askedFor(path).size
        repeat(2) { assertEquals(FILM, read(origin.at(path, host))) }
        return origin.askedFor(path).size - before
    }

    // What may go to the disk.

    @Test
    fun `a film's bytes come from the disk the second time`() {
        assertEquals(1, open().file().asksFor("/film"))
        assertEquals(2, open(diskCacheBytes = 0).file().asksFor("/other"))
    }

    @Test
    fun `only what wasn't read before is asked for`() {
        origin.serve("/film", FILM.toByteArray())
        val file = open().file()
        repeat(2) { assertEquals("345", file.read(origin.at("/film"), position = 3, length = 3)) }
        assertEquals(1, origin.asked.size)
        assertEquals("456789", file.read(origin.at("/film"), position = 4))
        assertEquals(listOf("bytes=3-5", "bytes=6-"), origin.asked.map { it.one("Range") })
    }

    @Test
    fun `a finished playlist's media goes to the disk, and nothing else of it`() {
        for (kind in listOf(StreamKind.HLS, StreamKind.DASH)) {
            val network = open(kind)
            network.timeline(isLive = false)
            assertEquals(1, network.source(Role.MEDIA).asksFor("/$kind.ts"))
            assertEquals(2, network.source(Role.PLAYLIST).asksFor("/$kind.list"))
            assertEquals(2, network.source(Role.KEY).asksFor("/$kind.key"))
            assertEquals(2, network.source(Role.LICENCE).asksFor("/$kind.licence"))
            val subtitle = SkySubtitle(origin.at("/$kind.srt"), requestHeaders(), null, null, null, null)
            assertEquals(2, network.subtitle(subtitle).asksFor("/$kind.srt"))
        }
    }

    @Test
    fun `HLS gets its parts by role`() {
        val network = open(StreamKind.HLS)
        network.timeline(isLive = false)
        fun asks(type: Int) = network.source(hlsRole(type)).asksFor("/type$type")
        assertEquals(1, asks(C.DATA_TYPE_MEDIA))
        assertEquals(2, asks(C.DATA_TYPE_MANIFEST))
        assertEquals(2, asks(C.DATA_TYPE_DRM))
    }

    @Test
    fun `nothing live goes to the disk, and a playlist is live until its timeline says otherwise`() {
        val network = open(StreamKind.HLS)
        // One data source for all segments, as Media3 has it.
        val segments = network.source(Role.MEDIA).createDataSource()
        val factory = DataSource.Factory { segments }
        assertEquals("before the timeline", 2, factory.asksFor("/1.ts"))
        network.timeline(isLive = true)
        assertEquals("live", 2, factory.asksFor("/2.ts"))
        network.timeline(isLive = false)
        assertEquals("over", 1, factory.asksFor("/3.ts"))

        val said = open(StreamKind.HLS, isLiveHint = true)
        said.timeline(isLive = false)
        assertEquals("said to be live", 2, said.source(Role.MEDIA).asksFor("/4.ts"))
        assertEquals("said to be live", 2, open(isLiveHint = true).file().asksFor("/5.ts"))

        val channel = open()
        channel.timeline(isLive = true)
        assertEquals("a channel typed as a film", 2, channel.file().asksFor("/6.ts"))
    }

    @Test
    fun `a source that turns out to be of another kind starts as that kind does`() {
        val network = open(StreamKind.FILE)
        network.timeline(isLive = false)
        network.readAs(StreamKind.HLS)
        assertEquals(2, network.source(Role.MEDIA).asksFor("/1.ts"))
        network.timeline(isLive = false)
        assertEquals(1, network.source(Role.MEDIA).asksFor("/2.ts"))
        network.readAs(StreamKind.FILE)
        assertEquals(1, network.file().asksFor("/3.ts"))
    }

    @Test
    fun `what the app's own proxy serves is kept like any other film`() {
        assertEquals(1, open(host = "127.0.0.1").file().asksFor("/film", host = "127.0.0.1"))
        // A playlist from the proxy, with segments there and elsewhere.
        val network = open(StreamKind.HLS, host = "127.0.0.1")
        network.timeline(isLive = false)
        assertEquals(1, network.source(Role.MEDIA).asksFor("/1.ts"))
        assertEquals(1, network.source(Role.MEDIA).asksFor("/2.ts", host = "127.0.0.1"))
    }

    @Test
    fun `an interceptor's bytes are not a plain source's`() {
        origin.on("/film") { MockResponse(body = if (it.headers["X-Signed"] == null) "plain" else "signed") }
        bench.interceptBy {
            Interceptor { it.proceed(it.request().newBuilder().header("X-Signed", "1").build()) }
        }
        assertEquals("plain", open().file().read(origin.at("/film")))
        assertEquals("signed", open(handle = "x:1").file().read(origin.at("/film")))
    }

    @Test
    fun `what was no media is asked for again once it is forgotten`() {
        val page = "<html>Slow down</html>"
        bench.interceptBy { Interceptor { it.proceed(it.request()) } }
        for (handle in listOf(null, "x:1")) {
            val film = open(handle = handle)
            val stream = open(StreamKind.HLS, handle = handle).apply { timeline(isLive = false) }
            val ways = listOf(
                Triple("/film-$handle", film, film.file()),
                Triple("/1-$handle.ts", stream, stream.source(Role.MEDIA)),
            )
            for ((path, network, media) in ways) {
                origin.serve("/other", FILM.toByteArray())
                media.read(origin.at("/other"))
                origin.on(path) { MockResponse(body = page) }
                assertEquals(page, media.read(origin.at(path)))

                // The server is well again, but nobody would ask it.
                origin.serve(path, FILM.toByteArray())
                assertEquals(page, media.read(origin.at(path)))
                network.forget(Uri.parse(origin.at(path)))
                val source = media.createDataSource()
                assertEquals(path, 10L, source.open(spec(origin.at(path))))
                assertEquals(path, FILM, String(DataSourceUtil.readToEnd(source)))
                source.close()

                val asked = origin.askedFor("/other").size
                assertEquals(FILM, media.read(origin.at("/other")))
                assertEquals("the rest stays", asked, origin.askedFor("/other").size)
            }
        }
        // A TV has nothing to forget.
        open(diskCacheBytes = 0).forget(Uri.parse(origin.at("/film")))
    }

    // What the end of an answer means. A TV has no disk cache, so each of these goes both ways.

    private fun bothWays(test: (diskCacheBytes: Long) -> Unit) = listOf(CACHE_BYTES, 0L).forEach(test)

    @Test
    fun `an answer without a length that ends leaves the file open`() = bothWays { bytes ->
        var film = FILM
        origin.on("/film") { Origin.withoutLength(film.toByteArray(), it) }
        val file = open(diskCacheBytes = bytes).file()
        assertEquals(FILM, file.read(origin.at("/film")))

        // The channel plays on. Who opens it again, or goes on from where it ended, asks the server.
        film = FILM + "abcde"
        for ((position, rest) in listOf(0L to film, 10L to "abcde")) {
            val asked = origin.asked.size
            val source = file.createDataSource()
            assertEquals(C.LENGTH_UNSET.toLong(), source.open(spec(origin.at("/film"), position)))
            assertEquals(rest, String(DataSourceUtil.readToEnd(source)))
            source.close()
            assertEquals(asked + 1, origin.asked.size)
            assertEquals("bytes=$position-".takeIf { position > 0 }, origin.asked.last().one("Range"))
        }
    }

    @Test
    fun `an empty answer is a broken connection, and the link lives on`() = bothWays { bytes ->
        val empties = listOf<(RecordedRequest) -> MockResponse>(
            { MockResponse() },
            { MockResponse(code = 204) },
            { Origin.withoutLength(ByteArray(0), it) },
            { MockResponse.Builder().code(416).addHeader("Content-Range", "bytes */0").build() },
        )
        for (empty in empties) {
            origin.on("/film", empty)
            val file = open(diskCacheBytes = bytes).file()
            val failed = assertThrows(DataSourceException::class.java) { file.read(origin.at("/film")) }
            // Which Media3 tries again.
            assertEquals(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED, failed.reason)

            origin.on("/film") { Origin.withoutLength(FILM.toByteArray(), it) }
            val source = file.createDataSource()
            assertEquals(C.LENGTH_UNSET.toLong(), source.open(spec(origin.at("/film"))))
            assertEquals(FILM, String(DataSourceUtil.readToEnd(source)))
            source.close()
        }
    }

    @Test
    fun `nothing more further on is a plain end, and is asked for again next time`() = bothWays { bytes ->
        origin.on("/film") { MockResponse(code = 206) }
        val file = open(diskCacheBytes = bytes).file()
        val source = file.createDataSource()
        assertEquals(C.LENGTH_UNSET.toLong(), source.open(spec(origin.at("/film"), position = 5)))
        repeat(2) { assertEquals(C.RESULT_END_OF_INPUT, source.read(ByteArray(4), 0, 4)) }
        source.close()
        origin.serve("/film", FILM.toByteArray())
        assertEquals("56789", file.read(origin.at("/film"), position = 5))
    }

    @Test
    fun `the end the server names is the end, and nobody is asked`() = bothWays { bytes ->
        origin.serve("/film", FILM.toByteArray())
        val file = open(diskCacheBytes = bytes).file { _, _ -> IOException("asked") }
        val source = file.createDataSource()
        // The server says 416, and how long the file is.
        assertEquals(0L, source.open(spec(origin.at("/film"), position = 10)))
        source.close()
        assertEquals(10L, source.open(spec(origin.at("/film"))))
        assertEquals(FILM, String(DataSourceUtil.readToEnd(source)))
        source.close()
    }

    @Test
    fun `who opens the file says what an end means`() = bothWays { bytes ->
        origin.on("/film") { Origin.withoutLength(FILM.toByteArray(), it) }
        val told = mutableListOf<Pair<Long, Long>>()
        val broken = IOException("broken off")
        val source = open(diskCacheBytes = bytes).file { position, received ->
            told += position to received
            broken.takeIf { received > 0 }
        }.createDataSource()
        assertEquals(C.LENGTH_UNSET.toLong(), source.open(spec(origin.at("/film"), position = 4)))
        assertEquals(6, source.read(ByteArray(20), 0, 20))
        assertEquals(broken, assertThrows(IOException::class.java) { source.read(ByteArray(20), 0, 20) })
        source.close()
        // It goes on from there, and nothing more comes.
        assertEquals("", source.read(spec(origin.at("/film"), position = 10)))
        assertEquals(listOf(10L to 6L, 10L to 0L), told)
    }

    @Test
    fun `who opens the file hears each answer of the host, and nothing of what the disk has kept`() {
        origin.on("/film") { Origin.capped(FILM.toByteArray(), it, most = 4).build() }
        val heard = mutableListOf<Pair<Long, String?>>()
        val listens = object : AnswerEnds {
            override fun at(position: Long, received: Long): IOException? = null

            override fun answered(position: Long, headers: Map<String, List<String>>) {
                heard += position to headers["Content-Range"]?.single()
            }
        }
        val file = open().file(ends = listens)
        assertEquals("012", file.read(origin.at("/film"), length = 3))
        assertEquals(listOf(0L to "bytes 0-2/10"), heard)
        heard.clear()
        assertEquals("the start is on the disk, the rest comes in two parts", FILM, file.read(origin.at("/film")))
        assertEquals(listOf(3L to "bytes 3-6/10", 7L to "bytes 7-9/10"), heard)
        heard.clear()
        assertEquals(FILM, file.read(origin.at("/film")))
        assertEquals("", open(diskCacheBytes = 0).file(ends = listens).read(origin.at("/film"), position = 10))
        assertEquals("there is no answer, or none about the film", emptyList<Any>(), heard)
        origin.on("/film") { MockResponse(code = 404) }
        assertThrows(HttpDataSource.HttpDataSourceException::class.java) {
            open(diskCacheBytes = 0).file(ends = listens).read(origin.at("/film"))
        }
        assertEquals("a refusal says nothing of it either", emptyList<Any>(), heard)
    }

    @Test
    fun `a segment that breaks off is asked for its rest`() = bothWays { bytes ->
        // The first connection breaks off in the middle, and nothing says so.
        origin.on("/1.ts") { request ->
            Origin.withoutLength((if (request.from() == null) FILM.take(4) else FILM).toByteArray(), request)
        }
        val network = open(StreamKind.HLS, diskCacheBytes = bytes)
        network.timeline(isLive = false)
        val segments = network.source(Role.MEDIA).createDataSource()
        assertEquals("0123", segments.read(spec(origin.at("/1.ts"))))
        assertEquals("456789", segments.read(spec(origin.at("/1.ts"), position = 4)))
        // This one gives less than the playlist names, and calls it all.
        origin.on("/2.ts") { request ->
            Origin.part((if (request.from() == 0) FILM.take(4) else FILM).toByteArray(), request).build()
        }
        assertEquals("0123", segments.read(spec(origin.at("/2.ts"), length = 10)))
        assertEquals("456789", segments.read(spec(origin.at("/2.ts"), position = 4, length = 6)))
        // An empty segment is one: Media3 goes on to the next.
        origin.on("/3.ts") { MockResponse() }
        assertEquals("", segments.read(spec(origin.at("/3.ts"))))
    }

    @Test
    fun `a segment without a length isn't kept`() {
        origin.on("/1.ts") { Origin.withoutLength(FILM.toByteArray(), it) }
        val network = open(StreamKind.HLS)
        network.timeline(isLive = false)
        repeat(2) { assertEquals(FILM, network.source(Role.MEDIA).read(origin.at("/1.ts"))) }
        // If it were, the server would be asked for a rest that there isn't, and might say anything.
        assertEquals(listOf(null, null), origin.asked.map { it.one("Range") })
        assertEquals(0, network.cachedBytes)
    }

    @Test
    fun `an answer that breaks off before its length is an error, and what came is kept`() {
        origin.on("/film") { request ->
            Origin.part(FILM.toByteArray(), request)
                .setHeader("Content-Length", FILM.length * 2)
                .onResponseEnd(SocketEffect.ShutdownConnection)
                .build()
        }
        val file = open().file()
        assertThrows(HttpDataSource.HttpDataSourceException::class.java) { file.read(origin.at("/film")) }
        assertEquals("0123", file.read(origin.at("/film"), length = 4))
        assertEquals(1, origin.asked.size)
    }

    // An answer that brings less than was asked for, as some hosts do with every range.

    @Test
    fun `a host that caps its ranges is asked on, to the end of the file`() = bothWays { bytes ->
        val film = FILM.toByteArray()
        val hosts = mapOf<String, (RecordedRequest) -> MockResponse>(
            "/always" to { Origin.capped(film, it, most = 4).build() },
            "/ranges" to {
                if (it.from() == null) MockResponse(body = FILM) else Origin.capped(film, it, most = 4).build()
            },
            // The next time it knows no ranges any more.
            "/once" to { if (it.from() == null) Origin.range(film, 0, 3).build() else MockResponse(body = FILM) },
        )
        for ((path, host) in hosts) {
            origin.on(path, host)
            // It has named the end, so nobody is asked what that means.
            val file = open(diskCacheBytes = bytes).file { _, _ -> IOException("asked") }
            for (position in listOf(3, 8, 0)) {
                val source = file.createDataSource()
                val length = source.open(spec(origin.at(path), position.toLong()))
                assertEquals("$path from $position", 10L - position, length)
                assertEquals("$path from $position", FILM.drop(position), String(DataSourceUtil.readToEnd(source)))
                source.close()
            }
        }
    }

    @Test
    fun `such a host is asked for each range once, and for no more than is wanted`() {
        origin.on("/film") { Origin.capped(FILM.toByteArray(), it, most = 4).build() }
        val file = open(diskCacheBytes = 0).file()
        assertEquals("3456789", file.read(origin.at("/film"), position = 3))
        assertEquals("123456", file.read(origin.at("/film"), position = 1, length = 6))
        assertEquals("1234", file.read(origin.at("/film"), position = 1, length = 4))
        assertEquals(
            listOf("bytes=3-", "bytes=7-", "bytes=1-6", "bytes=5-6", "bytes=1-4"),
            origin.asked.map { it.one("Range") },
        )
    }

    @Test
    fun `a segment comes whole from such a host too`() = bothWays { bytes ->
        origin.on("/1.ts") { Origin.capped(FILM.toByteArray(), it, most = 4).build() }
        val network = open(StreamKind.HLS, diskCacheBytes = bytes)
        network.timeline(isLive = false)
        val segments = network.source(Role.MEDIA)
        assertEquals("234567", segments.read(origin.at("/1.ts"), position = 2, length = 6))
        assertEquals(FILM, segments.read(origin.at("/1.ts")))
    }

    @Test
    fun `a range that isn't the next one is a broken connection`() = bothWays { bytes ->
        val film = FILM.toByteArray()
        val hosts = mapOf<String, (RecordedRequest) -> MockResponse>(
            "/nothing" to { MockResponse(code = 204) },
            "/empty" to { MockResponse.Builder().code(206).addHeader("Content-Range", "bytes 4-3/10").build() },
            "/unnamed" to { MockResponse(code = 206, body = "456789") },
            "/elsewhere" to { Origin.range(film, 0, 3).build() },
            "/over" to { Origin.part(film.copyOf(4), it).build() },
        )
        for ((path, next) in hosts) {
            origin.on(path) { if (it.from() == null) Origin.range(film, 0, 3).build() else next(it) }
            val file = open(diskCacheBytes = bytes).file()
            origin.asked.clear()
            val source = file.createDataSource()
            assertEquals(path, 10L, source.open(spec(origin.at(path))))
            assertEquals(path, 4, source.read(ByteArray(20), 0, 20))
            val broken = assertThrows(path, DataSourceException::class.java) { source.read(ByteArray(20), 0, 20) }
            // Which Media3 tries again, from there.
            assertEquals(path, PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED, broken.reason)
            source.close()
            assertEquals(path, listOf(null, "bytes=4-"), origin.asked.map { it.one("Range") })
            origin.serve(path, film)
            assertEquals(path, "456789", file.read(origin.at(path), position = 4))
        }
    }

    @Test
    fun `an answer that stops before the end it names is a broken connection`() = bothWays { bytes ->
        // It names no length, so the HTTP stack finds nothing wrong with it.
        origin.on("/film") { request ->
            val from = request.from() ?: 0
            Origin.withoutLength(FILM.take(from + 4).toByteArray(), request).newBuilder()
                .code(206).addHeader("Content-Range", "bytes $from-9/10").build()
        }
        val network = open(StreamKind.HLS, diskCacheBytes = bytes)
        network.timeline(isLive = false)
        for (factory in listOf(network.file(), network.source(Role.MEDIA))) {
            val source = factory.createDataSource()
            assertEquals(6L, source.open(spec(origin.at("/film"), position = 4)))
            assertEquals(4, source.read(ByteArray(20), 0, 20))
            val broken = assertThrows(DataSourceException::class.java) { source.read(ByteArray(20), 0, 20) }
            assertEquals(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED, broken.reason)
            source.close()
            network.forget(Uri.parse(origin.at("/film")))
        }
    }

    @Test
    fun `a range means nothing in an answer that is the whole file`() = bothWays { bytes ->
        origin.on("/film") { MockResponse.Builder().addHeader("Content-Range", "bytes 0-3/4").body(FILM).build() }
        assertEquals(FILM, open(diskCacheBytes = bytes).file().read(origin.at("/film")))
    }

    @Test
    fun `a range of a file whose length nobody names ends where it says`() = bothWays { bytes ->
        origin.on("/film") { request ->
            Origin.capped(FILM.toByteArray(), request, most = 4).setHeader("Content-Range", "bytes 0-3/*").build()
        }
        val source = open(diskCacheBytes = bytes).file().createDataSource()
        assertEquals(4L, source.open(spec(origin.at("/film"))))
        val asked = origin.asked.size
        assertEquals("0123", String(DataSourceUtil.readToEnd(source)))
        source.close()
        assertEquals("nothing more is asked for", asked, origin.asked.size)
    }

    // The disk's own troubles.

    @Test
    fun `a full disk stops nothing`() {
        val film = TestUtil.buildTestData(300_000)
        origin.serve("/film", film)
        val real = SimpleCache(
            File(bench.context.cacheDir, "full"),
            NoOpCacheEvictor(),
            StandaloneDatabaseProvider(bench.context),
        )
        val moments = mapOf(
            "at the first byte" to (FullDisk(real, atOnce = true) to 1_000_000L),
            "on the way" to (FullDisk(real) to 100_000L),
            "at the last byte" to (FullDisk(real) to 1_000_000L),
        )
        for ((moment, disk) in moments) {
            val (full, fragment) = disk
            val source = over(full, fragment)
            val whole = DataSpec.Builder().setUri(origin.at("/film")).setFlags(DataSpec.FLAG_ALLOW_CACHE_FRAGMENTATION)
            source.open(whole.build())
            assertArrayEquals(moment, film, DataSourceUtil.readToEnd(source))
            source.close()
            assertEquals(moment, 1, full.tried)
        }
        real.release()
    }

    @Test
    fun `a data source that was used before starts anew when the disk fails`() {
        val real = SimpleCache(
            File(bench.context.cacheDir, "soon full"),
            NoOpCacheEvictor(),
            StandaloneDatabaseProvider(bench.context),
        )
        val disk = FullDisk(real, atOnce = true).apply { hasRoom = true }
        // One for all segments, as Media3 has it.
        val segments = over(disk, fragment = 1_000_000)
        for (path in listOf("/1.ts", "/2.ts")) {
            origin.serve(path, FILM.toByteArray())
            assertEquals(path, FILM, segments.read(origin.at(path)))
            disk.hasRoom = false
        }
        assertEquals(1, disk.tried)
        real.release()
    }

    /** What Media3 reads, over [disk] in place of the engine's own. */
    private fun over(disk: Cache, fragment: Long): DataSource {
        val nothing = AnswerEnds { _, _ -> null }
        val server = ServerDataSource(OkHttpDataSource.Factory(bench.appClient).createDataSource(), nothing)
        val cached = CacheDataSource.Factory()
            .setCache(disk)
            .setCacheWriteDataSinkFactory(CacheDataSink.Factory().setCache(disk).setFragmentSize(fragment))
            .setUpstreamDataSourceFactory { server }
            .createDataSource()
        return MediaDataSource(server, cached, { true }, nothing)
    }

    @Test
    fun `it passes on what Media3 asks of a data source`() = bothWays { bytes ->
        origin.redirect("/film", origin.at("/film.ts", host = "cdn.example"))
        origin.serve("/film.ts", FILM.toByteArray(), "Icy-Name" to "channel")
        val source = open(diskCacheBytes = bytes).file().createDataSource()
        val transfers = Transfers()
        source.addTransferListener(transfers)
        source.open(spec(origin.at("/film")))
        assertEquals(origin.at("/film.ts", host = "cdn.example"), source.uri.toString())
        assertEquals("channel", source.responseHeaders.entries.first { it.key.equals("Icy-Name", true) }.value.single())
        DataSourceUtil.readToEnd(source)
        source.close()
        // Each byte once: from these Media3 tells how fast the connection is.
        assertEquals(FILM.length, transfers.overNetwork)
    }

    @Test
    fun `a disk cache that breaks stops nothing`() {
        origin.serve("/film", FILM.toByteArray())
        val source = open().file().createDataSource()
        val folder = File(bench.context.cacheDir, DiskCache.FOLDER)
        folder.deleteRecursively()
        folder.writeText("no folder any more")
        repeat(2) { assertEquals(FILM, source.read(origin.at("/film"))) }
        // To find it out takes a request more. From then on it does without.
        assertEquals(3, origin.asked.size)
    }

    /** A cache on a full disk: no file can be begun, or else none can be finished. */
    private class FullDisk(private val real: Cache, private val atOnce: Boolean = false) : Cache by real {
        var tried = 0
        var hasRoom = false

        override fun startFile(key: String, position: Long, length: Long): File {
            if (!hasRoom) tried++
            if (atOnce && !hasRoom) throw Cache.CacheException("no space")
            return real.startFile(key, position, length)
        }

        override fun commitFile(file: File, length: Long) {
            if (!hasRoom) throw Cache.CacheException("no space")
            real.commitFile(file, length)
        }
    }

    private class Transfers : TransferListener {
        var overNetwork = 0

        override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit

        override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit

        override fun onBytesTransferred(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean, bytes: Int) {
            if (isNetwork) overNetwork += bytes
        }

        override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit
    }

    private companion object {
        const val FILM = "0123456789"
        const val CACHE_BYTES = 10_000_000L
    }
}
