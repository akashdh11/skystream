/// A value on its way to its setting: it shows at once, its saves never queue
/// up, and those that write one name take turns (plan 6B, Ruling 6B-R3).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKey, Preferences;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/settings.dart';

import '../../app/support/test_preferences.dart';

/// What is stored, as a map that notifies.
class _Store extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const {'a': 1, 'b': 1};

  void put(String name, int value) => state = {...state, name: value};
}

final _store = NotifierProvider<_Store, Map<String, int>>(_Store.new);

/// One save that a test ends when it likes.
class _Turn {
  _Turn(this.name, this.value);

  final String name;
  final int value;
  final Completer<void> _end = Completer();

  Future<void> done() async {
    _end.complete();
    await pumpEventQueue();
  }

  Future<void> fails() async {
    _end.completeError(StateError('refused'));
    await pumpEventQueue();
  }
}

/// A setting whose saves wait for the test. It writes first and tells the app
/// then, or the other way round with [tellsFirst], as the preferences do.
final class _Slow extends SettingValue<int> {
  _Slow(this.name, this.turns, {Set<String>? names, this.tellsFirst = false})
    : names = names ?? {name};

  final String name;
  final List<_Turn> turns;
  final bool tellsFirst;

  @override
  final Set<String> names;

  @override
  ProviderListenable<int> get current =>
      _store.select((stored) => stored[name]!);

  @override
  int get initial => 1;

  @override
  Future<void> save(SettingsReader read, int value) async {
    final store = read(_store.notifier);
    if (tellsFirst) store.put(name, value);
    final turn = _Turn(name, value);
    turns.add(turn);
    await turn._end.future;
    if (!tellsFirst) store.put(name, value);
  }
}

void main() {
  late ProviderContainer container;
  late List<_Turn> turns;
  late List<SettingLoss> losses;

  setUp(() {
    container = ProviderContainer.test();
    turns = [];
    losses = [];
  });

  void set(SettingValue<int> setting, int value) => container
      .read(settingEditsProvider.notifier)
      .set(setting, value, onLost: (loss, error) => losses.add(loss));

  List<(String, int)> saved() => [
    for (final turn in turns) (turn.name, turn.value),
  ];

  test(
    'a value shows at once, and the setting says it once it is saved',
    () async {
      final setting = _Slow('a', turns);
      final seen = <int>[];
      container.listen(setting.shown, (_, value) => seen.add(value));

      set(setting, 5);

      expect(container.read(setting.shown), 5);
      expect(container.read(setting.current), 1);
      await turns.single.done();
      expect(container.read(setting.shown), 5);
      expect(container.read(setting.current), 5);
      expect(container.read(settingEditsProvider), isEmpty);
      // It never went back to the old one on the way.
      expect(seen, [5]);
    },
  );

  test('while one save runs the newest value waits, and those between are '
      'dropped', () async {
    final setting = _Slow('a', turns);
    for (var value = 2; value <= 21; value++) {
      set(setting, value);
      expect(container.read(setting.shown), value);
    }
    expect(saved(), [('a', 2)]);

    await turns.last.done();
    // The first is stored by now, and the row shows what was pressed last.
    expect(container.read(setting.current), 2);
    expect(container.read(setting.shown), 21);
    expect(saved(), [('a', 2), ('a', 21)]);

    await turns.last.done();
    expect(container.read(setting.current), 21);
    expect(turns, hasLength(2));
    expect(losses, isEmpty);
  });

  test('settings that write one name take turns, in the order in which they '
      'were set', () async {
    final opacity = _Slow('a', turns, names: {'background'});
    final colour = _Slow('b', turns, names: {'background'});
    set(opacity, 2);
    set(opacity, 3);
    set(colour, 7);
    expect(saved(), [('a', 2)]);
    await turns.last.done();
    expect(saved(), [('a', 2), ('a', 3)]);
    await turns.last.done();
    expect(saved(), [('a', 2), ('a', 3), ('b', 7)]);
    expect(container.read(colour.shown), 7);
    await turns.last.done();
    expect(container.read(settingEditsProvider), isEmpty);
  });

  test('a value set again goes to the end of the line', () async {
    final opacity = _Slow('a', turns, names: {'background'});
    final colour = _Slow('b', turns, names: {'background'});
    set(opacity, 2);
    set(opacity, 3);
    set(colour, 7);
    set(opacity, 4);
    await turns.last.done();
    await turns.last.done();
    await turns.last.done();
    expect(saved(), [('a', 2), ('b', 7), ('a', 4)]);
  });

  test('settings that share no name are saved side by side', () async {
    set(_Slow('a', turns), 2);
    set(_Slow('b', turns), 3);
    expect(saved(), [('a', 2), ('b', 3)]);
  });

  group('a value that could not be kept', () {
    test('is gone when the setting says the old one', () async {
      final setting = _Slow('a', turns);
      set(setting, 5);
      await turns.last.fails();
      expect(losses, [SettingLoss.undone]);
      expect(container.read(setting.shown), 1);
    });

    test(
      'stays until the app closes when the setting says the new one',
      () async {
        final setting = _Slow('a', turns, tellsFirst: true);
        set(setting, 5);
        await turns.last.fails();
        expect(losses, [SettingLoss.untilClosed]);
        expect(container.read(setting.shown), 5);
      },
    );

    test('is not said to stay when it was in force all along', () async {
      final setting = _Slow('a', turns);
      set(setting, 5);
      set(setting, 1);
      await turns.last.fails();
      await turns.last.fails();
      expect(losses, [SettingLoss.undone]);
      expect(container.read(setting.shown), 1);
    });

    test('is not spoken of when a newer one is kept', () async {
      final setting = _Slow('a', turns);
      set(setting, 5);
      set(setting, 6);
      await turns.last.fails();
      expect(losses, isEmpty);
      expect(container.read(setting.shown), 6);
      await turns.last.done();
      expect(losses, isEmpty);
      expect(container.read(setting.shown), 6);
    });

    test('is told once for all the presses that led to it', () async {
      final setting = _Slow('a', turns);
      for (var value = 2; value < 12; value++) {
        set(setting, value);
      }
      await turns.last.fails();
      await turns.last.fails();
      expect(losses, [SettingLoss.undone]);
    });

    test("doesn't keep the next one of its name waiting", () async {
      set(_Slow('a', turns, names: {'n'}), 5);
      set(_Slow('b', turns, names: {'n'}), 6);
      await turns.last.fails();
      expect(saved(), [('a', 5), ('b', 6)]);
    });
  });

  test('a change from elsewhere shows while nobody sets the value, and waits '
      'while somebody does', () async {
    final setting = _Slow('a', turns);
    container.listen(setting.shown, (_, _) {});
    container.read(_store.notifier).put('a', 3);
    expect(container.read(setting.shown), 3);

    set(setting, 5);
    container.read(_store.notifier).put('a', 9);
    expect(container.read(setting.shown), 5);
    await turns.last.done();
    expect(container.read(setting.shown), 5);

    container.read(_store.notifier).put('a', 2);
    expect(container.read(setting.shown), 2);
  });

  test('the value in force is saved again when it is set again', () async {
    final setting = _Slow('a', turns);
    set(setting, 1);
    expect(saved(), [('a', 1)]);
    await turns.last.done();
    expect(container.read(settingEditsProvider), isEmpty);
  });

  test('what waits is saved with nobody looking any more', () async {
    final setting = _Slow('a', turns);
    final row = container.listen(setting.shown, (_, _) {});
    set(setting, 5);
    set(setting, 6);
    row.close();
    await pumpEventQueue();
    await turns.last.done();
    await turns.last.done();
    expect(container.read(setting.current), 6);
  });

  test('an app that starts again meanwhile hears nothing of it', () async {
    final setting = _Slow('a', turns);
    set(setting, 5);
    container.dispose();
    await turns.last.fails();
    expect(losses, isEmpty);
  });

  test('a stored preference shows a value from the press on', () async {
    const setting = PrefValue(PrefKey<int?>('seconds', null));
    final Preferences prefs = await testPreferences({'seconds': 60});
    final container = ProviderContainer.test(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    final seen = <int?>[];
    container
      ..listen(setting.shown, (_, value) => seen.add(value))
      ..read(settingEditsProvider.notifier)
          .set(setting, null, onLost: (_, _) => fail('it can be kept'));
    expect(container.read(setting.shown), isNull);
    await pumpEventQueue();
    expect(container.read(setting.current), isNull);
    expect(prefs.peekRaw('seconds'), isNull);
    expect(container.read(settingEditsProvider), isEmpty);
    expect(seen, [null]);
  });
}
