package dev.akash.skystream.downloads

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.PersistableBundle
import android.util.Log

/**
 * The jobs for the downloads. From Android 14 on the first is the host. Below it waits for a time or
 * a network, and on 12 and 13 it is the host when there may be no service ([DownloadHosts]). Each
 * kind has an id of its own, so that none takes another's place: [ID], [LOOKS_ID], [STAND_IN_ID].
 * There is nothing in them that tells of a film: `dumpsys` shows a job to anybody with a cable.
 */
class TransferJob : JobService() {
    /** The last one of each id. Android has one object of this class for all that run. */
    private val runs = mutableMapOf<Int, Run>()

    /** The one whose network counts. */
    private var handed: Run? = null

    override fun onStartJob(params: JobParameters): Boolean {
        val system = AndroidSystem.of(this)
        val started = Run(params)
        // A job that is the host already goes on with its own, unless this one takes its place.
        if (!system.hosts.isInJob || DownloadHosts.isJob && started.id == ID) {
            handed = started
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) system.jobHas(params.network)
        }
        if (system.hosts.onlyLooks(started)) {
            takeBack(started)
            return false
        }
        runs[params.jobId] = started
        // Before all else: a job of the person's that isn't seen within ten seconds is ended as one
        // that hangs. But one that comes too early goes at once, and would only have it flash.
        system.hostComes()
        if (!system.keeper.sendsJobAway()) started.show()
        val goesOn = system.hosts.jobStarts(started)
        if (started.saidAgain == null && !started.isShown) started.show()
        if (!goesOn) takeBack(started)
        return goesOn
    }

    private fun takeBack(run: Run) {
        if (handed !== run) return
        handed = null
        AndroidSystem.of(this).jobHas(null)
    }

    /**
     * Answers whether the system is to start it again. It can come when the job has just said that
     * it is over, as a lost network ends both the work and the job. Then it is the same answer once
     * more: with a "no" the job would be gone, and from 14 on only the app on the screen could plan
     * another. (One that the person has stopped isn't started again, whatever the answer is.)
     */
    override fun onStopJob(params: JobParameters): Boolean {
        val stopped = runs[params.jobId] ?: return false
        takeBack(stopped)
        return stopped.saidAgain ?: AndroidSystem.of(this).hosts.ended(stopped)
    }

    /** From Android 14 on: the job runs on over another network, as from the Wi-Fi to mobile data. */
    override fun onNetworkChanged(params: JobParameters) {
        val run = runs[params.jobId] ?: return
        if (run === handed) AndroidSystem.of(this).jobHas(params.network)
    }

    /** The job from its start to its end. */
    inner class Run(private val params: JobParameters) : DownloadHost {
        /** What it has said at its end: whether it is to be started again. */
        var saidAgain: Boolean? = null
            private set

        val id get() = params.jobId

        /** Whether it has come because there is a network. */
        val isForNetwork get() = params.extras.getBoolean(FOR_NETWORK)

        /**
         * Below Android 14 a job has no notification of its own. One that we showed beside it would
         * stay when the process is killed.
         */
        override var isShown = false
            private set

        override fun show() {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
            isShown = true
            val notice = AndroidSystem.of(this@TransferJob).notice
            setNotification(
                params,
                DownloadNotice.NOW,
                notice.ofNow(),
                if (notice.staysAlone) JOB_END_NOTIFICATION_POLICY_DETACH else JOB_END_NOTIFICATION_POLICY_REMOVE,
            )
        }

        override fun end(again: Boolean) {
            saidAgain = again
            takeBack(this)
            jobFinished(params, again)
        }
    }

    companion object {
        /** WorkManager counts its own jobs up from 0 in the same row. */
        const val ID = 2_100_005_100

        /** The job that looks from time to time whether something works, on every Android. */
        const val LOOKS_ID = 2_100_005_101

        /** From 14 on: an ordinary job in the place of the person's, forgotten or refused. */
        const val STAND_IN_ID = 2_100_005_102

        /** How often a job looks. Android allows no shorter time. */
        const val LOOKS = 15 * 60 * 1000L

        /**
         * It looks in the last minutes of each quarter of an hour. Android starts one that may look
         * at any time at once, each time that it is planned.
         */
        const val LOOKS_LAST = 5 * 60 * 1000L

        /**
         * After each end that isn't its last the system waits for so long, and once more so long
         * each time (`JobSchedulerService.getRescheduleJobForFailureLocked`). From 14 on only
         * every third of its own ends counts, so after the first two it waits for nothing. It begins anew when
         * the app plans the job on the screen. The other way, twice as long each time, would soon
         * be hours.
         */
        const val AGAIN = 30 * 1000L

        /** The person's job. False when the app isn't on the screen: only there may it be planned. */
        fun planTransfer(app: Context): Boolean = plan(app, ID) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) setUserInitiated(true)
        }

        /** As soon as there is a network. */
        fun planForNetwork(app: Context): Boolean = plan(app, ID) {
            setExtras(PersistableBundle().apply { putBoolean(FOR_NETWORK, true) })
        }

        /** Not before [ms] have gone by, on the clock that nobody can set, and with a network. */
        fun planLater(app: Context, ms: Long): Boolean = plan(app, ID) { setMinimumLatency(ms) }

        /**
         * At once, also while the app isn't on the screen. Not when the person has forbidden the app
         * its long jobs: an ordinary one in their place would go round that.
         */
        fun planStandIn(app: Context): Boolean =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
                jobs(app).canRunUserInitiatedJobs() && plan(app, STAND_IN_ID) {}

        /** One that is planned stays as it is: to plan it anew would put it off, or end it. */
        fun planLooking(app: Context) {
            if (!isPlanned(app, LOOKS_ID)) plan(app, LOOKS_ID) { setPeriodic(LOOKS, LOOKS_LAST) }
        }

        fun isPlanned(app: Context, id: Int = ID): Boolean = jobs(app).getPendingJob(id) != null

        fun cancel(app: Context, id: Int = ID) = jobs(app).cancel(id)

        private const val FOR_NETWORK = "forNetwork"

        /** In the place of the one there was. */
        private fun plan(app: Context, id: Int, more: JobInfo.Builder.() -> Unit): Boolean = try {
            val job = JobInfo.Builder(id, ComponentName(app, TransferJob::class.java))
                .setPersisted(true)
                .setBackoffCriteria(AGAIN, JobInfo.BACKOFF_POLICY_LINEAR)
                .apply {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) setRequiredNetwork(network())
                    else setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    more()
                }
                .build()
            jobs(app).schedule(job) == JobScheduler.RESULT_SUCCESS
        } catch (error: RuntimeException) {
            // The person can forbid these jobs, and a device can have a rule of its own.
            Log.w("Downloads", "No job (${error.javaClass.simpleName})")
            false
        }

        /**
         * One that leads into the internet, a VPN too. Android's own "any network" also wants its
         * check at Google to have passed, and where that is blocked the job would never start.
         */
        private fun network() = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            .build()

        private fun jobs(app: Context) = app.getSystemService(JobScheduler::class.java)
    }
}
