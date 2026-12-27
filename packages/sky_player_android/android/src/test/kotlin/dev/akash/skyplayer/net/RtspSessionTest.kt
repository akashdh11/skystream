package dev.akash.skyplayer.net

import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.faultOf
import java.io.IOException
import java.io.InterruptedIOException
import java.util.concurrent.atomic.AtomicInteger
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** Who may read of a media server when, and what silence means. */
@RunWith(RobolectricTestRunner::class)
internal class RtspSessionTest {
    private val asked = AtomicInteger()
    private var bytes = 0L
    private val session = RtspSession(
        RtspTimes(silentMs = 300, unreadMs = 300, quietMs = 100),
        ask = { asked.incrementAndGet() },
        onMedia = { bytes = it },
    )

    private fun fill() = repeat(256) { session.onPacket(1_024) }

    /** Reads on another thread, until that is done. */
    private fun waiting(read: () -> Unit): Pair<Thread, () -> Throwable?> {
        var error: Throwable? = null
        val reader = thread { error = runCatching(read).exceptionOrNull() }
        waitUntil("it waits") { reader.state == Thread.State.WAITING }
        return reader to { error }
    }

    @Test
    fun `after each quarter of a megabyte the reading waits until there is room`() {
        session.onPacket(1_000)
        session.beforeLine()
        fill()
        assertEquals(1, asked.get())
        assertEquals(1_000L + 256 * 1_024, bytes)
        assertTrue(session.isHeld)
        val (reader, error) = waiting(session::beforeLine)
        session.letOn()
        reader.join(5_000)
        assertFalse(reader.isAlive)
        assertNull(error())
        // It counts from there.
        repeat(255) { session.onPacket(1_024) }
        assertFalse(session.isHeld)
        session.onPacket(1_024)
        assertEquals(2, asked.get())
    }

    @Test
    fun `whoever waits for room is gone at once when nobody wants it any more`() {
        fill()
        val (reader, error) = waiting(session::beforePacket)
        reader.interrupt()
        reader.join(5_000)
        assertEquals(InterruptedIOException::class.java, error()!!.javaClass)
        assertNull("that is no failure", session.failure)
    }

    @Test
    fun `over UDP what comes after a long wait doesn't fit any more, over the server's own line it does`() {
        fill()
        var (reader, error) = waiting(session::beforeLine)
        Thread.sleep(400)
        session.letOn()
        reader.join()
        assertNull(error())
        fill()
        waiting(session::beforePacket).let { (r, e) -> reader = r; error = e }
        Thread.sleep(400)
        session.letOn()
        reader.join()
        assertEquals(LoadFault.CONNECTION, faultOf(error() as IOException))
        assertEquals(error(), session.failure)
    }

    @Test
    fun `silence counts from when the server plays, and not while nobody reads`() {
        Thread.sleep(400)
        session.onNothing()
        session.plays()
        assertFalse(session.isSilent)
        fill()
        Thread.sleep(400)
        assertFalse(session.isSilent)
        assertFalse(session.isQuiet())
        session.letOn()
        assertFalse(session.isSilent)
        session.onNothing()
        Thread.sleep(400)
        assertTrue(session.isQuiet())
        assertEquals(LoadFault.CONNECTION, faultOf(assertThrows(IOException::class.java, session::onNothing)))
    }

    @Test
    fun `the session's clock stands while nobody reads`() {
        val from = session.clockMs
        Thread.sleep(100)
        assertTrue(session.clockMs - from >= 100)
        fill()
        val held = session.clockMs
        Thread.sleep(300)
        assertEquals(held, session.clockMs)
        session.letOn()
        assertTrue(session.clockMs - held in 0..200)
        Thread.sleep(100)
        assertTrue(session.clockMs - held in 100..350)
    }

    @Test
    fun `the first failure is the one that counts`() {
        val first = brokenConnection()
        session.fail(first)
        session.fail(malformed())
        assertEquals(first, session.failure)
    }
}
