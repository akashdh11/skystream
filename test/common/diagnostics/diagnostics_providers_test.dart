import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart';
import 'package:skystream/core/logger/app_logger.dart' show appLogRing;

/// A store that keeps nothing: the tests only tell one store from another.
class _FakeCrashStore implements CrashStore {
  @override
  Future<void> record(CrashRecord r) async {}

  @override
  Future<List<CrashRecord>> recent({int limit = 20}) async => const [];

  @override
  Future<bool> clear() async => true;
}

void main() {
  /// A container for the test, with [overrides], disposed when the test ends.
  ProviderContainer containerWith([List<Override> overrides = const []]) {
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    return container;
  }

  test('without an override, the start-up providers throw', () {
    final container = containerWith();
    expect(() => container.read(crashStoreProvider), throwsA(anything));
    expect(() => container.read(safeStartDecisionProvider), throwsA(anything));
  });
  test('overridden with a value, they return it', () {
    final store = _FakeCrashStore();
    const decision = SafeStartDecision(skipExtensions: true, failedStarts: 2);
    final container = containerWith([
      crashStoreProvider.overrideWithValue(store),
      safeStartDecisionProvider.overrideWithValue(decision),
    ]);
    expect(container.read(crashStoreProvider), same(store));
    expect(container.read(safeStartDecisionProvider), same(decision));
  });
  test('logRingProvider is appLogRing', () {
    expect(containerWith().read(logRingProvider), same(appLogRing));
  });

  // Beyond the three above. Each test pins a clause they leave unchecked.
  test('the errors say which provider start-up has to override', () {
    final container = containerWith();
    expect(
      () => container.read(crashStoreProvider),
      throwsA(
        predicate<Object>(
          (e) => '$e'.contains('crashStoreProvider is overridden at start-up'),
        ),
      ),
    );
    expect(
      () => container.read(safeStartDecisionProvider),
      throwsA(
        predicate<Object>(
          (e) => '$e'.contains(
            'safeStartDecisionProvider is overridden at start-up',
          ),
        ),
      ),
    );
  });
  test('the providers are kept alive when nobody listens', () async {
    // Not overridden: a provider that start-up overrides with a value is kept
    // whatever its own setting is. The two that throw are listened to with an
    // error handler, so that the error is not reported as unhandled.
    final container = containerWith();
    container.listen(crashStoreProvider, (_, _) {}, onError: (_, _) {}).close();
    container
        .listen(safeStartDecisionProvider, (_, _) {}, onError: (_, _) {})
        .close();
    container.listen(logRingProvider, (_, _) {}).close();
    await container.pump();
    expect(container.read(crashStoreProvider.exists), isTrue);
    expect(container.read(safeStartDecisionProvider.exists), isTrue);
    expect(container.read(logRingProvider.exists), isTrue);
  });
}
