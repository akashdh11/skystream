// Plan 5B, 5B-R3 and 5B-R22: the app's own engine as the app builds it: it
// follows the saved settings and the network, and the real one, in its isolate,
// hears of a change while it runs.
import 'dart:async' show FutureOr;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart' show DohResolver, DohSettings;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/downloads/engine_home.dart';
import 'package:skystream/common/downloads/own_engine.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/net/net_providers.dart';

import '../../app/support/test_preferences.dart';
import 'support/own_stage.dart';
import 'support/saved_device.dart';

DeviceFacts _facts({required bool isTv, required int ram}) => DeviceFacts(
  isTv: isTv,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: ram,
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('any saved number is brought within bounds, a weak TV has few '
      'connections in all, and a device low on memory loads one at a time over '
      'one connection', () async {
    for (final (films, connections, isWeakTv, isLowOnMemory, wanted) in [
      (null, null, false, false, (3, 1, 16)),
      (0, -4, false, false, (1, 1, 16)),
      (99, 99, false, false, (10, 8, 16)),
      (5, 4, true, false, (5, 4, 4)),
      (5, 4, false, true, (1, 1, 16)),
      (null, null, true, true, (1, 1, 4)),
    ]) {
      final prefs = await testPreferences({
        PrefKeys.downloadConcurrency.name: ?films,
        PrefKeys.downloadChunks.name: ?connections,
      });
      final settings = engineSettingsOf(
        prefs,
        names: const DohSettings(),
        isWeakTv: isWeakTv,
        isLowOnMemory: isLowOnMemory,
      );
      expect((
        settings.filmsAtOnce,
        settings.connections,
        settings.connectionsInAll,
      ), wanted);
      // Null is the engine's own number.
      expect(settings.aheadBytes, isWeakTv ? 16 * 1024 * 1024 : null);
    }
  });

  test(
    'each of the three settings is followed, until nobody listens',
    () async {
      final prefs = await testPreferences(const {});
      final names = DohResolver();
      addTearDown(names.close);
      var changes = 0;
      final listener = engineSettingsChanges(
        prefs,
        names,
      ).listen((_) => changes++);
      Future<int> after(FutureOr<void> Function() change) async {
        await pumpEventQueue();
        final before = changes;
        await change();
        await pumpEventQueue();
        return changes - before;
      }

      Future<List<int>> each(int number) async => [
        await after(() => prefs.set(PrefKeys.downloadConcurrency, number)),
        await after(() => prefs.set(PrefKeys.downloadChunks, number)),
        await after(() => names.apply(DohSettings(enabled: number.isEven))),
      ];
      expect(await each(2), [1, 1, 1]);
      await listener.cancel();
      expect(await each(3), [0, 0, 0]);
    },
  );

  test('a changed setting reaches the films that wait, and the network is '
      'followed until the app lets it go', () async {
    const status = EventChannel(
      'dev.fluttercommunity.plus/connectivity_status',
    );
    var followed = 0;
    binding.defaultBinaryMessenger.setMockStreamHandler(
      status,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          followed++;
          sink.success(['wifi']);
        },
        onCancel: (_) => followed--,
      ),
    );
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockStreamHandler(status, null),
    );
    final stage = await OwnStage.open();
    addTearDown(stage.close);
    final prefs = await testPreferences({PrefKeys.downloadConcurrency.name: 1});
    final names = DohResolver();
    addTearDown(names.close);
    final container = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(stage.support),
        preferencesProvider.overrideWithValue(prefs),
        dohResolverProvider.overrideWithValue(names),
        deviceFactsProvider.overrideWithValue(_facts(isTv: false, ram: 8000)),
        savedFilesProvider.overrideWithValue(SavedDevice().files),
      ],
    );
    addTearDown(container.dispose);

    final executor = container.read(ownEngineProvider).make();
    // The provider closes it and nobody waits for that, but the stage's folder
    // can only go when it has let go of it.
    addTearDown(executor.close);
    final states = <String, ExecutorState>{};
    executor.events.listen((event) => states[event.id] = event.state);
    await executor.attach();
    expect(followed, 1);
    int running() => states.values.whereType<StateRunning>().length;
    Future<void> until(bool Function() isSo) async {
      while (!isSo()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    final films = [for (var i = 1; i <= 3; i++) CaseFilm(stage, i)];
    for (final film in films) {
      stage.hold(film);
      await executor.add(film.order);
    }
    await until(() => running() == 1);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(running(), 1);

    await prefs.set(PrefKeys.downloadConcurrency, 3);
    await until(() => running() == 3);
    container.dispose();
    await until(() => followed == 0);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
