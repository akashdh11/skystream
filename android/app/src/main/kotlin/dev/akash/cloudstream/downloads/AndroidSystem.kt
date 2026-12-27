package dev.akash.skystream.downloads

import android.app.ActivityManager
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.activity.ComponentActivity
import androidx.annotation.MainThread
import androidx.annotation.VisibleForTesting
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import io.flutter.plugin.common.BinaryMessenger

/** The engine without a screen, as [AndroidSystem] uses it. A JVM has no Flutter, so a test plays it. */
interface OneEngine {
    /** Null while no engine is there. */
    val channel: HeadlessChannel?

    fun start()

    fun destroy()
}

/**
 * All that the [Keeper] needs of Android, and the one keeper of the process. It is made when the
 * app asks for an engine for the first time, when it comes on the screen with something to go on,
 * or when the system starts a host or a receiver. Without a download none of that happens.
 *
 * It decides nothing. Each part has its own class: which host there is ([DownloadHosts]), the
 * network ([NetworkWatch]), the screen ([ScreenWatch]), the locks ([StaysAwake]), the notification
 * ([DownloadNotice]), and what is on the disk ([KeptFile]).
 */
@MainThread
class AndroidSystem private constructor(private val app: Context) : KeeperPorts {
    val notice = DownloadNotice(app, ::isAppInFocus)
    val hosts = DownloadHosts(app, notice, HostEars())
    private val engine = engineOf(app, EngineEars())
    private val clock = Handler(Looper.getMainLooper())
    private val main = Handler(Looper.getMainLooper())

    /** An engine was asked for, and isn't made yet. */
    private var isEngineDue = false
    private val awake = StaysAwake(app)
    private val file = KeptFile.of(app)
    private val network =
        NetworkWatch(app.getSystemService(ConnectivityManager::class.java)) { keeper.network(it) }
    private val screen = ScreenWatch(app, screens) { keeper.looksAt(it) }

    // The last: it asks for what was kept while it is made.
    val keeper: Keeper = Keeper(this, isJob = DownloadHosts.isJob)

    /** The network counts for an engine and for a host that waits, the screen for a host. */
    private fun watch() {
        network.isOn = isEngineDue || engine.channel != null || hosts.isThere
        screen.isOn = hosts.isThere
    }

    private inner class HostEars : HostWords {
        override fun isThere() {
            keeper.hostIsThere()
            watch()
        }

        override fun isRefused() = keeper.hostRefused()

        override fun ends(): Boolean {
            val again = keeper.hostEnds()
            watch()
            return again
        }

        override fun neverCame() = keeper.hostNeverCame()

        override fun broughtBack(byNetwork: Boolean) {
            // The keeper takes this one as heard, so it isn't to come again as a change.
            if (byNetwork) network.isThere()
            keeper.broughtBack(byNetwork)
        }
    }

    private inner class EngineEars : HeadlessWords {
        override fun ready() = keeper.engineReady()

        override fun noBrief() = keeper.engineHasNoBrief()

        override fun needs(need: Need) = keeper.engineNeeds(need)

        override fun notice(form: Map<*, *>) {
            val isNew = notice.hear(
                form,
                hasHost = hosts.isShown,
                isPauseDue = keeper.isPauseDue,
                isLeaving = keeper.isEngineLeaving,
                isAppThere = keeper.isAppThere,
            )
            if (isNew) hosts.renew()
        }

        override fun left() = keeper.engineLeft()
    }

    // -- The notification

    /** The notice says it first: the keeper gives the host back at once. */
    fun pausePressed() {
        notice.sayPaused()
        hosts.renew()
        keeper.pauseAll()
    }

    private fun appIsThere() {
        notice.appIsThere(hosts.isShown)
        hosts.renew()
    }

    /** A host begins, and says something before all else. */
    fun hostComes() = notice.hostComes(hasEngine = engine.channel != null, keeper.isPauseDue)

    private fun stopAll(answer: (Boolean) -> Unit) {
        notice.end()
        hosts.renew()
        keeper.stopAll(answer)
    }

    // -- The clock

    override fun elapsed() = SystemClock.elapsedRealtime()

    override fun wall() = System.currentTimeMillis()

    /**
     * It stands still while the processor sleeps, and comes late then. What has to come in time
     * keeps the processor awake or has an alarm.
     */
    override fun wakeIn(ms: Long?) {
        clock.removeCallbacksAndMessages(null)
        if (ms != null) clock.postDelayed({ keeper.look() }, ms)
    }

    // -- The engine

    /**
     * It is made in the main thread's next message. Most often a job or a service has just begun,
     * and Flutter takes seconds on a weak device: a job that doesn't answer Android within eight is
     * ended for good.
     */
    override fun startEngine() {
        isEngineDue = true
        watch()
        main.post {
            isEngineDue = false
            engine.start()
        }
    }

    private fun takeEngineBack() {
        isEngineDue = false
        main.removeCallbacksAndMessages(null)
    }

    override fun sayLeave() {
        if (!isEngineDue) return engine.channel?.leave() ?: Unit
        takeEngineBack()
        main.post { keeper.engineLeft() }
    }

    override fun sayNetwork(isThere: Boolean) {
        engine.channel?.network(isThere)
    }

    override fun sayLook(look: Look) {
        engine.channel?.looks(look)
    }

    override fun sayPauseAll(done: (Boolean) -> Unit) {
        engine.channel?.pauseAll(done)
    }

    override fun sayAppPause(done: (Boolean) -> Unit) {
        door?.pauseAll(done)
    }

    override fun askAnswers(answered: () -> Unit) {
        // Below 11 nothing else says afterwards until when it was at work.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) file.touch()
        engine.channel?.answers(answered)
    }

    override fun destroyEngine() {
        takeEngineBack()
        engine.destroy()
        if (notice.engineIsGone()) hosts.renew()
        watch()
    }

    // -- What keeps the process

    override fun makeHost() = hosts.make()

    override fun isHostTheLast() = hosts.isTheLast

    override fun endHost() {
        hosts.end()
        watch()
    }

    override fun bringBack(back: Back) = hosts.bringBack(back)

    override fun keepAwake(processor: Boolean, wifi: Boolean) = awake.keep(processor, wifi)

    override fun isNetworkThere() = network.isThere()

    /** What a job has been handed with its start or since then, or null when it is over. */
    fun jobHas(network: Network?) {
        this.network.handed = network
    }

    override fun isMemoryThere(): Boolean {
        val memory = ActivityManager.MemoryInfo()
        app.getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        return MemoryGate.isOpen(memory.availMem, memory.threshold)
    }

    // -- The rest

    override fun tellApp(isThere: Boolean) {
        door?.tell(isThere)
    }

    override fun showNoMemory(isShown: Boolean) {
        if (isShown) notice.sayNoMemory() else notice.sayWaiting()
        hosts.renew()
    }

    override fun showWaiting() {
        notice.sayWaiting()
        hosts.renew()
    }

    override fun readKept() = file.read()

    override fun writeKept(kept: Kept) {
        file.write(kept)
    }

    override fun lastEnd() = LastEnd.read(app, file)

    companion object {
        private var one: AndroidSystem? = null
        private var door: AppDoor? = null
        private val screens = mutableSetOf<ComponentActivity>()

        /** Not while something lies over it, as the shade does. */
        private fun isAppInFocus() = screens.any {
            it.lifecycle.currentState == Lifecycle.State.RESUMED && it.hasWindowFocus()
        }

        /**
         * The one of this process. A new one has decided nothing yet, and the first that it hears is
         * what the system has started: a job that is planned anew before that would end the one of
         * the same number that is just beginning.
         */
        fun of(context: Context): AndroidSystem =
            one ?: AndroidSystem(context.applicationContext).also { one = it }

        /** As the app needs it: it knows what is on the screen. */
        private fun ofApp(app: Context) = of(app).also { it.screen.look() }

        /** Binds the app's end of the channel. Until the app says something, that is all. */
        fun bind(activity: ComponentActivity, messenger: BinaryMessenger) {
            val app = activity.applicationContext
            val door = door ?: AppDoor(
                open = { ofApp(app).keeper.open(it) },
                stopAll = { ofApp(app).stopAll(it) },
            ).also { door = it }
            door.bind(messenger)
            if (!screens.add(activity)) return
            activity.lifecycle.addObserver(
                LifecycleEventObserver { _, event ->
                    if (event == Lifecycle.Event.ON_DESTROY) screens -= activity
                    if (event == Lifecycle.Event.ON_CREATE) {
                        // The shade has closed, and the app is there again.
                        activity.window.decorView.viewTreeObserver.addOnWindowFocusChangeListener {
                            if (it) one?.appIsThere()
                        }
                    }
                    if (event == Lifecycle.Event.ON_RESUME) {
                        // The app may never ask for an engine in this run. The keeper then does it.
                        if (one == null && KeptFile.of(app).read().goesOn) of(app)
                        one?.appIsThere() ?: DownloadNotice.appIsThere(app)
                    }
                    one?.screen?.look()
                }
            )
        }

        fun letGo(messenger: BinaryMessenger) {
            door?.letGo(messenger)
        }

        @VisibleForTesting
        internal var engineOf: (Context, HeadlessWords) -> OneEngine = ::RealEngine

        /** A test begins as a new process does. */
        @VisibleForTesting
        internal fun forget() {
            one?.wakeIn(null)
            one?.takeEngineBack()
            one = null
            door = null
            screens.clear()
        }
    }
}

/** Flutter's own. */
private class RealEngine(app: Context, words: HeadlessWords) : OneEngine {
    private val engine = HeadlessEngine(app, words)

    override val channel get() = engine.channel

    override fun start() = engine.start()

    override fun destroy() = engine.destroy()
}
