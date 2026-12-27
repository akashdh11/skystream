package dev.akash.skystream.downloads

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Looper
import android.os.PersistableBundle
import androidx.activity.ComponentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.nio.ByteBuffer
import java.time.Duration
import org.junit.Assert.assertEquals
import org.robolectric.Robolectric
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.android.controller.ActivityController
import org.robolectric.android.controller.ServiceController
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowConnectivityManager
import org.robolectric.shadows.ShadowJobScheduler
import org.robolectric.shadows.ShadowJobService
import org.robolectric.shadows.ShadowNetwork
import org.robolectric.shadows.ShadowPowerManager
import org.robolectric.shadows.ShadowService
import org.robolectric.util.ReflectionHelpers

/** Every order that the system or an engine has got, in its order. */
val orders = mutableListOf<String>()

/**
 * An engine without Flutter. It says what the test has it say, and leaves when it is told to.
 * [isSeen]: whether the host's notification is there.
 */
class PlayedEngine(val words: HeadlessWords, private val isSeen: () -> Boolean) : OneEngine {
    /** It hangs: nothing that it is asked has an answer. */
    var isSilent = false

    override var channel: HeadlessChannel? = null
        private set

    override fun start() {
        orders += if (isSeen()) "engine" else "engine unseen"
        channel = HeadlessChannel(PlayedMessenger { isSilent }, words)
    }

    override fun destroy() {
        channel?.close()
        channel = null
        orders += "no engine"
    }
}

/** Has all done that Kotlin says to an engine. */
private class PlayedMessenger(private val isSilent: () -> Boolean) : BinaryMessenger {
    private val codec = StandardMethodCodec.INSTANCE

    override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)

    override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
        val call = codec.decodeMethodCall(message!!.apply { rewind() })
        orders += (listOf(call.method) + ((call.arguments as? Map<*, *>)?.values ?: listOf())).joinToString(" ")
        if (!isSilent()) callback?.reply(codec.encodeSuccessEnvelope(null).apply { rewind() })
    }

    override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
}

/** An app that Android may refuse a service, as from 12 on while it isn't on the screen. */
class PlayedApp : Application() {
    var isRefused = false

    /** Android finds no service of ours. */
    var isMissing = false

    override fun startForegroundService(service: Intent): ComponentName? {
        check(service.extras == null && service.data == null)
        orders += "service"
        // Its own class is only there from 12 on, and it is one of these.
        if (isRefused) throw IllegalStateException("not allowed")
        if (isMissing) return null
        return super.startForegroundService(service)
    }
}

/**
 * Shows what a job shows, for as long as one runs that has shown it. Robolectric's own forgets it, and
 * knows only one job for a service.
 */
@Implements(JobService::class)
class SeenJob : ShadowJobService() {
    @Implementation(minSdk = 34)
    override fun setNotification(params: JobParameters, id: Int, shown: Notification, atEnd: Int) {
        assertEquals(DownloadNotice.NOW, id)
        shows++
        showing[params] = atEnd == JobService.JOB_END_NOTIFICATION_POLICY_REMOVE
        notifications.notify(id, shown)
    }

    override fun jobFinished(params: JobParameters, again: Boolean) {
        super.jobFinished(params, again)
        ends[params] = again
        if (!again) isOver(params)
        if (showing.remove(params) == true && showing.isEmpty()) notifications.cancel(DownloadNotice.NOW)
    }

    /** What was planned of each. */
    val planned = mutableMapOf<JobParameters, JobInfo>()

    /** Android has no job any more that is over, but for one that comes from time to time. */
    fun isOver(params: JobParameters) {
        val job = planned.remove(params) ?: return
        val jobs = RuntimeEnvironment.getApplication().getSystemService(JobScheduler::class.java)
        if (!job.isPeriodic && jobs.getPendingJob(job.id) === job) jobs.cancel(job.id)
    }

    /** What each job has said at its end: whether it is to be started again. */
    val ends = mutableMapOf<JobParameters, Boolean>()

    /** The jobs that show something, and whether that goes with them. */
    private val showing = mutableMapOf<JobParameters, Boolean>()

    companion object {
        /** How often a job has shown something in this test. */
        var shows = 0
    }

    private val notifications
        get() = RuntimeEnvironment.getApplication().getSystemService(NotificationManager::class.java)
}

/** Who may plan a job of the person's. Robolectric's own knows nothing of that. */
@Implements(className = "android.app.JobSchedulerImpl", isInAndroidSdk = false)
class SeenJobs : ShadowJobScheduler.ShadowJobSchedulerImpl() {
    @Implementation(minSdk = 34)
    fun canRunUserInitiatedJobs() = !isForbidden

    override fun schedule(job: JobInfo): Int {
        val isPersons = Build.VERSION.SDK_INT >= 34 && job.isUserInitiated
        return if (isPersons && (isAway || isForbidden)) JobScheduler.RESULT_FAILURE else super.schedule(job)
    }

    companion object {
        /** The app isn't on the screen. */
        var isAway = false

        /** The person has forbidden the app its long jobs. */
        var isForbidden = false
    }
}

/** An app that the person has restricted isn't told that its service may not stay. */
@Implements(Service::class)
class SeenService : ShadowService() {
    @Implementation(minSdk = 29)
    override fun getForegroundServiceType() = if (isIgnored) 0 else super.getForegroundServiceType()

    companion object {
        var isIgnored = false
    }
}

/** The system round one process of the app. */
class PlayedAndroid {
    val app = RuntimeEnvironment.getApplication() as PlayedApp
    lateinit var engine: PlayedEngine
    val jobs: JobScheduler = app.getSystemService(JobScheduler::class.java)
    val alarms get() = shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms
    val connectivity: ConnectivityManager = app.getSystemService(ConnectivityManager::class.java)
    val network: ShadowConnectivityManager = shadowOf(connectivity)
    val file = File(app.noBackupFilesDir, KeptFile.NAME)

    /** The app's screen, or null when it isn't open. */
    var screen: ActivityController<ComponentActivity>? = null
    private var service: ServiceController<TransferService>? = null
    private var starts = 0
    private val networkBefore = connectivity.activeNetworkInfo
    private val receiversBefore = shadowOf(app).registeredReceivers.size

    init {
        orders.clear()
        SeenService.isIgnored = false
        SeenJob.shows = 0
        SeenJobs.isAway = false
        SeenJobs.isForbidden = false
        ShadowPowerManager.clearWakeLocks()
        AndroidSystem.forget()
        DownloadNotice.channelNameIn = { "Downloads" }
        AndroidSystem.engineOf = { _, words -> PlayedEngine(words) { shown != null }.also { engine = it } }
        memory(free = 1000)
    }

    /** The app asks for an engine, as Dart does it. */
    fun open() {
        PlayedDoor.ask("open") {}
        pass(0)
    }

    fun stopAll(answered: (Any?) -> Unit) = PlayedDoor.ask("stopAll", answered)

    /** What the app was told, but for the engines that come and go. */
    val appHeard get() = PlayedDoor.heard.filter { it != "engine" }

    /** [free]: how many MB there are above the line where Android begins to end processes. */
    fun memory(free: Long) = shadowOf(app.getSystemService(ActivityManager::class.java)).setMemoryInfo(
        ActivityManager.MemoryInfo().apply {
            threshold = 100L shl 20
            availMem = threshold + (free shl 20)
        }
    )

    /** What an earlier process has left. */
    fun left(kept: Kept) {
        KeptFile(app.noBackupFilesDir) { 0 }.write(kept)
    }

    fun openApp() {
        screen = Robolectric.buildActivity(ComponentActivity::class.java).create().also {
            AndroidSystem.bind(it.get(), PlayedDoor)
        }.start().resume()
    }

    fun goHome() {
        screen!!.pause().stop()
        pass(0)
    }

    fun comeBack() {
        screen!!.restart().start().resume()
        pass(0)
    }

    /** The app's window has the keys and the touches, or something lies over it: the shade, for one. */
    fun focus(isThere: Boolean) {
        screen!!.visible().windowFocusChanged(isThere)
        pass(0)
    }

    /** The person wipes a notification away. */
    fun swipe(id: Int) = app.getSystemService(NotificationManager::class.java).cancel(id)

    /** The app is on the screen, has an engine, and has given it work. */
    fun load() {
        openApp()
        open()
        engine.words.ready()
        engine.words.needs(Need.AtWork)
    }

    fun networkGoes() {
        val gone = connectivity.activeNetwork!!
        network.setActiveNetworkInfo(null)
        network.networkCallbacks.toList().forEach { it.onLost(gone) }
    }

    /** [isSaid]: whether those who listen hear of it already. */
    fun networkIsBack(isSaid: Boolean = true) {
        network.setActiveNetworkInfo(networkBefore)
        if (isSaid) network.networkCallbacks.toList().forEach { it.onAvailable(connectivity.activeNetwork!!) }
    }

    /** Another one. */
    fun networkComes(id: Int) =
        network.networkCallbacks.toList().forEach { it.onAvailable(ShadowNetwork.newInstance(id)) }

    fun pass(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    /** Android has the service come, as it was asked to or [byItself], and what waits for that follows. */
    fun serviceComes(byItself: Boolean = false, prepare: (TransferService) -> Unit = {}): TransferService {
        val made = service ?: Robolectric.buildService(TransferService::class.java).create()
        service = made
        prepare(made.get())
        made.get().onStartCommand(if (byItself) null else Intent(), 0, ++starts)
        pass(0)
        return made.get()
    }

    /** Android has one begin by itself, and takes it back before its start. */
    fun serviceFallsThrough() {
        Robolectric.buildService(TransferService::class.java).create().destroy()
        pass(0)
    }

    fun serviceGoes() {
        service!!.destroy()
        service = null
    }

    val job: JobInfo? get() = jobs.getPendingJob(TransferJob.ID)

    /** The job that looks from time to time. */
    val looks: JobInfo? get() = jobs.getPendingJob(TransferJob.LOOKS_ID)

    val standIn: JobInfo? get() = jobs.getPendingJob(TransferJob.STAND_IN_ID)

    /**
     * Android starts the job that is planned, or one of a process before this one. It has its answer
     * before anything else can happen, and then [follows] what waits for that. [with]: the network that
     * Android hands over with it. [id]: which job. [beside]: one that runs, since Android has one
     * service for all.
     */
    fun jobStarts(
        follows: Boolean = true,
        with: Network? = null,
        id: Int = TransferJob.ID,
        beside: PlayedJob? = null,
    ): PlayedJob {
        val service = beside?.service ?: Robolectric.buildService(TransferJob::class.java).create().get()
        return PlayedJob(service, id, jobs.getPendingJob(id), with).also {
            it.starts()
            if (follows) pass(0)
        }
    }

    /** What the app has left for a time without an engine. */
    fun sentences(json: String) =
        File(HeadlessEngine.folderIn(app).apply { mkdirs() }, "app.json").writeText(json)

    val text: String? get() = shown?.extras?.getString(Notification.EXTRA_TEXT)

    val shown: Notification? get() = shown(DownloadNotice.NOW)

    fun shown(id: Int): Notification? =
        shadowOf(app.getSystemService(NotificationManager::class.java)).getNotification(id)

    val receiver get() = app.packageManager.getComponentEnabledSetting(ComponentName(app, BringsBack::class.java))

    val isAwake get() = ShadowPowerManager.getLatestWakeLock()?.isHeld == true

    /** What there is of ours, by its name. */
    fun things(): List<String> = listOfNotNull(
        "engine".takeIf { ::engine.isInitialized && engine.channel != null },
        "service".takeIf { shadowOf(app).peekNextStartedService() != null },
        "job".takeIf { job != null },
        "looks".takeIf { looks != null },
        "stand-in".takeIf { standIn != null },
        "alarm".takeIf { alarms.isNotEmpty() },
        "receiver".takeIf { receiver != PackageManager.COMPONENT_ENABLED_STATE_DEFAULT },
        "screen".takeIf { shadowOf(app).registeredReceivers.size != receiversBefore },
        "network".takeIf { network.networkCallbacks.isNotEmpty() },
        "awake".takeIf { isAwake },
        "file".takeIf { file.exists() },
        "notification".takeIf { shown != null },
    )
}

class PlayedJob(val service: TransferJob, id: Int, planned: JobInfo?, network: Network?) {
    val params: JobParameters = Shadow.newInstanceOf(JobParameters::class.java).also {
        ReflectionHelpers.setField(it, "jobId", id)
        ReflectionHelpers.setField(it, "extras", planned?.extras ?: PersistableBundle.EMPTY)
        if (network != null) hand(it, network)
    }
    var goesOn = false
        private set
    private val seen: SeenJob = Shadow.extract(service)

    init {
        if (planned != null) seen.planned[params] = planned
    }

    fun starts() {
        goesOn = service.onStartJob(params)
        if (!goesOn) seen.isOver(params)
    }

    /** Null while it hasn't said that it is over, else whether it wants to be started again. */
    val again: Boolean? get() = seen.ends[params]

    /** Android ends it. Answers whether it is to be started again. */
    fun stops() = service.onStopJob(params).also { if (!it) seen.isOver(params) }

    /** Android 14 and later say so while the job runs. */
    fun changesTo(network: Network?) {
        hand(params, network)
        service.onNetworkChanged(params)
    }

    private fun hand(params: JobParameters, network: Network?) =
        ReflectionHelpers.setField(params, if (Build.VERSION.SDK_INT >= 34) "mNetwork" else "network", network)
}

/** The app's end of the channel. It hears nothing, and can ask. */
private object PlayedDoor : BinaryMessenger {
    private val codec = StandardMethodCodec.INSTANCE
    private var handler: BinaryMessenger.BinaryMessageHandler? = null
    val heard = mutableListOf<String>()

    fun ask(what: String, answered: (Any?) -> Unit) =
        handler!!.onMessage(codec.encodeMethodCall(MethodCall(what, null)).apply { rewind() }) {
            answered(codec.decodeEnvelope(it!!.apply { rewind() }))
        }

    override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)

    override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
        heard += codec.decodeMethodCall(message!!.apply { rewind() }).method
        callback?.reply(codec.encodeSuccessEnvelope(null).apply { rewind() })
    }

    override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {
        this.handler = handler
        heard.clear()
    }
}

