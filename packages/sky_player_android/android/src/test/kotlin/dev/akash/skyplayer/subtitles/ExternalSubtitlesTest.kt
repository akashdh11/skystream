package dev.akash.skyplayer.subtitles

import android.content.Context
import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.cs3.CueText
import dev.akash.skyplayer.net.NetworkStack
import dev.akash.skyplayer.net.Origin
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.net.sourceOf
import dev.akash.skyplayer.net.toSubtitle
import dev.akash.skyplayer.pigeon.SubtitleMessage
import java.io.File
import java.nio.charset.Charset
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import mockwebserver3.MockResponse
import mockwebserver3.SocketEffect
import okhttp3.OkHttpClient
import okio.Buffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Over the way that the player takes too: Task 3's, against a real server. */
@RunWith(RobolectricTestRunner::class)
class ExternalSubtitlesTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val origin = Origin()
    private val client = OkHttpClient.Builder().dns(Origin.names).build()
    private val network = SourceNetwork(
        context = ApplicationProvider.getApplicationContext<Context>(),
        source = sourceOf(origin.at("/film.mp4")),
        stack = NetworkStack.OKHTTP,
        cronet = null,
        callbacks = { it.run() },
        client = lazyOf(client),
        cache = null,
        onClose = {},
    )
    private val alarms = FakeAlarms()
    private val main = LinkedBlockingQueue<Runnable>()

    /** What happened, in order. */
    private val log = mutableListOf<String>()

    /** As the player does it: a file that comes is picked, and one that is lost gives way to the pick before. */
    private inner class Player(private val inSource: Int) : ExternalSubtitles.Host {
        /** Whether the source's own tracks are known. Until then Dart has no list. */
        var isListKnown = true
        var picked: String? = null
        private var before: String? = null
        private var added = 0
        private var wishes = 0

        override fun willAdd() = ++wishes

        override fun add(file: SubtitleMessage, wish: Int): String {
            val id = "x:${inSource + added++}"
            log += "listed $id"
            if (wish == wishes) {
                before = picked
                picked = id
            }
            return id
        }

        override fun lost(id: String) {
            log += "lost $id"
            if (picked == id) picked = before
            tell()
        }

        override fun tell() {
            if (!isListKnown) return
            log += "told"
            files.choose(picked)
        }

        fun pick(id: String?) {
            wishes++
            before = picked
            picked = id
            files.choose(picked)
        }

        override fun show(cues: SubtitleTimeline<CueText>?) {
            log += "shows ${cues?.words() ?: "nothing"}"
        }
    }

    private fun SubtitleTimeline<CueText>.words() = at(1000).what.flatMap { it.cues() }.joinToString("+") { "${it.text}" }

    private lateinit var player: Player
    private lateinit var files: ExternalSubtitles

    private fun open(vararg inSource: SubtitleMessage, isReady: Boolean = true) {
        player = Player(inSource.size)
        files = ExternalSubtitles(inSource.map { it.toSubtitle() }, player, alarms, main::add)
        if (isReady) files.ready { network.subtitle(it).createDataSource() }
    }

    private fun add(file: SubtitleMessage, name: String = "added") = files.add(file) { log += "$name: $it" }

    /** Runs what comes to the main thread until [isSo]. */
    private fun waitUntil(what: String, isSo: () -> Boolean) {
        while (!isSo()) (main.poll(20, TimeUnit.SECONDS) ?: error("Waited in vain until $what. $log")).run()
    }

    private fun waitFor(line: String) = waitUntil(line) { line in log }

    /** As [waitUntil], and lets the pauses between two tries go by. */
    private fun waitThroughTries(what: String, isSo: () -> Boolean) = dev.akash.skyplayer.net.waitUntil(what) {
        main.poll(20, TimeUnit.MILLISECONDS)?.run() ?: alarms.pass(100)
        isSo()
    }

    private fun srt(words: String) = "1\n00:00:01,000 --> 00:00:02,000\n$words\n".toByteArray()

    private fun at(path: String, charset: String? = null, headers: Map<String, String> = emptyMap()) =
        SubtitleMessage(origin.at(path), headers, charset = charset)

    private fun file(name: String, bytes: ByteArray) =
        SubtitleMessage(Uri.fromFile(File(folder.root, name).apply { writeBytes(bytes) }).toString(), emptyMap())

    @After
    fun end() {
        files.end()
        origin.close()
        client.dispatcher.executorService.shutdown()
    }

    @Test
    fun `a file of the source is fetched when it is chosen, once, with its own headers`() {
        origin.serve("/en.srt", srt("Hello"))
        origin.serve("/es.srt", srt("Hola"))
        open(at("/en.srt"), at("/es.srt", headers = mapOf("Referer" to "https://subs.example/")))
        files.choose(null)
        files.choose("x:1")
        waitFor("shows Hola")
        files.choose("x:1")
        player.pick(null)
        player.pick("x:1")
        assertEquals(listOf("shows Hola", "shows nothing", "shows Hola"), log)
        assertEquals("https://subs.example/", origin.asked.single().headers["Referer"])
    }

    @Test
    fun `an added file is listed, told and shown, and then it is answered`() {
        origin.serve("/en.srt", srt("Hello"))
        open()
        add(at("/en.srt"))
        waitFor("added: true")
        assertEquals(listOf("listed x:0", "told", "shows Hello", "added: true"), log)
    }

    @Test
    fun `while the film's own tracks aren't known, an added file waits with its answer`() {
        origin.serve("/en.srt", srt("Hello"))
        open()
        player.isListKnown = false
        add(at("/en.srt"))
        waitFor("listed x:0")
        assertEquals(listOf("listed x:0"), log)
        player.isListKnown = true
        player.tell()
        player.tell()
        assertEquals(listOf("listed x:0", "told", "shows Hello", "added: true", "told"), log)
    }

    @Test
    fun `what can't be had or read is answered with false, once, and what shows stays`() {
        origin.serve("/en.srt", srt("Hello"))
        origin.serve("/page", "<!DOCTYPE html><html><body>Not found</body></html>".toByteArray())
        origin.serve("/empty", ByteArray(0))
        origin.serve("/large", ByteArray(MOST_BYTES + 1) { 'a'.code.toByte() })
        origin.on("/endless") { Origin.withoutLength(srt("a") + ByteArray(MOST_BYTES) { 'a'.code.toByte() }, it) }
        origin.on("/broken") {
            MockResponse.Builder().body(Buffer().write(srt("Hello"))).onResponseBody(SocketEffect.ShutdownConnection).build()
        }
        open(at("/en.srt"))
        files.choose("x:0")
        waitFor("shows Hello")
        val dead = listOf(at("/page"), at("/empty"), at("/large"), at("/endless"), at("/broken"), at("/404"),
            SubtitleMessage("http://127.0.0.1:1/x.srt", emptyMap()), SubtitleMessage("file:///no/such/file.srt", emptyMap()),
            SubtitleMessage("", emptyMap()), SubtitleMessage("gopher://x/y", emptyMap()))
        dead.forEachIndexed { number, file -> add(file, "$number") }
        waitThroughTries("all are answered") { log.size > dead.size }
        assertEquals(dead.indices.map { "$it: false" }.toSet() + "shows Hello", log.toSet())
        assertEquals(dead.size + 1, log.size)
        assertEquals(0, alarms.waiting)
    }

    /** Lets the pause of [ms] go by that is before the next try. */
    private fun waitForNextTry(ms: Long) {
        waitUntil("it is to be tried again") { alarms.waiting == 2 }
        assertEquals(ms, alarms.nextInMs)
        alarms.pass(ms)
    }

    @Test
    fun `a file whose server fails for a moment comes a little later`() {
        val busy = MockResponse.Builder().code(503).build()
        val answers = listOf(MockResponse.Builder().onResponseStart(SocketEffect.CloseSocket()).build(), busy).iterator()
        origin.on("/en.srt") { if (answers.hasNext()) answers.next() else MockResponse.Builder().body(Buffer().write(srt("Hello"))).build() }
        open(at("/en.srt"))
        player.pick("x:0")
        waitForNextTry(1_000)
        waitForNextTry(2_000)
        waitFor("shows Hello")
        assertEquals(listOf("shows Hello"), log)
        assertEquals(3, origin.asked.size)
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `one that stays away is asked for four times, and not when nobody wants it any more`() {
        origin.on("/en.srt") { MockResponse.Builder().code(503).build() }
        open(at("/en.srt"))
        player.pick("x:0")
        listOf(1_000L, 2_000L, 4_000L).forEach(::waitForNextTry)
        waitFor("lost x:0")
        assertEquals(4, origin.asked.size)
        assertEquals(0, alarms.waiting)
        player.pick("x:0")
        waitUntil("it is to be tried again") { alarms.waiting == 2 }
        player.pick(null)
        assertEquals(0, alarms.waiting)
        add(at("/en.srt"))
        waitUntil("it is to be tried again") { alarms.waiting == 2 }
        files.end()
        assertEquals("added: false", log.last())
        assertEquals(0, alarms.waiting)
        assertEquals(6, origin.asked.size)
    }

    @Test
    fun `the end of the open answers at once, and nothing comes after it`() {
        origin.on("/stalls") { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        origin.serve("/en.srt", srt("Hello"))
        open()
        add(at("/stalls"), "stalls")
        add(at("/en.srt"), "late")
        // The second has come, and the main thread hasn't heard of it yet.
        val late = main.poll(20, TimeUnit.SECONDS)
        files.end()
        assertEquals(setOf("stalls: false", "late: false"), log.toSet())
        late!!.run()
        files.end()
        add(at("/en.srt"), "after")
        files.choose("x:0")
        assertEquals(listOf("after: false"), log.drop(2))
        assertEquals(0, alarms.waiting)
    }

    @Test
    fun `an added file that Dart hasn't been told of ends with the open too`() {
        origin.serve("/en.srt", srt("Hello"))
        open()
        player.isListKnown = false
        add(at("/en.srt"))
        waitFor("listed x:0")
        files.end()
        assertEquals(listOf("listed x:0", "added: false"), log)
    }

    @Test
    fun `the waiting has an end`() {
        origin.on("/stalls") { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        origin.serve("/en.srt", srt("Hello"))
        open()
        add(at("/stalls"))
        alarms.pass(PATIENCE_MS - 1)
        assertEquals(emptyList<String>(), log)
        alarms.pass(1)
        assertEquals(listOf("added: false"), log)
        add(at("/en.srt"), "next")
        waitFor("next: true")
    }

    @Test
    fun `a server that hands out a byte now and then is given up too`() {
        origin.on("/drips") {
            MockResponse.Builder().body(Buffer().write(srt("Hello".repeat(1000)))).throttleBody(1, 5, TimeUnit.MILLISECONDS).build()
        }
        open()
        add(at("/drips"))
        dev.akash.skyplayer.net.waitUntil("it is asked") { origin.asked.isNotEmpty() }
        alarms.pass(PATIENCE_MS)
        assertEquals(listOf("added: false"), log)
        dev.akash.skyplayer.net.waitUntil("nobody reads any more") { files.working == 0 }
    }

    @Test
    fun `another encoding reads the same bytes again, without a request`() {
        origin.serve("/ru.srt", srt("Привет").decodeToString().toByteArray(Charset.forName("windows-1251")))
        open(at("/ru.srt", charset = "ISO-8859-1"))
        files.choose("x:0")
        waitFor("shows Ïðèâåò")
        files.encoding("windows-1251")
        waitFor("shows Привет")
        files.encoding("windows-1251")
        files.encoding(null)
        waitUntil("the declared one counts again") { log.size == 3 }
        assertEquals("shows Ïðèâåò", log.last())
        assertEquals(1, origin.asked.size)
        // It shows nothing with this one, but it isn't lost: the next one may do.
        files.encoding("UTF-16")
        waitFor("shows nothing")
        files.encoding("windows-1251")
        waitUntil("it shows again") { log.last() == "shows Привет" }
        assertEquals(1, origin.asked.size)
    }

    @Test
    fun `an encoding that is set while a file is on its way counts for it`() {
        origin.serve("/ru.srt", srt("Привет").decodeToString().toByteArray(Charset.forName("windows-1251")))
        open(isReady = false)
        add(at("/ru.srt", charset = "ISO-8859-1"))
        files.ready { network.subtitle(it).createDataSource().also { files.encoding("windows-1251") } }
        waitFor("shows Привет")
        assertEquals(1, origin.asked.size)
        assertEquals(1, log.count { it == "added: true" })
    }

    @Test
    fun `a file of the source that can't be had is lost, and is asked for again when it is picked again`() {
        origin.serve("/en.srt", srt("Hello"))
        open(at("/en.srt"), at("/later.srt"))
        player.pick("x:0")
        waitFor("shows Hello")
        player.pick("x:1")
        waitFor("lost x:1")
        assertEquals(listOf("shows Hello", "shows nothing", "lost x:1", "told", "shows Hello"), log)
        origin.serve("/later.srt", srt("Later"))
        player.pick("x:1")
        waitFor("shows Later")
        assertEquals(2, origin.askedFor("/later.srt").size)
        assertEquals(1, origin.askedFor("/en.srt").size)
    }

    @Test
    fun `who picks another file meanwhile doesn't see the first one come`() {
        origin.on("/slow.srt") { MockResponse.Builder().onResponseStart(SocketEffect.Stall).build() }
        origin.serve("/en.srt", srt("Hello"))
        open(at("/slow.srt"), at("/en.srt"))
        player.pick("x:0")
        player.pick("x:1")
        waitFor("shows Hello")
        alarms.pass(PATIENCE_MS * 2)
        assertEquals(listOf("shows Hello"), log)
        dev.akash.skyplayer.net.waitUntil("nobody waits for it") { files.working == 0 }
    }

    @Test
    fun `a file that the viewer picked on the device is read, whatever it is called`() {
        open()
        for (name in listOf("plain.srt", "My film #1 (50%) ü.srt")) {
            add(file(name, srt(name)), name)
            waitFor("$name: true")
            assertTrue("shows $name" in log)
        }
        assertEquals(0, origin.asked.size)
    }

    @Test
    fun `packed files are unpacked, by the server's word or without it`() {
        val packed = gzip(srt("Hello"))
        origin.serve("/told.srt", packed, "Content-Encoding" to "gzip")
        origin.serve("/untold.srt", packed)
        origin.serve("/film.zip", zip("film.srt" to srt("Hello")))
        for (path in listOf("/told.srt", "/untold.srt", "/film.zip")) {
            open()
            log.clear()
            add(at(path))
            waitUntil("an answer") { log.any { "added" in it } }
            assertEquals(path, listOf("listed x:0", "told", "shows Hello", "added: true"), log)
        }
    }

    @Test
    fun `MicroDVD and VobSub are answered with false, and the pictures aren't loaded to their end`() {
        origin.serve("/film.sub", "{25}{50}Hello|there\n{75}{100}More\n".toByteArray())
        origin.serve("/film.idx", "# VobSub index file, v7\ntimestamp: 00:00:01:000, filepos: 000000000\n".toByteArray())
        origin.on("/pictures.sub") {
            MockResponse.Builder().body(Buffer().write(byteArrayOf(0, 0, 1, 0xba.toByte())).write(ByteArray(5_000_000)))
                .throttleBody(20_000, 1, TimeUnit.SECONDS).build()
        }
        open()
        for (path in listOf("/film.sub", "/film.idx", "/pictures.sub")) add(at(path), path)
        waitUntil("all are answered") { log.size == 3 }
        assertEquals(setOf("/film.sub: false", "/film.idx: false", "/pictures.sub: false"), log.toSet())
    }

    @Test
    fun `whoever asks before the way to the server is there, waits for it`() {
        origin.serve("/en.srt", srt("Hello"))
        open(at("/en.srt"), isReady = false)
        files.choose("x:0")
        add(at("/en.srt"))
        assertNull(main.peek())
        files.ready { network.subtitle(it).createDataSource() }
        waitFor("added: true")
        // And where it never comes, the open's end answers.
        files.end()
        log.clear()
        open(isReady = false)
        add(at("/en.srt"))
        files.end()
        assertEquals(listOf("added: false"), log)
    }
}
