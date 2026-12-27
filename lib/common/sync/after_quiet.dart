import 'package:clock/clock.dart';

/// Tells of the first press on a device that nobody has touched for [quiet]: a TV
/// that stood on Home, say. A press costs the look at a stopwatch.
final class AfterQuiet {
  AfterQuiet(this._onPress);

  static const Duration quiet = Duration(minutes: 5);

  final void Function() _onPress;

  /// Since the last press, or since the app has been there.
  final Stopwatch _since = clock.stopwatch()..start();

  /// A key, a click or a touch.
  void press() {
    final isFirst = _since.elapsed >= quiet;
    _since.reset();
    if (isFirst) _onPress();
  }
}
