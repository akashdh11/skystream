package dev.akash.skyplayer.net

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.ParserException
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException
import androidx.media3.datasource.TransferListener
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.hls.playlist.DefaultHlsPlaylistParserFactory
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import dev.akash.skyplayer.Black
import dev.akash.skyplayer.Black.Companion.HANGING
import dev.akash.skyplayer.Black.Companion.LARGE
import dev.akash.skyplayer.Black.Companion.SMALL
import dev.akash.skyplayer.H264
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.errors.ErrorBench.Companion.brokenAt
import dev.akash.skyplayer.errors.ErrorBench.Companion.page
import dev.akash.skyplayer.errors.ErrorBench.Companion.status
import dev.akash.skyplayer.errors.FailedLoad
import dev.akash.skyplayer.errors.first
import dev.akash.skyplayer.filmPart
import dev.akash.skyplayer.transportStream
import dev.akash.skyplayer.withoutLengths
import java.io.ByteArrayInputStream
import java.io.IOException
import java.io.InterruptedIOException
import java.net.SocketTimeoutException
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val PART_MS = 1_920L
private const val PARTS = 10

/** Within the fifth part. */
private const val IN_THE_MIDDLE_MS = 4 * PART_MS + 500

private val KEY = ByteArray(16) { (it * 17).toByte() }

private fun encrypted(bytes: ByteArray, start: ByteArray): ByteArray = Cipher.getInstance("AES/CBC/PKCS5Padding")
    .apply { init(Cipher.ENCRYPT_MODE, SecretKeySpec(KEY, "AES"), IvParameterSpec(start)) }
    .doFinal(bytes)

/** What a part begins with where the playlist doesn't say: its number (RFC 8216, 5.2). */
private fun startOf(number: Int) = ByteArray(16).also { it[15] = number.toByte() }

/** Films as HLS that say only in their first part how their pictures are read, through all of the engine's own sources. */
@RunWith(RobolectricTestRunner::class)
internal class FilmWithOneSetupTest {
    private val net = NetworkBench()
    private val bench = ErrorBench(net)

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(net).around(bench)

    private val picture get() = bench.renderers[0]
    private val sizes get() = picture.formatsRead.map { it.width }

    /** What was asked for of a film's parts, with the first and the last byte where it wasn't all of one. */
    private fun asked(name: String = "") = net.origin.asked.filter { it.url.encodedPath.endsWith(".ts") && name in it.url.encodedPath }
        .map { it.url.encodedPath.removePrefix("/") + it.headers["Range"]?.removePrefix("bytes=")?.let { range -> " $range" }.orEmpty() }

    private fun askedForHead(name: String = "") = asked(name).count { it.endsWith("0.ts 0-65535") }

    /** As most films are written: how long a picture is they don't say. */
    private fun part(number: Int, picture: ByteArray) = withoutLengths(filmPart(number * PART_MS, PART_MS, picture))

    private fun serveParts(name: String = "", picture: (Int) -> ByteArray = { if (it == 0) SMALL.whole else SMALL.bare }) {
        for (i in 0 until PARTS) net.origin.serve("/$name$i.ts", part(i, picture(i)))
    }

    private fun serveList(name: String = "", isOver: Boolean = true, start: String = "", before: (Int) -> String = { "" }) = net.origin.serve(
        "/${name}film.m3u8",
        buildString {
            append("#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:2\n$start")
            for (i in 0 until PARTS) append("${before(i)}#EXTINF:1.92,\n/$name$i.ts\n")
            if (isOver) append("#EXT-X-ENDLIST\n")
        }.encodeToByteArray(),
    )

    private fun openInTheMiddle(diskCacheBytes: Long = 0) =
        bench.open("/film.m3u8", StreamKind.HLS, startMs = IN_THE_MIDDLE_MS, diskCacheBytes = diskCacheBytes)

    /** Little is loaded ahead, so nearly every other place has to be loaded anew. */
    private fun loadLittle() {
        bench.newLoadControl = { DefaultLoadControl.Builder().setBufferDurationsMs(2_000, 2_000, 500, 500).build() }
    }

    private fun jumpTo(ms: Long) {
        val before = picture.sampleBufferReadCount
        bench.exo.seekTo(ms)
        bench.runUntil("there is a picture at $ms") { picture.sampleBufferReadCount > before + 2 && bench.exo.isPlaying }
    }

    private fun assertNothingWasSaid() {
        assertEquals(emptyList<Any>(), bench.errors)
        assertEquals(emptyList<Any>(), bench.told)
    }

    /** As without any of this: Media3 loads the film to its end for a picture that never comes, and then gives up. */
    private fun assertAsBefore(headAsked: Int) {
        val error = bench.runUntilError()
        assertEquals("Loading finished before preparation is complete.", error.first<ParserException>()?.message?.substringBefore('{')?.trim())
        assertEquals(1, asked().count { it.startsWith("${PARTS - 1}.ts") })
        assertEquals(0, picture.sampleBufferReadCount)
        assertEquals(headAsked, asked().count { it.startsWith("0.ts") })
        assertEquals(emptyList<Any>(), bench.told)
    }

    @Test
    fun `whoever goes on in its middle has the picture there`() {
        serveList()
        serveParts()
        openInTheMiddle()
        bench.runUntilReady()
        assertTrue("${bench.exo.currentPosition}", bench.exo.currentPosition in IN_THE_MIDDLE_MS..IN_THE_MIDDLE_MS + 500)
        bench.runUntilEnded()
        assertEquals(listOf(SMALL.size), sizes)
        assertTrue("${picture.sampleBufferReadCount}", picture.sampleBufferReadCount >= 5 * 30 - 1)
        assertEquals("the head comes once, when the part has shown that it needs it", "4.ts", asked()[0])
        assertEquals(1, askedForHead())
        assertEquals(1, asked().count { it.startsWith("0.ts") })
        assertNothingWasSaid()
    }

    @Test
    fun `so has whoever jumps there, and asks once for all jumps`() {
        serveList()
        serveParts()
        loadLittle()
        bench.open("/film.m3u8", StreamKind.HLS)
        bench.runUntilReady()
        assertEquals(0, askedForHead())
        jumpTo(12_000)
        jumpTo(5_000)
        jumpTo(16_000)
        assertEquals(1, askedForHead())
        bench.runUntilEnded()
        assertNothingWasSaid()
    }

    private fun serveTwoQualities() {
        net.origin.serve(
            "/film.m3u8",
            ("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=300000\n/small-film.m3u8\n" +
                "#EXT-X-STREAM-INF:BANDWIDTH=900000\n/large-film.m3u8\n").encodeToByteArray(),
        )
        for ((name, black) in listOf("small-" to SMALL, "large-" to LARGE)) {
            serveList(name)
            serveParts(name) { if (it == 0) black.whole else black.bare }
        }
    }

    private fun take(quality: Int) {
        val group = bench.exo.currentTracks.groups.first { it.type == C.TRACK_TYPE_VIDEO }.mediaTrackGroup
        val only = TrackSelectionOverride(group, quality)
        bench.exo.trackSelectionParameters = bench.exo.trackSelectionParameters.buildUpon().setOverrideForType(only).build()
    }

    @Test
    fun `each quality has its own setup, and keeps it`() {
        serveTwoQualities()
        loadLittle()
        openInTheMiddle()
        bench.runUntilReady()
        take(0)
        jumpTo(3_000)
        take(1)
        jumpTo(6_000)
        take(0)
        jumpTo(9_000)
        take(1)
        jumpTo(16_000)
        val seen = sizes.fold(emptyList<Int>()) { all, size -> if (all.lastOrNull() == size) all else all + size }
        assertEquals(listOf(SMALL.size, LARGE.size, SMALL.size, LARGE.size), seen.takeLast(4))
        assertEquals(1, askedForHead("small-"))
        assertEquals(1, askedForHead("large-"))
        assertNothingWasSaid()
    }

    /** Media3 changes it between two parts, with a new reader and what is loaded still playing. */
    @Test
    fun `a change of quality while it plays keeps the picture`() {
        serveTwoQualities()
        loadLittle()
        openInTheMiddle()
        bench.runUntilReady()
        val before = sizes.last()
        take(if (before == SMALL.size) 1 else 0)
        bench.runUntilEnded()
        assertEquals(if (before == SMALL.size) LARGE.size else SMALL.size, sizes.last())
        assertTrue("${picture.sampleBufferReadCount}", picture.sampleBufferReadCount >= 5 * 30 - 4)
        assertNothingWasSaid()
    }

    @Test
    fun `a film with its setup in every part is asked for as ever`() {
        serveList()
        serveParts { SMALL.whole }
        openInTheMiddle()
        bench.runUntilEnded()
        assertEquals((4 until PARTS).map { "$it.ts" }, asked())
        assertEquals(PARTS - 4 + 1, net.origin.asked.size)
    }

    @Test
    fun `also where its parts begin before a key picture`() {
        serveList()
        for (i in 0 until PARTS) {
            val fromMs = i * PART_MS
            net.origin.serve("/$i.ts", filmPart(fromMs, 640, HANGING) + filmPart(fromMs + 640, PART_MS - 640, SMALL.whole))
        }
        openInTheMiddle()
        bench.runUntilEnded()
        assertEquals((4 until PARTS).map { "$it.ts" }, asked())
    }

    /** From there on it goes by that one, without a look at the first. */
    @Test
    fun `a part that brings a setup of its own is read by that`() {
        serveList()
        serveParts { if (it == 0) SMALL.whole else if (it < 6) SMALL.bare else LARGE.whole }
        loadLittle()
        openInTheMiddle()
        bench.runUntilReady()
        assertEquals(listOf(SMALL.size), sizes)
        jumpTo(15_000)
        assertEquals(listOf(SMALL.size, LARGE.size), sizes)
        assertEquals(1, askedForHead())
        bench.runUntilEnded()
        assertNothingWasSaid()
    }

    /** A refusal (403) is none of these: many servers take it back a little later. It has the turns of one that is busy. */
    @Test
    fun `where nobody has the first part any more all is as before`() {
        for (answer in listOf(status(404), status(401), status(410), page())) {
            serveList()
            serveParts()
            net.origin.on("/0.ts") { answer }
            openInTheMiddle()
            assertAsBefore(headAsked = 1)
            bench.close()
            net.origin.asked.clear()
        }
    }

    @Test
    fun `and where the first part has no setup either`() {
        serveList()
        serveParts { SMALL.bare }
        openInTheMiddle()
        assertAsBefore(headAsked = 1)
    }

    /** It has its turns, as with any other part, and the film goes on meanwhile with what it has. */
    @Test
    fun `a server that is busy or refuses is asked for the head three times, each in its turn`() {
        for (code in listOf(503, 403)) {
            serveList()
            serveParts()
            val at = mutableListOf<Long>()
            net.origin.on("/0.ts") { at += System.nanoTime(); status(code) }
            openInTheMiddle()
            assertAsBefore(headAsked = 3)
            val apart = at.zipWithNext { a, b -> TimeUnit.NANOSECONDS.toMillis(b - a) }
            assertTrue("$apart", apart[0] >= 990 && apart[1] >= 1_990)
            bench.close()
            net.origin.asked.clear()
        }
    }

    @Test
    fun `one that was busy for a moment gives it after all`() {
        serveList()
        serveParts()
        var turn = 0
        net.origin.on("/0.ts") { if (turn++ == 0) status(429) else Origin.part(part(0, SMALL.whole), it).build() }
        openInTheMiddle()
        bench.runUntilEnded()
        assertTrue("from the first picture on", picture.sampleBufferReadCount >= 5 * 30 - 1)
        assertEquals(2, askedForHead())
        assertNothingWasSaid()
    }

    /** [bytes] with so much behind them that is no film that there is a rest to ask for after the head. */
    private fun long(bytes: ByteArray): ByteArray {
        val nothing = ByteArray(188) { -1 }.also { byteArrayOf(0x47, 0x1F, -1, 0x10).copyInto(it) }
        return bytes + ByteArray(1_000 * nothing.size) { nothing[it % nothing.size] }
    }

    /** Whom the outage hears of. */
    private fun hearFailures() = CopyOnWriteArrayList<FailedLoad>().also { bench.outage.onFailure = it::add }

    private fun assertRefused(name: String, times: Int, failed: List<FailedLoad>) {
        assertEquals(List(times) { net.origin.at(name) }, failed.map { it.address })
        assertTrue(failed.all { it.failure.isRefusal })
    }

    /** That is the film's own matter, with the turns that its parts have, and as if nobody had asked for a head in between. */
    @Test
    fun `a film whose part is refused after the head goes on with its picture once the server lets it in`() {
        serveList()
        serveParts()
        var turn = 0
        net.origin.on("/4.ts") { if (turn++ in 1..2) status(403) else Origin.part(long(part(4, SMALL.bare)), it).build() }
        openInTheMiddle()
        val failed = hearFailures()
        bench.runUntilEnded()
        assertRefused("/4.ts", times = 2, failed)
        assertTrue("from the first picture on", picture.sampleBufferReadCount >= 5 * 30 - 1)
        assertEquals("what was found is kept", 1, askedForHead())
        assertFalse(bench.outage.isRefused)
        assertEquals(emptyList<Any>(), bench.errors)
    }

    /** They come from the same server, and say nothing about whether it gives the film's part. */
    @Test
    fun `the bytes of a head don't end the outage of the film's part`() {
        serveList()
        serveParts()
        var heads = 0
        val first = part(0, SMALL.whole)
        net.origin.on("/0.ts") { if (heads++ == 0) brokenAt(end = 100, first, it) else Origin.part(first, it).build() }
        var turn = 0
        val wasRefused = CopyOnWriteArrayList<Boolean>()
        net.origin.on("/4.ts") {
            wasRefused += bench.outage.isRefused
            if (turn++ == 1) status(403) else Origin.part(long(part(4, SMALL.bare)), it).build()
        }
        openInTheMiddle()
        val failed = hearFailures()
        bench.runUntilEnded()
        assertRefused("/4.ts", times = 1, failed)
        assertEquals("its start, after no head, again from its start, and after the head", listOf(false, false, true, true), wasRefused)
        assertEquals(2, heads)
        assertFalse(bench.outage.isRefused)
        assertTrue("from the first picture on", picture.sampleBufferReadCount >= 5 * 30 - 1)
    }

    @Test
    fun `the app hears of it once there has been a picture`() {
        serveList()
        serveParts()
        loadLittle()
        bench.open("/film.m3u8", StreamKind.HLS)
        val failed = hearFailures()
        bench.runUntilReady()
        var turn = 0
        net.origin.on("/6.ts") { if (turn++ == 1) status(403) else Origin.part(long(part(6, SMALL.bare)), it).build() }
        jumpTo(12_000)
        assertRefused("/6.ts", times = 1, failed)
        assertEquals(listOf("refused"), bench.told)
        bench.runUntilEnded()
        assertEquals(1, askedForHead())
        assertEquals(emptyList<Any>(), bench.errors)
    }

    /** From its fourth number on, so the first part's own start differs from all others'. */
    private fun serveEncrypted(keyLine: (Int) -> String) {
        serveList(start = "#EXT-X-MEDIA-SEQUENCE:3\n", before = keyLine)
        for (i in 0 until PARTS) {
            net.origin.serve("/$i.ts", encrypted(part(i, if (i == 0) SMALL.whole else SMALL.bare), startOf(i + 3)))
        }
        for (name in listOf("/key", "/other")) net.origin.serve(name, KEY)
    }

    @Test
    fun `an encrypted film has it too, with the key that is there`() {
        serveEncrypted { if (it == 0) "#EXT-X-KEY:METHOD=AES-128,URI=\"/key\"\n" else "" }
        openInTheMiddle()
        bench.runUntilEnded()
        assertEquals(listOf(SMALL.size), sizes)
        assertTrue("${picture.sampleBufferReadCount}", picture.sampleBufferReadCount >= 5 * 30 - 1)
        assertEquals(1, askedForHead())
        assertEquals(1, net.origin.askedFor("/key").size)
        assertNothingWasSaid()
    }

    @Test
    fun `but not where its first part has another key, which nobody asks for`() {
        serveEncrypted { if (it == 0 || it == 2) "#EXT-X-KEY:METHOD=AES-128,URI=\"${if (it == 0) "/other" else "/key"}\"\n" else "" }
        openInTheMiddle()
        assertAsBefore(headAsked = 0)
        assertEquals(0, net.origin.askedFor("/other").size)
    }

    /** What lies before it may be another film. The first part behind it is asked, and has none here. */
    @Test
    fun `nor by what comes before a break in the times`() {
        serveList(before = { if (it == 2) "#EXT-X-DISCONTINUITY\n" else "" })
        serveParts()
        openInTheMiddle()
        assertAsBefore(headAsked = 0)
        assertEquals(listOf("2.ts 0-65535"), asked("2.ts"))
    }

    @Test
    fun `behind an intro the film goes by its own first part`() {
        serveList(before = { if (it == 2) "#EXT-X-DISCONTINUITY\n" else "" })
        serveParts { if (it < 2) LARGE.whole else if (it == 2) SMALL.whole else SMALL.bare }
        openInTheMiddle()
        bench.runUntilEnded()
        assertEquals(listOf(SMALL.size), sizes)
        assertTrue("${picture.sampleBufferReadCount}", picture.sampleBufferReadCount >= 5 * 30 - 1)
        assertEquals(listOf("2.ts 0-65535"), asked("2.ts"))
        assertEquals(emptyList<String>(), asked("0.ts"))
        assertNothingWasSaid()
    }

    @Test
    fun `also behind one that no break is marked after`() {
        val names = List(PARTS) { if (it < 2) "/intro/$it.ts" else "/$it.ts" }
        names.forEachIndexed { i, name -> net.origin.serve(name, part(i, if (i < 2) LARGE.whole else if (i == 2) SMALL.whole else SMALL.bare)) }
        val lines = names.joinToString("") { "#EXTINF:1.92,\n$it\n" }
        net.origin.serve("/film.m3u8", "#EXTM3U\n#EXT-X-TARGETDURATION:2\n$lines#EXT-X-ENDLIST\n".encodeToByteArray())
        openInTheMiddle()
        bench.runUntilEnded()
        assertEquals(listOf(SMALL.size), sizes)
        assertEquals(listOf("2.ts 0-65535"), asked("2.ts"))
        assertEquals(emptyList<String>(), asked("intro"))
        assertNothingWasSaid()
    }

    /** One that is still being written may let go of its first part at any time. */
    @Test
    fun `nor in a list without its end`() {
        serveList(isOver = false)
        serveParts()
        openInTheMiddle()
        bench.runUntil("its parts are loaded") { asked().any { it.startsWith("${PARTS - 1}.ts") } }
        bench.runFor(3_000)
        assertFalse(bench.exo.isPlaying)
        assertEquals(0, asked().count { it.startsWith("0.ts") })
    }

    @Test
    fun `nor where the list names a setup of another kind for its parts`() {
        serveList(start = "#EXT-X-MAP:URI=\"/map.ts\"\n")
        serveParts()
        net.origin.serve("/map.ts", transportStream(0, 0, H264 to ByteArray(0)))
        openInTheMiddle()
        assertAsBefore(headAsked = 0)
    }

    /** One file, whose parts the list tells by their bytes. */
    @Test
    fun `where all parts lie in one file, the head is that of the first`() {
        val parts = (0 until PARTS).map { part(it, if (it == 0) SMALL.whole else SMALL.bare) }
        val front = 1_000
        val places = parts.runningFold(front) { at, bytes -> at + bytes.size }
        net.origin.serve("/all.ts", parts.fold(ByteArray(front)) { all, bytes -> all + bytes })
        net.origin.serve(
            "/film.m3u8",
            buildString {
                append("#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:2\n")
                parts.forEachIndexed { i, bytes -> append("#EXTINF:1.92,\n#EXT-X-BYTERANGE:${bytes.size}@${places[i]}\n/all.ts\n") }
                append("#EXT-X-ENDLIST\n")
            }.encodeToByteArray(),
        )
        openInTheMiddle()
        bench.runUntilEnded()
        assertEquals(listOf(SMALL.size), sizes)
        val head = "$front-${front + minOf(1 shl 16, parts[0].size) - 1}"
        assertEquals(1, asked().count { it == "all.ts $head" })
        assertNothingWasSaid()
    }

    /** What was there already comes from the disk. */
    @Test
    fun `a film that has begun at its start is asked for nothing more, where the disk keeps it`() {
        serveList()
        serveParts()
        loadLittle()
        bench.open("/film.m3u8", StreamKind.HLS, diskCacheBytes = 10_000_000)
        bench.runUntilReady()
        jumpTo(12_000)
        assertEquals(listOf("0.ts"), asked().filter { it.startsWith("0.ts") })
    }

    @Test
    fun `a jump while the head is on its way ends that, and the film plays there`() {
        serveList()
        serveParts()
        loadLittle()
        val mayAnswer = CountDownLatch(1)
        val at = CopyOnWriteArrayList<Long>()
        net.origin.on("/0.ts") {
            if (it.headers["Range"] != null) at += System.nanoTime()
            if (it.headers["Range"] != null && at.size == 1) mayAnswer.await(30, TimeUnit.SECONDS)
            Origin.part(part(0, SMALL.whole), it).build()
        }
        bench.open("/film.m3u8", StreamKind.HLS)
        bench.runUntilReady()
        bench.exo.seekTo(12_000)
        bench.runUntil("the head is asked for") { at.size == 1 }
        jumpTo(6_000)
        // A server that is silent is let go of after fifteen seconds.
        assertTrue("$at", at[1] - at[0] < TimeUnit.SECONDS.toNanos(12))
        mayAnswer.countDown()
        bench.runUntilEnded()
        assertEquals(2, askedForHead())
        assertNothingWasSaid()
    }

    /** The engine takes another player after some errors. What is known of the film stays. */
    @Test
    fun `another player of the same film goes by the setup that is there`() {
        serveList()
        serveParts()
        openInTheMiddle()
        bench.runUntilReady()
        bench.exo.release()
        bench.build(startMs = 15_000)
        bench.runUntilReady()
        assertEquals(1, askedForHead())
    }

    /** The head is asked for as the film's parts are. */
    @Test
    fun `with the headers of the film`() {
        serveList()
        serveParts()
        openInTheMiddle()
        bench.runUntilReady()
        val (part, head) = listOf("/4.ts", "/0.ts").map { net.origin.askedFor(it).first().headers }
        val apart = setOf("Range")
        assertEquals(part.filter { it.first !in apart }, head.filter { it.first !in apart })
    }
}

/** What goes over the wire for it, and when. */
@RunWith(RobolectricTestRunner::class)
internal class FirstPartsTest {
    private val log = mutableListOf<String>()
    private val forgotten = mutableListOf<Uri>()

    /** What the server says to who asks for the head, in turn. The last one goes on. */
    private var heads: List<() -> ByteArray> = listOf { first }
    private val first = filmPart(0, PART_MS, SMALL.whole)
    private val fifth = filmPart(4 * PART_MS, PART_MS, SMALL.bare)
    private var film: () -> ByteArray = { fifth }

    private var nowMs = 0L
    private var readTakesMs = 0L

    /** How long the server takes until it answers. */
    private var openTakesMs = 0L

    private var parts = FirstParts(forgotten::add, pause = { log += "waits $it" }, nowMs = { nowMs })

    private fun nextHead(): ByteArray {
        val answer = heads.first()
        if (heads.size > 1) heads = heads.drop(1)
        return answer()
    }

    /** One way to the server, which tells what is done with it. */
    private inner class Way : DataSource {
        private var isOpen = false
        private var bytes = ByteArray(0)
        private var at = 0
        private var uri: Uri? = null

        override fun addTransferListener(transferListener: TransferListener) = Unit

        override fun open(dataSpec: DataSpec): Long {
            check(!isOpen) { "Two at once" }
            isOpen = true
            uri = dataSpec.uri
            val name = dataSpec.uri.lastPathSegment.orEmpty()
            log += "$name ${dataSpec.position}" + if (dataSpec.length < 0) "" else "+${dataSpec.length}"
            nowMs += openTakesMs
            val all = if (name == "0.ts") nextHead() else film()
            bytes = all.copyOfRange(dataSpec.position.toInt(), all.size)
            if (dataSpec.length >= 0) bytes = bytes.copyOf(minOf(bytes.size, dataSpec.length.toInt()))
            at = 0
            return dataSpec.length
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            check(isOpen)
            nowMs += readTakesMs
            if (at == bytes.size) return C.RESULT_END_OF_INPUT
            val count = minOf(length, bytes.size - at, 1_000)
            bytes.copyInto(buffer, offset, at, at + count)
            at += count
            return count
        }

        override fun getUri() = uri

        override fun close() {
            if (isOpen) log += "closed"
            isOpen = false
        }
    }

    private fun list(vararg lines: String) = parts.over(DefaultHlsPlaylistParserFactory()).createPlaylistParser().parse(
        Uri.parse("http://films.test/list.m3u8"),
        ByteArrayInputStream(lines.joinToString("\n", "#EXTM3U\n#EXT-X-TARGETDURATION:2\n", "\n#EXT-X-ENDLIST\n").encodeToByteArray()),
    )

    private fun listFilm() = list(*(0..5).flatMap { listOf("#EXTINF:2,", "$it.ts") }.toTypedArray())

    private val source by lazy { parts.over(Role.MEDIA, DataSource.Factory { Way() }).createDataSource() }

    private fun open(name: String = "4.ts", place: Long = 0) =
        source.open(DataSpec.Builder().setUri("http://films.test/$name").setPosition(place).build())

    private fun readOn(count: Int): ByteArray {
        val bytes = ByteArray(count)
        var size = 0
        while (size < count) size += source.read(bytes, size, count - size).also { check(it > 0) }
        return bytes
    }

    private fun way() = parts.over(Role.MEDIA, DataSource.Factory { Way() }).createDataSource()

    private fun DataSource.openFifth() = open(DataSpec(Uri.parse("http://films.test/4.ts")))

    /** A server that doesn't answer is let go of after a quarter of a minute. */
    private fun silent(): Nothing {
        nowMs += 15_000
        throw HttpDataSourceException.createForIOException(SocketTimeoutException(), DataSpec(Uri.EMPTY), HttpDataSourceException.TYPE_OPEN)
    }

    private fun refused(code: Int, retryAfter: String? = null): Nothing {
        val headers = if (retryAfter == null) emptyMap() else mapOf("Retry-After" to listOf(retryAfter))
        throw InvalidResponseCodeException(code, null, null, headers, DataSpec(Uri.EMPTY), ByteArray(0))
    }

    private fun assertGoesOn(from: Int) =
        assertArrayEquals(fifth.copyOfRange(from, from + 5_000), readOn(5_000))

    @Test
    fun `the film's way leaves its part, reads the head, and goes on where it was`() {
        listFilm()
        open()
        readOn(3_000)
        assertArrayEquals(SMALL.setup, parts.setup())
        assertEquals(listOf("4.ts 0", "closed", "0.ts 0+65536", "closed"), log)
        assertGoesOn(from = 3_000)
        assertEquals("4.ts 3000", log.last())
        source.close()
        assertEquals("closed", log.last())

        log.clear()
        open("5.ts")
        assertArrayEquals("it is kept", SMALL.setup, parts.setup())
        assertEquals(listOf("5.ts 0"), log)
    }

    /** As where a load is tried again: it begins in the middle of a part. */
    @Test
    fun `also where the part was begun in its middle`() {
        listFilm()
        open(place = 2_000)
        readOn(1_000)
        assertArrayEquals(SMALL.setup, parts.setup())
        assertGoesOn(from = 3_000)
        assertEquals("4.ts 3000", log.last())
    }

    @Test
    fun `nothing more is asked for where the part has come to its end`() {
        list("#EXTINF:2,", "0.ts", "#EXTINF:2,", "#EXT-X-BYTERANGE:3000@0", "4.ts")
        source.open(DataSpec.Builder().setUri("http://films.test/4.ts").setLength(3_000).build())
        readOn(3_000)
        assertArrayEquals(SMALL.setup, parts.setup())
        assertEquals(C.RESULT_END_OF_INPUT, source.read(ByteArray(10), 0, 10))
        assertEquals("closed", log.last())
    }

    @Test
    fun `no more of the head is read than it takes`() {
        listFilm()
        heads = listOf { first + ByteArray(1_000_000) }
        var read = 0
        val counting = parts.over(
            Role.MEDIA,
            DataSource.Factory {
                object : DataSource by Way() {
                    private val way = Way()
                    private var isHead = false

                    override fun open(dataSpec: DataSpec) = way.open(dataSpec).also { isHead = "0.ts" in "${dataSpec.uri}" }

                    override fun read(buffer: ByteArray, offset: Int, length: Int) =
                        way.read(buffer, offset, length).also { if (isHead) read += it }

                    override fun close() = way.close()
                }
            },
        ).createDataSource()
        counting.open(DataSpec(Uri.parse("http://films.test/4.ts")))
        assertArrayEquals(SMALL.setup, parts.setup())
        assertTrue("$read", read <= 10_000)
    }

    @Test
    fun `none is asked for by the first part itself, by one of another film, or by nobody`() {
        listFilm()
        assertNull(parts.setup())
        open("0.ts")
        assertNull(parts.setup())
        source.close()
        open("7.ts")
        assertNull(parts.setup())
        source.close()
        assertNull(parts.setup())
        assertFalse(log.any { it.startsWith("0.ts 0+") })
    }

    /** Two qualities with parts in common and another first one each: nobody knows whose it is. */
    @Test
    fun `none where two lists have the part, and don't begin alike`() {
        listFilm()
        val other = parts.over(DefaultHlsPlaylistParserFactory())
        val text = "#EXTM3U\n#EXT-X-TARGETDURATION:2\n#EXTINF:2,\nother.ts\n#EXTINF:2,\n4.ts\n#EXT-X-ENDLIST\n"
        other.createPlaylistParser(HlsMultivariantPlaylist.EMPTY, null)
            .parse(Uri.parse("http://films.test/other.m3u8"), ByteArrayInputStream(text.encodeToByteArray()))
        open()
        assertNull(parts.setup())
        assertEquals(listOf("4.ts 0"), log)
    }

    @Test
    fun `a server that is busy is left alone for its turn, with nothing open meanwhile`() {
        listFilm()
        heads = listOf { refused(503) }
        open()
        readOn(3_000)
        assertNull(parts.setup())
        val ask = listOf("0.ts 0+65536", "closed")
        val expected = listOf("4.ts 0", "closed") + ask + "waits 1000" + ask + "waits 2000" + ask + "waits 4000" + "4.ts 3000"
        assertEquals(expected, log)
        assertGoesOn(from = 3_000)
        log.clear()
        assertNull("it isn't asked again and again", parts.setup())
        assertEquals(emptyList<String>(), log)
    }

    /** As on the film's own parts: many let in again a little later whom they had refused. */
    @Test
    fun `one that refuses has the same turns`() {
        listFilm()
        heads = listOf({ refused(403) }, { refused(403) }, { first })
        open()
        assertArrayEquals(SMALL.setup, parts.setup())
        assertEquals(listOf("waits 1000", "waits 2000"), log.filter { it.startsWith("waits") })

        parts = FirstParts(forgotten::add, pause = { log += "waits $it" }, nowMs = { nowMs })
        listFilm()
        heads = listOf { refused(403) }
        val way = way()
        way.openFifth()
        log.clear()
        repeat(3) { assertNull(parts.setup()) }
        assertEquals(listOf("waits 1000", "waits 2000", "waits 4000"), log.filter { it.startsWith("waits") })
        assertEquals("4.ts 0", log.last())
    }

    /** A loading thread that waits for longer holds up the sound too, and the app hears of nothing meanwhile. */
    @Test
    fun `it is left alone for as long as it says, and the film goes on where that is long`() {
        for ((said, restMs) in listOf("0" to 1_000L, "5" to 5_000L, "6" to 6_000L, "20" to 20_000L, "300" to 30_000L)) {
            parts = FirstParts(forgotten::add, pause = { log += "waits $it" }, nowMs = { nowMs })
            listFilm()
            heads = listOf({ refused(429, said) }, { first })
            log.clear()
            val way = way()
            way.openFifth()
            val ask = listOf("0.ts 0+65536", "closed")
            val asked = listOf("4.ts 0", "closed") + ask
            if (restMs <= 5_000) {
                assertArrayEquals(said, SMALL.setup, parts.setup())
                assertEquals(asked + "waits $restMs" + ask, log)
            } else {
                assertNull(said, parts.setup())
                assertEquals(asked + "4.ts 0", log)
                nowMs += restMs - 1
                assertNull(said, parts.setup())
                assertEquals("the film's part stays open", asked + "4.ts 0", log)
                nowMs++
                assertArrayEquals(said, SMALL.setup, parts.setup())
            }
            way.close()
        }
    }

    /** Each piece comes in time, and all of them never would. */
    @Test
    fun `a head that comes drop by drop holds up the film for a quarter of a minute at most`() {
        listFilm()
        heads = listOf({ filmPart(0, 6_400, HANGING) + first }, { first })
        open()
        readTakesMs = 2_000
        assertNull(parts.setup())
        assertTrue("$nowMs", nowMs in 15_000..17_000)
        readTakesMs = 0
        assertGoesOn(from = 0)
        assertNull(parts.setup())
        assertEquals(listOf("4.ts 0", "closed", "0.ts 0+65536", "closed", "4.ts 0"), log)
        nowMs += 30_000
        assertArrayEquals("it isn't one without a setup", SMALL.setup, parts.setup())
    }

    /** Until then it is the connection's time that runs. */
    @Test
    fun `that time begins with the answer`() {
        listFilm()
        open()
        openTakesMs = 14_000
        readTakesMs = 1_000
        assertArrayEquals(SMALL.setup, parts.setup())
        assertTrue("$nowMs", nowMs > 16_000)
    }

    @Test
    fun `a server that is silent is asked three times, half a minute apart, and nobody waits for that`() {
        listFilm()
        heads = listOf { silent() }
        open()
        repeat(3) {
            log.clear()
            assertNull(parts.setup())
            assertEquals(listOf("closed", "0.ts 0+65536", "closed", "4.ts 0"), log)
            nowMs += 29_999
            assertNull(parts.setup())
            assertEquals(4, log.size)
            nowMs++
        }
        log.clear()
        assertNull("that was the last", parts.setup())
        assertEquals(emptyList<String>(), log)
    }

    /** Where the film's own part finds no server either, it wasn't slow, and its next try may have the head at once. */
    @Test
    fun `half a minute isn't waited for where there was no connection`() {
        for ((answer, isThere) in listOf<Pair<() -> Nothing, Boolean>>({ throw brokenConnection() } to true, { refused(403) } to false)) {
            parts = FirstParts(forgotten::add, pause = { log += "waits $it" }, nowMs = { nowMs })
            listFilm()
            heads = listOf({ silent() }, { first })
            val way = way()
            way.openFifth()
            film = answer
            assertThrows(IOException::class.java) { parts.setup() }
            way.close()
            film = { fifth }
            way.openFifth()
            assertEquals(isThere, parts.setup() != null)
            way.close()
        }
    }

    /** 403 is none of these any more: see `one that refuses has the same turns`. */
    @Test
    fun `what is refused for good is asked for once`() {
        for (code in listOf(401, 404, 410)) {
            parts = FirstParts(forgotten::add, pause = { log += "waits $it" })
            listFilm()
            heads = listOf { refused(code) }
            val way = parts.over(Role.MEDIA, DataSource.Factory { Way() }).createDataSource()
            log.clear()
            repeat(3) {
                way.open(DataSpec(Uri.parse("http://films.test/4.ts")))
                assertNull(parts.setup())
                way.close()
            }
            assertEquals("$code", 1, log.count { it.startsWith("0.ts") })
            assertFalse("$log", log.any { it.startsWith("waits") })
        }
    }

    /** Whether the way is broken shows with the film's own part, and goes by the film's own rules. */
    @Test
    fun `a connection that breaks sends the film on first, and what breaks there counts as the film's`() {
        listFilm()
        heads = listOf({ throw brokenConnection() }, { throw brokenConnection() }, { throw brokenConnection() }, { first })
        open()
        repeat(2) {
            assertNull(parts.setup())
            assertEquals(listOf("0.ts 0+65536", "closed", "4.ts 0"), log.takeLast(3))
        }
        film = { throw brokenConnection() }
        assertThrows(IOException::class.java) { parts.setup() }
        source.close()
        film = { fifth }
        open()
        assertArrayEquals("the outage is over, and it has all its tries again", SMALL.setup, parts.setup())
        assertFalse("$log", log.any { it.startsWith("waits") })
    }

    /** Each time that the film's part has come, the head breaks off, and then the film's part does. */
    @Test
    fun `a host that drops every second connection is asked for the head four times in all`() {
        listFilm()
        heads = listOf { throw brokenConnection() }
        var opened = 0
        film = { if (opened++ % 2 == 1) throw brokenConnection() else fifth }
        repeat(20) {
            runCatching {
                open()
                parts.setup()
            }
            source.close()
        }
        assertEquals(1 + 3, log.count { it.startsWith("0.ts") })
    }

    /**
     * How long a loading thread rests for a head and how long it waits for one in all, and the most of both at once, when a
     * film has a picture every two seconds that needs it. With [isCutOff] the film's part doesn't come after the third try.
     */
    private fun held(answers: List<() -> ByteArray>, isCutOff: Boolean = false): List<Long> {
        var restedMs = 0L
        var waitedMs = 0L
        var mostMs = 0L
        parts = FirstParts(forgotten::add, pause = { restedMs += it; nowMs += it }, nowMs = { nowMs })
        listFilm()
        val oneMore: () -> ByteArray = { error("It is asked for once more") }
        heads = answers + oneMore
        film = { if (isCutOff && heads.size == answers.size + 1 - 3) refused(403) else fifth }
        val way = way()
        way.openFifth()
        repeat(100) {
            val fromMs = nowMs
            try {
                assertNull(parts.setup())
            } catch (_: InvalidResponseCodeException) {
                way.close()
                film = { fifth }
                way.openFifth()
            }
            waitedMs += nowMs - fromMs
            mostMs = maxOf(mostMs, nowMs - fromMs)
            nowMs += 2_000
        }
        way.close()
        assertEquals("each answer has come", 1, heads.size)
        return listOf(restedMs, waitedMs - restedMs, mostMs)
    }

    /** The app gives a film 25 s until its first picture. */
    @Test
    fun `what a head may cost the film has a number`() {
        val busy = List<() -> ByteArray>(3) { { refused(503) } }
        val busyForLong = List<() -> ByteArray>(3) { { refused(429, "5") } }
        val silent = List<() -> ByteArray>(3) { { silent() } }
        assertEquals("busy", listOf(7_000L, 0L, 7_000L), held(busy))
        assertEquals("as long as is waited for", listOf(15_000L, 0L, 15_000L), held(busyForLong))
        assertEquals("silent", listOf(0L, 45_000L, 15_000L), held(silent))
        assertEquals("both, with the film's part refused between", listOf(7_000L, 45_000L, 15_000L), held(busy + silent, isCutOff = true))
        assertEquals("the longest rest of all", listOf(30_000L, 0L, 15_000L), held(busyForLong + busyForLong, isCutOff = true))
    }

    /** An intro, the film with a number of its own behind it, and what comes last. */
    private fun listWithIntro() = list(
        "#EXT-X-MEDIA-SEQUENCE:7", "#EXT-X-KEY:METHOD=AES-128,URI=\"other\"", "#EXTINF:2,", "intro.ts", "#EXTINF:2,", "more.ts",
        "#EXT-X-DISCONTINUITY", "#EXT-X-KEY:METHOD=AES-128,URI=\"key\"", "#EXTINF:2,", "#EXT-X-BYTERANGE:40000@1000", "0.ts",
        "#EXTINF:2,", "4.ts", "#EXT-X-DISCONTINUITY", "#EXTINF:2,", "last.ts",
    )

    @Test
    fun `the first part is that behind the last break, with its own key, number and place`() {
        listWithIntro()
        heads = listOf { ByteArray(1_000) + encrypted(first, startOf(9)) }
        loadKey("key")
        loadKey("other", bytes = ByteArray(16))
        open()
        assertArrayEquals(SMALL.setup, parts.setup())
        assertEquals(listOf("4.ts 0", "closed", "0.ts 1000+40000", "closed"), log)
    }

    @Test
    fun `and one that is itself the first behind a break asks nobody`() {
        listWithIntro()
        loadKey("key")
        loadKey("other", bytes = ByteArray(16))
        for ((name, place) in listOf("intro.ts" to 0L, "0.ts" to 1_000L, "last.ts" to 0L)) {
            heads = listOf { ByteArray(41_000) }
            log.clear()
            open(name, place)
            assertNull(parts.setup())
            assertEquals(listOf("$name $place"), log)
            source.close()
        }
    }

    /** The parts [names], and what else a list has between them, in a film of its own. */
    private fun begin(vararg names: String) {
        parts = FirstParts(forgotten::add, pause = null, nowMs = { nowMs })
        list(*names.flatMap { if (it[0] == '#') listOf(it) else listOf("#EXTINF:2,", it) }.toTypedArray())
    }

    /** Which heads the part [name] asks for, that has no setup, and whether it gets one. Only 0.ts has one. */
    private fun headsFor(name: String = "4.ts", getsIt: Boolean = true): List<String> {
        log.clear()
        val way = way()
        way.open(DataSpec(Uri.parse("http://films.test/$name")))
        val setup = parts.setup()
        way.close()
        assertArrayEquals("$log", if (getsIt) SMALL.setup else null, setup)
        return log.filter { it != "closed" }.drop(1).map { it.substringBefore(' ') }
    }

    @Test
    fun `an intro is told from the film where no break is marked`() {
        for (intro in listOf("http://other.test/9.ts", "intro/9.ts", "intro-9.ts?of=0.ts")) {
            begin(intro, intro.replace('9', '8'), "0.ts", "1.ts", "4.ts")
            assertEquals(intro, listOf("0.ts"), headsFor())
        }
        // All of the parts have one address, but for what is asked of it.
        begin("9.ts?of=intro/9", "8.ts?of=intro/8", "0.ts?of=film/0", "1.ts?of=film/1", "4.ts?of=film/4")
        assertEquals(listOf("0.ts"), headsFor("4.ts?of=film/4"))
        // All that tells this one is that it is in the clear.
        begin("9.ts", "8.ts", "#EXT-X-KEY:METHOD=AES-128,URI=\"key\"", "0.ts", "4.ts")
        heads = listOf { encrypted(first, startOf(2)) }
        loadKey("key")
        assertEquals(listOf("0.ts"), headsFor())
    }

    @Test
    fun `an advertisement in the middle doesn't come between a film and its first part`() {
        begin("0.ts", "1.ts", "ads/7.ts", "ads/8.ts", "4.ts")
        assertEquals(listOf("0.ts"), headsFor())
        // The other goes by its own. There is none here, so it gets the one that is known, as ever.
        assertEquals(listOf("7.ts"), headsFor("ads/8.ts"))
    }

    /** One film from two servers in turn. */
    @Test
    fun `where the first of its kind has no setup, that of the first of all counts`() {
        begin("http://other.test/0.ts", "1.ts", "http://other.test/2.ts", "3.ts", "4.ts")
        assertEquals(listOf("1.ts", "0.ts"), headsFor())
        assertEquals("both are known now", emptyList<String>(), headsFor("3.ts"))
    }

    @Test
    fun `but not where that one can't be had now`() {
        begin("intro/9.ts", "0.ts", "4.ts")
        heads = listOf({ refused(503) }, { first })
        assertEquals(listOf("0.ts"), headsFor(getsIt = false))
        assertEquals("nobody holds up a load here, so there is one try", emptyList<String>(), headsFor(getsIt = false))
    }

    /** A film that moves to another folder in its middle. */
    @Test
    fun `where that one is gone for good, the first of all counts again`() {
        for (code in listOf(404, 410)) {
            begin("1.ts", "2.ts", "new/0.ts", "new/3.ts", "new/4.ts")
            film = { first }
            heads = listOf { refused(code) }
            assertEquals("$code", listOf("0.ts", "1.ts"), headsFor("new/4.ts"))
            assertEquals("$code", emptyList<String>(), headsFor("new/3.ts"))
        }
    }

    /** Its server says that all is well, and sends some words. */
    @Test
    fun `but not that of an intro where what comes in place of the film's is no stream`() {
        for (answer in listOf("", "Too many requests", "{\"error\": \"busy\"}".repeat(1_000))) {
            forgotten.clear()
            begin("intro/1.ts", "0.ts", "4.ts")
            film = { first }
            heads = listOf { answer.encodeToByteArray() }
            assertEquals(answer.take(20), listOf("0.ts"), headsFor(getsIt = false))
            assertEquals(answer.take(20), emptyList<String>(), headsFor(getsIt = false))
            assertEquals("the disk doesn't keep it", listOf("http://films.test/0.ts"), forgotten.map { "$it" })
        }
    }

    /** One film from two servers in turn. */
    @Test
    fun `one part waits for one of them, and the next part for the other`() {
        begin("http://other.test/0.ts", "1.ts", "http://other.test/2.ts", "3.ts", "4.ts")
        openTakesMs = 7_000
        assertEquals(listOf("1.ts"), headsFor(getsIt = false))
        assertEquals(listOf("0.ts"), headsFor("3.ts"))
    }

    /** A film whose beginning is in the clear, and whose keys change. */
    @Test
    fun `the first of all counts as well where nobody has the key of the other`() {
        begin(
            "0.ts", "1.ts", "#EXT-X-KEY:METHOD=AES-128,URI=\"old\"", "2.ts",
            "#EXT-X-KEY:METHOD=AES-128,URI=\"key\"", "3.ts", "4.ts",
        )
        loadKey("key")
        assertEquals(listOf("0.ts"), headsFor())
    }

    @Test
    fun `names and places that are new with each part say nothing`() {
        begin("0.ts", "x1.ts", "y.ts", "z.ts", "v.ts", "w.ts", "x2.ts")
        assertEquals("names", listOf("0.ts"), headsFor("x2.ts"))
        begin("a/0.ts", "b/1.ts", "c/2.ts", "d/3.ts", "e/5.ts", "b/4.ts")
        assertEquals("places", listOf("0.ts"), headsFor("b/4.ts"))
    }

    /** Of the setup that the list names, too, only what stands at that part counts. */
    @Test
    fun `none where the first behind the break has a setup in the list`() {
        list("#EXTINF:2,", "intro.ts", "#EXT-X-DISCONTINUITY", "#EXT-X-MAP:URI=\"map.ts\"", "#EXTINF:2,", "0.ts", "#EXTINF:2,", "4.ts")
        open()
        assertNull(parts.setup())
        assertEquals(listOf("4.ts 0"), log)
    }

    @Test
    fun `where nobody holds up a load there is one try`() {
        parts = FirstParts(forgotten::add, pause = null)
        listFilm()
        heads = listOf({ refused(503) }, { first })
        open()
        repeat(3) { assertNull(parts.setup()) }
        assertEquals(1, log.count { it.startsWith("0.ts") })
    }

    @Test
    fun `whoever lets go of the load ends it at once, and the next one asks anew`() {
        listFilm()
        heads = listOf({ throw InterruptedIOException() }, { first })
        open()
        assertThrows(InterruptedIOException::class.java) { parts.setup() }
        source.close()
        assertEquals(listOf("4.ts 0", "closed", "0.ts 0+65536", "closed"), log)
        open()
        assertArrayEquals(SMALL.setup, parts.setup())

        parts = FirstParts(forgotten::add, pause = { throw InterruptedException() })
        listFilm()
        heads = listOf { refused(503) }
        val way = parts.over(Role.MEDIA, DataSource.Factory { Way() }).createDataSource()
        way.open(DataSpec(Uri.parse("http://films.test/4.ts")))
        assertThrows("in the wait too", InterruptedIOException::class.java) { parts.setup() }
    }

    @Test
    fun `also in the middle of the head`() {
        listFilm()
        open()
        Thread.currentThread().interrupt()
        assertThrows(InterruptedIOException::class.java) { parts.setup() }
        assertFalse("it is told once", Thread.interrupted())
        assertEquals("closed", log.last())
    }

    /** The disk cache would have it for the first part until the app is started again. */
    @Test
    fun `a page in place of the head is forgotten`() {
        listFilm()
        heads = listOf { throw PageInstead() }
        open()
        assertNull(parts.setup())
        assertEquals(listOf("http://films.test/0.ts"), forgotten.map { "$it" })
    }

    // Encrypted ones.

    private fun loadKey(name: String, bytes: ByteArray = KEY) {
        film = { bytes }
        val keys = parts.over(Role.KEY, DataSource.Factory { Way() }).createDataSource()
        keys.open(DataSpec(Uri.parse("http://films.test/$name")))
        val buffer = ByteArray(100)
        while (keys.read(buffer, 0, 100) != C.RESULT_END_OF_INPUT) Unit
        keys.close()
        film = { fifth }
        log.clear()
    }

    private fun listEncrypted(says: String, thenSays: String? = null) = list(
        "#EXT-X-MEDIA-SEQUENCE:7", "#EXT-X-KEY:$says", "#EXTINF:2,", "0.ts",
        *listOfNotNull(thenSays?.let { "#EXT-X-KEY:$it" }).toTypedArray(), "#EXTINF:2,", "4.ts",
    )

    @Test
    fun `the head is decrypted by the number of the first part, or by what the list says`() {
        val start = ByteArray(16) { (200 - it).toByte() }
        val inHex = start.joinToString("") { "%02x".format(it) }
        for ((says, itsStart) in listOf("" to startOf(7), ",IV=0x$inHex" to start, ",IV=0X000000000000000000000000000000FF" to startOf(255))) {
            parts = FirstParts(forgotten::add, pause = null)
            listEncrypted("METHOD=AES-128,URI=\"key\"$says")
            heads = listOf { encrypted(first, itsStart) }
            loadKey("key")
            val way = parts.over(Role.MEDIA, DataSource.Factory { Way() }).createDataSource()
            way.open(DataSpec(Uri.parse("http://films.test/4.ts")))
            assertArrayEquals(says, SMALL.setup, parts.setup())
        }
    }

    @Test
    fun `without its key it isn't asked for, and once that is there it is`() {
        listEncrypted("METHOD=AES-128,URI=\"key\"", thenSays = "METHOD=NONE")
        heads = listOf { encrypted(first, startOf(7)) }
        loadKey("other")
        loadKey("key", bytes = ByteArray(700))
        open()
        assertNull(parts.setup())
        assertEquals(listOf("4.ts 0"), log)
        loadKey("key")
        assertArrayEquals(SMALL.setup, parts.setup())
    }

    @Test
    fun `none where another way to encrypt is named`() {
        listEncrypted("METHOD=SAMPLE-AES,URI=\"skd://a\",KEYFORMAT=\"com.apple.streamingkeydelivery\",KEYFORMATVERSIONS=\"1\"")
        open()
        assertNull(parts.setup())
        listEncrypted(
            "METHOD=SAMPLE-AES-CTR,URI=\"data:text/plain;base64,AAAA\",KEYFORMAT=\"urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed\"",
        )
        assertNull(parts.setup())
        assertEquals(listOf("4.ts 0"), log)
    }
}
