package dev.akash.skyplayer.net

import androidx.media3.common.PlaybackException
import androidx.media3.datasource.DataSourceException
import java.io.IOException
import java.io.InterruptedIOException
import okhttp3.Call
import okhttp3.EventListener
import okhttp3.OkHttpClient

/**
 * We have hung up ourselves, to ask for the same over a new connection ([SourceNetwork.startAfresh]). That is no fault
 * of the host's, and nobody counts it or waits for it. Whoever knows nothing of this takes it for a connection that
 * broke.
 */
internal class HungUp : DataSourceException("We hung up", PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED)

/**
 * The web requests that run, so that all of them can be ended at once. Only the last [MOST] are known. No stream has
 * that many, and what is over isn't among them.
 */
internal class RunningCalls {
    private val calls = ArrayDeque<Call>()

    /** How often they were ended. A request that breaks and finds another number than it began with was ended here. */
    @Volatile
    var hangUps = 0
        private set

    /**
     * The same client, but its requests are known here while they run.
     *
     * An interceptor would hear of a request on a thread of OkHttp's, and late: one that is just beginning would be
     * missed. `RealCall.enqueue` tells the listener first of all, on the thread of who asks.
     */
    fun over(client: OkHttpClient): OkHttpClient = client.alsoTelling { ear }

    private val ear = object : EventListener() {
        override fun callStart(call: Call) {
            hold(call)
            // Whoever interrupts a loader and then calls [cancel] would miss a request that is just beginning.
            if (Thread.currentThread().isInterrupted) {
                // It never begins, so nobody will say that it has ended.
                drop(call)
                throw InterruptedIOException("Canceled")
            }
        }

        override fun callEnd(call: Call) = drop(call)

        override fun callFailed(call: Call, ioe: IOException) = drop(call)
    }

    /** Ends all that run. Closing a connection may write to the network: not for the main thread. */
    fun cancel() = take().forEach(Call::cancel)

    /** Those that run, for whoever ends them on another thread. What begins after this isn't among them. */
    fun take(): List<Call> = synchronized(calls) {
        hangUps++
        calls.toList().also { calls.clear() }
    }

    private fun hold(call: Call) = synchronized(calls) {
        if (calls.size == MOST) calls.removeFirst()
        calls.addLast(call)
    }

    private fun drop(call: Call) {
        synchronized(calls) { calls.remove(call) }
    }

    private companion object {
        const val MOST = 8
    }
}
