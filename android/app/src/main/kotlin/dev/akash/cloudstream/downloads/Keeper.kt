package dev.akash.skystream.downloads

import kotlin.math.max
import kotlin.math.min

/**
 * Decides what is there for the downloads: the engine without a screen, what keeps the process for
 * it, and what brings both back (plan 5C, R1 and R4 to R8). It is the only one that decides, and
 * knows nothing of Android, so that a test can play the whole system.
 *
 * Every event ends in [look], which compares what is there with what there should be. So an event
 * that comes twice, or in a moment that nobody thought of, does no harm.
 *
 * **There is never a second engine before the first has gone.** It has gone when it has closed its
 * files and said so, or [GONE] after it was destroyed.
 *
 * **As long as something is to go on, something is there that brings it back:** a host, or a [Back]
 * that hasn't been used up.
 *
 * **None begins by itself within a minute of the last one** ([AGAIN]). Whatever goes wrong, engines
 * don't start and end in a circle.
 *
 * @param isJob whether the host is Android 14's job for the person. It can't stay without work, and
 *   the system itself starts it again. The service below 14 stays while there is no network.
 */
class Keeper(private val ports: KeeperPorts, private val isJob: Boolean) {
    private enum class Stage { none, starting, ready, leaving, destroyed }

    private enum class Host { none, asked, there }

    private class Opening(val until: Long, val answer: (Boolean) -> Unit)

    private var stage = Stage.none
    private var host = Host.none
    private var need: Need? = null
    private var screen = Look.elsewhere
    private var screenSince = 0L
    private var hasAppBeenThere = false

    /** When the stage ends by itself, or the engine is too late with it. */
    private var stageUntil = 0L
    private var isToldThere = false
    private var nothingSince: Long? = null

    /** When the app last got an engine. What it wants of it may still be under way. */
    private var openedAt = -STAY

    /** When the loader was asked last, whether that is still open, and whether the clock was late. */
    private var askedAt = 0L
    private var isAsked = false
    private var wasLate = false

    private var isNetworkThere = ports.isNetworkThere()
    private var hasNetworkChanged = false

    /** Since when the host that is there has none. */
    private var networkGoneAt: Long? = null

    /** The system gives none now. The app on the screen changes that, or what was planned. */
    private var isRefused = false
    private var refusals = 0
    private var hostNotBefore = 0L

    /** None starts by itself before this time. One that the app asks for does. */
    private var startNotBefore = 0L

    /** What was planned has come, and this is its moment. */
    private var isBrought = false

    /** Since when a host waits at the shut gate, and when it is asked next. */
    private var shutSince: Long? = null
    private var gateAgain = 0L

    private val openings = mutableListOf<Opening>()
    private val stops = mutableListOf<Opening>()
    private var isOver = false

    private var kept = ports.readKept()
    private var awake = false to false

    /** What is planned. Null when nothing is, or when it has come. */
    private var back: Back? = null

    /** It was planned with the app away: from 14 on Android refuses that, and we don't hear it. */
    private var isPlanUnsure = false

    /** The end of the wait in [kept], on the clock that nobody can set. */
    private var waitsUntil: Long? = null

    init {
        takeUpLastEnd()
        readWait()
    }

    // -- What is heard: from the app

    /** The app needs an engine. [answer] hears true as soon as one is ready. */
    fun open(answer: (Boolean) -> Unit) {
        if (isOver) return answer(false)
        keep(kept.copy(needsApp = false))
        if (stage == Stage.ready) {
            openedAt = ports.elapsed()
            return answer(true)
        }
        // It would hardly be there before it had to leave again.
        if (isShutOut()) return answer(false)
        openings += Opening(ports.elapsed() + READY, answer)
        look()
    }

    /** Factory Reset: all ends, and nothing begins in this run. [answer]: whether it has gone. */
    fun stopAll(answer: (Boolean) -> Unit) {
        isOver = true
        keep(Kept())
        readWait()
        stops += Opening(ports.elapsed() + STOP, answer)
        turnAway()
        look()
    }

    /** What the person has before them now. */
    fun looksAt(now: Look) {
        if (now == screen) return
        screen = now
        screenSince = ports.elapsed()
        if (now == Look.app) {
            if (!hasAppBeenThere) startNotBefore = max(startNotBefore, ports.elapsed() + APP_FIRST)
            hasAppBeenThere = true
            isRefused = false
            refusals = 0
            hostNotBefore = 0
            isPlanUnsure = true
            // Nobody has listened since the last was there.
            if (!hasEngine() && host != Host.there) takeInNetwork()
            // A site's own wait stays: opening the app doesn't make it answer.
            if (!hasEngine() && (kept.isAfterEnd || kept.forNetwork && isNetworkThere)) endWait()
            keep(kept.copy(ends = 0, needsApp = false))
        }
        // The gate is asked at once: the film in front has ended, or nobody watches it.
        gateAgain = 0
        if (stage == Stage.ready) ports.sayLook(now)
        look()
    }

    /** "Pause" was pressed, and no engine has heard it yet. */
    val isPauseDue get() = kept.isPauseDue

    /** The engine loads nothing any more, but may still speak. */
    val isEngineLeaving get() = stage == Stage.leaving || stage == Stage.destroyed

    /** What the person has before them, as it was heard last. */
    val isAppThere get() = screen == Look.app

    /** "Pause" in the notification. */
    fun pauseAll() {
        if (isOver) return
        keep(kept.copy(isPauseDue = true))
        if (stage == Stage.ready) sayPause() else if (stage != Stage.starting) stopForPause()
        look()
    }

    // -- From the engine

    fun engineReady() {
        if (stage != Stage.starting) return
        stage = Stage.ready
        isAsked = false
        wasLate = false
        askedAt = ports.elapsed()
        if (openings.isNotEmpty()) openedAt = ports.elapsed()
        ports.sayLook(screen)
        if (!isNetworkThere || hasNetworkChanged) ports.sayNetwork(isNetworkThere)
        // Before the app hears of the engine, or it would show for a moment that all goes on.
        if (kept.isPauseDue) sayPause()
        isToldThere = true
        ports.tellApp(true)
        val waiting = openings.toList()
        openings.clear()
        waiting.forEach { it.answer(true) }
        look()
    }

    /** The app has left nothing that an engine could begin with. */
    fun engineHasNoBrief() {
        // One that was told to leave while it started says only this.
        if (!hasEngine() && stage != Stage.leaving) return
        keep(kept.copy(needsApp = true))
        ports.destroyEngine()
        gone()
        turnAway()
        look()
    }

    /** What there is to do. The first may come before [engineReady]. */
    fun engineNeeds(now: Need) {
        if (!hasEngine() || isOver) return
        if (now == need) return
        need = now
        nothingSince = null
        when (now) {
            Need.AtWork -> keepWait(goesOn = true)
            Need.NothingLeft -> {
                nothingSince = ports.elapsed()
                keepWait(goesOn = false)
            }
            is Need.AllWait -> {
                val goesOn = now.until != null || now.forNetwork
                if (!goesOn) nothingSince = ports.elapsed()
                keepWait(goesOn, now.until, now.forNetwork)
            }
        }
        look()
    }

    /** It has closed its files, because it was asked to or by itself. */
    fun engineLeft() {
        when (stage) {
            Stage.none -> return
            Stage.destroyed -> {}
            else -> ports.destroyEngine()
        }
        gone()
        look()
    }

    // -- From the system

    /**
     * A job begins, and [hostIsThere] is said next. Answers whether it is ended at once: nothing is
     * to go on, or not yet. It then shows no notification, which would flash each time while a site
     * or the memory has us wait.
     */
    fun sendsJobAway(): Boolean {
        takeInNetwork()
        return when {
            isOver -> true
            hasEngine() -> nothingSince != null
            stage != Stage.none || openings.isNotEmpty() -> false
            else -> !isToGoOn() || isNetworkMissing() || isForLater(startsFrom() - ports.elapsed())
        }
    }

    /** A host runs: the one that was asked for, or one that the system has started itself. */
    fun hostIsThere() {
        takeInNetwork()
        host = Host.there
        isRefused = false
        refusals = 0
        look()
    }

    fun hostRefused() {
        host = Host.none
        isRefused = true
        hostNotBefore = ports.elapsed() + longer(AFTER_REFUSALS, ++refusals)
        look()
    }

    /** The system ends the host. Answers whether it is to bring it back. */
    fun hostEnds(): Boolean {
        host = Host.none
        networkGoneAt = null
        hostNotBefore = ports.elapsed() + HOST_AGAIN
        if (screen != Look.app) leave()
        look()
        return isToGoOn()
    }

    /**
     * The system had one begin again and took it back before it was there. Nothing else comes of
     * that, so what goes on is planned now.
     */
    fun hostNeverCame() {
        hostNotBefore = max(hostNotBefore, ports.elapsed() + HOST_AGAIN)
        takeInNetwork()
        look()
    }

    /**
     * What was planned has come, or the device has started, or the app was updated: there may be
     * something to go on with. [byNetwork]: because the system has a network for it.
     */
    fun broughtBack(byNetwork: Boolean = false) {
        back = null
        gateAgain = 0
        isRefused = false
        // The system says that there is one. This process may hear of it later, or not at all.
        if (byNetwork && !(isNetworkThere && hasEngine())) hearNetwork(true)
        // Nobody has listened since the last was there.
        if (!byNetwork && host != Host.there && !hasEngine()) takeInNetwork()
        isBrought = true
        look()
        isBrought = false
    }

    /** The system's network: none, one, or another one. It is said once for each change. */
    fun network(isThere: Boolean) {
        hearNetwork(isThere)
        look()
    }

    /**
     * While nothing is there nobody listens to the network. What becomes of a host depends on it,
     * and told as a change of its own it would have us ask for a host while that one arrives.
     */
    private fun takeInNetwork() {
        val isThere = ports.isNetworkThere()
        if (isThere != isNetworkThere) hearNetwork(isThere)
    }

    private fun hearNetwork(isThere: Boolean) {
        if (isThere) networkGoneAt = null
        else if (isNetworkThere && host == Host.there) networkGoneAt = ports.elapsed()
        isNetworkThere = isThere
        hasNetworkChanged = true
        if (stage == Stage.ready) ports.sayNetwork(isThere)
        // Whatever a site or a Wi-Fi without internet had all wait for may be over. What the
        // memory has it wait for isn't.
        if (isThere && !hasEngine() && !kept.isAfterEnd) endWait()
    }

    // -- What there should be

    private var isLooking = false
    private var isToLookAgain = false

    /** Brings what is there to what there should be. Any event may call it, and the clock does. */
    fun look() {
        if (isLooking) {
            isToLookAgain = true
            return
        }
        isLooking = true
        try {
            do {
                isToLookAgain = false
                endWhatIsLate()
                decide()
            } while (isToLookAgain)
        } finally {
            isLooking = false
        }
        stayAwake()
        ports.wakeIn(nextTime()?.let { max(0L, it - ports.elapsed()) })
    }

    private fun endWhatIsLate() {
        val now = ports.elapsed()
        when (stage) {
            Stage.starting -> if (now >= stageUntil) {
                isNoGood()
                destroy()
            }
            Stage.leaving -> if (now >= stageUntil) destroy()
            Stage.destroyed -> if (now >= stageUntil) gone()
            Stage.ready -> watch(now)
            Stage.none -> {}
        }
        answerLate(openings, now)
        if (stage == Stage.none && stops.isNotEmpty()) {
            val waiting = stops.toList()
            stops.clear()
            waiting.forEach { it.answer(true) }
        }
        if (stops.any { now >= it.until } && stage == Stage.leaving) destroy()
        answerLate(stops, now)
    }

    private fun answerLate(those: MutableList<Opening>, now: Long) {
        val late = those.filter { now >= it.until }
        those.removeAll(late)
        late.forEach { it.answer(false) }
    }

    /** The app gets none now. It asks again when it needs one. */
    private fun turnAway() {
        val waiting = openings.toList()
        openings.clear()
        waiting.forEach { it.answer(false) }
    }

    /**
     * One question a minute, whatever the engine does. One that is open when the next is due has no
     * answer. When the clock itself was late, the process stood still, and the loader with it: it
     * is asked once more.
     */
    private fun watch(now: Long) {
        if (now < askedAt + ANSWERS) return
        if (isAsked) {
            if (wasLate || now < askedAt + ANSWERS + LATE) {
                isNoGood()
                leave()
                return
            }
            wasLate = true
        }
        isAsked = true
        askedAt = now
        ports.askAnswers {
            if (askedAt == now) {
                isAsked = false
                wasLate = false
            }
        }
    }

    private fun decide() {
        if (isOver) {
            leave()
            plan(Back.Never)
            endHost()
            leaveGate()
            return
        }
        when (stage) {
            Stage.starting, Stage.ready -> decideWithEngine()
            Stage.none -> decideWithout()
            Stage.leaving, Stage.destroyed -> {}
        }
        // Should the process end now, something brings it back. What was planned has come and is
        // gone, or the host has gone that would have done it.
        val isHeld = host != Host.none || hasEngine()
        if (isToGoOn() && (back == null || back == Back.WhenItEnds && !isHeld)) {
            plan(if (host == Host.none) Back.At(ports.elapsed() + STAYS) else Back.WhenItEnds)
        }
    }

    private fun decideWithEngine() {
        val now = ports.elapsed()
        when {
            need == null -> {}
            isWorking() -> if (isShutOut() && host == Host.none) {
                // Nothing works without a host. The app on the screen is as good.
                turnAway()
                plan(backWithoutHost())
                leave()
            } else {
                plan(Back.WhenItEnds)
                if (host == Host.none && !isRefused && now >= hostNotBefore) askForHost()
            }
            nothingSince != null -> {
                plan(Back.Never)
                endHost()
                if (now >= staysUntil()) leave()
            }
            else -> {
                // Also when there is no host: the app alone had the engine started. Not for what has
                // come by now: the engine says next what it does about it.
                val until = waitsUntil ?: 0
                if (isNetworkMissing()) plan(Back.WithNetwork)
                if (until > now) plan(Back.At(until))
                if (isLongWait() && now >= staysUntil()) leave()
            }
        }
    }

    private fun decideWithout() {
        if (openings.isNotEmpty() && isGateOpen()) return start()
        if (host != Host.there) {
            leaveGate()
            if (host == Host.none) decideWithoutHost()
            return
        }
        val from = startsFrom()
        val left = from - ports.elapsed()
        when {
            !isToGoOn() -> {
                plan(Back.Never)
                endHost()
            }
            isNetworkMissing() -> {
                plan(Back.WithNetwork)
                if (isJob && ports.elapsed() >= endsWithoutNetwork()) endHost()
            }
            isForLater(left) -> {
                plan(Back.At(from))
                if (!ports.isHostTheLast()) endHost()
            }
            // The alarm too: without anything that keeps the device awake a timer comes late.
            left > 0 -> plan(Back.At(from))
            isGateOpen() -> start()
            else -> return waitAtGate()
        }
        leaveGate()
    }

    /** Nothing is there. It is planned, or the host is asked for if this is the moment. */
    private fun decideWithoutHost() {
        if (!isToGoOn()) {
            if (isBrought || back != null) plan(Back.Never)
            return
        }
        // No host only to wait in: it would show a notification for nothing.
        val isDue = isNetworkThere && ports.elapsed() >= hostFrom()
        if (isDue && (isBrought || canAskByItself())) askForHost() else plan(backWithoutHost())
    }

    /** Asks the gate, once a minute while it is shut. With the app on the screen there is none. */
    private fun isGateOpen(): Boolean {
        if (screen == Look.app) return true
        val now = ports.elapsed()
        if (now < gateAgain) return false
        if (ports.isMemoryThere()) return true
        gateAgain = now + GATE_AGAIN
        return false
    }

    /** Says it once, and looks again each minute. An alarm too: the device may sleep after the film. */
    private fun waitAtGate() {
        val now = ports.elapsed()
        val since = shutSince ?: now.also {
            shutSince = now
            ports.showNoMemory(true)
        }
        if (isJob) {
            if (now < leavesGateFrom(since)) return
            hostNotBefore = now + STAYS
            plan(Back.At(hostNotBefore))
            endHost()
            leaveGate()
        } else if ((back as? Back.At)?.let { it.at > now } != true) {
            plan(Back.At(now + STAYS))
        }
    }

    private fun leaveGate() {
        if (shutSince == null) return
        shutSince = null
        ports.showNoMemory(false)
    }

    // -- What is done

    private fun start() {
        val now = ports.elapsed()
        stage = Stage.starting
        stageUntil = now + READY
        startNotBefore = now + AGAIN
        need = null
        nothingSince = null
        hasNetworkChanged = false
        gateAgain = 0
        leaveGate()
        keep(kept.copy(upSince = ports.wall()))
        ports.startEngine()
    }

    private fun leave() {
        if (!hasEngine()) return
        stage = Stage.leaving
        stageUntil = ports.elapsed() + LEAVE
        ports.sayLeave()
    }

    private fun destroy() {
        stage = Stage.destroyed
        stageUntil = ports.elapsed() + GONE
        ports.destroyEngine()
    }

    private fun gone() {
        stage = Stage.none
        need = null
        nothingSince = null
        keep(kept.copy(upSince = null))
        if (isToldThere) ports.tellApp(false)
        isToldThere = false
    }

    private fun askForHost() {
        host = Host.asked
        ports.makeHost()
    }

    /** One that was only asked for is ended when it comes. */
    private fun endHost() {
        if (host != Host.there) return
        host = Host.none
        networkGoneAt = null
        ports.endHost()
    }

    private fun plan(now: Back) {
        if (now == back && !isPlanUnsure) return
        isPlanUnsure = false
        back = now
        ports.bringBack(now)
    }

    private fun keep(now: Kept) {
        if (now == kept) return
        kept = now
        ports.writeKept(now)
    }

    private fun sayPause() = ports.sayPauseAll { isDone ->
        if (isDone) keep(kept.copy(isPauseDue = false)) else stopForPause()
        look()
    }

    /**
     * No engine hears the pause now. So none starts by itself. An app that lives here pauses its rows
     * itself: else they would say on and on what they waited for. When there is none, the next engine
     * hears it first.
     */
    private fun stopForPause() {
        keepWait(goesOn = false)
        ports.sayAppPause { isDone -> if (isDone) keep(kept.copy(isPauseDue = false)) }
    }

    private fun stayAwake() {
        val isLoading = stage == Stage.starting ||
            stage == Stage.ready && (need == null || isWorking())
        // Files are closed with the device awake.
        val isNeeded = stage != Stage.none && nothingSince == null || stage == Stage.leaving ||
            stage == Stage.destroyed
        val now = isNeeded to isLoading
        if (now == awake) return
        awake = now
        ports.keepAwake(processor = now.first, wifi = now.second)
    }

    // -- What holds

    private fun hasEngine() = stage == Stage.starting || stage == Stage.ready

    private fun isWorking() = need == Need.AtWork

    private fun isToGoOn() = kept.goesOn && !kept.needsApp && !isOver

    /** The system gives no host, and the app isn't on the screen in its place. */
    private fun isShutOut() = isRefused && screen != Look.app

    private fun canAskByItself() = screen == Look.app && !isRefused

    private fun isForNetworkAlone() = kept.forNetwork && kept.notBefore == null

    private fun isNetworkMissing() = isForNetworkAlone() && !isNetworkThere

    private fun isLongWait() =
        isForNetworkAlone() || (waitsUntil ?: 0) > ports.elapsed() + STAYS

    /** A job that waited for nothing but the memory would only show a notification. */
    private fun isForLater(left: Long) = left > STAYS || left > 0 && isJob && kept.isAfterEnd

    // -- Times

    /** When an engine may start by itself. */
    private fun startsFrom() = max(waitsUntil ?: 0, startNotBefore)

    /** An engine that isn't needed stays for a moment: more may come, above all from the app. */
    private fun staysUntil() = max(nothingSince ?: -STAY, openedAt) + STAY

    /** When a host is asked for next, if the moment is right. */
    private fun hostFrom() = max(startsFrom(), hostNotBefore)

    /** Without a network nothing loads, whatever it waits for besides. */
    private fun backWithoutHost(): Back =
        if (isNetworkThere) Back.At(hostFrom()) else Back.WithNetwork

    /**
     * A lost network ends the job by itself, a moment later than we hear of it. An end of our own
     * would count as a try that has failed, and the system's pause would be longer each time.
     */
    private fun endsWithoutNetwork() = networkGoneAt?.let { it + SYSTEM_FIRST } ?: 0

    /**
     * How long a job waits at the shut gate that it found [since] then. It keeps the device awake.
     * With the screen on that costs nothing; by night it asks for a minute, and comes again later.
     */
    private fun leavesGateFrom(since: Long) =
        if (screen == Look.off) max(since, screenSince) + GATE_AGAIN else since + STAYS

    private fun keepWait(goesOn: Boolean, until: Long? = null, forNetwork: Boolean = false) {
        keep(
            kept.copy(
                goesOn = goesOn,
                notBefore = until,
                forNetwork = forNetwork,
                isAfterEnd = false,
            ),
        )
        readWait()
    }

    private fun endWait() = keepWait(kept.goesOn)

    /**
     * The wait's end, a time of the device's clock, on the one that nobody can set. When that clock
     * was set back, it is an hour at most, also for the processes that come after this one.
     */
    private fun readWait() {
        val until = kept.notBefore
        val left = until?.let { it - ports.wall() } ?: 0
        if (left > LONGEST) keep(kept.copy(notBefore = ports.wall() + LONGEST))
        waitsUntil = until?.let { ports.elapsed() + min(max(0L, left), LONGEST) }
    }

    /** An engine that is there and doesn't do its work. What it said last is no longer true. */
    private fun isNoGood() {
        countEnd(ports.wall())
        if (host == Host.there) ports.showWaiting()
    }

    /** Somebody else has ended the engine at [at], or it was no good: the next waits longer. */
    private fun countEnd(at: Long) {
        val worked = at - (kept.upSince ?: at)
        val ends = if (worked >= WORKED) 1 else kept.ends + 1
        keep(
            kept.copy(
                ends = ends,
                notBefore = at + longer(AFTER_ENDS, ends),
                forNetwork = false,
                upSince = null,
                isAfterEnd = true,
            ),
        )
        readWait()
    }

    private fun longer(times: LongArray, count: Int) = times[min(count, times.size) - 1]

    /** What became of the engine of the process before this one. */
    private fun takeUpLastEnd() {
        // One that was taken up before says nothing new. It is written down with the next change.
        val end = ports.lastEnd()?.takeIf { it.at != kept.endSeen }
        if (end != null) kept = kept.copy(endSeen = end.at)
        if (end?.by == ProcessEnd.By.person && kept.goesOn) keep(kept.copy(needsApp = true))
        if (kept.upSince == null) return
        if (end?.by == ProcessEnd.By.system) countEnd(end.at) else keep(kept.copy(upSince = null))
    }

    /** When something changes without an event. */
    private fun nextTime(): Long? {
        val now = ports.elapsed()
        val times = mutableListOf<Long>()
        when (stage) {
            Stage.starting, Stage.leaving, Stage.destroyed -> times += stageUntil
            Stage.ready -> {
                times += askedAt + ANSWERS
                when {
                    need == null -> {}
                    isWorking() -> if (host == Host.none && !isRefused) times += hostNotBefore
                    nothingSince != null || isLongWait() -> times += staysUntil()
                }
            }
            Stage.none -> {
                if (openings.isNotEmpty()) times += gateAgain
                if (isToGoOn() && isNetworkMissing()) {
                    if (isJob && host == Host.there) times += endsWithoutNetwork()
                } else if (isToGoOn()) {
                    val from = startsFrom()
                    when {
                        host == Host.none -> if (canAskByItself() && isNetworkThere) times += hostFrom()
                        host == Host.asked -> {}
                        from > now -> times += from
                        else -> {
                            times += gateAgain
                            if (isJob) shutSince?.let { times += leavesGateFrom(it) }
                        }
                    }
                }
            }
        }
        (openings + stops).forEach { times += it.until }
        return times.minOrNull()
    }

    companion object {
        private const val SECOND = 1000L
        private const val MINUTE = 60 * SECOND

        /** An engine is ready within this time, or it is given up. */
        const val READY = 30 * SECOND

        /** Dart answers `leave` within 12 s, and this is a little more. */
        const val LEAVE = 13 * SECOND

        /** A loader that hasn't answered can write on for so long after its engine was destroyed. */
        const val GONE = 10 * SECOND

        /** `stopAll` is answered within this time. */
        const val STOP = 14 * SECOND

        /** How long an engine stays with nothing left, or after the app has asked for one. */
        const val STAY = 30 * SECOND

        const val ANSWERS = MINUTE

        /** A clock that is later than this stood still in between. */
        const val LATE = 10 * SECOND
        const val GATE_AGAIN = MINUTE
        const val HOST_AGAIN = MINUTE
        const val AGAIN = MINUTE

        /**
         * The app has the device for itself while it starts. It looks itself after half a minute,
         * once nobody presses a key (R10), and this is only for a run in which it doesn't.
         */
        const val APP_FIRST = 2 * MINUTE

        /** So long the system has to end a job that has no network any more. */
        const val SYSTEM_FIRST = MINUTE

        /** A wait up to this long keeps what is there. For a longer one all goes. */
        const val STAYS = 10 * MINUTE

        /** An engine that has worked for so long wasn't ended for its start. */
        const val WORKED = 10 * MINUTE
        const val LONGEST = 60 * MINUTE

        /** How long the next start waits after so many ends in a row. */
        val AFTER_ENDS = longArrayOf(1, 2, 4, 8, 15).map { it * MINUTE }.toLongArray()

        /** How long the next question for a host waits after so many refusals in a row. */
        val AFTER_REFUSALS = longArrayOf(1, 5, 15, 60).map { it * MINUTE }.toLongArray()
    }
}
