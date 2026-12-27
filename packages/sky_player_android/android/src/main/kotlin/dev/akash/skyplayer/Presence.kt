package dev.akash.skyplayer

/** What somebody has of a player at the moment. */
internal enum class Audience {
    /** The app is on the screen: whole, beside another, or as a small window. */
    WATCHES,

    /** Nobody sees it, but it plays on, because the viewer wants to hear it. */
    LISTENS,

    /** It plays for nobody. */
    NOBODY,
}

/**
 * Whether the app is on the screen, from the signs that Android gives. There is one for each engine.
 *
 * | Sign | On the screen |
 * |---|---|
 * | the activity has started, whatever lies over a part of it | yes |
 * | it is paused, as in picture-in-picture and beside another app | yes |
 * | it has stopped, also because its small window was closed | no |
 * | it has stopped to be made anew, as for a rotation | as before |
 * | the activity goes to make way for a new one | as before |
 * | the activity goes for good | no |
 * | the screen is dark, whatever the activity says: a TV that is switched off tells it a second later | no |
 *
 * As long as there has never been an activity nobody knows, and it counts as on the screen.
 */
internal class Stage(
    private val isTv: () -> Boolean = { false },
    private val onChange: (isOnScreen: Boolean) -> Unit,
) {
    private var hasWindow = true
    private var isLit = true
    val isOnScreen: Boolean get() = hasWindow && isLit

    /** Whether its small window went because somebody closed it. */
    private var isClosed = false

    /**
     * Nobody wants to hear it either: the viewer has switched the TV off, or closed the small window. A phone with a
     * dark screen may be in a pocket, and heard.
     */
    val isOff: Boolean get() = isClosed || !isLit && isTv()

    /** There is an activity. It has started, or is about to. */
    fun attached() = change {
        hasWindow = true
        isClosed = false
    }

    fun started() = attached()

    fun stopped(isMadeAnew: Boolean, isClosed: Boolean = false) = change {
        if (isMadeAnew) return@change
        hasWindow = false
        this.isClosed = isClosed
    }

    fun detached(comesBack: Boolean) = stopped(isMadeAnew = comesBack)

    fun screen(isLit: Boolean) = change { this.isLit = isLit }

    private inline fun change(what: () -> Unit) {
        val before = isOnScreen to isOff
        what()
        if (isOnScreen to isOff != before) onChange(isOnScreen)
    }
}

/**
 * For whom one player plays, and what follows from that (the plan's decision 10):
 *
 * | | On the screen | Off it, to be heard | Off it |
 * |---|---|---|---|
 * | [audience] | [Audience.WATCHES] | [Audience.LISTENS] | [Audience.NOBODY] |
 * | plays, if the viewer wants it | yes | yes | no |
 * | an error | is mended, or told | is mended, or told | is kept for the way back |
 * | its ExoPlayer | stays | stays, its picture rests after [RESTS_MS] | goes after [RESTS_MS], or for want of memory |
 *
 * Somebody listens only while it is to play: who has paused it hears nothing, and it holds a decoder for nobody.
 * And nobody listens to a TV that is off: the box would stay awake all night, and the series go on without anybody.
 * Nor to what has ended, or to a small window that somebody has closed.
 *
 * What played when they left goes on by itself when somebody is back, but only for [GOES_ON_MS]. After that it stands
 * paused at its place: hours later nobody expects a room to fill with sound. Whoever presses play meanwhile, on a
 * headset or as the app comes back, has just said that they want it, and the time begins anew.
 *
 * [look] has to be called after each change of [Wishes.plays]. For the main thread.
 */
internal class Presence(
    private val wishes: Wishes,
    private val clock: MainClock,
    /** What the app's [Stage] says. */
    isOnScreen: Boolean = true,
    /** The [audience] is another one than [before]. */
    private val onChange: (before: Audience) -> Unit,
    /** Whatever costs something may go. It comes once for each time away. */
    private val onRest: () -> Unit,
) {
    var audience = if (isOnScreen) Audience.WATCHES else Audience.NOBODY
        private set

    var isOnScreen = isOnScreen
        private set

    /** Nobody listens any more until the app is on the screen: no sound comes from behind when the TV is on again. */
    var isOver = false
        private set

    /** Whether the viewer wants to hear it while they see something else. */
    var playsBehind = false
        set(value) {
            field = value
            look()
        }

    private val listeners = mutableListOf<(Audience) -> Unit>()

    /** Has [listener] hear of each new [audience], once the player has done what follows from it. */
    fun tell(listener: (Audience) -> Unit) {
        listeners += listener
    }

    private val rest = Runnable(::rests)
    private var isResting = false

    /**
     * When it began to play for nobody, or was told to play since. By a clock, and not by an alarm: those stand still
     * while the device sleeps.
     */
    private var leftAtMs = clock.nowMs

    /** What the viewer wanted at the last [look]. */
    private var wasToPlay = wishes.plays

    init {
        wishes.isHeld = !isOnScreen
    }

    /** What the app's [Stage] says now. */
    fun stands(isOnScreen: Boolean, isOff: Boolean = false) {
        this.isOnScreen = isOnScreen
        isOver = !isOnScreen && (isOff || isOver)
        look()
    }

    /** What plays behind other apps is over for this time. A film that is to play does so when somebody is back. */
    fun endsBehind() = stands(isOnScreen, isOff = true)

    fun look() {
        val before = audience
        audience = when {
            isOnScreen -> Audience.WATCHES
            playsBehind && wishes.plays && !isOver -> Audience.LISTENS
            else -> Audience.NOBODY
        }
        val isTold = wishes.plays && !wasToPlay
        wasToPlay = wishes.plays
        if (audience == Audience.NOBODY && (audience != before || isTold)) leftAtMs = clock.nowMs
        if (audience == before) return
        isResting = false
        // Before it is held back no longer, or it would play for a moment. Whoever only listens has pressed play.
        if (audience == Audience.WATCHES && isLongAgo(before)) wishes.plays = false
        wishes.isHeld = audience == Audience.NOBODY
        if (wishes.isHeld) clock.later(RESTS_MS, rest) else clock.cancel(rest)
        onChange(before)
        for (listener in listeners.toList()) listener(audience)
    }

    /** Whether somebody is back after so long that they have to press play. */
    private fun isLongAgo(before: Audience) = before == Audience.NOBODY && clock.nowMs - leftAtMs > GOES_ON_MS

    /** Android's `onTrimMemory`. From 40 on the app is among those that are ended when memory runs short. */
    fun trim(level: Int) {
        if (level >= MAY_BE_ENDED && audience == Audience.NOBODY) rests()
    }

    private fun rests() {
        if (isResting) return
        isResting = true
        clock.cancel(rest)
        onRest()
    }

    /** The player is no more. */
    fun end() = clock.cancel(rest)

    companion object {
        /** What is of use only to somebody who looks stays for so long, should they be back in a moment. */
        const val RESTS_MS = 30_000L

        /** The same on every system (B18 of the playback list). */
        const val GOES_ON_MS = 600_000L

        /** `ComponentCallbacks2.TRIM_MEMORY_BACKGROUND`. */
        private const val MAY_BE_ENDED = 40
    }
}
