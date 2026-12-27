/// Something that goes quiet while the app is out of sight, and takes up its
/// work again when the app is back: a timer that polls, a runtime that holds
/// memory, a marker file that says the app is running.
///
/// What registers it, the app's lifecycle controller, calls [pause] once when
/// the app leaves the foreground and [resume] once when it returns. It also
/// calls [pause] at once for a pausable that is registered while the app is in
/// the background, so a registered pausable is paused exactly while the app is
/// out of sight.
///
/// Both calls run inside the platform's lifecycle report, so they return
/// quickly: slow work is started and not waited for. A call that throws is
/// logged, and the other pausables are still told.
abstract interface class Pausable {
  /// The app left the foreground: it is hidden, paused or detached.
  void pause();

  /// The app is in the foreground again: it is resumed or inactive.
  void resume();
}
