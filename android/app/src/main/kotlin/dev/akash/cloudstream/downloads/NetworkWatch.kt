package dev.akash.skystream.downloads

import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.MainThread

/**
 * The system's network (plan 5C, R6). While somebody listens [changed] hears that there is none any
 * more, that there is one again, and that there is another one: each change once, and what was
 * missed before that as the first. What Android says when one begins to listen isn't a change when
 * it is what [isThere] has answered.
 */
@MainThread
class NetworkWatch(
    private val connectivity: ConnectivityManager,
    private val changed: (Boolean) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private var listener: Listener? = null
    private var network: Network? = null

    /** What has been said last. */
    private var wasThere = true

    /**
     * The one that Android has handed to the job that runs. For the app itself there can still be
     * none in that moment: with the battery saver or the data saver it is only let through because
     * the job runs.
     */
    var handed: Network? = null

    /** Whether there is one now. That counts as said, and only what differs from it is a change. */
    fun isThere(): Boolean {
        network = current()
        wasThere = network != null
        return wasThere
    }

    private fun current(): Network? = connectivity.activeNetwork ?: handed

    var isOn: Boolean
        get() = listener != null
        set(now) = when {
            now == isOn -> {}
            now -> start()
            else -> stop()
        }

    private fun start() {
        val made = Listener()
        listener = made
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                connectivity.registerDefaultNetworkCallback(made, main)
            } else {
                connectivity.registerDefaultNetworkCallback(made)
            }
        } catch (error: RuntimeException) {
            // Some devices throw here without a reason, and WorkManager lives with it as well. The
            // engine finds out by itself that a connection is dead.
            Log.w(TAG, "The network isn't followed (${error.javaClass.simpleName})")
            listener = null
        }
        network = current()
        val isThereNow = network != null
        if (isThereNow != wasThere) tell(isThereNow)
    }

    private fun stop() {
        val old = listener ?: return
        listener = null
        connectivity.unregisterNetworkCallback(old)
    }

    private fun tell(isThereNow: Boolean) {
        wasThere = isThereNow
        changed(isThereNow)
    }

    private inner class Listener : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = onMain {
            if (network != this@NetworkWatch.network) {
                this@NetworkWatch.network = network
                tell(true)
            }
        }

        /**
         * Of a change from one network to another only [onAvailable] is said, or the job is handed
         * the new one.
         */
        override fun onLost(network: Network) = onMain {
            if (network == handed) handed = null
            if (network == this@NetworkWatch.network) {
                this@NetworkWatch.network = handed
                tell(handed != null)
            }
        }

        /** Below Android 8 it is called on a thread of the system's. A late word isn't heard. */
        private fun onMain(work: () -> Unit) {
            if (Looper.myLooper() != Looper.getMainLooper()) {
                main.post { onMain(work) }
            } else if (listener === this) {
                work()
            }
        }
    }

    private companion object {
        const val TAG = "Downloads"
    }
}
