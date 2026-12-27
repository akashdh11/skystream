import 'player_panel_model.dart';

/// How far the sound or the subtitles can be moved against the picture. What is
/// further out isn't out of step but another film.
const Duration _most = Duration(minutes: 1);

/// [delay] as it is heard or seen where the engine goes no further than [most],
/// or has no end of its own. It cuts a longer one without a word, and the one
/// that was set stays: the next source may take the whole of it.
Duration delayInForce(Duration delay, {Duration? most}) {
  final end = most != null && most < _most ? most : _most;
  return delay < -end
      ? -end
      : delay > end
      ? end
      : delay;
}

/// What [delay] is after one [step], or after one of a key or a finger that
/// stays down ([held]): 0.1 s, which is as fine as anybody sees, and 0.5 s. It
/// goes on from what is in force ([delayInForce]).
Duration delayAfter(
  Duration delay,
  PanelStep step, {
  bool held = false,
  Duration? most,
}) {
  final now = delayInForce(delay, most: most);
  final by = Duration(milliseconds: held ? 500 : 100);
  return delayInForce(switch (step) {
    PanelStep.less => now - by,
    PanelStep.more => now + by,
    PanelStep.reset => Duration.zero,
  }, most: most);
}

/// "+100 ms" under a second, "−1.5 s" from there, and "0 ms": as the player says
/// it over the film when a key moves the subtitles.
String delayText(Duration delay) {
  final ms = delay.inMilliseconds;
  final sign = switch (ms) {
    > 0 => '+',
    < 0 => '−',
    _ => '',
  };
  return ms.abs() < 1000
      ? '$sign${ms.abs()} ms'
      : '$sign${(ms.abs() / 1000).toStringAsFixed(1)} s';
}

/// The row that moves the sound or the subtitles, as far as the engine goes
/// ([most]; see [delayInForce]). [does] is what OK asks for on a TV, whose row
/// has no button that takes the delay back.
PanelStepper<V> delayStepper<V extends Object>(
  Duration delay, {
  required String id,
  required String title,
  String? line,
  V? does,
  Duration? most,
}) {
  final now = delayInForce(delay, most: most);
  String? after(PanelStep step) {
    final next = delayAfter(now, step, most: most);
    return next == now ? null : delayText(next);
  }

  return PanelStepper(
    id: id,
    does: does,
    title: title,
    line: line,
    value: delayText(now),
    less: after(PanelStep.less),
    more: after(PanelStep.more),
    widest: const ['+900 ms', '+59.9 s'],
    canReset: delay != Duration.zero,
  );
}
