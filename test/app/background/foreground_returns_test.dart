// ForegroundReturns (task 1G-13, fix round 1): the one copy of the rising-edge
// check that a RecurringIdleTask and start-up's forgetting of dead artwork
// hosts share.
import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueListenable, ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/background/foreground_returns.dart';

/// A foreground signal that notifies on every [set], changed or not.
class _Signal extends ChangeNotifier implements ValueListenable<bool> {
  _Signal(this._value);

  bool _value;

  @override
  bool get value => _value;

  void set(bool value) {
    _value = value;
    notifyListeners();
  }
}

void main() {
  test('each return to the foreground is told once, and leaving it is not', () {
    final foreground = ValueNotifier(true);
    addTearDown(foreground.dispose);
    var returns = 0;
    final watch = ForegroundReturns(
      foreground: foreground,
      onReturn: () => returns++,
    );
    foreground.value = false;
    expect(returns, 0);
    foreground.value = true;
    expect(returns, 1);
    foreground
      ..value = false
      ..value = true;
    expect(returns, 2);
    watch.dispose();
  });

  test('a notification that brings no change is no return, nor a second true in a row', () {
    final signal = _Signal(true);
    addTearDown(signal.dispose);
    var returns = 0;
    final watch = ForegroundReturns(
      foreground: signal,
      onReturn: () => returns++,
    );
    signal.set(true); // in front already, from the start
    expect(returns, 0);
    signal
      ..set(false)
      ..set(true)
      ..set(true);
    expect(returns, 1);
    watch.dispose();
  });

  test('made in the background, the first foreground is a return', () {
    final foreground = ValueNotifier(false);
    addTearDown(foreground.dispose);
    var returns = 0;
    final watch = ForegroundReturns(
      foreground: foreground,
      onReturn: () => returns++,
    );
    foreground.value = true;
    expect(returns, 1);
    watch.dispose();
  });

  test('dispose stops the listening, and doing it twice is harmless', () {
    final foreground = ValueNotifier(true);
    addTearDown(foreground.dispose);
    var returns = 0;
    ForegroundReturns(foreground: foreground, onReturn: () => returns++)
      ..dispose()
      ..dispose();
    foreground
      ..value = false
      ..value = true;
    expect(returns, 0);
  });
}
