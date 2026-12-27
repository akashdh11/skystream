import 'dart:async';

/// Whether a run leaves its line to somebody else for a while: to a film that is
/// being watched and has run low.
///
/// Whatever reads there finds its line cut, and goes on from where it was once
/// that is [over]. It is no fault of the site's, so no try counts.
final class Aside {
  Completer<void>? _over;

  bool get isOn => _over != null;

  /// How often it has begun. A line that is cut when this has gone up since it
  /// was opened was left for that.
  int get times => _times;
  int _times = 0;

  /// Ends when it is over, at once when it isn't on.
  Future<void> get over async {
    while (isOn) {
      await _over!.future;
    }
  }

  void begin() {
    if (isOn) return;
    _over = Completer<void>();
    _times++;
  }

  void end() {
    _over?.complete();
    _over = null;
  }
}
