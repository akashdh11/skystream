package com.example.flutter_torrent_server

import android.os.Handler
import android.os.Looper
import android.os.SystemClock

/**
 * How often TorrServer is asked who reads, which also keeps the torrent
 * loaded. A request gives it another minute (`GetTorrent`), but a reader that
 * closes sets what is left to 30 s (`CloseReader`): a look every 30 s could
 * come just too late, and a torrent that comes back from its hash alone has
 * lost its trackers.
 */
internal const val LOOK_EVERY_MS = 20_000L

/**
 * How long nobody may read before the other player is taken for closed. One
 * that has loaded the film's end closes its request and plays on from its
 * buffer, and that must not cut the film off. So long without any answer, the
 * server is taken for gone: a busy device can miss a few looks in a row while
 * it plays.
 */
internal const val NO_READER_LIMIT_MS = 10 * 60_000L

/**
 * How long an open reader may stand still. A player that is paused keeps its
 * request open, and one that was left paused never closes it.
 */
internal const val PAUSE_LIMIT_MS = 30 * 60_000L

/** What the notification says, in the app's language. */
internal data class HoldWords(
    /** The notification channel's name in Android's settings. */
    val channel: String,
    val title: String,
    val text: String,
    /** The button that ends the hold. */
    val stop: String,
)

/** The foreground service, as [ExternalHold] uses it. */
internal interface HoldPlace {
    /**
     * Calls `startForeground` with a notification of [words], or of the app's
     * name without any. Throws when Android refuses.
     */
    fun show(words: HoldWords?)

    /** Ends the service, and the notification with it. */
    fun leave()

    /** Writes [line] to a debug build's log. */
    fun log(line: String)
}

/**
 * An external player's hold on this process's TorrServer: the foreground
 * service that keeps Android from freezing the process stands as long as it
 * lasts. The engine that began it can go meanwhile, so nothing here needs Dart
 * to end it.
 *
 * All of it runs on the main thread.
 */
internal class ExternalHold(
    /** Runs a body that many ms from now, and returns what cancels it. */
    private val later: (Long, () -> Unit) -> () -> Unit,
    /** Asks for [SharedTorrServer.readers]; the answer is null when that failed. */
    private val look: (String, (List<Int>?) -> Unit) -> Unit,
    /** Stops TorrServer if that engine started it last. */
    private val stopServerOf: (Any) -> Unit,
    /** Milliseconds that never jump and count the device's sleep. */
    private val now: () -> Long,
) {
    /**
     * The engines that began this hold or took it over, each with what tells
     * its Dart side that the hold is over: null once the engine is gone.
     */
    private val holders = LinkedHashMap<Any, (() -> Unit)?>()

    /** Who reads; null while nothing is held. */
    private var watch: ReaderWatch? = null

    /** The last hold's, also after its end: its service may come up only then. */
    private var words: HoldWords? = null

    /** Whether the service was asked for and hasn't come up yet. */
    private var starting = false

    /** The service, once it stands. */
    private var place: HoldPlace? = null

    /** The engines that wait to hear whether the hold stands. */
    private val answers = mutableListOf<Pair<Any, (Boolean) -> Unit>>()

    private var cancelLook: () -> Unit = {}

    /**
     * Begins a hold for [engine], or lets the one that stands go on for it.
     * [answer] gets true once the service stands, and false when Android
     * refuses it or the hold ends first.
     */
    fun begin(
        engine: Any,
        words: HoldWords?,
        startService: () -> Unit,
        tellDart: () -> Unit,
        answer: (Boolean) -> Unit,
    ) {
        holders[engine] = tellDart
        this.words = words
        watch = ReaderWatch(now)
        answers += engine to answer
        if (place != null) return stands()
        // One that was asked for answers when it comes up.
        if (starting) return
        starting = true
        try {
            startService()
        } catch (error: Throwable) {
            starting = false
            end()
        }
    }

    /**
     * [engine] holds nothing for an external player any more. It may never have
     * known of the hold, which an engine before it left behind.
     */
    fun release(engine: Any) = end(askedBy = engine)

    /** The notification's button, or Android's time limit. */
    fun stop() = end()

    /**
     * [engine] is gone. Returns whether the hold keeps the server that it
     * started; it is stopped with the hold then.
     */
    fun keepsServerOf(engine: Any): Boolean {
        if (engine !in holders) return false
        holders[engine] = null
        return true
    }

    /**
     * The service was started. Android ends an app whose service goes before
     * its `startForeground`, so that comes first, also when nobody wants the
     * service by now.
     */
    fun started(service: HoldPlace) {
        starting = false
        val refused = runCatching { service.show(words) }.isFailure
        if (refused || watch == null) {
            service.leave()
            return end()
        }
        place = service
        stands()
    }

    /** Android has ended [service]. */
    fun gone(service: HoldPlace) {
        if (place === service) end()
    }

    /**
     * [engine] adds a torrent, the one the external player is to play if the
     * hold is this engine's. What it returns takes the torrent's hash, or null
     * when the add failed.
     */
    fun adding(engine: Any): (String?) -> Unit {
        val watch = watch
        if (watch == null || engine !in holders) return {}
        val add = watch.adding()
        return { hash ->
            watch.added(add, hash?.ifEmpty { null })
            if (watch === this.watch && place != null) lookNow()
        }
    }

    private fun stands() {
        answerAll(true)
        lookNow()
    }

    private fun answerAll(stands: Boolean) {
        val waiting = answers.toList()
        answers.clear()
        waiting.forEach { (_, answer) -> answer(stands) }
    }

    /** Looks who reads, now and every [LOOK_EVERY_MS] from now on. */
    private fun lookNow() {
        val watch = watch ?: return
        cancelLook()
        cancelLook = later(LOOK_EVERY_MS, ::lookNow)
        val hash = watch.hash
        if (hash == null) {
            if (watch.waitedInVain()) end()
            return
        }
        look(hash) { pieces ->
            // Of this hold, and of the torrent it plays now.
            if (watch !== this.watch || hash != watch.hash) return@look
            val over = watch.looked(pieces)
            place?.log(watch.describe(pieces) + if (over) ", so it ends" else "")
            if (over) end()
        }
    }

    /**
     * Ends the hold and leaves nothing of it. Each engine that is still there
     * lets its own hold go, and stops the server by its own rules; one that is
     * gone can't, so its server stops here. [askedBy] knows already, and one
     * that waits for its answer learns it from that.
     */
    private fun end(askedBy: Any? = null) {
        cancelLook()
        cancelLook = {}
        watch = null
        val service = place
        place = null
        service?.leave()
        val held = holders.toList()
        holders.clear()
        val knows = answers.map { (engine, _) -> engine } + askedBy
        for ((engine, tellDart) in held) {
            if (tellDart == null) stopServerOf(engine)
            else if (engine !in knows) tellDart()
        }
        answerAll(false)
    }

    companion object {
        /** This process's. */
        val instance = SharedTorrServer.instance.let { shared ->
            ExternalHold(
                later = ::onMainLater,
                look = { hash, answer ->
                    // No thread can be made for it when memory is short.
                    runCatching {
                        shared.call {
                            val pieces = runCatching { shared.readers(hash) }.getOrNull()
                            onMainLater(0) { answer(pieces) }
                        }
                    }.onFailure { answer(null) }
                },
                stopServerOf = { engine -> shared.goThread { shared.stopServerOf(engine) } },
                now = SystemClock::elapsedRealtime,
            )
        }
    }
}

private fun onMainLater(delayMs: Long, body: () -> Unit): () -> Unit {
    val main = Handler(Looper.getMainLooper())
    val task = Runnable(body)
    main.postDelayed(task, delayMs)
    return { main.removeCallbacks(task) }
}

/** Tells from TorrServer's open readers when the external player is done. */
internal class ReaderWatch(private val now: () -> Long) {
    /** The torrent to look at; null until its add is answered. */
    var hash: String? = null
        private set

    /** The newest add's number, and whether it still waits: minutes, for a cold magnet. */
    private var add = 0
    private var waits = false

    /** When a reader was last seen open, and when one last moved. */
    private var openAt = now()
    private var movedAt = now()

    /** Where the readers stood at the last look, sorted: TorrServer lists them in any order. */
    private var stoodAt = emptyList<Int>()

    /** When a look was last answered. */
    private var answeredAt = now()

    /** A torrent is being added, in place of any before it. Returns the add's number. */
    fun adding(): Int {
        hash = null
        waits = true
        add += 1
        return add
    }

    /** The add of that [number] was answered; only the newest one counts. */
    fun added(number: Int, hash: String?) {
        if (number != add) return
        waits = false
        this.hash = hash
        openAt = now()
        movedAt = now()
        answeredAt = now()
    }

    /** Whether there has been no torrent, and none on its way, for too long. */
    fun waitedInVain(): Boolean {
        if (waits) openAt = now()
        return now() - openAt >= NO_READER_LIMIT_MS
    }

    /**
     * Takes in one look: the piece each open reader stands at, or null when
     * the server gave no answer, which says nothing about reading. Returns
     * whether the external player is done, or the server gone.
     */
    fun looked(pieces: List<Int>?): Boolean {
        if (pieces == null) return now() - answeredAt >= NO_READER_LIMIT_MS
        answeredAt = now()
        val standAt = pieces.sorted()
        val moved = standAt != stoodAt
        stoodAt = standAt
        if (standAt.isEmpty()) return now() - openAt >= NO_READER_LIMIT_MS
        openAt = now()
        if (moved) movedAt = now()
        return now() - movedAt >= PAUSE_LIMIT_MS
    }

    /** The last look in one line. */
    fun describe(pieces: List<Int>?): String {
        if (pieces == null) return "look: no answer for ${(now() - answeredAt) / 1000} s"
        val quietSince = if (pieces.isEmpty()) openAt else movedAt
        return "look: readers ${pieces.size}, pieces ${pieces.sorted()}, " +
            "quiet ${(now() - quietSince) / 1000} s"
    }
}
