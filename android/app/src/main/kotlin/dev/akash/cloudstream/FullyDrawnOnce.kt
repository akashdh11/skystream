package dev.akash.skystream

/**
 * Tells Android, once, that the activity is fully drawn: when Flutter shows its first frame.
 *
 * Android logs the time from the launch to the report as `Fully drawn <package>/<activity>: +N ms`,
 * under `ActivityTaskManager` from API 29 and `ActivityManager` before, which the perf harness reads
 * for a cold start (tool/perf/run_android.sh, tool/perf/README.md, "Start-up"). A `FlutterActivity`
 * reports it itself on its first frame, but [MainActivity] hosts a `FlutterFragment`, which only
 * forwards the frame to its activity (`FlutterFragment.onFlutterUiDisplayed`). The fragment calls
 * again each time its view shows Flutter UI anew, as after the app comes back to the foreground, and
 * only the first call is the launch's.
 *
 * It reports on every Android version the app supports. `FlutterActivity` reports only from API 29,
 * because `Activity.reportFullyDrawn` asked for a permission on some older versions. The app's
 * minSdk is Flutter's default, 24, and [MainActivity] extends
 * `com.lagradost.cloudstream3.MainActivity`, an androidx `AppCompatActivity`, so the call goes
 * through androidx's `ComponentActivity.reportFullyDrawn`. That guards the one old case itself: it
 * calls the platform's method above API 19, and on API 19 only with `UPDATE_DEVICE_STATS` (androidx
 * activity 1.9.0). So an Android 7 to 9 device gets its cold start too.
 */
class FullyDrawnOnce(private val report: () -> Unit) {
    private var called = false

    /** Calls `report` on the first call, and never again. */
    fun onFlutterUiDisplayed() {
        if (called) return
        called = true
        report()
    }
}
