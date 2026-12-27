package dev.akash.skyplayer.net

import dev.akash.skyplayer.FakePicture
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.box
import dev.akash.skyplayer.errors.ErrorBench
import dev.akash.skyplayer.pigeon.EventMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage.READY
import dev.akash.skyplayer.pigeon.SnapshotMessage
import java.util.concurrent.CopyOnWriteArrayList
import mockwebserver3.MockResponse
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule

/** How long each segment of a [HeardFilm] is. */
internal const val EACH_MS = 2_000L

/** What it is one of. The picture comes in two qualities, of 300 and of 900 kbit/s. */
internal enum class Rendition(val bytes: Int) {
    SOUND(16_000),
    SMALL(75_000),
    LARGE(225_000),
    ;

    val path = name.lowercase()
}

/** A film in segments on a server, which notes what is asked for. */
internal abstract class HeardFilm(private val origin: Origin, val type: MediaTypeMessage, val path: String) {
    /** A segment, by its place in the whole film. */
    data class Asked(val kind: Rendition, val ms: Long)

    val asked = CopyOnWriteArrayList<Asked>()
    val pictures get() = asked.filter { it.kind != Rendition.SOUND }.map { it.ms }
    open val sounds get() = asked.filter { it.kind == Rendition.SOUND }.map { it.ms }
    val speed = Speed(20_000.0)

    /** Whether the server has the picture. */
    @Volatile
    var hasPicture = true

    /** Whether whoever asks for the picture has to wait. */
    @Volatile
    var holdsPicture = false

    /** Nothing, of so many bytes. */
    protected open fun filling(size: Int) = box("free", ByteArray(size))

    protected fun serve(name: String, kind: Rendition, ms: Long, segment: () -> ByteArray) = origin.on(name) {
        asked += Asked(kind, ms)
        val bytes = segment()
        while (kind != Rendition.SOUND && holdsPicture) Thread.sleep(5)
        if (kind != Rendition.SOUND && !hasPicture) MockResponse(code = 503)
        else speed.answer(bytes + filling(kind.bytes - bytes.size))
    }
}

/** A [film] is played with a real ExoPlayer, its loaders and a server, and somebody stops to look and looks again. */
internal abstract class HeardFilmTest<T : HeardFilm> {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()
    protected val player = bench.player
    protected lateinit var film: T
    protected val at get() = bench.now.positionMs
    private val picture get() = bench.builds.last().picture

    /** How many pictures the decoder was given. */
    protected val taken get() = picture.counters.queuedInputBufferCount

    /** When the pictures were due that it was given since it had [count] of them. */
    protected fun times(count: Int = 0) = picture.timesMs.drop(count)

    /** With a [minBufferMs] near the most it loads all the time, and not in turns. */
    protected fun play(film: T, maxBufferMs: Long = 10_000, minBufferMs: Long? = null) {
        this.film = film
        bench.isReal = true
        bench.openNetwork = { net.open(it) }
        bench.speed = 10
        bench.prepare = { it.picture.flow = FakePicture.Flow.SHOWN }
        bench.tools.outageTimes = ErrorBench.STREAM_TIMES
        player.setBackgroundPlayback(true)
        val uri = net.origin.at(film.path)
        val asked = bench.request(1, isLocal = false, uri = uri, type = film.type, maxBufferMs = maxBufferMs)
        player.open(if (minBufferMs == null) asked else asked.copy(budget = asked.budget.copy(minBufferMs = minBufferMs)))
        bench.runUntil("it plays") { bench.now.playing }
    }

    @After
    fun nobodyListens() {
        film.speed.isOver = true
        film.holdsPicture = false
    }

    protected fun playUntil(ms: Long) = bench.runUntil("it is at $ms ms") { at >= ms }

    /** Only listens from here on, until nothing of the picture is asked for any more. */
    protected fun listen() {
        player.setOnScreen(false)
        playUntil(at + 33_000)
    }

    /** Somebody looks again. The picture goes on, where the sound is. */
    protected fun comeBack() {
        val from = at
        val asked = film.pictures.size
        look()
        val since = film.pictures.drop(asked)
        assertTrue("$since from $from on", since.first() in from - EACH_MS..from + 1_500)
    }

    /** The sound may have less left than the first segment of the picture takes. */
    protected fun assertSoundIsAskedForWithPicture() {
        listen()
        val last = film.sounds.size
        bench.runUntil("the sound has loaded once more") { film.sounds.size > last && !bench.exo.isLoading }
        film.holdsPicture = true
        val from = at
        val asked = film.pictures.size
        val sounds = film.sounds.size
        player.setOnScreen(true)
        bench.runUntil("both are asked for") { film.pictures.size > asked && film.sounds.size > sounds }
        assertTrue("$at, from $from on", at < from + 500)
        film.holdsPicture = false
        bench.runUntil("the picture is back") { film.pictures.size > asked + 2 }
    }

    /** What is loaded of the picture from then on is so without a gap. */
    protected fun look() {
        val from = at
        val asked = film.pictures.size
        val given = taken
        player.setOnScreen(true)
        bench.runUntil("the picture is back") { taken > given + 5 }
        assertTrue("$at", at < from + 5_000)
        playUntil(from + 6_000)
        assertInOrder(film.pictures.drop(asked))
    }

    /** Whoever comes back after a minute has the picture from where the sound is by then, and nothing of all between. */
    protected fun assertGoesOnInChannel() {
        val from = bench.told.size
        listen()
        val asked = film.pictures.size
        playUntil(at + 60_000)
        assertEquals(asked, film.pictures.size)
        look()
        val back = film.pictures[asked]
        val heard = film.sounds.last()
        assertTrue("$back beside $heard", back in heard - 16_000..heard)
        assertUntouched(from)
    }

    /** Each once, without a gap. */
    protected fun assertInOrder(segments: List<Long>) =
        assertEquals((segments.first()..segments.last() step EACH_MS).toList(), segments)

    /** Nothing has happened to the sound, and Dart has heard of nothing. */
    protected fun assertUntouched(from: Int) {
        assertInOrder(film.sounds)
        val told = bench.told.drop(from)
        assertEquals(emptyList<Any>(), told.filterIsInstance<EventMessage>())
        val snapshots = told.filterIsInstance<SnapshotMessage>()
        assertTrue(snapshots.all { it.state == READY && it.playing })
        assertTrue(snapshots.zipWithNext().all { (a, b) -> b.positionMs >= a.positionMs - 50 })
    }
}
