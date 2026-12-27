// integration_test/cloudstream/support.dart's shared wait and CloudStream
// lookups (plan 2I, Task 2I-7's fix round; Ruling 2I-35), on the host. The
// QoE smoke's recipes and the HLS quality test use them on paths no local run
// exercises, CloudStream's, so what a device would show only by failing there
// is pinned here.
// - untilServed listens to a runtime's registryChanged itself (Ruling 2J-23,
//   B2). It answers what is served already, or at the change that serves it,
//   and then stops listening. A lookup that throws, a runtime that closes, or
//   its bound ends the wait, saying what went wrong.
// - While CloudStream is switched off, servedCloudStream and ensureInstalled
//   fail at once and name the switch: its catalog installs nothing then, and
//   the registry lists none of its providers.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show RegistryChanges;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;

import '../../integration_test/cloudstream/support.dart'
    show ensureInstalled, servedCloudStream, untilServed;
import '../app/support/test_preferences.dart';

/// A runtime's change signal, fired by hand.
final class _Registry implements RegistryChanges {
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get registryChanged => _changes.stream;

  /// Whether a wait still listens.
  bool get listened => _changes.hasListener;

  void change() => _changes.add(null);

  Future<void> close() => _changes.close();
}

const _what = 'the plugin to be served';

void main() {
  group('untilServed', () {
    test(
      'answers at once what is served already, and stops listening',
      () async {
        final registry = _Registry();
        expect(
          await untilServed(registry, () => 'served', what: _what),
          'served',
        );
        expect(registry.listened, isFalse);
      },
    );

    test('answers at the change that serves it, not before, and stops '
        'listening', () async {
      final registry = _Registry();
      String? served;
      final waiting = untilServed(registry, () => served, what: _what);
      var answered = false;
      unawaited(waiting.then((_) => answered = true));
      registry.change();
      await pumpEventQueue();
      expect(answered, isFalse);
      served = 'served';
      registry.change();
      expect(await waiting, 'served');
      expect(registry.listened, isFalse);
    });

    test('a lookup that throws ends the wait with its error, not at its '
        'bound', () async {
      final registry = _Registry();
      var looks = 0;
      final waiting = untilServed<String>(registry, () {
        if (++looks > 1) throw StateError('the list would not read');
        return null;
      }, what: _what);
      registry.change();
      await expectLater(
        waiting,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'the list would not read',
          ),
        ),
      );
      expect(registry.listened, isFalse);
    });

    test('a runtime that closes ends the wait, naming what it waited '
        'for', () async {
      final registry = _Registry();
      final waiting = untilServed<String>(registry, () => null, what: _what);
      await registry.close();
      await expectLater(
        waiting,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'the runtime closed before $_what',
          ),
        ),
      );
    });

    // Real time, for a second: under fake time, the wait's awaited cancel of
    // its subscription resumes through a root-zone future that fake time
    // never flushes.
    test('its bound ends the wait, naming what it waited for', () async {
      final registry = _Registry();
      await expectLater(
        untilServed<String>(
          registry,
          () => null,
          what: _what,
          within: const Duration(seconds: 1),
        ),
        throwsA(
          isA<TimeoutException>().having(
            (e) => e.message,
            'message',
            '$_what took over 1 s',
          ),
        ),
      );
      expect(registry.listened, isFalse);
    });
  });

  group('while CloudStream is switched off', () {
    // Nothing else is overridden: a check made later than first would fail
    // on another read, with another error.
    Future<ProviderContainer> switchedOff() async {
      final prefs = await testPreferences();
      await prefs.set(PrefKeys.cloudStreamEnabled, false);
      final container = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      return container;
    }

    final namesTheSwitch = throwsA(
      isA<StateError>().having(
        (e) => e.message,
        'message',
        startsWith('CloudStream is switched off'),
      ),
    );

    test('servedCloudStream fails at once, naming the switch', () async {
      final container = await switchedOff();
      await expectLater(
        servedCloudStream(container, internalName: 'SkyStreamTest'),
        namesTheSwitch,
      );
    });

    testWidgets('ensureInstalled fails at once, naming the switch', (
      tester,
    ) async {
      final container = await switchedOff();
      await expectLater(
        ensureInstalled(tester, container, internalName: 'SkyStreamTest'),
        namesTheSwitch,
      );
    });
  });
}
