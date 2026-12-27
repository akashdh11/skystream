package com.example.flutter_torrent_server

/**
 * What [ExternalHold] has of Android: a service that comes up when [comeUp]
 * says so (at once with [atOnce]), and a clock that only [pass] moves.
 */
internal class FakeAndroid(
    stopServerOf: (Any) -> Unit,
    look: (String, (List<Int>?) -> Unit) -> Unit,
    private val atOnce: Boolean = false,
) : HoldPlace {
    /** One whose looks and stops go to TorrServer, as in the app. */
    constructor(shared: SharedTorrServer, main: MainThread) : this(
        stopServerOf = { engine -> shared.goThread { shared.stopServerOf(engine) } },
        look = { hash, answer ->
            shared.call {
                val pieces = runCatching { shared.readers(hash) }.getOrNull()
                main.post(0) { answer(pieces) }
            }
        },
        atOnce = true,
    )

    val hold = ExternalHold(::later, look, stopServerOf, now = { time })

    /** What the service was asked for, in order: `start`, `show <title>`, `leave`. */
    val log = mutableListOf<String>()

    /** What a debug build's log has. */
    val lines = mutableListOf<String>()

    var refusesStart = false
    var refusesShow = false

    private var time = 0L
    private val timers = mutableListOf<Pair<Long, () -> Unit>>()

    /** How many waits are left. */
    val waits get() = timers.size

    fun startService() {
        log += "start"
        // ForegroundServiceStartNotAllowedException is one.
        if (refusesStart) throw IllegalStateException("not in front")
        if (atOnce) comeUp()
    }

    /** The service's `onStartCommand`. */
    fun comeUp() = hold.started(this)

    /** Lets [ms] go by, with every wait that ends in them. */
    fun pass(ms: Long) {
        val until = time + ms
        while (true) {
            val next = timers.filter { it.first <= until }.minByOrNull { it.first } ?: break
            timers -= next
            time = next.first
            next.second()
        }
        time = until
    }

    /** The device sleeps for [ms]: the clock goes on, and no wait ends. */
    fun sleep(ms: Long) {
        time += ms
        timers.replaceAll { (at, body) -> at + ms to body }
    }

    override fun show(words: HoldWords?) {
        log += "show ${words?.title}"
        if (refusesShow) throw SecurityException("six hours are used up")
    }

    override fun leave() {
        log += "leave"
    }

    override fun log(line: String) {
        lines += line
    }

    private fun later(delayMs: Long, body: () -> Unit): () -> Unit {
        val timer = time + delayMs to body
        timers += timer
        return { timers.removeAll { it === timer } }
    }
}
