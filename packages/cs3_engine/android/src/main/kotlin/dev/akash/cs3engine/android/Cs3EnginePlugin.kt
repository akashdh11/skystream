package dev.akash.cs3engine.android

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.widget.Toast
import com.lagradost.cloudstream3.CloudStreamApp
import com.lagradost.cloudstream3.CommonActivity
import dev.akash.cs3engine.Engine
import dev.akash.cs3engine.android.ui.AndroidUiHost
import dev.akash.cs3engine.android.ui.ExtensionPageFactory
import dev.akash.cs3engine.android.ui.WindowHook
import dev.akash.cs3engine.android.ui.WindowOwners
import dev.akash.cs3engine.host.HostHooks
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch

/** Hosts the engine in the app process; Dart talks to it over the `cs3_engine` channel. */
class Cs3EnginePlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private lateinit var channel: MethodChannel
    private lateinit var appContext: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "cs3_engine")
        channel.setMethodCallHandler(this)
        // Extensions' own pages, lent to the sheet (part 5).
        binding.platformViewRegistry.registerViewFactory(ExtensionPageFactory.VIEW_TYPE, ExtensionPageFactory { ui })
        HostHooks.log = { Log.i(TAG, it) }
        HostHooks.toast = { message ->
            Handler(Looper.getMainLooper()).post { Toast.makeText(appContext, message, Toast.LENGTH_SHORT).show() }
        }
        // Events come from plugin threads; the channel is used on the main thread.
        HostHooks.event = { event -> Handler(Looper.getMainLooper()).post { channel.invokeMethod("event", event) } }
        // The WebView's own agent, as CloudStream's resolver read it from the WebView it made.
        HostHooks.browserAgent = { browserAgent(appContext) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        HostHooks.event = {}
        HostHooks.browserAgent = { null }
        channel.setMethodCallHandler(null)
        scope.cancel()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "call") return result.notImplemented()
        val request = call.argument<String>("request")!!
        answer(scope, request, result) { engine(appContext).respond(it) }
    }

    // Plugins that build settings UI need the real activity, like in CloudStream.
    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        CommonActivity.setActivityInstance(binding.activity)
        val fragments = binding.activity as? androidx.fragment.app.FragmentActivity ?: return
        if (!WindowHook.installed) ui?.watchFragments(fragments)
    }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivityForConfigChanges() = CommonActivity.setActivityInstance(null)
    override fun onDetachedFromActivity() = CommonActivity.setActivityInstance(null)

    companion object {
        private const val TAG = "cs3"

        /**
         * Answers [request] with what [respond], the engine, says, from the engine's thread: a reply may be sent from
         * any thread, and the main one is also the UI's (Flutter 3.50), where encoding a long answer would hold up
         * frames. A call [scope]'s end cancels (the plugin detaching) isn't answered.
         */
        internal fun answer(
            scope: CoroutineScope,
            request: String,
            result: MethodChannel.Result,
            respond: suspend (String) -> String,
        ): Job = scope.launch(Dispatchers.IO) {
            // Engine start-up failures must reach Dart as errors, not crash the app; so must a request whose error
            // couldn't be written. Either answers with the request's id.
            val response = try {
                respond(request)
            } catch (t: Throwable) {
                Engine.answerFailure(request, t)
            }
            ensureActive()
            result.success(response)
        }

        @Volatile
        private var engine: Engine? = null

        @Volatile
        private var ui: AndroidUiHost? = null

        /** Without an engine there is no extension's page. */
        internal fun pagesMayEnd(ready: Collection<android.webkit.WebView>): Boolean = ui?.pagesMayEnd(ready) ?: true

        /** One engine per process: plugins register providers into process-wide state. */
        @Synchronized
        private fun engine(context: Context): Engine = engine ?: run {
            CloudStreamApp.installContext(context)
            if (context.applicationContext !is ExtensionHostApplication) {
                Log.w(TAG, "the app's Application isn't ExtensionHostApplication: an extension restarting through it ends the app")
            }
            val ui = AndroidUiHost(
                WindowOwners(
                    pluginIn = { error -> engine?.pluginFileIn(error) },
                    pluginOf = { type -> engine?.pluginFileOf(type) },
                    activity = { CommonActivity.activity },
                ),
                resourcesOf = { file -> engine?.pluginResources(file) },
            )
            Cs3EnginePlugin.ui = ui
            Engine(AndroidPluginLoader(context), { CommonActivity.activity ?: context }, "android", ui).also { created ->
                engine = created
                PluginCrashGuard.install(
                    created::pluginIn,
                    windows = {
                        if (WindowHook.installed) WindowHook.windows() else listOfNotNull(CommonActivity.activity?.window?.peekDecorView())
                    },
                    fragments = { (CommonActivity.activity as? androidx.fragment.app.FragmentActivity)?.supportFragmentManager },
                )
                RestartGuard.start(extensionCalling = { created.pluginFileIn(Throwable()) != null })
                LinkGuard.start(
                    calling = { created.pluginFileIn(Throwable()) },
                    opened = { plugin, url -> created.notice("openUrl", plugin, mapOf("url" to url)) },
                )
                WindowHook.install(ui)
                if (!WindowHook.installed) (CommonActivity.activity as? androidx.fragment.app.FragmentActivity)?.let(ui::watchFragments)
            }
        }
    }
}
