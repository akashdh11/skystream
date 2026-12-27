// The speed and the volume as somebody sets them: the range, what a press and a
// held button do, the presets, and what the engine is asked meanwhile.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:skystream/features/player/presentation/view_models/value_dial.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

ValueDial? _speed(double rate, [double min = 0.25, double max = 4]) =>
    ValueDial.speed(_l10n, rate: rate, minRate: min, maxRate: max);

ValueDial? _volume(int level, {int min = 0, int max = 200}) =>
    ValueDial.volume(_l10n, level: level, min: min, max: max);

void main() {
  group('the speed', () {
    for (final (min, max, range, presets) in [
      (0.25, 4.0, (25, 400), ['0.5x', '1x', '1.25x', '1.5x', '2x', '3x', '4x']),
      (0.5, 2.0, (50, 200), ['0.5x', '1x', '1.25x', '1.5x', '2x']),
      // More than the player offers, and an end between two steps.
      (0.1, 16.0, (25, 400), ['0.5x', '1x', '1.25x', '1.5x', '2x', '3x', '4x']),
      (0.98, 1.99, (100, 195), ['1x', '1.25x', '1.5x']),
    ]) {
      test('of an engine that plays from $min to $max', () {
        final dial = _speed(1, min, max)!;
        expect((dial.min, dial.max), range);
        expect(dial.presets.map(dial.textOf), presets);
        expect(dial.textOf(dial.value), '1x');
        expect(dial.chosen, 100);
      });
    }

    test('is no choice where the engine has one speed alone', () {
      expect(_speed(1, 1, 1), isNull);
      expect(_speed(1, 0.99, 1.01), isNull);
    });

    test('is a whole number of hundredths, whatever the double says', () {
      // 1.15 * 100 is 114.99999999999999.
      final dial = _speed(1.15)!;
      expect(dial.value, 115);
      expect(dial.textOf(dial.value), '1.15x');
      expect(dial.next(1), 120);
      expect(dial.next(-1), 110);
    });

    test('never warns, however fast', () {
      expect(_speed(4)!.warns, isFalse);
    });
  });

  group('the volume', () {
    for (final (min, max, presets) in [
      (0, 200, [0, 50, 100, 150, 200]),
      (0, 150, [0, 40, 75, 115, 150]),
      (0, 100, [0, 25, 50, 75, 100]),
      // A TV, whose own volume is all below 100.
      (100, 200, [100, 125, 150, 175, 200]),
      (100, 150, [100, 115, 125, 140, 150]),
      // Too few steps for five.
      (100, 110, [100, 105, 110]),
    ]) {
      test('from $min to $max has the presets $presets', () {
        final dial = _volume(100, min: min, max: max)!;
        expect((dial.min, dial.max), (min, max));
        expect(dial.presets, presets);
      });
    }

    test('is no choice on a TV that may not be louder than recorded', () {
      expect(_volume(100, min: 100, max: 100), isNull);
    });

    test('warns above 100 % alone', () {
      expect(_volume(100)!.warns, isFalse);
      expect(_volume(105)!.warns, isTrue);
    });

    test('that lies outside its range is shown at the end of it', () {
      expect(_volume(30, min: 100)!.value, 100);
      expect(_volume(180, max: 150)!.value, 150);
    });
  });

  test('a press goes one step on, to the nearest from between two', () {
    for (final (from, more, less) in [
      (100, 105, 95),
      (0, 5, null),
      (200, null, 195),
      (37, 40, 35),
      (198, 200, 195),
      (3, 5, 0),
    ]) {
      final dial = _volume(from)!;
      expect(dial.next(1), more, reason: '+ from $from');
      expect(dial.next(-1), less, reason: '− from $from');
      expect(dial.atEnd, more == null, reason: '$from');
      expect(dial.atStart, less == null, reason: '$from');
    }
  });

  test('a preset is chosen while the value looks like it', () {
    for (final (level, chosen) in [
      (100, 100),
      (102, 100),
      (98, 100),
      (103, null),
      (75, null),
      (0, 0),
    ]) {
      expect(_volume(level)!.chosen, chosen, reason: '$level');
    }
  });

  test('the arrows come to the chosen preset, or to the one next to it', () {
    for (final (rate, preset) in [
      (1.0, 100),
      (1.25, 125),
      (1.05, 100),
      (2.4, 200),
      (0.25, 50),
      (4.0, 400),
    ]) {
      expect(_speed(rate)!.nearest, preset, reason: '$rate');
    }
  });

  test('the focus starts on +, and on − where there is no more', () {
    expect(_volume(100, min: 100)!.firstStep, 1);
    expect(_volume(200, min: 100)!.firstStep, -1);
  });

  test('a held button goes faster after a second', () {
    final waits = [for (var n = 0; n < 14; n++) ValueDial.untilNext(n)];
    expect(waits.first, const Duration(milliseconds: 400));
    final first = waits.sublist(1, 11);
    expect(first.reduce((a, b) => a + b), const Duration(seconds: 1));
    expect(waits.last, lessThan(first.last));
  });

  test('the presets stand in one row, or in as few as have room', () {
    final dial = _speed(1)!;
    List<int> sizes(double width, double each) => [
      for (final row in dial.rows(width: width, each: each)) row.length,
    ];
    expect(sizes(364, 48), [7]);
    // A phone's 340 less its padding: a finger needs 48 for each.
    expect(sizes(308, 48), [4, 3]);
    // Large text.
    expect(sizes(364, 80), [4, 3]);
    expect(sizes(200, 80), [2, 2, 2, 1]);
    // Never none at all.
    expect(sizes(40, 80), [1, 1, 1, 1, 1, 1, 1]);
    expect(dial.rows(width: 308, each: 48).expand((row) => row), dial.presets);
  });

  test('it is a popover where the film stays in sight beside it', () {
    expect(
      {for (final device in DeviceClass.values) device: DialMetrics.of(device)}
          .entries
          .where((e) => e.value.isPopover)
          .map((e) => e.key),
      {DeviceClass.tablet, DeviceClass.desktop},
    );
  });

  group('while it is turned', () {
    late ValueNotifier<ValueDial?> says;
    late List<int> asked;
    late List<Completer<void>> answers;
    late DialControl control;
    var told = 0;

    setUp(() {
      says = ValueNotifier(_volume(100));
      asked = [];
      answers = [];
      told = 0;
      control = DialControl(
        dial: says,
        set: (value) {
          asked.add(value);
          answers.add(Completer());
          return answers.last.future;
        },
      )..addListener(() => told++);
    });

    test('the value moves at once, and the engine gets the newest alone', () {
      fakeAsync((async) {
        for (final value in [105, 110, 115, 120]) {
          control.set(value);
          expect(control.dial!.value, value);
        }
        expect(asked, [105]);
        answers.last.complete();
        async.flushMicrotasks();
        expect(asked, [105, 120]);
        answers.last.complete();
        async.flushMicrotasks();
        expect(asked, [105, 120]);
        expect(control.dial!.value, 120);
      });
    });

    test('what the engine says of an earlier value moves nothing back', () {
      fakeAsync((async) {
        control.set(105);
        control.set(150);
        says.value = _volume(105);
        expect(control.dial!.value, 150);
        answers.last.complete();
        async.flushMicrotasks();
        answers.last.complete();
        async.flushMicrotasks();
        expect(control.dial!.value, 150);
        says.value = _volume(150);
        expect(control.dial!.value, 150);
        // Confirmed, so another remote's change shows at once.
        says.value = _volume(60);
        expect(control.dial!.value, 60);
      });
    });

    test('an engine that takes a value and keeps its own is believed', () {
      fakeAsync((async) {
        control.set(150);
        answers.last.complete();
        async.flushMicrotasks();
        expect(control.dial!.value, 150);
        async.elapse(const Duration(seconds: 1));
        expect(control.dial!.value, 100);
      });
    });

    test('an engine that refuses keeps the value it has, and so does it', () {
      fakeAsync((async) {
        control.set(150);
        answers.last.completeError(StateError('no'));
        async.flushMicrotasks();
        expect(control.dial!.value, 100);
        control.set(105);
        expect(asked, [150, 105]);
      });
    });

    test('a step counts from what is shown, and ends at the end', () {
      fakeAsync((async) {
        expect(
          [for (var i = 0; i < 3; i++) control.step(1)],
          [true, true, true],
        );
        expect(control.dial!.value, 115);
        control.set(200);
        final before = told;
        expect(control.step(1), isFalse);
        expect(told, before);
      });
    });

    test('a new range keeps the value inside it', () {
      control.set(180);
      says.value = _volume(100, max: 150);
      expect(control.dial!.value, 150);
      expect(control.dial!.presets.last, 150);
    });

    test('one that lost its use says so, and asks nothing more', () {
      says.value = null;
      expect(control.usable, isFalse);
      expect(told, 1);
      // What it was, for the moment in which it goes.
      expect(control.dial!.value, 100);
      control.set(150);
      expect(control.step(1), isFalse);
      expect(asked, isEmpty);
    });

    test('gone, it asks nothing more and tells nobody', () {
      fakeAsync((async) {
        control.set(150);
        control.set(160);
        control.dispose();
        answers.last.complete();
        async.elapse(const Duration(seconds: 2));
        says.value = _volume(10);
        expect(asked, [150]);
      });
    });
  });
}
