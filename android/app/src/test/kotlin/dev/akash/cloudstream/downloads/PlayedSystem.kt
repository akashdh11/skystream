package dev.akash.skystream.downloads

/**
 * All that [Keeper] needs of Android, played: a clock that only the test moves, an engine that says
 * what the test has it say, and a system that gives a host or refuses it.
 *
 * It isn't kinder than Android: a host comes later than it was asked for, what was planned comes
 * once and is gone, a timer stands still while the device sleeps, and a loader writes on for nine
 * seconds after its engine was destroyed.
 */
class PlayedSystem(var kept: Kept = Kept(), var last: ProcessEnd? = null) : KeeperPorts {
    private class Later(val at: Long, val what: () -> Unit)

    var now = 1_000_000L
    var wallAt = 1_800_000_000_000L
    var wakeAt: Long? = null
    private val later = mutableListOf<Later>()

    /** Every order, in its order. */
    val orders = mutableListOf<String>()
    val told = mutableListOf<Boolean>()

    /** How many engines there are that may still write: two would spoil a film. */
    var alive = 0
    var isUp = false
    private var lives = 0
    private val starts = mutableListOf<Long>()

    /** How many may start within a minute. One that the app asks for starts at any time. */
    var startsMost = 3

    /** What an engine says by itself, as soon as it is ready. Null: the test speaks for it. */
    var says: (() -> Need)? = null

    /** An app that waits for it can have work for an engine before that has said `ready`. */
    var isNeedFirst = false
    var answers = true
    var pauseWorks: Boolean? = true
    var leaves = true

    var host = false
    var isHostAsked = false
    var hostIsRefused = false
    var hostTakes = 50L

    /** Android 12 and 13: a service that has gone doesn't come again while the app is away. */
    var isLastHost = false

    var back: Back? = null
    var plans = 0
    private var plan = 0

    /** How much too early, by the keeper's clock, the next that was planned for a time comes. */
    var early = 0L

    /** Timers stand still, unless the processor is held. What the system has planned comes. */
    var isAsleep = false
    var isMemory = true
    var isNetwork = true
    var awake = false to false
    var noMemoryShown = 0
    var isNoMemory = false
    var waitingShown = 0
    var writes = 0
    lateinit var keeper: Keeper

    private var isJob = false

    /**
     * Whether the system has Android 14's job, if one was left. It takes a new one only from an app
     * that is on the screen, and else says nothing of it to the keeper.
     */
    private var isPlanned = kept.goesOn

    /** How many jobs were sent away in the moment they came, and how many would have flashed. */
    var sentAway = 0
    var flashes = 0

    fun keeper(isJob: Boolean = false) = Keeper(this, isJob).also {
        this.isJob = isJob
        keeper = it
    }

    /** The process ends, and another one begins with what was kept. Its keeper isn't made yet. */
    fun next(end: ProcessEnd?) = PlayedSystem(kept, end).also {
        it.now = now
        it.wallAt = wallAt
    }

    private fun later(ms: Long, what: () -> Unit) {
        later += Later(now + ms, what)
    }

    /** Lets [ms] go by, and calls the keeper whenever it wanted that. */
    fun pass(ms: Long) {
        val end = now + ms
        var turns = 0
        while (true) {
            val wake = wakeAt.takeUnless { isAsleep && !awake.first }
            val next = later.minByOrNull { it.at }
            val at = maxOf(now, listOfNotNull(wake, next?.at).minOrNull() ?: break)
            if (at > end) break
            turns = if (at == now) turns + 1 else 0
            check(turns < 20) { "It turns in a circle: $orders" }
            wallAt += at - now
            now = at
            if (next != null && next.at <= at) {
                later.remove(next)
                next.what()
            } else {
                wakeAt = null
                keeper.look()
                check(wakeAt != now) { "It turns in a circle: $orders" }
            }
        }
        wallAt += end - now
        now = end
    }

    /** Lets all come that is under way. */
    fun settle() = pass(SECOND)

    fun count(what: String) = orders.count { it == what }

    /** In about how many minutes something is planned, or null. */
    val backIn get() = (back as? Back.At)?.let { (it.at - now + MINUTE / 2) / MINUTE }

    /** What the keeper has heard of the network, or was answered. */
    private var wasNetwork = true

    /** The network changes. The job that waits for one comes too. Without either nobody listens. */
    fun network(isThere: Boolean) {
        isNetwork = isThere
        if (isUp || host) {
            wasNetwork = isThere
            keeper.network(isThere)
        }
        if (isThere && back == Back.WithNetwork) comes(byNetwork = true)
    }

    private fun comes(byNetwork: Boolean) {
        plan++
        back = null
        if (byNetwork) isNetworkThere()
        // From 14 on the job that comes is the host itself.
        if (isJob) hostComes() else keeper.broughtBack(byNetwork)
    }

    override fun elapsed() = now
    override fun wall() = wallAt
    override fun wakeIn(ms: Long?) {
        wakeAt = ms?.let { now + it }
    }

    override fun startEngine() {
        check(alive == 0) { "A second engine: $orders" }
        starts += now
        check(starts.count { it > now - MINUTE } <= startsMost) { "One after another: $orders" }
        alive++
        isUp = true
        listen()
        orders += "start"
        val life = ++lives
        later(300) {
            val need = says ?: return@later
            if (life != lives || !isUp) return@later
            if (isNeedFirst) keeper.engineNeeds(need())
            keeper.engineReady()
            if (!isNeedFirst) keeper.engineNeeds(need())
        }
    }

    override fun sayLeave() {
        orders += "leave"
        val life = lives
        if (leaves) later(100) { if (life == lives && alive > 0) hasClosed() }
    }

    /** The engine has closed its files. */
    fun hasClosed() {
        alive = 0
        if (isUp) keeper.engineLeft()
    }

    override fun sayNetwork(isThere: Boolean) {
        orders += "network $isThere"
    }

    override fun sayLook(look: Look) {
        orders += "look $look"
    }

    override fun sayPauseAll(done: (Boolean) -> Unit) {
        orders += "pause"
        later(20) { if (isUp) pauseWorks?.let(done) }
    }

    /** What the app says when it is told of a pause. Null: none lives here. */
    var appPauses: Boolean? = null

    override fun sayAppPause(done: (Boolean) -> Unit) {
        orders += "app pause"
        later(20) { appPauses?.let(done) }
    }

    override fun askAnswers(answered: () -> Unit) {
        orders += "ask"
        if (answers) later(20) { if (isUp) answered() }
    }

    override fun destroyEngine() {
        check(isUp) { "There is none to destroy: $orders" }
        isUp = false
        orders += "destroy"
        val life = lives
        if (alive > 0) later(9 * SECOND) { if (life == lives) alive = 0 }
    }

    override fun makeHost() {
        check(!isHostAsked && !host) { "A second host: $orders" }
        orders += "host"
        isHostAsked = true
        val isRefused = isJob && !keeper.isAppThere
        // It is the same job, and what was planned of it before is over.
        if (isJob) plan++
        later(hostTakes) {
            isHostAsked = false
            host = !hostIsRefused && !isRefused
            if (host) hostIsThere() else keeper.hostRefused()
        }
    }

    /** The system has started one by itself. */
    fun hostComes() {
        host = true
        hostIsThere()
    }

    /** Android's job asks before it shows itself, and one that stays is seen. */
    private fun hostIsThere() {
        val isSentAway = isJob && keeper.sendsJobAway()
        keeper.hostIsThere()
        check(!isSentAway || !host) { "It stays unseen: $orders, $kept" }
        if (isSentAway) sentAway++ else if (isJob && !host) flashes++
        if (host) listen()
    }

    /** The system ends it. */
    fun hostEnds(): Boolean {
        host = false
        // It still counts as planned while it is told of its end.
        isPlanned = true
        return keeper.hostEnds().also { isPlanned = it }
    }

    override fun isHostTheLast() = isLastHost

    override fun endHost() {
        check(host) { "Android ends an app that stops a service too early: $orders" }
        host = false
        isPlanned = back != null && back != Back.Never
        orders += "no host"
    }

    override fun bringBack(back: Back) {
        plans++
        val which = ++plan
        if (isJob && !host) {
            isPlanned = back != Back.Never && (isPlanned || keeper.isAppThere)
            if (!isPlanned && back != Back.Never) {
                this.back = null
                return
            }
        }
        this.back = back
        if (back is Back.At) {
            later(maxOf(0, back.at - now - early)) { if (which == plan) comes(byNetwork = false) }
            early = 0
        } else if (back == Back.WithNetwork) {
            // There can be one already, and nobody here has heard of it.
            later(200) { if (which == plan && isNetwork) comes(byNetwork = true) }
        }
    }

    override fun keepAwake(processor: Boolean, wifi: Boolean) {
        awake = processor to wifi
    }

    override fun isMemoryThere() = isMemory
    override fun isNetworkThere() = isNetwork.also { wasNetwork = it }

    /** Somebody listens from now on, and hears first what was missed. */
    private fun listen() {
        if (isNetwork == wasNetwork) return
        wasNetwork = isNetwork
        keeper.network(isNetwork)
    }
    override fun tellApp(isThere: Boolean) {
        told += isThere
    }

    override fun showNoMemory(isShown: Boolean) {
        isNoMemory = isShown
        if (isShown) noMemoryShown++
    }

    override fun showWaiting() {
        check(host) { "Nobody shows it: $orders" }
        waitingShown++
    }

    override fun readKept() = kept
    override fun writeKept(kept: Kept) {
        this.kept = kept
        writes++
    }

    override fun lastEnd() = last

    companion object {
        const val SECOND = 1000L
        const val MINUTE = 60 * SECOND
    }
}
