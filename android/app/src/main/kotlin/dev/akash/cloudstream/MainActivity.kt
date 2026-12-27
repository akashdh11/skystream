package dev.akash.skystream

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Bundle
import android.net.Uri
import android.widget.FrameLayout
import io.flutter.embedding.android.FlutterEngineConfigurator
import io.flutter.embedding.android.FlutterFragment
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.android.TransparencyMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.util.GeneratedPluginRegister
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener
import io.flutter.plugin.common.MethodChannel
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.PictureInPictureParams
import android.os.Build
import android.util.Log
import android.util.Rational
import android.view.ViewConfiguration
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import dev.akash.challenge_browser.PageProcess
import dev.akash.cs3engine.android.Cs3Pages
import dev.akash.cs3engine.android.Cs3Video
import dev.akash.skyplayer.SkyPlayerAndroidHooks
import dev.akash.skystream.downloads.AndroidSystem
import java.io.File
import java.io.IOException
import kotlin.math.roundToInt

/**
 * The app's only activity. CloudStream extensions cast their context to CloudStream's
 * `MainActivity`, an `AppCompatActivity`, so this is one, hosting Flutter in a
 * [FlutterFragment], [AppFragment], the way `FlutterFragmentActivity` does rather than being a
 * `FlutterActivity`.
 */
class MainActivity : com.lagradost.cloudstream3.MainActivity(), FlutterEngineConfigurator,
    FlutterUiDisplayListener {
    private var flutterFragment: FlutterFragment? = null

    /**
     * Android's fully-drawn report, made once for this activity, on its first Flutter frame, on every
     * Android version the app supports. A `FlutterActivity` reports it itself; the fragment only
     * forwards its frames here, through [onFlutterUiDisplayed] (see [FullyDrawnOnce]).
     */
    private val fullyDrawn = FullyDrawnOnce { reportFullyDrawn() }

    /** A link that comes back with the app after its process has gone waits for Dart. */
    private val links = LinksInTime { flutterFragment?.onNewIntent(it) }

    private val flutterEngine: FlutterEngine?
        get() = flutterFragment?.flutterEngine

    private val CHANNEL = "dev.akash.skystream.player/pip"
    private val PLAYER_CHANNEL = "dev.akash.skystream/external_player"
    private val TEXT_INPUT_CHANNEL = "dev.akash.skystream/text_input"
    private val DIAGNOSTICS_CHANNEL = "skystream/diagnostics"
    private val MEMORY_CHANNEL = "dev.akash.skystream/device_memory"
    private val INPUT_CHANNEL = "skystream/input"

    /** What the phone remote finds, and is found by. */
    private var nearby: Nearby? = null

    private var isPlaying = false

    /// The shape of the video currently playing, as the PiP window should be
    /// shaped. Null until Dart has decoded a frame and told us. Held as a
    /// field because `updatePipActions()` rebuilds the params from scratch on
    /// every play/pause flip, and a rebuild that dropped the aspect ratio
    /// would snap the window back to square in the middle of a film.
    private var pipAspectRatio: Rational? = null

    /**
     * Whether the film goes on in the small window when the person leaves the app: Dart says so
     * while one plays, and takes it back with a pause, at the end and on the way out of the player.
     */
    private var smallWhenLeft = false

    /**
     * Another app was asked for something, a subtitle file for one. The person comes back with it:
     * they haven't left the film.
     */
    private var awaitsAnswer = false

    private val hasSmallWindow by lazy {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
    }

    /**
     * An Android TV is laid out 960 dp wide whatever density the box reports (see [TvDensity]).
     * FlutterView takes its pixel ratio from this activity's resources, so the density is set on
     * the context they come from, before anything reads them. The override stays through the
     * configuration changes this activity handles itself (see `configChanges` in the manifest).
     */
    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(TvDensity.normalise(newBase))
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        // Before the first player: a link whose extension signs its requests plays through that.
        SkyPlayerAndroidHooks.clientFor = Cs3Video::clientFor
        // The app's own pages and the extensions' run in one process: one watch sees that no page keeps it.
        Cs3Pages.watch = PageProcess::watch
        PageProcess.mayEnd = Cs3Pages::mayEnd
        // A FlutterActivity registers plugins itself; a fragment's host has to.
        GeneratedPluginRegister.registerGeneratedPlugins(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        AndroidSystem.bind(this, messenger)

        // Whether a Flutter text field has focus, for the televisions that give
        // a keyboard a session only for a text editor - see TextEditorProxy.
        val textEditing = TextEditingReports(resources) { flutterViewIn(flutterFragment?.view) }
        MethodChannel(messenger, TEXT_INPUT_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "needed" -> result.success(textEditing.needed())
                "editing" -> {
                    textEditing.editing(call.arguments == true)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // How the earlier runs of this app ended, as Android recorded it, for the
        // crash reports (lib/app/diagnostics/exit_reason_reader.dart). Android 11
        // keeps the record; below it, and when reading it fails, the answer is
        // null and Dart asks its own marker instead. The call is a binder call
        // and a trace can be large, and the main thread is the one Dart's UI
        // runs on, so the work goes to a thread of its own and the answer comes
        // back on the main thread.
        //
        // And how long ago Android started this process, in milliseconds, for
        // the start-up timeline's Home cached line (lib/app/bootstrap/bootstrap.dart,
        // plan 3E): the time since the fork, a little after the launch intent
        // that `am start -W` counts from, on the clock Android records the
        // process's start on (API 24, the app's minSdk).
        MethodChannel(messenger, DIAGNOSTICS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "processAgeMs" -> result.success(
                    android.os.SystemClock.elapsedRealtime() -
                        android.os.Process.getStartElapsedRealtime()
                )
                // Where this run takes place, for the marker that tells a crash from
                // a power cut and from an update of the app
                // (lib/app/diagnostics/run_session.dart). From Android 11 on
                // exitReasons says how a run ended, and nothing is read for it.
                "runSession" -> result.success(
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) null else runSession()
                )
                // Factory Reset (lib/app/storage/factory_reset.dart): the system deletes
                // everything private of the app and ends it. An answer that comes at
                // all is a no, or a yes that the end follows in a moment.
                "clearAppData" -> result.success(
                    try {
                        (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager)
                            .clearApplicationUserData()
                    } catch (e: Exception) {
                        false
                    }
                )
                "exitReasons" -> if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                    result.success(null)
                } else {
                    val max = call.argument<Int>("max") ?: 10
                    Thread {
                        val reasons = try {
                            readExitReasons(max)
                        } catch (e: Throwable) {
                            null
                        }
                        runOnUiThread { result.success(reasons) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }

        // What the player sizes its read-ahead from (lib/core/providers/device_memory.dart).
        // lowRam is the OEM's verdict, isLowRamDevice(); MemoryInfo.lowMemory only says
        // memory is short at this moment.
        MethodChannel(messenger, MEMORY_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "read") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
            val info = ActivityManager.MemoryInfo()
            manager.getMemoryInfo(info)
            result.success(
                mapOf(
                    "totalMb" to info.totalMem / 1_048_576L,
                    "freeMb" to info.availMem / 1_048_576L,
                    "lowRam" to manager.isLowRamDevice,
                )
            )
        }

        DeviceStorage.register(messenger, packageManager)
        V2Downloader.register(messenger, applicationContext)
        BrowserUpdate.register(messenger, this)
        SignIn.register(messenger, this)
        nearby?.end()
        nearby = Nearby(this).also { it.register(messenger) }

        // The system's long-press time, read by lib/common/input/system_long_press.dart.
        MethodChannel(messenger, INPUT_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "longPressTimeoutMs") {
                result.success(ViewConfiguration.getLongPressTimeout())
            } else {
                result.notImplemented()
            }
        }

        // PiP Channel
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "enterPip") {
                val playing = call.argument<Boolean>("isPlaying") ?: false
                this.isPlaying = playing // Sync state immediately
                pipAspectRatio = aspectRatioOf(
                    call.argument<Int>("videoWidth"),
                    call.argument<Int>("videoHeight"),
                ) ?: pipAspectRatio

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && hasSmallWindow) {
                    // Returns false when the user has PiP switched off for
                    // this app: no exception, and no onPictureInPictureModeChanged
                    // either. Dart needs the answer to undo its own optimism.
                    result.success(enterPictureInPictureMode(pipParams()))
                } else {
                    result.error("UNSUPPORTED", "PIP not supported", null)
                }
            } else if (call.method == "setPipState") {
                // Flutter tells us if playing or not
                val playing = call.argument<Boolean>("isPlaying") ?: false
                smallWhenLeft = call.argument<Boolean>("whenLeft") ?: false
                aspectRatioOf(
                    call.argument<Int>("videoWidth"),
                    call.argument<Int>("videoHeight"),
                )?.let { pipAspectRatio = it }
                // Always update state and force refresh actions
                // The user reported sync issues, so we shouldn't skip update if values match
                this.isPlaying = playing
                updatePipActions()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        // External Player Channel — uses native Intent to avoid Uri.parse() issues.
        // `start` is lib/common/playback/external_start_android.dart's; the other is the old
        // service's, and goes with it (plan 4E, Task 4E-13).
        MethodChannel(messenger, PLAYER_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "start") {
                PlayerIntent.start(this, call, result)
            } else if (call.method == "launchVideoInPlayer") {
                val videoUrl = call.argument<String>("url") ?: run {
                    result.error("INVALID_ARGS", "url is required", null)
                    return@setMethodCallHandler
                }
                val packageName = call.argument<String>("package")
                val mimeType = call.argument<String>("mimeType") ?: "video/*"
                val title = call.argument<String>("title")
                @Suppress("UNCHECKED_CAST")
                val headers = call.argument<Map<String, String>>("headers")

                try {
                    val uri = if (videoUrl.startsWith("file://") || (videoUrl.startsWith("/") && File(videoUrl).exists())) {
                        val filePath = if (videoUrl.startsWith("file://")) {
                            videoUrl.substring(7)
                        } else {
                            videoUrl
                        }
                        FileProvider.getUriForFile(this, "${applicationContext.packageName}.fileProvider", File(filePath))
                    } else {
                        Uri.parse(videoUrl)
                    }

                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, mimeType)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        if (!packageName.isNullOrEmpty()) setPackage(packageName)
                        if (!title.isNullOrEmpty()) {
                            putExtra("title", title)
                            putExtra("android.intent.extra.TITLE", title)
                        }
                        // VLC / MX / Just Player style HTTP headers.
                        if (!headers.isNullOrEmpty()) {
                            val headerBundle = Bundle()
                            val headerString = StringBuilder()
                            for ((key, value) in headers) {
                                if (key.isBlank() || value.isBlank()) continue
                                headerBundle.putString(key, value)
                                headerString.append(key).append(": ").append(value).append("\r\n")
                            }
                            putExtra("android.media.intent.extra.HTTP_HEADERS", headerBundle)
                            putExtra("headers", headerString.toString())
                            // VLC-Android accepts a string array of "Key: Value".
                            putExtra(
                                "android.media.intent.extra.HTTP_HEADERS_ARRAY",
                                headers.map { "${it.key}: ${it.value}" }.toTypedArray(),
                            )
                        }
                    }
                    startActivity(intent)
                    result.success(true)
                } catch (e: android.content.ActivityNotFoundException) {
                    result.success(false) // Player not installed / not found
                } catch (e: Exception) {
                    result.error("LAUNCH_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
    
    /**
     * How often the device was started, and when the app was installed last, an
     * update included: small reads, one of them from another process. What can't
     * be read is null.
     */
    private fun runSession(): Map<String, Any?> = mapOf(
        "boot" to try {
            android.provider.Settings.Global.getInt(
                contentResolver,
                android.provider.Settings.Global.BOOT_COUNT
            )
        } catch (e: Exception) {
            null
        },
        "installed" to try {
            packageManager.getPackageInfo(packageName, 0).lastUpdateTime
        } catch (e: Exception) {
            null
        }
    )

    /**
     * How this app's own process ended in its earlier runs, newest first, as the
     * maps lib/app/diagnostics/exit_reason_reader.dart reads. `timestamp`, `pssKb`
     * and `rssKb` are Longs, which arrive in Dart as ints.
     *
     * Only the process named for the package counts. Any other process the app
     * has is not a run of the app, and Android lists its ends in the same record.
     * `max` bounds what Android hands back before that filter, so the answer can
     * be shorter.
     *
     * A binder call: not for the main thread.
     */
    @RequiresApi(Build.VERSION_CODES.R)
    private fun readExitReasons(max: Int): List<Map<String, Any?>> {
        val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
        return manager.getHistoricalProcessExitReasons(packageName, 0, max)
            .filter { it.processName == packageName }
            .map { info ->
                mapOf(
                    "reason" to info.reason,
                    "status" to info.status,
                    "importance" to info.importance,
                    "timestamp" to info.timestamp,
                    "pssKb" to info.pss,
                    "rssKb" to info.rss,
                    "description" to info.description,
                    "trace" to traceHead(info),
                )
            }
    }

    /**
     * The first [TRACE_HEAD_BYTES] bytes of the trace Android took when it ended
     * the process as an ANR, or null for any other end, when Android no longer
     * has the trace, or when it cannot be read.
     *
     * The stream is read with a plain loop over `read(buffer, offset, length)`,
     * which a stream may answer in pieces: the call that reads a given number of
     * bytes in one go exists only from API 33, and this code runs from API 30.
     * The stream is closed whatever happens. A multi-byte character cut by the
     * limit decodes to a replacement character, which a head can do without.
     */
    @RequiresApi(Build.VERSION_CODES.R)
    private fun traceHead(info: ApplicationExitInfo): String? {
        if (info.reason != ApplicationExitInfo.REASON_ANR) return null
        return try {
            info.traceInputStream?.use { stream ->
                val buf = ByteArray(TRACE_HEAD_BYTES)
                var n = 0
                while (n < buf.size) {
                    val read = stream.read(buf, n, buf.size - n)
                    if (read <= 0) break
                    n += read
                }
                String(buf, 0, n, Charsets.UTF_8)
            }
        } catch (e: IOException) {
            null
        }
    }

    // Action Constants
    //
    // Namespaced, and paired with RECEIVER_NOT_EXPORTED below. The bare
    // "media_control" string was registered as an exported receiver, so any
    // app on the device could broadcast it and pause, resume or seek whatever
    // the user was watching.
    private val ACTION_MEDIA_CONTROL = "dev.akash.skystream.MEDIA_CONTROL"
    private val EXTRA_CONTROL_TYPE = "control_type"
    private val CONTROL_TYPE_PLAY = 1
    private val CONTROL_TYPE_PAUSE = 2
    private val CONTROL_TYPE_REWIND = 3
    private val CONTROL_TYPE_FORWARD = 4

    private val receiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: android.content.Context?, intent: android.content.Intent?) {
            if (intent?.action == ACTION_MEDIA_CONTROL) {
                val type = intent.getIntExtra(EXTRA_CONTROL_TYPE, 0)
                val method = when (type) {
                    CONTROL_TYPE_PLAY -> "play"
                    CONTROL_TYPE_PAUSE -> "pause"
                    CONTROL_TYPE_REWIND -> "seekBackward"
                    CONTROL_TYPE_FORWARD -> "seekForward"
                    else -> null
                }
                if (method != null) {
                    flutterEngine?.dartExecutor?.binaryMessenger?.let {
                        MethodChannel(it, CHANNEL).invokeMethod(method, null)
                    }
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        nearby?.end()
        nearby = null
        AndroidSystem.letGo(flutterEngine.dartExecutor.binaryMessenger)
    }

    private fun flutterViewIn(view: android.view.View?): FlutterView? = when (view) {
        is FlutterView -> view
        is android.view.ViewGroup ->
            (0 until view.childCount).firstNotNullOfOrNull { flutterViewIn(view.getChildAt(it)) }
        else -> null
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        switchLaunchThemeForNormalTheme()
        // Before super, which brings back a fragment and with it the plugins (AppLinks).
        intent?.let {
            intent = AppLinks.withoutFollowedLink(AppLinks.withoutDownloaderTap(it))
        }
        super.onCreate(savedInstanceState)
        setContentView(FrameLayout(this).apply { id = FRAGMENT_CONTAINER_ID })
        flutterFragment = supportFragmentManager.findFragmentByTag(TAG_FLUTTER_FRAGMENT) as FlutterFragment?
            ?: AppFragment.builder()
                .shouldAutomaticallyHandleOnBackPressed(true)
                // A link, skystreamapp://open/<location>, goes to the app's router, which
                // opens that location. A FlutterFragment takes a link only when told to
                // (its default is false, where FlutterFragmentActivity reads the
                // manifest's flutter_deeplinking_enabled): that is the link that reaches
                // the running app, through onNewIntent below.
                .handleDeeplinking(true)
                // The link that starts the app is the fragment's initial route. The
                // embedding looks at the intent only when the fragment has none, and
                // this builder's own is "/" (FlutterFragmentActivity passes null), so
                // the link would be dropped. Only our own link is passed, and "/"
                // otherwise (AppLinks.ownLink): the route stays in the fragment's arguments,
                // and go_router's constructor throws on a link that does not parse.
                .initialRoute(AppLinks.ownLink(intent?.data) ?: "/")
                // Opaque, as FlutterFragmentActivity builds it. A fragment is
                // transparent by default, which puts Flutter's surface above
                // the whole window: platform views shown through hybrid
                // composition (challenge_browser's page, in the check and
                // sign-in sheets) were drawn beneath it, never seen.
                .renderMode(RenderMode.surface)
                .transparencyMode(TransparencyMode.opaque)
                .build<FlutterFragment>()
                .also {
                    supportFragmentManager.beginTransaction()
                        .add(FRAGMENT_CONTAINER_ID, it, TAG_FLUTTER_FRAGMENT)
                        .commit()
                }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val filter = android.content.IntentFilter(ACTION_MEDIA_CONTROL)
            // ContextCompat rather than registerReceiver(..., RECEIVER_NOT_EXPORTED)
            // directly: below Android 13 there is no flag, and the plain
            // two-argument overload the old code used there is exported by
            // default. ContextCompat closes that gap by registering with a
            // signature-level permission only this app holds.
            //
            // The PiP buttons still work: their PendingIntents are sent with
            // this app's own identity and uid, and a same-uid broadcast
            // reaches a non-exported receiver. The intents below also name
            // this package explicitly, so the broadcast never leaves the app.
            ContextCompat.registerReceiver(
                this,
                receiver,
                filter,
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        try {
            unregisterReceiver(receiver)
        } catch (e: Exception) {}
    }

    private fun createPipActions(): List<android.app.RemoteAction> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return emptyList()

        val actions = mutableListOf<android.app.RemoteAction>()

        // 1. Rewind (Use custom 10s icon)
        val rewindIntent = android.content.Intent(ACTION_MEDIA_CONTROL).apply {
            setPackage(packageName)
            putExtra(EXTRA_CONTROL_TYPE, CONTROL_TYPE_REWIND)
        }
        val rewindPendingIntent = android.app.PendingIntent.getBroadcast(
            this, CONTROL_TYPE_REWIND, rewindIntent, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        val rewindIcon = android.graphics.drawable.Icon.createWithResource(this, R.drawable.ic_replay_10)
        actions.add(android.app.RemoteAction(rewindIcon, "Rewind", "Rewind 10s", rewindPendingIntent))

        // 2. Play/Pause
        val playPauseIntent = android.content.Intent(ACTION_MEDIA_CONTROL).apply {
            setPackage(packageName)
            putExtra(EXTRA_CONTROL_TYPE, if (isPlaying) CONTROL_TYPE_PAUSE else CONTROL_TYPE_PLAY)
        }
        // Unique Request Code is Critical
        val playPauseReqCode = if (isPlaying) CONTROL_TYPE_PAUSE else CONTROL_TYPE_PLAY
        val playPausePendingIntent = android.app.PendingIntent.getBroadcast(
            this, playPauseReqCode, playPauseIntent, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        val playPauseIconIdx = if (isPlaying) R.drawable.ic_pause else R.drawable.ic_play_arrow
        val playPauseTitle = if (isPlaying) "Pause" else "Play"
        val playPauseIcon = android.graphics.drawable.Icon.createWithResource(this, playPauseIconIdx)
        actions.add(android.app.RemoteAction(playPauseIcon, playPauseTitle, playPauseTitle, playPausePendingIntent))

        // 3. Forward (Use custom 10s icon)
        val forwardIntent = android.content.Intent(ACTION_MEDIA_CONTROL).apply {
            setPackage(packageName)
            putExtra(EXTRA_CONTROL_TYPE, CONTROL_TYPE_FORWARD)
        }
        val forwardPendingIntent = android.app.PendingIntent.getBroadcast(
            this, CONTROL_TYPE_FORWARD, forwardIntent, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        val forwardIcon = android.graphics.drawable.Icon.createWithResource(this, R.drawable.ic_forward_10)
        actions.add(android.app.RemoteAction(forwardIcon, "Forward", "Forward 10s", forwardPendingIntent))

        return actions
    }

    private fun updatePipActions() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && hasSmallWindow) {
            setPictureInPictureParams(pipParams())
        }
    }

    @RequiresApi(Build.VERSION_CODES.O)
    private fun pipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder().setActions(createPipActions())
        // Without this the window is whatever shape Android last used, so a
        // 2.39:1 film is letterboxed inside a window that is already small.
        pipAspectRatio?.let { builder.setAspectRatio(it) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(goesSmall)
        }
        return builder.build()
    }

    private val goesSmall get() = smallWhenLeft && !awaitsAnswer

    /** [awaits]: another app is about to come up with an answer for this one, or it is over. */
    private fun awaitAnswer(awaits: Boolean) {
        if (awaits == awaitsAnswer) return
        awaitsAnswer = awaits
        if (smallWhenLeft) updatePipActions()
    }

    /**
     * The video's shape as a [Rational] PiP will accept, or null when Dart has
     * not decoded a frame yet and there is nothing to say.
     *
     * Clamped, and that is the load-bearing part: Android rejects any aspect
     * ratio outside roughly 1:2.39 .. 2.39:1 by throwing
     * IllegalArgumentException out of `enterPictureInPictureMode`, which would
     * crash the app on the way into the window. A 2.76:1 Ultra Panavision
     * transfer or a phone-shot vertical clip is not a hypothetical, so the
     * bound is applied a hair inside the documented limit rather than at it.
     */
    private fun aspectRatioOf(width: Int?, height: Int?): Rational? {
        if (width == null || height == null || width <= 0 || height <= 0) {
            return null
        }
        val ratio = (width.toDouble() / height.toDouble())
            .coerceIn(1.0 / MAX_PIP_ASPECT, MAX_PIP_ASPECT)
        return Rational((ratio * 10_000).roundToInt(), 10_000)
    }

    /** The manifest's NormalTheme, as FlutterActivity applies it once the launch screen is up. */
    private fun switchLaunchThemeForNormalTheme() {
        try {
            val metaData = packageManager.getActivityInfo(componentName, PackageManager.GET_META_DATA).metaData
            val theme = metaData?.getInt("io.flutter.embedding.android.NormalTheme", -1) ?: -1
            if (theme != -1) setTheme(theme)
        } catch (e: PackageManager.NameNotFoundException) {
        }
    }

    // Lifecycle calls a FlutterFragment needs from its host, as FlutterFragmentActivity forwards them.
    override fun onPostResume() {
        super.onPostResume()
        flutterFragment?.onPostResume()
    }

    // The fragment calls these when its view starts and stops showing Flutter UI, because this
    // activity is a FlutterUiDisplayListener (FlutterFragment.onFlutterUiDisplayed).
    override fun onFlutterUiDisplayed() {
        fullyDrawn.onFlutterUiDisplayed()
        links.onFlutterUiDisplayed()
    }

    override fun onFlutterUiNoLongerDisplayed() {}

    // An explicit intent reaches here without passing the manifest's filter, and the engine pushes
    // an intent's data to the router. Only our own link goes on, with the intent's action and
    // extras still there for the plugins (AppLinks).
    override fun onNewIntent(intent: Intent) {
        val own = AppLinks.withOwnLinkOnly(AppLinks.withoutDownloaderTap(intent))
        super.onNewIntent(own)
        links.onNewIntent(own)
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        flutterFragment?.onUserLeaveHint()
        // From Android 12 on the system does it by itself (setAutoEnterEnabled).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
            hasSmallWindow && goesSmall && !isInPictureInPictureMode
        ) {
            // It throws where the system allows none just now, with the app pinned for one.
            runCatching { enterPictureInPictureMode(pipParams()) }
        }
    }

    // startActivity comes through here as well, with a negative code: a link opens in the browser,
    // and the film goes on in the small window beside it. The dialog that asks for a permission takes
    // another way and would count as leaving on Android 8 to 11: nothing asks for one during a film.
    @Deprecated("Plugins still ask for an answer with it")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        if (requestCode >= 0) awaitAnswer(true)
        try {
            super.startActivityForResult(intent, requestCode, options)
        } catch (e: RuntimeException) {
            // Nobody there to answer.
            awaitAnswer(false)
            throw e
        }
    }

    override fun onResume() {
        super.onResume()
        awaitAnswer(false)
    }

    // The fragment sends Flutter its bare warning, and then the level goes on skystream/memory_trim,
    // which carries how hard the system is pressed (MemoryTrim).
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        flutterFragment?.onTrimMemory(level)
        MemoryTrim.send(flutterEngine?.dartExecutor?.binaryMessenger, level)
    }

    @Deprecated("Forwarded for plugins that still use startActivityForResult")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        flutterFragment?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        flutterFragment?.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    companion object {
        private const val TAG_FLUTTER_FRAGMENT = "flutter_fragment"
        private const val TV_DENSITY_TAG = "TvDensity"
        private val FRAGMENT_CONTAINER_ID = android.view.View.generateViewId()

        /**
         * Android's documented ceiling is 2.39:1 (and its reciprocal). Held a
         * hair inside it so a film that *is* exactly 2.39:1 cannot land on the
         * wrong side of a float comparison inside the framework.
         */
        private const val MAX_PIP_ASPECT = 2.38

        /** The shadow of a small window on Android 8 and 9, as `DecorView` has it. */
        private const val SMALL_WINDOW_SHADOW_DP = 5

        /**
         * How much of an ANR's trace the exit reasons carry to Dart. The head
         * holds the process's header and, as a rule, the main thread's stack,
         * which is what an ANR is about; the whole trace can be large.
         */
        private const val TRACE_HEAD_BYTES = 8192
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: android.content.res.Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (isInPictureInPictureMode) leaveNoRoomForAShadow()
        // Safe call, not !!. Closing the PiP window is one of the ways this
        // activity is torn down, and the engine can already be detached by the
        // time the leave-PiP callback lands — which crashed the app on exit.
        // The receiver above uses the same guarded form for the same reason.
        flutterEngine?.dartExecutor?.binaryMessenger?.let {
            MethodChannel(it, CHANNEL).invokeMethod("pipModeChanged", isInPictureInPictureMode)
        }
    }

    /**
     * Android 8 and 9 give a small window a shadow and make its surface larger for it, which
     * shows as a black strip at the window's right and bottom edge. Android 10 does the same and
     * shows the shadow.
     *
     * The system's own view asks for that at each layout, but only while its height isn't the
     * shadow's yet (`DecorView.updateElevation`). So the view gets that height here, without the
     * window making the room. Out of the small window the system sets it back to nothing.
     */
    private fun leaveNoRoomForAShadow() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return
        window.setElevation(0f)
        val decor = window.decorView
        decor.elevation = SMALL_WINDOW_SHADOW_DP * decor.resources.displayMetrics.density
    }

    /**
     * Logs the width this activity is laid out at, and its density, for the device check of
     * [TvDensity] (`adb logcat -s TvDensity`).
     *
     * Read from this activity's own resources: `newConfig` is the system's, which knows nothing
     * of the density [TvDensity] set. The width is the screen's in pixels over that density,
     * which follows the screen: `Configuration.screenWidthDp` is fixed when the override is made,
     * and would still say 960 after the screen's size changed.
     */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        val metrics = resources.displayMetrics
        Log.i(TV_DENSITY_TAG, "${metrics.widthPixels * 160 / metrics.densityDpi} dp at ${metrics.densityDpi}")
    }
}
