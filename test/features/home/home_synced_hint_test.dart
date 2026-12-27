// Plan 3H (Task 3H-5; Rulings 3H-10 and 3H-12): Home's synced-row hint,
// whether Home last showed the synced row, kept in `home_synced_row_shown`
// so the row's slot is reserved from the first showing of the next launch.
// It reads the key at its build, writes it only when it changes, and a write
// the platform refuses is caught and logged once by its type, Home going on
// with the value noted.
//
// Every case runs over preferences in memory (testPreferences), or over a
// store in memory whose bool writes fail.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart'
    show SharedPreferencesOptions;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/home/application/home_synced_hint.dart';
import 'package:talker/talker.dart' as tk show LogLevel;

import '../../app/support/test_preferences.dart';
import '../../support/test_logging.dart';

/// The hint's name in the preferences.
const _name = 'home_synced_row_shown';

/// A container whose preferences are [preferences], disposed after the case.
ProviderContainer _over(Preferences preferences) {
  final container = ProviderContainer(
    overrides: [preferencesProvider.overrideWithValue(preferences)],
  );
  addTearDown(container.dispose);
  return container;
}

/// Each write made through [preferences] to the hint's key, in order, a
/// write of the value already there counting too: `watch` gives the value
/// as it stands first, then one for each write.
List<bool> _writesTo(Preferences preferences) {
  final writes = <bool>[];
  var first = true;
  final watching = preferences.watch(PrefKeys.homeSyncedRowShown).listen((
    value,
  ) {
    if (first) {
      first = false;
    } else {
      writes.add(value);
    }
  });
  addTearDown(watching.cancel);
  return writes;
}

/// A full disk's refusal. Its text holds a path and a query, which no log
/// line may carry.
final class _DiskFull implements Exception {
  @override
  String toString() =>
      'disk full at /private/prefs/skystream_preferences?key=k5';
}

/// A store in memory whose bool writes fail with [_DiskFull] while
/// [failing], keeping what it held.
final class _BoolWritesFail extends InMemorySharedPreferencesAsync {
  _BoolWritesFail.withData(super.data) : super.withData();

  /// Whether a bool write fails.
  bool failing = true;

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) {
    if (failing) return Future<bool>.error(_DiskFull());
    return super.setBool(key, value, options);
  }
}

/// The warnings the hint logged, in order.
List<String> _hintWarnings() => [
  for (final line in loggedMessages(tk.LogLevel.warning))
    if (line.startsWith('Home')) line,
];

void main() {
  test('build reads home_synced_row_shown, false unless written', () async {
    for (final (stored, expected) in [
      (const <String, Object>{}, false),
      (const <String, Object>{_name: true}, true),
      (const <String, Object>{_name: false}, false),
      // A value of another type, as a hand-edited file may hold: the default.
      (const <String, Object>{_name: 'true'}, false),
    ]) {
      final preferences = await testPreferences(stored);
      final container = _over(preferences);
      expect(
        container.read(homeSyncedRowHintProvider),
        expected,
        reason: '$stored',
      );
      // Reading it writes nothing.
      expect(preferences.peekRaw(_name), stored[_name], reason: '$stored');
    }
    // The key itself: its name, and false a fresh install's.
    expect(PrefKeys.homeSyncedRowShown.name, _name);
    expect(PrefKeys.homeSyncedRowShown.defaultValue, isFalse);
  });

  test('note writes only a change', () async {
    final preferences = await testPreferences();
    final writes = _writesTo(preferences);
    final container = _over(preferences);
    final hint = container.read(homeSyncedRowHintProvider.notifier);
    // False, as the hint holds already: no write, and nothing stored.
    await hint.note(false);
    await pumpEventQueue();
    expect(writes, isEmpty);
    expect(preferences.containsRaw(_name), isFalse);
    // True: written, and held.
    await hint.note(true);
    await pumpEventQueue();
    expect(writes, [true]);
    expect(container.read(homeSyncedRowHintProvider), isTrue);
    expect(preferences.peekRaw(_name), isTrue);
    // True again: no write.
    await hint.note(true);
    await pumpEventQueue();
    expect(writes, [true]);
    // False: written, as false, and held.
    await hint.note(false);
    await pumpEventQueue();
    expect(writes, [true, false]);
    expect(container.read(homeSyncedRowHintProvider), isFalse);
    expect(preferences.peekRaw(_name), isFalse);

    // Over a stored true: true writes nothing; false is written.
    final shown = await testPreferences({_name: true});
    final shownWrites = _writesTo(shown);
    final again = _over(shown).read(homeSyncedRowHintProvider.notifier);
    await again.note(true);
    await pumpEventQueue();
    expect(shownWrites, isEmpty);
    await again.note(false);
    await pumpEventQueue();
    expect(shownWrites, [false]);
    expect(shown.peekRaw(_name), isFalse);
  });

  testLogging('a write that fails changes nothing and is logged once by its '
      'type', (_) async {
    final store = _BoolWritesFail.withData(const {_name: false});
    SharedPreferencesAsyncPlatform.instance = store;
    final preferences = await Preferences.open();
    final container = _over(preferences);
    final hint = container.read(homeSyncedRowHintProvider.notifier);

    // The platform refuses the write: the note completes, and no error
    // escapes to Home. Home goes on with the value noted, as the
    // preferences' cache holds it; the disk keeps the value it had, which
    // the next launch reads.
    await hint.note(true);
    expect(container.read(homeSyncedRowHintProvider), isTrue);
    expect(preferences.peek(PrefKeys.homeSyncedRowShown), isTrue);
    expect((await Preferences.open()).peek(PrefKeys.homeSyncedRowShown), false);
    // Logged once, by its type, with neither its path nor its query.
    expect(_hintWarnings(), hasLength(1));
    expect(_hintWarnings().single, contains('_DiskFull'));
    expectLogHoldsNone(['/private/prefs', 'key=k5', 'disk full']);

    // Another refusal while the writes still fail is not logged again.
    await hint.note(false);
    await hint.note(true);
    expect(container.read(homeSyncedRowHintProvider), isTrue);
    expect(_hintWarnings(), hasLength(1));

    // Writes that land end the failure, the next launch reading the last;
    // the next refusal is logged, once.
    store.failing = false;
    await hint.note(false);
    await hint.note(true);
    expect((await Preferences.open()).peek(PrefKeys.homeSyncedRowShown), true);
    expect(_hintWarnings(), hasLength(1));
    store.failing = true;
    await hint.note(false);
    await hint.note(true);
    expect(_hintWarnings(), hasLength(2));
    expect(_hintWarnings().last, contains('_DiskFull'));
    expectLogHoldsNone(['/private/prefs', 'key=k5', 'disk full']);
  });
}
