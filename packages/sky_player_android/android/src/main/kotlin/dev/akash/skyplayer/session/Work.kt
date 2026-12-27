package dev.akash.skyplayer.session

import dev.akash.skyplayer.Alarms
import dev.akash.skyplayer.pigeon.PlaybackStateMessage

/**
 * What a player does, as far as the process has to live for it while other apps are on the screen.
 *
 * [staysMs] is how long the service outlives the start of it. Null: for as long as it lasts.
 */
internal enum class Work(val staysMs: Long?, val needsProcessor: Boolean, val beginsService: Boolean = false) {
    NONE(staysMs = 0, needsProcessor = false),

    PLAYS(staysMs = null, needsProcessor = true, beginsService = true),

    /**
     * It is about to play: it opens, stalls, or waits for the connection to come back. Without a network an outage has
     * no end, and a phone in flight mode would stay awake all night. So this has one.
     */
    WAITS(staysMs = 600_000, needsProcessor = true, beginsService = true),

    /**
     * One is over, and the app looks for the next: the next episode, another mirror. Without the service
     * Android 12 and later would refuse it a new one from the background, and Dart needs the processor.
     */
    LOOKS_ON(staysMs = 60_000, needsProcessor = true),

    /** Paused. Play on the lock screen has to find it again. The time is Media3's own. */
    PAUSED(staysMs = 600_000, needsProcessor = false),
}

internal fun workOf(state: PlaybackStateMessage, isPaused: Boolean, hasNext: Boolean): Work = when (state) {
    PlaybackStateMessage.IDLE -> Work.NONE
    PlaybackStateMessage.FAILED -> if (isPaused) Work.PAUSED else Work.LOOKS_ON
    PlaybackStateMessage.ENDED -> if (hasNext) Work.LOOKS_ON else Work.NONE
    PlaybackStateMessage.OPENING, PlaybackStateMessage.BUFFERING -> if (isPaused) Work.PAUSED else Work.WAITS
    PlaybackStateMessage.READY -> if (isPaused) Work.PAUSED else Work.PLAYS
}

/** Something that is held or not. */
internal interface Hold {
    fun take()
    fun letGo()
}

/**
 * Keeps the process going while a film plays on behind other apps: by a [service], and there with the
 * processor and the network awake ([awake]).
 *
 * The service begins when it begins to play, which is on the screen as a rule, and not when the app leaves
 * it: from the background Android 12 and later refuse one.
 */
internal class Background(
    private val alarms: Alarms,
    private val service: Hold,
    private val awake: Hold,
    /** The service has ended because the time of its [Work] was up. */
    private val onTimeUp: () -> Unit,
) {
    private var work = Work.NONE
    private var hasService = false
    private var isAwake = false

    /** Whether the time of [work] is up. It gets no service again before it does something else. */
    private var isLate = false

    /**
     * Whether the service of a paused film has ended while nobody saw the app: its small window was closed, the TV switched
     * off, or the time was up. That was the end of listening for that time only: once somebody sees it again, it has one
     * like any other paused film, whose service is there from its play on.
     */
    private var isOwed = false
    private var isUnseen = false
    private val timeIsUp = Runnable {
        isLate = true
        end(isForGood = !isUnseen)
        onTimeUp()
    }

    /** Whether there is a service for [work], or will be. */
    fun lastsFor(work: Work) = when {
        work == Work.NONE -> false
        hasService -> true
        else -> work.beginsService && !(isLate && work == this.work)
    }

    /** [work] is what it does now, and NONE where it may not play on in the background. */
    fun does(work: Work, isUnseen: Boolean) {
        this.isUnseen = isUnseen
        val isNew = work != this.work
        if (isNew) {
            this.work = work
            isLate = false
            alarms.cancel(timeIsUp)
        }
        val isDue = work.beginsService && !isLate || isOwed && !isUnseen && work == Work.PAUSED
        val begins = isDue && !hasService
        if (begins) {
            hasService = true
            isOwed = false
            service.take()
        }
        val staysMs = work.staysMs
        when {
            staysMs == null -> Unit
            staysMs == 0L -> {
                isOwed = false
                end(isForGood = true)
            }
            hasService && (isNew || begins) -> alarms.later(staysMs, timeIsUp)
        }
        stayAwake(hasService && isUnseen && work.needsProcessor)
    }

    /**
     * It is over at once. It begins anew when it plays again, and, unless this [isForGood], a paused film's when somebody sees
     * it again.
     */
    fun end(isForGood: Boolean) {
        alarms.cancel(timeIsUp)
        stayAwake(false)
        if (!hasService) return
        hasService = false
        isOwed = !isForGood && work == Work.PAUSED
        service.letGo()
    }

    private fun stayAwake(isAwake: Boolean) {
        if (isAwake == this.isAwake) return
        this.isAwake = isAwake
        if (isAwake) awake.take() else awake.letGo()
    }
}
