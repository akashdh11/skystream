package dev.akash.skyplayer.errors

import android.content.Context
import android.net.ConnectivityManager
import android.net.ConnectivityManager.NetworkCallback
import android.net.Network
import android.os.Build
import java.io.Closeable

/**
 * Tells [onChange] whether there is a network that this app may use: at once when there is none, and then
 * with each change, on a thread of Android's. Where Android doesn't let us listen there always is one, or
 * an outage would never be over.
 *
 * And it tells [onOther] when that is another network than the last one, just before [onChange] where both have
 * something to hear: from Wi-Fi to mobile data, from cable to Wi-Fi, or the same Wi-Fi after a break, which is a new
 * network for Android. What was connected over the old one lives for another thirty seconds at the most, and may be
 * silent at once. The first network after the start is no other, and neither is one whose abilities change.
 *
 * One open has one of these, and closes it.
 */
internal class Connectivity(
    context: Context,
    private val level: Int = Build.VERSION.SDK_INT,
    private val onOther: () -> Unit = {},
    private val onChange: (Boolean) -> Unit,
) : Closeable {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    private var current: Network? = null

    /** The last one that we might use, and whether it has gone since. */
    private var last: Network? = null
    private var hasGone = false
    private var isThere = true
    private var hasSpoken = false
    private var isClosed = false

    private val callback = object : NetworkCallback() {
        override fun onAvailable(network: Network) {
            // Since Android 10 it goes on to say whether we may use it: not in the background with data
            // saving on, for example.
            if (level < Build.VERSION_CODES.Q) tell(network, true)
        }

        override fun onBlockedStatusChanged(network: Network, blocked: Boolean) = tell(network, !blocked)

        override fun onLost(network: Network) = tell(network, false, isGone = true)
    }

    private val isListening = listen()

    private fun listen(): Boolean {
        val isOnline: Boolean
        try {
            // Without a network the callback says nothing at all.
            isOnline = manager.activeNetwork != null
            manager.registerDefaultNetworkCallback(callback)
        } catch (_: RuntimeException) {
            // An app may have a hundred of them, and some Android 11 say that it isn't who it is.
            return false
        }
        synchronized(this) { if (!isOnline && !hasSpoken) change(false) }
        return true
    }

    private fun tell(network: Network, isUsable: Boolean, isGone: Boolean = false) {
        synchronized(this) {
            hasSpoken = true
            // The one before may go when the next is there already.
            val isOld = !isUsable && current != null && current != network
            if (isClosed || isOld) return
            current = network
            if (isGone) hasGone = true
            if (isUsable) uses(network)
            change(isUsable)
        }
    }

    private fun uses(network: Network) {
        val isOther = last != null && (network != last || hasGone)
        last = network
        hasGone = false
        if (isOther) onOther()
    }

    private fun change(isUsable: Boolean) {
        if (isThere == isUsable) return
        isThere = isUsable
        onChange(isUsable)
    }

    override fun close() {
        synchronized(this) { isClosed = true }
        if (isListening) manager.unregisterNetworkCallback(callback)
    }
}
