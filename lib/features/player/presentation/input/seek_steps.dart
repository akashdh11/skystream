import '../seek_bar_controller.dart';
import 'player_readout.dart';

/// Takes every step of a seek, whether a key, a double tap, a wheel, a button or
/// a screen reader asks for it, so that they add up: "30 s" after three of ten.
/// [SeekBarController.stepTo] makes one seek at a time of them.
final class SeekSteps {
  SeekSteps(this.bar, this.readout) {
    // What was counted hasn't happened.
    bar.onRefused = () {
      if (readout.value is SaidSeek) readout.clear();
    };
  }

  final SeekBarController bar;
  final PlayerReadout readout;

  /// The viewer's step, [count] times, back when negative. See [by] for [held].
  void steps(int count, {bool held = false}) {
    final step = bar.facts.step;
    by(
      (step > Duration.zero ? step : const Duration(seconds: 10)) * count,
      held: held,
    );
  }

  /// Goes [delta] on from where the last step went, for as long as that is
  /// told, else from where the film is. Nothing happens where it can't.
  ///
  /// A key that is [held] stops before a film's end, which would start the next
  /// episode under the viewer's thumb. Pressed anew it goes there.
  void by(Duration delta, {bool held = false}) {
    final value = bar.value;
    if (value.scrub.on) return;
    if (held &&
        !value.live &&
        value.length > Duration.zero &&
        delta > Duration.zero &&
        value.position + delta * 2 > value.length) {
      return;
    }
    final to = value.stepped(delta);
    if (to == null) return;
    bar.stepTo(to);
    final before = switch (readout.value) {
      // A turn starts a count of its own.
      SaidSeek(:final sum) when sum.isNegative == delta.isNegative => sum,
      _ => Duration.zero,
    };
    readout.say(SaidSeek(before + delta));
  }
}
