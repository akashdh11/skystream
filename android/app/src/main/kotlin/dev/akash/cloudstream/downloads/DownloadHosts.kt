package dev.akash.skystream.downloads

import android.content.Context
import android.os.Build
import android.os.SystemClock
import androidx.annotation.MainThread
import kotlin.math.max

/** What keeps the process for the engine. */
interface DownloadHost {
    /**
     * Whether it has a notification. It has shown it before it says that it is there, but for a job
     * that is sent away at once.
     */
    val isShown: Boolean

    /** What the notification says has changed. */
    fun show()

    /**
     * It isn't needed any more. [again]: whether the system is to start it again by itself. Its
     * notification goes with it, but for one that says "Paused".
     */
    fun end(again: Boolean)
}

/** What becomes of a host. Each one that was asked for is there one day, or is refused. */
interface HostWords {
    fun isThere()

    fun isRefused()

    /** The system ends it, and not [DownloadHosts.end]. Answers whether it is to start it again. */
    fun ends(): Boolean

    /** One that the system had begun again by itself was taken back before it was there. */
    fun neverCame()

    /** What was planned has come, and [byNetwork]: because there is a network for it. */
    fun broughtBack(byNetwork: Boolean)
}

/**
 * Which host there is, and what brings it back, by the Android version (plan 5C, R5):
 *
 * - **From 14 on** [TransferJob], as one job that the person has started. The system starts it
 *   again by itself, after a wait, a lost network, a restart and an update alike. Only an app that
 *   is on the screen may plan one. So an alarm or a receiver could do nothing there, and there are
 *   none.
 * - **Below** [TransferService]. What brings it back is a job that looks from time to time or
 *   waits for a network, an alarm, and the receivers ([BringsBack]).
 * - **On 12 and 13** only the receivers may start a service. So a job takes the alarm's place, and
 *   the engine works in the job itself, ten minutes at a time.
 * - **On all of them** a job of its own looks every quarter of an hour, for as long as something is
 *   to go on. An alarm is used up when the system ends the process before it could plan the next.
 *   And from 14 on the system can forget the person's job: when it has ended the process, it plans
 *   the job anew without a look whether it could start, and a quiet device looks at it no more. (On
 *   Android 16 nothing came for ten minutes, 24 December 2026.) Then an ordinary job stands in for
 *   it, for as long as Android lets one run, until the person's own comes.
 */
@MainThread
class DownloadHosts(
    private val app: Context,
    private val notice: DownloadNotice,
    private val words: HostWords,
) {
    private var host: DownloadHost? = null
    private var back: Back = Back.Never

    /** One was asked for, and hasn't come or been refused yet. */
    private var isAsked = false

    /** The job that has just started and has no work yet. It can be the host if no service may. */
    private var starting: TransferJob.Run? = null

    init {
        // It can still be on from the Android before this one.
        if (isJob) BringsBack.plan(app, Back.Never)
    }

    val isThere get() = host != null

    val isInJob get() = host is TransferJob.Run

    /** Whether one shows the notification. */
    val isShown get() = host?.isShown == true

    /** On 12 and 13 a service, for as long as the app is away: nothing may start another then. */
    val isTheLast get() = !isJob && !hasAlarm && host is TransferService

    // -- What the keeper wants

    /** From 14 on it is there when the job begins, and that waits for a network if there is none. */
    fun make() {
        isAsked = true
        if (isJob) {
            TransferJob.planLooking(app)
            // Without the app on the screen Android says no, and leaves the one that is planned.
            if (!TransferJob.planTransfer(app) && !TransferJob.planStandIn(app)) refuse()
        } else if (!TransferService.start(app)) {
            serviceIsRefused()
        }
    }

    /**
     * Only one that is there. A service that goes before it was in the foreground brings the app
     * down, so one that is still on its way is left alone.
     */
    fun end() {
        val old = host ?: return
        host = null
        letGo(old, again = isJob && back != Back.Never)
        notice.hostIsGone()
    }

    private fun letGo(old: DownloadHost, again: Boolean) {
        old.end(again)
        // While it was the host, the job couldn't be planned anew.
        if (!isJob && old is TransferJob.Run) planBelow()
    }

    /** It is said before [end]. */
    fun bringBack(back: Back) {
        this.back = back
        if (isJob) {
            planFrom14()
        } else {
            BringsBack.plan(app, back)
            planBelow()
        }
    }

    private fun planFrom14() {
        if (back == Back.Never) {
            TransferJob.cancel(app, TransferJob.LOOKS_ID)
            // The host hears it at its end.
            for (id in listOf(TransferJob.ID, TransferJob.STAND_IN_ID)) if (!isHost(id)) TransferJob.cancel(app, id)
            // Else the one that was asked for would never be answered.
            if (host == null && isAsked) arrived(NoHost)
            return
        }
        TransferJob.planLooking(app)
        if (TransferJob.isPlanned(app)) return
        // The host that is there, or that is asked for next, is what comes back. But a stand-in gives
        // its place to the person's job as soon as Android grants one.
        val isNeeded = if (host == null) back != Back.WhenItEnds else isHost(TransferJob.STAND_IN_ID)
        if (isNeeded) TransferJob.planTransfer(app)
    }

    private fun isHost(id: Int) = (host as? TransferJob.Run)?.id == id

    /** What the notification says has changed. */
    fun renew() {
        if (isShown) host?.show() else notice.showAlone()
    }

    // -- What the system does

    /** [now] runs, and has shown itself. It may be over when this returns. */
    fun arrived(now: DownloadHost) {
        val before = host
        host = now
        isAsked = false
        starting = null
        if (before != null && before !== now) letGo(before, again = false)
        if (isJob && isHost(TransferJob.ID)) TransferJob.cancel(app, TransferJob.STAND_IN_ID)
        words.isThere()
    }

    /** The service came and may not stay, or couldn't come at all. The job can take its place. */
    fun serviceIsRefused() {
        val job = starting
        if (job != null) arrived(job) else refuse()
    }

    /** The service went before its start. */
    fun serviceNeverCame() = when {
        host != null -> {}
        isAsked -> serviceIsRefused()
        else -> words.neverCame()
    }

    private fun refuse() {
        isAsked = false
        words.isRefused()
    }

    /**
     * From 14 on: whether [job] can't be the host. The one that looks never is: the keeper asks for
     * one when nobody works. That the person's job is missing says nothing about the person: Android
     * drops one also when the process was slow to answer. Of a "Stop" [LastEnd] knows.
     */
    fun onlyLooks(job: TransferJob.Run): Boolean {
        if (!isJob || job.id == TransferJob.ID) return false
        if (host != null) return true
        if (job.id == TransferJob.STAND_IN_ID) return false
        words.broughtBack(byNetwork = false)
        return true
    }

    /**
     * A job has started. Answers whether it goes on. That is so also for one that was the host for
     * no more than a moment: it has said itself how it ends ([DownloadHost.end]), and to answer
     * "no" would be an end for good.
     */
    fun jobStarts(job: TransferJob.Run): Boolean {
        starting = job
        when {
            isJob -> arrived(job)
            // One that looks has nothing to say while the service is there. The others are used up
            // now, and the keeper has to know it: it may wait for this moment with the service.
            job.id != TransferJob.LOOKS_ID || host == null -> words.broughtBack(job.isForNetwork)
        }
        val isTaken = starting == null
        starting = null
        return isTaken
    }

    /** The system ends [old]. Answers whether it is to start it again. */
    fun ended(old: DownloadHost): Boolean {
        if (old !== host) return false
        host = null
        notice.hostIsGone()
        return words.ends()
    }

    /**
     * The jobs below 14: one looks, and one waits for a network, or on 12 and 13 for its time. One
     * that is the host stays as it is. To plan it anew would end it.
     */
    private fun planBelow() {
        if (!isHost(TransferJob.LOOKS_ID)) {
            if (back == Back.Never) TransferJob.cancel(app, TransferJob.LOOKS_ID)
            else TransferJob.planLooking(app)
        }
        if (isHost(TransferJob.ID)) return
        when (val back = back) {
            Back.WithNetwork -> TransferJob.planForNetwork(app)
            is Back.At ->
                if (hasAlarm) TransferJob.cancel(app)
                else TransferJob.planLater(app, max(0L, back.at - SystemClock.elapsedRealtime()))
            Back.WhenItEnds, Back.Never -> TransferJob.cancel(app)
        }
    }

    /** The answer for a job that was asked for and taken back before it began. */
    private object NoHost : DownloadHost {
        override val isShown = false

        override fun show() {}

        override fun end(again: Boolean) {}
    }

    companion object {
        /** Whether the host is Android 14's job. */
        val isJob get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE

        /** Whether an alarm may start a service. */
        val hasAlarm get() = Build.VERSION.SDK_INT < Build.VERSION_CODES.S
    }
}
