package dev.akash.skyplayer.example

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.ext.SdkExtensions
import dev.akash.skyplayer.SkyPlayerAndroidPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.ByteArrayOutputStream
import kotlin.random.Random

/** Gives the device tests what only native code has. */
class MainActivity : FlutterActivity() {
    private val burden = Burden()
    private lateinit var times: TimesProbe
    private lateinit var plugin: SkyPlayerAndroidPlugin
    private lateinit var subtitles: SubtitleProbe
    private lateinit var pictures: PicturesProbe
    private lateinit var eye: EyeProbe

    @Volatile
    private var soundFails = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Of the first start alone: who starts it again may be anybody.
        word = word ?: intent.getStringExtra("word").orEmpty()
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val plugin = flutterEngine.plugins.get(SkyPlayerAndroidPlugin::class.java) as SkyPlayerAndroidPlugin
        MomentsProbe(messenger, plugin)
        RestlessProbe(messenger, plugin)
        times = TimesProbe(messenger, plugin)
        subtitles = SubtitleProbe(plugin)
        pictures = PicturesProbe(plugin)
        eye = EyeProbe(messenger, plugin) { window.decorView }
        breakSound(plugin)
        this.plugin = plugin
        // Its own thread, since a collection takes a while.
        MethodChannel(
            messenger,
            "dev.akash.skyplayer.example/device",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler(::answer)
    }

    override fun onDestroy() {
        burden.set(false)
        super.onDestroy()
    }

    private fun answer(call: MethodCall, result: MethodChannel.Result) = when (call.method) {
        "word" -> result.success(word)
        "isTv" -> result.success(packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK))
        "level" -> result.success(Build.VERSION.SDK_INT)
        // Android makes this folder at the question. An app can't do that itself.
        "sharedFolder" -> result.success(getExternalFilesDir(null)?.path)
        "hasCronet" -> result.success(hasCronet())
        "memory" -> result.success(memory())
        "failSound" -> {
            soundFails = call.arguments as Boolean
            result.success(null)
        }
        "openSeekPreviews" -> {
            openSeekPreviews(call.arguments as Boolean)
            result.success(null)
        }
        "pretendRates" -> {
            pretendRates(call.arguments as? DoubleArray)
            result.success(null)
        }
        "goSmall" -> goSmall(result)
        // What Android goes by, whether there is such a mode or not.
        "askedMode" -> result.success(window.attributes.preferredDisplayModeId)
        "threads" -> result.success(Thread.getAllStackTraces().keys.associate { it.id to it.name })
        "times" -> result.success(times.take())
        "pictures" -> result.success(pictures.counted())
        "openEye" -> {
            eye.open()
            result.success(null)
        }
        "number" -> eye.number(result::success)
        "framesOf" -> result.success(framesOf(call.argument("uri")!!, call.argument("placesMs")!!))
        "subtitles" -> result.success(subtitles.shown())
        "subtitleCosts" -> result.success(subtitles.costs())
        "holdUp" -> {
            burden.set(call.arguments as Boolean)
            result.success(null)
        }
        else -> result.notImplemented()
    }

    /** Picture-in-picture, as the app itself will ask for it. */
    private fun goSmall(result: MethodChannel.Result) = runOnUiThread {
        val canBe = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
        result.success(canBe && enterPictureInPictureMode(PictureInPictureParams.Builder().build()))
    }

    /** As `android.net.http.HttpEngine` says of itself: with Android 14, and with later updates of 12 and 13. */
    private fun hasCronet() = Build.VERSION.SDK_INT >= 34 ||
        Build.VERSION.SDK_INT >= 31 && SdkExtensions.getExtensionVersion(Build.VERSION_CODES.S) >= 7

    /**
     * Has the device's sound decoders fail while [soundFails] says so. The plugin has a switch for that in
     * its tools, but no way to it: an app has no use for one.
     */
    private fun breakSound(plugin: SkyPlayerAndroidPlugin) {
        val tools = toolsOf(plugin)
        val fails: () -> Boolean = { soundFails }
        tools.javaClass.getMethod("setSoundFails", Function0::class.java).invoke(tools, fails)
    }

    /** Has the next players make pictures for the seek bar, which are shut off until a device test has held. */
    private fun openSeekPreviews(isOpen: Boolean) {
        val tools = toolsOf(plugin)
        tools.javaClass.getMethod("openSeekPreviews", Boolean::class.javaPrimitiveType).invoke(tools, isOpen)
    }

    private fun toolsOf(plugin: SkyPlayerAndroidPlugin): Any =
        plugin.javaClass.getDeclaredField("tools").apply { isAccessible = true }.get(plugin)!!

    /** Has the engine believe that the display has these rates too, from the mode 1001 on. An emulator has one. */
    private fun pretendRates(rates: DoubleArray?) {
        val tools = toolsOf(plugin)
        val display = tools.javaClass.getMethod("getDisplay").invoke(tools)!!
        display.javaClass.getMethod("setRatesForTest", FloatArray::class.java)
            .invoke(display, rates?.let { FloatArray(it.size) { place -> it[place].toFloat() } })
    }

    /** What Android's own reader finds in the film at [uri] at these places, very small: each time the next keyframe. */
    private fun framesOf(uri: String, placesMs: List<Number>): List<ByteArray> {
        val film = MediaMetadataRetriever()
        try {
            film.setDataSource(uri, emptyMap())
            return placesMs.map {
                val frame = film.getFrameAtTime(it.toLong() * 1_000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)!!
                ByteArrayOutputStream()
                    .also { png -> frame.scale(64, 36).compress(Bitmap.CompressFormat.PNG, 100, png) }
                    .toByteArray()
            }
        } finally {
            film.release()
        }
    }

    private fun Bitmap.scale(width: Int, height: Int) =
        Bitmap.createScaledBitmap(this, width, height, /* filter= */ true)

    /** What this process holds, in bytes. The Java heap is measured after a collection. */
    private fun memory(): Map<String, Long> {
        val runtime = Runtime.getRuntime()
        // Twice, with the finalizers between: they let go of more.
        runtime.gc()
        System.runFinalization()
        runtime.gc()
        return mapOf(
            "javaHeap" to runtime.totalMemory() - runtime.freeMemory(),
            "pss" to Debug.getPss() * 1024,
        )
    }
}

/** What `tool/accept.sh` knows the tests by, see `support/script.dart`. */
@Volatile
private var word: String? = null

/** Holds the main thread up again and again, as on a device that has too much to do. */
private class Burden : Runnable {
    private val main = Handler(Looper.getMainLooper())
    private val random = Random(7)

    fun set(on: Boolean) = main.post {
        main.removeCallbacks(this)
        if (on) run()
    }

    override fun run() {
        Thread.sleep(random.nextLong(1, 12))
        main.postDelayed(this, random.nextLong(0, 5))
    }
}
