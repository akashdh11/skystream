package dev.akash.skyplayer.net

import android.content.Context
import android.net.wifi.WifiManager
import androidx.media3.common.PlaybackException
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSpec
import androidx.test.core.app.ApplicationProvider
import dev.akash.skyplayer.PlayerBench
import dev.akash.skyplayer.errors.LoadFault
import dev.akash.skyplayer.errors.faultOf
import dev.akash.skyplayer.pigeon.EventKindMessage
import dev.akash.skyplayer.pigeon.FailureKindMessage
import dev.akash.skyplayer.pigeon.MediaTypeMessage
import dev.akash.skyplayer.pigeon.PlaybackStateMessage
import dev.akash.skyplayer.transportStream
import java.io.Closeable
import java.io.IOException
import java.io.InterruptedIOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.MulticastSocket
import java.net.NetworkInterface
import java.net.UnknownHostException
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What is sent over UDP, by real senders on this very machine. */
@RunWith(RobolectricTestRunner::class)
internal class UdpSourceTest {
    @get:Rule(order = 0)
    val net = NetworkBench()

    @get:Rule(order = 1)
    val bench = PlayerBench()

    private val here = InetAddress.getByName("127.0.0.1")
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val sender = DatagramSocket(0, here)
    private val port = DatagramSocket(0, here).use { it.localPort }
    private val loopback = NetworkInterface.getNetworkInterfaces().toList().filter { it.isLoopback }
    private val network by lazy { net.open(sourceOf("udp://@:$port")) }
    private val source = newSource()
    private val room = ByteArray(1_000)

    private fun newSource(times: UdpTimes = UdpTimes(firstMs = 10_000, nextMs = 10_000, unreadMs = 10_000)) =
        UdpSource(context, { network.addresses(it) }, times) { loopback }

    @After
    fun close() {
        source.close()
        sender.close()
        network.close()
    }

    private fun send(text: String, to: InetAddress = here) =
        sender.send(DatagramPacket(text.toByteArray(), text.length, to, port))

    private fun open(address: String, source: UdpSource = this.source) =
        source.open(DataSpec.Builder().setUri(address).build())

    private fun UdpSource.next(most: Int = room.size) = String(room, 0, read(room, 0, most))

    @Test
    fun `it gives what comes, and a packet that is too large for the reader in parts`() {
        assertEquals(-1, open("udp://127.0.0.1:$port"))
        send("0123456")
        send("789")
        assertEquals("0123", source.next(most = 4))
        assertEquals("456", source.next())
        assertEquals("789", source.next())
        // As large as they get on this machine.
        send("x".repeat(9_000))
        assertEquals(9_000, generateSequence { source.next().length }.runningReduce(Int::plus).first { it >= 9_000 })
    }

    @Test
    fun `what lies around a transport stream isn't given on`() {
        open("udp://127.0.0.1:$port")
        // The stream's mark is a G. It stands in the frames, too: in the number, and as one of two sources.
        fun frame(first: Int, more: String = "") =
            byteArrayOf(first.toByte(), 33, 0, 'G'.code.toByte()) + ByteArray(8) + more.toByteArray(Charsets.ISO_8859_1)
        val frames = listOf(
            frame(0x80),
            frame(0x82, "GGGGGGGG"),
            frame(0x90, "\u0000\u0000\u0000\u0002GGGGGGGG"),
        )
        for (frame in frames) {
            val packet = frame + "G and more".toByteArray()
            sender.send(DatagramPacket(packet, packet.size, here, port))
            assertEquals("G and more", source.next())
        }
        // Whatever only looks like a frame is given as it is.
        for (frame in frames) {
            sender.send(DatagramPacket(frame, frame.size, here, port))
            assertEquals(frame.size, source.next().length)
        }
    }

    @Test
    fun `it listens whatever way the link names this device, or whoever sends`() {
        for (address in listOf("udp://127.0.0.1:$port", "udp://@:$port", "udp://:$port", "udp://192.0.2.7:$port", "udp://@any.example:$port")) {
            open(address)
            send("a")
            assertEquals(address, "a", source.next())
            source.close()
        }
    }

    @Test
    fun `it joins a group, and lets go of it and of the lock`() {
        // On a Mac Java gets nothing from a group of IPv4's over the loopback, and on Linux it can't bind to one of
        // IPv6's there. The device test has one of IPv4's.
        val name = if (System.getProperty("os.name") == "Linux") "239.255.71.14" else "[ff02::7114]"
        val group = InetAddress.getByName(name)
        open("udp://@$name:$port")
        val lock = UdpSource::class.java.getDeclaredField("lock").apply { isAccessible = true }
            .get(source) as WifiManager.MulticastLock
        assertTrue(lock.isHeld)
        MulticastSocket().use { sender ->
            sender.networkInterface = loopback.first()
            // What is sent to this port otherwise is somebody else's.
            send("not for the group")
            sender.send(DatagramPacket("a".toByteArray(), 1, group, port))
        }
        assertEquals("a", source.next())
        source.close()
        assertFalse(lock.isHeld)
        DatagramSocket(port, here).close()
    }

    @Test
    fun `silence is a time-out, before the first packet and after it`() {
        val patient = newSource(UdpTimes(firstMs = 900, nextMs = 300))
        open("udp://127.0.0.1:$port", patient)
        assertSilentAfter(900) { patient.next() }
        send("a")
        assertEquals("a", patient.next())
        assertSilentAfter(300) { patient.next() }
        patient.close()
    }

    private fun assertSilentAfter(ms: Long, read: () -> Unit) {
        val began = System.nanoTime()
        val error = assertThrows(DataSourceException::class.java) { read() }
        assertTrue(TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - began) >= ms)
        assertEquals(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT, error.reason)
        assertEquals(LoadFault.CONNECTION, faultOf(error))
    }

    @Test
    fun `when nobody has read for a while, what follows doesn't fit any more`() {
        val left = newSource(UdpTimes(unreadMs = 1_000))
        open("udp://127.0.0.1:$port", left)
        send("a")
        assertEquals("a", left.next())
        send("b")
        Thread.sleep(1_100)
        assertEquals(LoadFault.CONNECTION, faultOf(assertThrows(IOException::class.java) { left.next() }))
        left.close()
        // Begun anew it is as good as ever.
        open("udp://127.0.0.1:$port", left)
        send("c")
        assertEquals("c", left.next())
        left.close()
    }

    @Test
    fun `whoever waits for a packet is gone at once, and the port is free`() {
        val patient = newSource(UdpTimes())
        lateinit var error: Throwable
        val reader = thread {
            open("udp://127.0.0.1:$port", patient)
            error = runCatching { patient.next() }.exceptionOrNull()!!
            patient.close()
        }
        // To try the port would take it away from the one that is about to have it.
        waitUntil("it listens") { reader.stackTrace.any { it.methodName == "receive" } }
        reader.interrupt()
        reader.join(5_000)
        assertFalse(reader.isAlive)
        assertEquals(InterruptedIOException::class.java, error.javaClass)
        DatagramSocket(port, here).close()
    }

    @Test
    fun `an address that can't be listened to is a broken connection, and no error names it`() {
        // Somebody else has the port, and doesn't share it.
        DatagramSocket(port, here).use {
            val error = assertThrows(IOException::class.java) { open("udp://127.0.0.1:$port") }
            assertEquals(LoadFault.CONNECTION, faultOf(error))
            assertFalse("$error ${error.cause}", "$port" in "$error ${error.cause}")
        }
        // Java's own error says which name it was.
        val lost = UdpSource(context, { throw UnknownHostException(it) }) { loopback }
        val error = assertThrows(IOException::class.java) { open("udp://films.example:$port", lost) }
        assertEquals(LoadFault.CONNECTION, faultOf(error))
        assertFalse("films.example" in error.stackTraceToString())
        val nowhere = assertThrows(IOException::class.java) { open("udp://127.0.0.1:99999") }
        assertEquals(LoadFault.FINAL, faultOf(nowhere))
        assertFalse("99999" in nowhere.stackTraceToString())
    }

    // The whole player.

    /** Sends sound as a transport stream, in time, from another place in it each time. */
    private inner class Sender : Closeable {
        @Volatile
        var isOn = true

        @Volatile
        private var isOver = false

        /** With what is in it said every second, for whoever comes later. */
        private val packets = (0 until 60).map { transportStream(50_000 + it * 960L, ms = 960) }.reduce(ByteArray::plus).let { all ->
            (0 until all.size / 1_316).map { all.copyOfRange(it * 1_316, (it + 1) * 1_316) }
        }
        private val thread = thread {
            val bytesPerMs = packets.size * 1_316 / 57_600.0
            val began = System.nanoTime()
            for ((i, packet) in packets.withIndex()) {
                val dueMs = i * 1_316 / bytesPerMs
                while (!isOver && (System.nanoTime() - began) / 1e6 < dueMs) Thread.sleep(1)
                if (isOver) break
                if (isOn) sender.send(DatagramPacket(packet, packet.size, here, port))
            }
        }

        override fun close() {
            isOver = true
            thread.join()
        }
    }

    private fun play(isLiveHint: Boolean? = true) {
        bench.isReal = true
        bench.openNetwork = { net.open(it.copy(isLiveHint = isLiveHint)) }
        // The app may take it for anything.
        bench.player.open(bench.request(1, isLocal = false, uri = "udp://@127.0.0.1:$port", type = MediaTypeMessage.HLS))
    }

    @Test
    fun `a channel plays, comes back after a break, and leaves nothing behind`() {
        play()
        Sender().use {
            bench.runUntil("it plays") { bench.now.playing }
            assertFalse(bench.now.isSeekable)
        }
        bench.runUntil("the break shows") { bench.now.state == PlaybackStateMessage.BUFFERING }
        bench.runUntil("the app hears of it") { bench.events.any { it.kind == EventKindMessage.FAILED } }
        val said = bench.events.last { it.kind == EventKindMessage.FAILED }
        assertEquals(FailureKindMessage.NETWORK to true, said.failureKind to said.recoverable)
        Sender().use {
            bench.runUntil("it plays again") { bench.now.playing }
        }
        bench.player.stop()
        bench.runUntil("nobody listens") { runCatching { DatagramSocket(port, here).close() }.isSuccess }
        assertTrue(bench.snapshots.none { it.state == PlaybackStateMessage.ENDED })
    }

    @Test
    fun `where nothing ever comes the app hears of the network`() {
        play()
        bench.speed = 4
        bench.runUntil(PlaybackStateMessage.FAILED)
        assertEquals(FailureKindMessage.NETWORK, bench.events.last { it.kind == EventKindMessage.FAILED }.failureKind)
    }
}
