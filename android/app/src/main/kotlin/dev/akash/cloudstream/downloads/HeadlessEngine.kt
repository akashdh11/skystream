package dev.akash.skystream.downloads

import android.content.Context
import androidx.annotation.MainThread
import dev.akash.skystream.EngineGroup
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineGroup
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint
import java.io.File

/**
 * The engine without a screen: at most one in the process, from the same group as the app's
 * ([EngineGroup]), with no plugin in it. When one starts and when it ends is the [Keeper]'s to say.
 */
@MainThread
class HeadlessEngine(private val context: Context, private val words: HeadlessWords) {
    private var engine: FlutterEngine? = null

    /** The channel to the engine that runs, or null when none does. */
    var channel: HeadlessChannel? = null
        private set

    fun start() {
        check(engine == null) { "There is an engine already." }
        val app = context.applicationContext
        // The group first: making it starts Flutter's loader, and only then is there a bundle path.
        val group = EngineGroup.of(app)
        val made = group.createAndRunEngine(
            FlutterEngineGroup.Options(app)
                .setDartEntrypoint(
                    DartEntrypoint(
                        FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                        LIBRARY,
                        ENTRY,
                    )
                )
                .setDartEntrypointArgs(listOf(folderIn(app).path))
                .setAutomaticallyRegisterPlugins(false)
        )
        engine = made
        // In time: Dart's entry only runs once this call of the main thread is over.
        channel = HeadlessChannel(made.dartExecutor.binaryMessenger, words)
    }

    fun destroy() {
        channel?.close()
        channel = null
        engine?.destroy()
        engine = null
    }

    companion object {
        /** Where `downloadsMain` stands. A test holds both names against the Dart file. */
        const val LIBRARY = "package:skystream/common/downloads/headless/headless.dart"
        const val ENTRY = "downloadsMain"

        /** The engine's folder: no backup takes what lies there (Dart's `engineFolderIn`). */
        fun folderIn(context: Context) = File(context.noBackupFilesDir, "download_engine")
    }
}
