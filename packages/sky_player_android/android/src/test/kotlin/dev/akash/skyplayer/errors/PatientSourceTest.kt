package dev.akash.skyplayer.errors

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource.HttpDataSourceException
import androidx.media3.datasource.TransferListener
import dev.akash.skyplayer.net.AnotherFile
import dev.akash.skyplayer.net.HungUp
import dev.akash.skyplayer.net.PackInstead
import dev.akash.skyplayer.net.PageInstead
import dev.akash.skyplayer.net.Spare
import dev.akash.skyplayer.net.brokenConnection
import java.io.IOException
import java.io.InterruptedIOException
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val HOUR = 3_600_000L
private const val TURN_MS = 200L

@RunWith(RobolectricTestRunner::class)
internal class PatientSourceTest {
    private val done = CopyOnWriteArrayList<String>()
    private val openedNs = CopyOnWriteArrayList<Long>()
    private val refusals = ArrayDeque<IOException?>()
    private var bytes = ByteArray(2_000)

    /** Where each of the next connections breaks, and what the headers of each answer are, by where it begins. */
    private val breaks = ArrayDeque<Int>()

    /** At which of them the server lets go without a word, as at a film's end. */
    private var closesAt = -1
    private var headers: (place: Int) -> Map<String, List<String>> = { emptyMap() }

    /** Writes down what is done with it. */
    private val server = object : DataSource {
        private var place = 0
        private var end = 0
        private var answer = emptyMap<String, List<String>>()
        private val listeners = mutableListOf<TransferListener>()

        override fun open(dataSpec: DataSpec): Long {
            done += "open ${dataSpec.position}"
            openedNs += System.nanoTime()
            for (at in 0 until dataSpec.position step 100) if (sendsWhole) {
                listeners.forEach { it.onBytesTransferred(this, dataSpec, /* isNetwork= */ true, 100) }
                passes()
            }
            refusals.removeFirstOrNull()?.let { throw it }
            place = dataSpec.position.toInt()
            end = breaks.removeFirstOrNull() ?: bytes.size
            answer = headers(place)
            return answer["Content-Length"]?.single()?.toLong() ?: C.LENGTH_UNSET.toLong()
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            val count = minOf(length, end - place)
            if (count == 0 && end < bytes.size && end != closesAt) throw brokenConnection()
            if (count == 0) return C.RESULT_END_OF_INPUT
            bytes.copyInto(buffer, offset, place, place + count)
            place += count
            return count
        }

        override fun close() {
            done += "close"
        }

        override fun getUri(): Uri? = null
        override fun getResponseHeaders() = answer
        override fun addTransferListener(transferListener: TransferListener) {
            listeners += transferListener
        }
    }

    /** Whether it reads through the file to the place that is asked for, and what happens at each hundred bytes. */
    private var sendsWhole = false
    private var passes: () -> Unit = {}

    private fun outage(firstMs: Long = 0) = Outage(false, { 0 }, OutageTimes(firstMs = firstMs, againMs = listOf(0)))

    private fun from(place: Long) = DataSpec(Uri.parse("https://films.example/film"), place, C.LENGTH_UNSET.toLong())

    private fun refused(at: DataSpec) = HttpDataSourceException(
        at, PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED, HttpDataSourceException.TYPE_OPEN,
    )

    @Test
    fun `it lets go of a connection before it waits, and asks for the same place`() {
        refusals += List(2) { refused(from(700)) }
        PatientSource(server, outage(), isFile = true).open(from(700))
        assertEquals(listOf("open 700", "close", "open 700", "close", "open 700"), done)
    }

    @Test
    fun `a connection that is refused once after a seek back is no outage any more when it answers`() {
        val outage = outage().apply { pictures(areThere = true) }
        val source = PatientSource(server, outage, isFile = true)
        fun reads(place: Long) {
            source.open(from(place))
            source.read(ByteArray(100), 0, 100)
        }
        reads(1_500)
        source.close()
        refusals += refused(from(700))
        reads(700)
        outage.pictures(areThere = false)
        assertNull(outage.look().againInMs)
    }

    @Test
    fun `a film that is read through to where it broke off is not given up while that comes`() {
        var nowMs = 0L
        val outage = Outage(isTorrent = false, { nowMs }, OutageTimes(againMs = listOf(0)))
        val source = PatientSource(server, outage, isFile = true)
        val buffer = ByteArray(1_000)
        fun over() = outage.look().over
        outage.pictures(areThere = true)
        breaks += 1_000
        source.open(from(0))
        var come = 0
        while (come < 1_000) come += source.read(buffer, 0, 1_000)
        outage.pictures(areThere = false)
        assertThrows(IOException::class.java) { source.read(buffer, 0, 1_000) }
        // The rules ask, as Media3 has them do.
        assertEquals(0L, outage.failed(failedLoad(from(1_000), brokenConnection(), isFile = true)))
        source.close()

        sendsWhole = true
        passes = {
            nowMs += 50_000
            assertNull("${nowMs / 1_000} s", over())
        }
        // It breaks once more before it is there. What has come before doesn't count again.
        refusals += brokenConnection()
        var turn = 0
        val passed = passes
        passes = { if (turn++ < 10) passed() }
        source.open(from(1_000))
        assertEquals(20, turn)
        // Fifty seconds have gone since the last that counts.
        nowMs += 9_000
        assertNull(over())
        nowMs += 1_000
        assertNotNull("nothing came after it", over())
    }

    @Test
    fun `where a refused place is given at last, or left for another, the film is there again with its first bytes`() {
        for (isLeft in listOf(false, true)) {
            val outage = outage().apply { pictures(areThere = true) }
            val source = PatientSource(server, outage, isFile = true)
            refusals += Errors.status(403)
            if (isLeft) refusals += InterruptedIOException()
            val isOpen = runCatching { source.open(from(1_500)) }.isSuccess
            assertEquals(!isLeft, isOpen)
            assertTrue(outage.isRefused)
            source.close()
            source.open(from(700))
            source.read(ByteArray(100), 0, 100)
            assertFalse("$isLeft", outage.isRefused)
        }
    }

    @Test
    fun `each refusal is told, also where nobody else hears of it`() {
        val told = mutableListOf<Boolean>()
        val outage = outage().apply { onFailure = { told += it.failure.httpStatus != null } }
        refusals += listOf(refused(from(700)), Errors.status(503))
        PatientSource(server, outage, isFile = true).open(from(700))
        assertEquals("both were tried again, and the second one was an answer", listOf(false, true), told)
        refusals += InterruptedIOException()
        assertThrows(IOException::class.java) { PatientSource(server, outage, isFile = true).open(from(700)) }
        assertEquals("one that was cancelled is none", 2, told.size)
    }

    @Test
    fun `where we have hung up ourselves it asks again at once, and nobody hears of a failure`() {
        val told = mutableListOf<FailedLoad>()
        // Whoever waits for a next try has failed before, and that would be told.
        val outage = outage(firstMs = 1_000).apply { onFailure = { told += it } }
        refusals += List(3) { HungUp() }
        PatientSource(server, outage, isFile = true).open(from(700))
        assertEquals(List(3) { listOf("open 700", "close") }.flatten() + "open 700", done)
        assertEquals(emptyList<Any>(), told)
        outage.pictures(areThere = false)
        assertNull(outage.look().againInMs)
    }

    @Test
    fun `but a server that had refused it is asked only at its next turn`() {
        val outage = Outage(false, { 0 }, OutageTimes(refusedMs = listOf(TURN_MS))).apply { pictures(areThere = true) }
        refusals += listOf(Errors.status(403), HungUp())
        PatientSource(server, outage, isFile = true).open(from(700))
        val waitedMs = openedNs.zipWithNext { a, b -> (b - a) / 1_000_000 }
        assertEquals(2, waitedMs.size)
        assertTrue("$waitedMs", waitedMs.all { it >= TURN_MS - 1 })
    }

    @Test
    fun `an error that counts gets out as it is, and the rules know it again`() {
        val last = refused(from(0))
        refusals += listOf(refused(from(0)), last)
        val outage = outage()
        val source = PatientSource(server, outage, isFile = true)
        assertSame(last, assertThrows(IOException::class.java) { source.open(from(0)) })
        assertSame(last, outage.hasCounted)
    }

    @Test
    fun `a part of a playlist is Media3's to try again`() {
        refusals += refused(from(0))
        val source = PatientSource(server, outage(), isFile = false)
        assertThrows(IOException::class.java) { source.open(from(0)) }
        assertEquals(listOf("open 0"), done)
    }

    @Test
    fun `a part that the stream goes on without is empty, and nobody is asked for it`() {
        val outage = Outage(false, { 0 })
        val source = PatientSource(server, outage, isFile = false)
        headers = { mapOf("Content-Type" to listOf("audio/aac")) }
        source.open(from(700))
        source.close()
        done.clear()

        val error = Errors.status(404)
        outage.leaveOut(failedLoad(from(700), error, isFile = false), error)
        source.open(from(700))
        assertSame(error, assertThrows(LeftOut::class.java) { source.read(ByteArray(7), 0, 7) }.cause)
        assertEquals(from(700).uri, source.uri)
        assertEquals("it is of the last one's kind", listOf("audio/aac"), source.responseHeaders["Content-Type"])
        source.close()
        source.open(from(0))
        assertEquals("another part of the same file is there", 7, source.read(ByteArray(7), 0, 7))
        assertEquals(listOf("close", "open 0"), done)
    }

    @Test
    fun `while a text's server is dead, no more of the text is asked for, but the film is`() {
        val outage = Outage(false, { 0 })
        val film = PatientSource(server, outage, isFile = false)
        val text = PatientSource(server, outage, isFile = false)
        val error = brokenConnection()
        val isDead = failedLoad(from(700), error, isFile = false, isText = true, followsGap = true)
        outage.leaveOut(isDead, error)
        for (place in listOf(700L, 800)) {
            text.open(from(place))
            assertThrows(LeftOut::class.java) { text.read(ByteArray(7), 0, 7) }
        }
        assertEquals(emptyList<String>(), done)
        film.open(from(900))
        assertEquals(listOf("open 900"), done)
    }

    // A server that allows one connection, and still counts one of ours that has ended.

    @Test
    fun `right after a connection of ours has ended a refused film is asked for again once that is a second ago`() {
        for (isMidFilm in listOf(false, true)) {
            done.clear()
            openedNs.clear()
            refusals += Errors.status(403)
            val outage = outage().apply { if (isMidFilm) pictures(areThere = true) }
            val source = PatientSource(server, outage, isFile = true) { 900L.also { done += "ended" } }
            source.open(from(700))
            assertEquals("it goes by when it was asked", listOf("ended", "open 700", "close", "ended", "open 700"), done)
            assertTrue("$isMidFilm", openedNs[1] - openedNs[0] >= TimeUnit.MILLISECONDS.toNanos(100))
        }
    }

    @Test
    fun `what the film can do without is asked for again only where the server was quick to refuse it`() {
        fun asks(tookMs: Long): List<String> {
            done.clear()
            refusals += List(2) { Errors.status(403) }
            var nowMs = 0L
            val source = PatientSource(server, Outage(false, { nowMs }), isFile = true) { 2_990L.also { nowMs += tookMs } }
            runCatching { source.open(from(700).buildUpon().setCustomData(Spare).build()) }
            refusals.clear()
            return done.filter { it == "open 700" }
        }
        assertEquals(3, asks(tookMs = 300).size)
        assertEquals(1, asks(tookMs = 2_500).size)
    }

    @Test
    fun `so is what may lie behind a film's end, and a link that is only tried`() {
        closesAt = 700
        breaks += 700
        refusals += listOf(null, Errors.status(403))
        val outage = outage().apply { pictures(areThere = true) }
        assertEquals(2_000, readsFilm(outage, isEndUnsure = true) { 2_900 }.size)
        assertNull("nobody hears of it", outage.look().tell)

        refusals += Errors.status(403)
        val (piece, _) = PatientSource(server, outage(), isFile = true) { 2_900 }.tries(from(700), 10)
        assertEquals(bytes.drop(700).take(10), piece.toList())
        refusals += Errors.status(403)
        assertThrows(IOException::class.java) { PatientSource(server, outage(), isFile = true) { 3_100 }.tries(from(700), 10) }
    }

    // A film that Media3 could only begin at its start again.

    /** All that comes of a film that it goes on with by itself. */
    private fun readsFilm(
        outage: Outage,
        into: MutableList<Byte> = mutableListOf(),
        isEndUnsure: Boolean = false,
        endedAgoMs: (Uri) -> Long? = { null },
    ): List<Byte> {
        bytes = ByteArray(2_000) { (it % 251).toByte() }
        return read(0, isFile = true, into, outage, goesOnHere = { true }, isEndUnsure = { isEndUnsure }, endedAgoMs)
    }

    @Test
    fun `where a connection breaks, a film goes on at that byte, and nobody hears of it`() {
        breaks += listOf(700, 700, 1_300)
        refusals += listOf(null, refused(from(700)))
        val outage = outage().apply { pictures(areThere = true) }
        val got = readsFilm(outage)
        assertEquals(bytes.toList(), got)
        val asked = listOf(0, 700, 700, 700, 1_300).flatMap { listOf("close", "open $it") }
        assertEquals("it lets go of each before the next", asked.drop(1), done)
        outage.pictures(areThere = false)
        assertNull("and it is no outage any more", outage.look().againInMs)
    }

    @Test
    fun `how often it asks is the outage's to say, and then the break counts`() {
        breaks += List(9) { 700 }
        val outage = outage()
        val got = mutableListOf<Byte>()
        val error = assertThrows(IOException::class.java) { readsFilm(outage, got) }
        assertSame(error, outage.hasCounted)
        assertEquals("before the first picture there are three tries at a place", 3, done.count { "open" in it })
        assertEquals(700, got.size)
    }

    @Test
    fun `what may be a channel doesn't go on by itself`() {
        breaks += 700
        val got = mutableListOf<Byte>()
        assertThrows(IOException::class.java) { read(0, isFile = true, got) }
        assertEquals(700 to listOf("open 0"), got.size to done)
    }

    @Test
    fun `it goes on with the same film only, as far as the server names it`() {
        fun first(vararg said: Pair<String, String>) = { place: Int -> if (place == 0) said.toMap() else emptyMap() }
        fun rest(vararg said: Pair<String, String>) = { place: Int -> if (place > 0) said.toMap() else emptyMap() }
        val tagged = first("ETag" to "\"a\"", "Last-Modified" to "Mon")
        val same = listOf(
            tagged to rest(),
            tagged to rest("etag" to "W/\"a\"", "last-modified" to "Mon"),
            first() to rest("ETag" to "\"b\"", "Content-Range" to "bytes 700-1999/2000", "Content-Length" to "1300"),
        )
        val others = listOf(
            tagged to rest("ETag" to "\"b\""),
            tagged to rest("ETag" to "\"a\"", "Last-Modified" to "Tue"),
            first() to rest("Content-Range" to "bytes 0-1999/2000"),
            // Its words lie between the bytes, and are counted from where an answer begins.
            first() to rest("icy-metaint" to "8192"),
        )
        for ((index, it) in (same + others).withIndex()) {
            val (first, rest) = it
            headers = { place -> (first(place) + rest(place)).mapValues { (_, value) -> listOf(value) } }
            breaks += 700
            done.clear()
            val got = mutableListOf<Byte>()
            val outage = outage()
            val error = runCatching { readsFilm(outage, got) }.exceptionOrNull()
            assertEquals("$index", if (index < same.size) null else outage.hasCounted, error)
            assertEquals("$index: the link has run out", index - same.size in 0..1, error is AnotherFile)
            assertEquals("$index: nothing of another one", if (index < same.size) 2_000 else 700, got.size)
        }
    }

    @Test
    fun `its size may come with the second answer, and has to stay`() {
        breaks += listOf(700, 1_300)
        val lengths = mapOf(700 to "1300", 1_300 to "9")
        headers = { place -> lengths[place]?.let { mapOf("Content-Length" to listOf(it)) }.orEmpty() }
        val got = mutableListOf<Byte>()
        assertThrows(IOException::class.java) { readsFilm(outage(), got) }
        assertEquals(1_300, got.size)
    }

    @Test
    fun `where the server has nothing there, the break is what is told, and no end`() {
        breaks += 700
        refusals += listOf(null, Errors.status(416))
        val outage = outage()
        val error = assertThrows(IOException::class.java) { readsFilm(outage) }
        assertEquals(LoadFault.CONNECTION, faultOf(error))
        assertSame(error, outage.hasCounted)
    }

    @Test
    fun `where an answer just ends that hasn't said how long it is, the next byte is asked for`() {
        closesAt = 700
        val over = Errors.status(416)
        val another = { place: Int -> mapOf("ETag" to listOf(if (place == 0) "a" else "b")) }
        val cases = listOf<Triple<String, List<IOException?>, Int>>(
            Triple("there is more", listOf(null, null, over), 2_000),
            Triple("nobody answers at first", listOf(null, refused(from(700)), null, over), 2_000),
            Triple("it is the end", listOf(null, over), 700),
            Triple("it is, and nobody answers at first", listOf(null, refused(from(700)), over), 700),
            Triple("the server doesn't want to be asked again", listOf(null, Errors.status(403)), 700),
            Triple("another file", listOf(null, null), 700),
        )
        for ((what, answers, count) in cases) {
            breaks += 700
            refusals += answers
            headers = if (what == "another file") another else { _ -> emptyMap() }
            val times = OutageTimes(againMs = listOf(0), answerMs = emptyList())
            val outage = Outage(false, { 0 }, times).apply { pictures(areThere = true) }
            val got = readsFilm(outage, isEndUnsure = true)
            assertEquals(what, bytes.take(count), got)
            assertNull(what, outage.hasCounted)
            assertFalse(what, outage.looksBehind)
            breaks.clear()
            refusals.clear()
        }
        done.clear()
        breaks += 700
        assertEquals("one that has said its end isn't asked", 700, readsFilm(outage()).size)
        assertEquals(listOf("open 0"), done)
    }

    @Test
    fun `what a server says of the moment is no sign of another file`() {
        fun at(minute: Int, second: Int) = "Mon, 28 Dec 2026 04:%02d:%02d GMT".format(minute, second)
        for ((hasNow, isSame) in listOf(true to true, false to false)) {
            headers = { place ->
                val now = at(place / 100, second = 5)
                val said = mapOf("Last-Modified" to at(place / 100, second = 3), "ETag" to "$place", "Date" to now)
                said.filterKeys { hasNow || it != "Date" }.mapValues { (_, value) -> listOf(value) }
            }
            breaks += 700
            val got = mutableListOf<Byte>()
            assertEquals(isSame, runCatching { readsFilm(outage(), got) }.isSuccess)
            assertEquals(if (isSame) 2_000 else 700, got.size)
        }
    }

    /** Runs [what] while a loader waits an hour for its next try, and gives what came of that. */
    private fun whileItWaits(outage: Outage, what: (Thread) -> Unit): Result<Long> {
        refusals += refused(from(0))
        var result: Result<Long>? = null
        val loader = thread { result = runCatching { PatientSource(server, outage, isFile = true).open(from(0)) } }
        val untilNs = System.nanoTime() + TimeUnit.SECONDS.toNanos(10)
        while (loader.state != Thread.State.TIMED_WAITING) {
            check(System.nanoTime() < untilNs) { "it doesn't wait" }
            Thread.sleep(1)
        }
        what(loader)
        loader.join(10_000)
        assertTrue("it still waits", !loader.isAlive)
        return checkNotNull(result)
    }

    @Test
    fun `a load that is cancelled doesn't wait any longer, and isn't tried again`() {
        val error = whileItWaits(outage(HOUR)) { it.interrupt() }.exceptionOrNull()
        assertEquals(InterruptedIOException::class.java, error?.javaClass)
        assertEquals(listOf("open 0", "close"), done)
    }

    @Test
    fun `it tries at once when the network is back, or somebody waits again`() {
        for (change in listOf(Outage::network, Outage::wanted)) {
            done.clear()
            val outage = outage(HOUR).also { change(it, false) }
            // What was asked before the change is still on its way.
            val result = whileItWaits(outage) { change(outage, true) }
            assertTrue(result.isSuccess)
            assertEquals(listOf("open 0", "close", "open 0"), done)
        }
    }

    @Test
    fun `it ends when the open is over, and asks for nothing more`() {
        val outage = outage(HOUR)
        val error = whileItWaits(outage) { outage.close() }.exceptionOrNull()
        assertEquals(InterruptedIOException::class.java, error?.javaClass)
        assertEquals(listOf("open 0", "close"), done)
    }

    /** All that a reader gets from [place] on, in pieces of seven bytes. */
    private fun read(
        place: Long,
        isFile: Boolean,
        into: MutableList<Byte> = mutableListOf(),
        outage: Outage = outage(),
        goesOnHere: () -> Boolean = { false },
        isEndUnsure: () -> Boolean = { false },
        endedAgoMs: (Uri) -> Long? = { null },
    ): List<Byte> {
        val source = PatientSource(server, outage, isFile, goesOnHere, isEndUnsure, endedAgoMs = endedAgoMs)
        source.open(from(place))
        val buffer = ByteArray(7)
        while (true) {
            val count = source.read(buffer, 0, 7)
            if (count == C.RESULT_END_OF_INPUT) return into
            into += buffer.take(count)
        }
    }

    @Test
    fun `a web page is known before anyone gets a byte of it`() {
        bytes = "\n<!DOCTYPE html><html><body>Sorry".padEnd(2_000).encodeToByteArray()
        for (isFile in listOf(true, false)) {
            val got = mutableListOf<Byte>()
            assertThrows(PageInstead::class.java) { read(0, isFile, got) }
            assertEquals(emptyList<Byte>(), got)
        }
        assertEquals("in the middle of a film it is none", bytes.drop(1), read(1, isFile = true))
    }

    @Test
    fun `so is a pack of files, where a film was to come`() {
        bytes = pack()
        val got = mutableListOf<Byte>()
        assertThrows(PackInstead::class.java) { read(0, isFile = true, got) }
        assertEquals(emptyList<Byte>(), got)
        // Some hosts put another mark in front of a segment.
        assertEquals(bytes.size, read(0, isFile = false).size)
        assertEquals("in the middle of a film it is none", bytes.size - 256, read(256, isFile = true).size)
    }

    @Test
    fun `whatever else comes gets through as it is, also when it is short or empty`() {
        for (size in listOf(0, 1, 511, 512, 513, 2_000)) {
            bytes = ByteArray(size) { it.toByte() }
            for (isFile in listOf(true, false)) assertEquals("$size", bytes.toList(), read(0, isFile))
        }
        for (text in listOf("<", "P", "PK\u0003", "PKK", "7", "Rar!", "  \n", "\n<MPD>".padEnd(2_000), "\uFEFFWEBVTT\n")) {
            bytes = text.encodeToByteArray()
            assertEquals(text, bytes.toList(), read(0, isFile = false))
        }
    }
}
