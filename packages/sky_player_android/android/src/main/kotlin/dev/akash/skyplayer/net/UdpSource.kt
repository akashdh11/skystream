package dev.akash.skyplayer.net

import android.content.Context
import android.net.ConnectivityManager
import android.net.Uri
import android.net.wifi.WifiManager
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSpec
import java.io.IOException
import java.io.InterruptedIOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.MulticastSocket
import java.net.NetworkInterface
import java.net.SocketAddress
import java.net.SocketTimeoutException

/** VLC's, for a link that names none. */
private const val DEFAULT_PORT = 1234

/** The largest packet there can be. What doesn't fit would be cut off without a word. */
private const val PACKET_BYTES = 65_535

/** Of its header, without the parts that may follow. */
private const val RTP_BYTES = 12
private const val RTP_VERSION = 2

/** Each packet of a transport stream begins with it. */
private const val TS_MARK = 0x47

/** What the system is asked to keep for us while the player builds its decoders. It gives what it likes. */
private const val SYSTEM_BYTES = 512 * 1024

/** How long a thread that waits for a packet may take to see that nobody wants it any more. */
private const val LOOK_MS = 200

/** The numbers of a [UdpSource]. A test shortens them. */
internal class UdpTimes(
    /** For the first packet. A router may take seconds to send a group's packets here, too. */
    val firstMs: Long = 8_000,
    /** For each packet after it. */
    val nextMs: Long = 4_000,
    /** For so long nobody may ask for the next packet. The system drops what comes then. */
    val unreadMs: Long = 4_000,
)

/**
 * What is sent to a port of this device, or to a group that it joins (`udp://@239.1.1.1:5000`, as VLC writes it).
 *
 * There is no server to ask: nobody sends anything twice, and the stream goes on whether somebody reads or not. So
 * the connection counts as broken when nothing comes, and also when nobody has read for a while, as after a pause that
 * has filled the buffer. What the player has plays on in both cases. Then it begins anew, with what is sent by then:
 * the time stamps on the other side of a gap may be anywhere.
 *
 * Not Media3's `UdpDataSource`: after a stop that keeps its thread and its port for up to eight seconds, so the next
 * ExoPlayer couldn't have the port; it listens to a device's own address only, where a link may name the sender's; and
 * it throws at a link without a port, and at groups on some TV boxes, for it doesn't say by which network to join.
 */
internal class UdpSource(
    context: Context,
    private val lookup: (host: String) -> List<InetAddress>,
    private val times: UdpTimes = UdpTimes(),
    private val networks: () -> List<NetworkInterface> = { networksOf(context) },
) : BaseDataSource(/* isNetwork = */ true) {
    private val context = context.applicationContext
    private val packet = DatagramPacket(ByteArray(PACKET_BYTES), PACKET_BYTES)

    /** How much of [packet] was given on. */
    private var given = 0
    private var address: Uri? = null
    private var socket: DatagramSocket? = null
    private var lock: WifiManager.MulticastLock? = null

    /** When the last packet was read, or null before the first. */
    private var lastAtMs: Long? = null
    private var isStarted = false

    override fun open(dataSpec: DataSpec): Long {
        address = dataSpec.uri
        lastAtMs = null
        packet.length = 0
        given = 0
        transferInitializing(dataSpec)
        try {
            listen(dataSpec.uri)
        } catch (_: IOException) {
            // Its words may hold the address.
            throw brokenConnection()
        } catch (_: SecurityException) {
            throw brokenConnection()
        } catch (_: IllegalArgumentException) {
            // There is no such port.
            throw malformed()
        }
        isStarted = true
        transferStarted(dataSpec)
        return C.LENGTH_UNSET.toLong()
    }

    private fun listen(address: Uri) {
        val port = if (address.port > 0) address.port else DEFAULT_PORT
        val host = address.host?.takeIf { it.isNotEmpty() }?.let { lookup(it).first() }
        if (host?.isMulticastAddress == true) {
            hold()
            val socket = MulticastSocket(null as SocketAddress?).also { socket = it }
            // Bound to the group, or what is sent to others on this port would come too.
            socket.begin(InetSocketAddress(host, port))
            socket.join(InetSocketAddress(host, port))
        } else {
            val isOurs = host != null && NetworkInterface.getByInetAddress(host) != null
            val socket = DatagramSocket(null as SocketAddress?).also { socket = it }
            socket.begin(if (isOurs) InetSocketAddress(host, port) else InetSocketAddress(port))
        }
    }

    private fun DatagramSocket.begin(place: InetSocketAddress) {
        reuseAddress = true
        receiveBufferSize = SYSTEM_BYTES
        soTimeout = LOOK_MS
        bind(place)
    }

    private fun MulticastSocket.join(group: InetSocketAddress) {
        var error: IOException? = null
        // Not by two networks: each packet would come twice.
        for (network in networks()) {
            try {
                return joinGroup(group, network)
            } catch (e: IOException) {
                error = e
            }
        }
        throw error ?: IOException()
    }

    /** Without this Android's Wi-Fi leaves out what is sent to a group. Some TV boxes have no Wi-Fi at all. */
    private fun hold() {
        try {
            lock = context.getSystemService(WifiManager::class.java)?.createMulticastLock("SkyPlayer")?.apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: RuntimeException) {
            // No permission, or too many of them. Over a cable it plays all the same.
        }
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        while (given == packet.length) receive()
        val count = minOf(length, packet.length - given)
        packet.data.copyInto(buffer, offset, given, given + count)
        given += count
        return count
    }

    private fun receive() {
        val socket = checkNotNull(socket)
        val beganMs = nowMs()
        val last = lastAtMs
        if (last != null && beganMs - last > times.unreadMs) throw brokenConnection()
        while (true) {
            if (Thread.interrupted()) throw InterruptedIOException()
            try {
                packet.length = PACKET_BYTES
                socket.receive(packet)
                break
            } catch (_: SocketTimeoutException) {
                packet.length = given
                if (nowMs() - beganMs > if (last == null) times.firstMs else times.nextMs) throw silence()
            } catch (_: IOException) {
                packet.length = given
                throw brokenConnection()
            }
        }
        given = frameBytes()
        lastAtMs = nowMs()
        bytesTransferred(packet.length)
    }

    /**
     * How much of the [packet] lies before its transport stream. Many senders put that into RTP (RFC 3550, 5.1) and
     * give out a link like any other. Media3 would look for the stream's mark in the frame, too, and sometimes find it.
     */
    private fun frameBytes(): Int {
        fun byte(at: Int) = if (at < packet.length) packet.data[at].toInt() and 0xff else 0
        if (byte(0) shr 6 != RTP_VERSION) return 0
        val sources = RTP_BYTES + 4 * (byte(0) and 0x0f)
        val hasMore = byte(0) and 0x10 != 0
        val size = if (hasMore) sources + 4 + 4 * (byte(sources + 2) shl 8 or byte(sources + 3)) else sources
        return if (byte(size) == TS_MARK) size else 0
    }

    override fun getUri(): Uri? = address

    override fun close() {
        address = null
        // It leaves its group with this.
        socket?.close()
        socket = null
        lock?.takeIf { it.isHeld }?.release()
        lock = null
        if (!isStarted) return
        isStarted = false
        transferEnded()
    }
}

/** Nothing comes where something should. Media3 tries again. */
internal fun silence() =
    DataSourceException("Nothing comes", PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT)

internal fun isSilence(error: IOException?) =
    (error as? DataSourceException)?.reason == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT

/**
 * By which networks a group can be joined. The one that the device uses comes first, the device itself last. A
 * tunnel (VPN) or a mobile network can be joined too, but no group's packets come that way.
 */
private fun networksOf(context: Context): List<NetworkInterface> {
    val android = context.getSystemService(ConnectivityManager::class.java)
    val used = android.getLinkProperties(android.activeNetwork)?.interfaceName
    val all = NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
    return all.filter { it.isUp && it.supportsMulticast() }.sortedBy {
        when {
            it.isLoopback -> 3
            it.isPointToPoint -> 2
            it.name == used -> 0
            else -> 1
        }
    }
}
