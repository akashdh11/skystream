package dev.akash.skystream

import android.content.Context
import androidx.annotation.Keep
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterFragment
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineGroup
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint

/**
 * The app's screen: a [FlutterFragment] whose engine comes from [EngineGroup] and not from a group
 * of its own. All else is as Flutter does it for a fragment that gets no engine
 * (`FlutterActivityAndFragmentDelegate.setUpFlutterEngine`, its last branch): `main`, the route in
 * the fragment's arguments, no plugins (MainActivity.configureFlutterEngine registers them, and
 * twice would be wrong), and Dart waits for its restoration data.
 *
 * `FlutterFragment.withNewEngineInGroup` isn't the way: it registers the plugins too, doesn't wait
 * for the restoration data, and throws when Android brings the fragment back after a kill and the
 * group isn't there yet.
 *
 * The engine still ends with the fragment: [builder] says so in its arguments.
 *
 * Android keeps this class by its name in the state that it saves, so the name stays in a release.
 */
@Keep
class AppFragment : FlutterFragment() {
    override fun provideFlutterEngine(context: Context): FlutterEngine =
        EngineGroup.of(context).createAndRunEngine(
            FlutterEngineGroup.Options(context)
                .setDartEntrypoint(
                    DartEntrypoint(
                        FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                        dartEntrypointFunctionName,
                    )
                )
                .setInitialRoute(initialRoute)
                .setAutomaticallyRegisterPlugins(false)
                .setWaitForRestorationData(shouldRestoreAndSaveState())
        )

    /**
     * The first route is followed once, and Dart has it now. Android keeps the arguments, and brings
     * the fragment back with them after a kill: a link would be followed again then, days later, over
     * the page that Dart comes back to by itself.
     */
    override fun onStart() {
        super.onStart()
        arguments?.putString(ARG_INITIAL_ROUTE, "/")
    }

    companion object {
        fun builder() = FlutterFragment.NewEngineFragmentBuilder(AppFragment::class.java)
    }
}
