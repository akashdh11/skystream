package dev.akash.challenge_browser_example

import android.os.SystemClock
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // For the integration tests: a TV remote's D-pad and Back, as native key events, as a person's
        // would be. A key Flutter synthesizes never reaches a shown page: on Android the page gets its
        // keys by the engine's redispatch of a native one. The handler runs on the main thread, where
        // key events are dispatched.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "challenge_browser_example/keys")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "dpad" -> {
                        val code = when (call.arguments) {
                            "up" -> KeyEvent.KEYCODE_DPAD_UP
                            "down" -> KeyEvent.KEYCODE_DPAD_DOWN
                            "left" -> KeyEvent.KEYCODE_DPAD_LEFT
                            "right" -> KeyEvent.KEYCODE_DPAD_RIGHT
                            else -> return@setMethodCallHandler result.notImplemented()
                        }
                        // Into the window's own input, as a remote's key comes: that also ends the touch mode
                        // a phone starts in, where a key sent to the activity leaves it on.
                        for (event in press(code)) window.injectInputEvent(event)
                        result.success(null)
                    }
                    "back" -> {
                        // Into the window's own input, as a remote's Back comes. On Android 16, for an app
                        // that targets it as this one does, the window hands Back to the back callbacks
                        // before any view or this activity sees it, and the activity's own Back stands
                        // aside (Activity.onKeyUp): sent to the activity, Back would close nothing there.
                        for (event in press(KeyEvent.KEYCODE_BACK)) window.injectInputEvent(event)
                        result.success(null)
                    }
                    // Whether Android counts the shown page as important for a screen reader: TalkBack goes past
                    // one that isn't. Flutter marks the page's view "auto" each time a reader asks for its
                    // place. No reader runs here, so that is done first. Null until a page is shown.
                    "pageIsRead" -> {
                        val shown = page(findViewById(FLUTTER_VIEW_ID))?.parent as? View
                        shown?.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_AUTO
                        result.success(shown?.isImportantForAccessibility)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** The first page in [view]. Flutter's view has the shown ones only: the hidden host lies beside it. */
    private fun page(view: View): WebView? = when (view) {
        is WebView -> view
        is ViewGroup -> (0 until view.childCount).firstNotNullOfOrNull { page(view.getChildAt(it)) }
        else -> null
    }

    /** One press of the key [code]: its down, then its up. */
    private fun press(code: Int): List<KeyEvent> {
        val time = SystemClock.uptimeMillis()
        return listOf(
            KeyEvent(time, time, KeyEvent.ACTION_DOWN, code, 0),
            KeyEvent(time, time, KeyEvent.ACTION_UP, code, 0),
        )
    }
}
