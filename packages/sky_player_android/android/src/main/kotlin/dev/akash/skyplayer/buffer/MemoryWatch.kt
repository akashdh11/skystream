package dev.akash.skyplayer.buffer

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.os.SystemClock
import java.util.concurrent.Executor
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/**
 * Says how much the buffer may hold while one film is open. That is the budget, until the device
 * runs short of memory: each sign of that halves it, for the rest of this film.
 *
 * It must be closed with the film, or Android holds on to it. A player that is built anew for the
 * same film goes on with the same watch.
 */
internal class MemoryWatch(
    context: Context,
    budget: ByteBudget,
    /** From Android 14 on an app in use gets no sign from the system, so it has to ask. */
    private val asks: Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE,
    private val worker: Executor = questions,
    /** How much is in use of all that Java may take, from 0 to 1. */
    private val heap: () -> Double = ::heapInUse,
    private val now: () -> Long = SystemClock::elapsedRealtime,
    /** Gives back what somebody else has for this film, and tells whether there was any. That goes first. */
    private val giveBack: () -> Boolean = { false },
) : ComponentCallbacks2, AutoCloseable {
    /** The most the buffer may hold now. It never grows. */
    @Volatile
    var capBytes: Int = budget.capBytes
        private set

    private val app = context.applicationContext
    private val system = app.getSystemService(ActivityManager::class.java)
    private var lastSignMs = NEVER

    @Volatile
    private var isClosed = false

    @Volatile
    private var askedMs = NEVER

    @Volatile
    private var isAsking = false
    private val question = Runnable {
        if (isShort()) runsLow()
        isAsking = false
    }

    /**
     * No sign of Android's tells of the app's own heap, in which all of the buffer lies. An MP4 of three hours has
     * its index there too, 12 MB for each of its sounds.
     */
    private fun isShort(): Boolean {
        val memory = ActivityManager.MemoryInfo()
        if (asks) system?.getMemoryInfo(memory)
        return memory.lowMemory || halved(capBytes) < capBytes && heap() > FULL
    }

    init {
        app.registerComponentCallbacks(this)
    }

    /**
     * The load control says so whenever it lets Media3 load, on the playback thread. With more
     * held than allowed nothing loads, so the next question comes only when the last answer has
     * been carried out, and none comes when there is no player any more.
     */
    fun somethingLoads() {
        if (isClosed || isAsking || now() - askedMs < EVERY_MS) return
        askedMs = now()
        isAsking = true
        try {
            worker.execute(question)
        } catch (_: OutOfMemoryError) {
            // No thread to be had ("pthread_create failed"). That's an answer, too.
            isAsking = false
            runsLow()
        }
    }

    override fun onTrimMemory(level: Int) {
        if (saysMemoryIsLow(level)) runsLow()
    }

    @Suppress("OVERRIDE_DEPRECATION") // Up to Android 13 it's still a sign.
    override fun onLowMemory() = runsLow()

    override fun onConfigurationChanged(newConfig: Configuration) = Unit

    /** Less can be had from now on. Android gives several signs of the same shortage, one right after the other. */
    @Synchronized
    fun runsLow() {
        if (isClosed || now() - lastSignMs < EVERY_MS) return
        lastSignMs = now()
        if (!giveBack()) capBytes = halved(capBytes)
    }

    @Synchronized
    override fun close() {
        isClosed = true
        app.unregisterComponentCallbacks(this)
    }

    private companion object {
        const val EVERY_MS = 10_000L
        const val NEVER = -EVERY_MS

        /** With the buffer within its budget, a third of the heap at most, something else has taken so much. */
        const val FULL = 0.85

        /** What only waits to be collected isn't in use. */
        fun heapInUse(): Double {
            val java = Runtime.getRuntime()
            fun inUse() = (java.totalMemory() - java.freeMemory()).toDouble() / java.maxMemory()
            if (inUse() > FULL) java.gc()
            return inUse()
        }

        /** One thread for all, which ends when nobody has asked for a while. */
        val questions = ThreadPoolExecutor(1, 1, 15, TimeUnit.SECONDS, LinkedBlockingQueue()) {
            Thread(it, "SkyPlayer:memory")
        }.apply { allowCoreThreadTimeOut(true) }
    }
}
