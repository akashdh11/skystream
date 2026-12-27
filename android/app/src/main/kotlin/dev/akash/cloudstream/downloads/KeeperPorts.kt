package dev.akash.skystream.downloads

/** What the person has before them. The names are those of Dart's `ScreenLook`. */
enum class Look { off, elsewhere, app }

/** What an engine has to do, as it says itself (Dart's `EngineNeed`). */
sealed interface Need {
    data object AtWork : Need

    data object NothingLeft : Need

    /** Until [until], in milliseconds since 1970; null when nothing goes on by itself. */
    data class AllWait(val until: Long?, val forNetwork: Boolean) : Need
}

/**
 * What brings the work back when nothing of it is in memory. A restart of the device and an update
 * of the app do that too, with all but [Never].
 */
sealed interface Back {
    /** Nothing: no receiver, no alarm, no job. */
    data object Never : Back

    /** It is at work, and is brought back when the process ends. */
    data object WhenItEnds : Back

    /**
     * At [at] on the clock of [KeeperPorts.elapsed], or as soon after it as the system likes. A
     * time that has passed means at once.
     *
     * **It is used up when it has come:** the keeper plans the next one. Where the system gives no
     * service to an app that isn't on the screen (12 and later), it has to be a job that can itself
     * be the host. An alarm alone brings nothing there.
     */
    data class At(val at: Long) : Back

    /** With a network. It is used up as [At] is, and comes as `broughtBack(byNetwork = true)`. */
    data object WithNetwork : Back
}

/** How this app's process ended the last time. */
data class ProcessEnd(val at: Long, val by: By) {
    enum class By {
        /**
         * "Stop" in Android's list of running apps, on 13. Android's `REASON_USER_REQUESTED` is
         * more than that: a swipe out of the recents and an update of the app are [other], and so
         * is every end of that kind on another version. Below 13 there is no such "Stop", and from
         * 14 on the system itself keeps the job from coming again.
         */
        person,

        /** The system took it, for its memory or another reason of its own. */
        system,

        /** A restart of the device, an update, or not known. */
        other,
    }
}

/**
 * All that is kept on the disk: no id, no name, no address.
 *
 * @property goesOn whether something is to go on without the person.
 * @property notBefore until when all waits, in milliseconds since 1970.
 * @property forNetwork whether all waits for a network, or for a site behind the one that is there.
 * @property ends how often in a row the engine was ended by somebody else.
 * @property upSince since when an engine runs. One that ended rightly has taken it away.
 * @property isPauseDue "Pause" was pressed, and no engine has heard it yet.
 * @property isAfterEnd whether [notBefore] is the pause after an engine was ended, not a site's wait.
 * @property needsApp nothing begins by itself before the app has been on the screen.
 * @property endSeen when the process ended that was taken up last. Android tells of the same one
 *   again when it has written down none since.
 */
data class Kept(
    val goesOn: Boolean = false,
    val notBefore: Long? = null,
    val forNetwork: Boolean = false,
    val ends: Int = 0,
    val upSince: Long? = null,
    val isPauseDue: Boolean = false,
    val isAfterEnd: Boolean = false,
    val needsApp: Boolean = false,
    val endSeen: Long? = null,
)

/** All that [Keeper] needs of Android. Everything is called on the main thread. */
interface KeeperPorts {
    // -- The clock
    /** Milliseconds that only ever go up, also while the device sleeps. */
    fun elapsed(): Long

    /** Milliseconds since 1970, by the device's clock. A person can set it. */
    fun wall(): Long

    /** Calls [Keeper.look] again in [ms], in the place of an earlier wish; null: not at all. */
    fun wakeIn(ms: Long?)

    // -- The engine. What an engine says after [destroy] isn't passed on.
    fun startEngine()

    /**
     * Says `leave`. Its answer is [Keeper.engineLeft]. An error is no answer: the loader had to be
     * killed, and a write of it may still be under way.
     */
    fun sayLeave()

    fun sayNetwork(isThere: Boolean)

    fun sayLook(look: Look)

    /** Says `pauseAll`. [done] hears whether it was done; it may never be called. */
    fun sayPauseAll(done: (Boolean) -> Unit)

    /**
     * Tells an app that lives in this process of a pause that no engine hears. [done] hears whether
     * it has paused all; it may never be called.
     */
    fun sayAppPause(done: (Boolean) -> Unit)

    /** Asks whether the loader is alive. [answered] may never be called. */
    fun askAnswers(answered: () -> Unit)

    fun destroyEngine()

    // -- What keeps the process
    /**
     * Asks the system for a host. **It always answers,** at once or later, with [Keeper.hostIsThere]
     * or [Keeper.hostRefused], also when something is thrown on the way.
     *
     * The host is in the foreground before [Keeper.hostIsThere] is called (`startForeground`, or
     * the job's `setNotification`): that may end it at once, and Android ends the app of a service
     * that is stopped before. Only a job that [Keeper.sendsJobAway] never shows itself.
     *
     * [Keeper.hostEnds] is only for an end that the system has decided, never for one that comes of
     * [endHost].
     */
    fun makeHost()

    /**
     * Whether the system would give no other host like the one that is there, while the app is away:
     * so it is with the service of 12 and 13.
     */
    fun isHostTheLast(): Boolean

    /**
     * Gives the host back, one that is there. [bringBack] was called before it, and says whether it
     * is to come again.
     */
    fun endHost()

    fun bringBack(back: Back)

    fun keepAwake(processor: Boolean, wifi: Boolean)

    fun isMemoryThere(): Boolean

    /**
     * Whether the system has a network now. It is asked when the keeper is made and at each host
     * that comes, since nobody listens before. What it has said must not come again as
     * [Keeper.network], and whatever differs from it has to.
     */
    fun isNetworkThere(): Boolean

    // -- The rest
    /** Tells the app of each engine that gets [isThere], and of each that has gone. */
    fun tellApp(isThere: Boolean)

    /** The one notification that all waits for memory. */
    fun showNoMemory(isShown: Boolean)

    /**
     * The host's notification says that all waits, in the place of what an engine said last: that
     * one was ended. A service that the system has started again by itself begins with the same.
     */
    fun showWaiting()

    fun readKept(): Kept

    fun writeKept(kept: Kept)

    fun lastEnd(): ProcessEnd?
}
