import 'dart:async';
import 'dart:io' show HttpOverrides;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_net/sky_net.dart'
    show DohProvider, DohResolver, DohSettings, DohStatus;
import 'package:sky_test/sky_test.dart' show TestDohServer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/net/doh_settings_store.dart';
import 'package:skystream/common/net/net_providers.dart';

import '../../app/support/test_preferences.dart';

/// A store the test scripts. [load] and [save] default to a store that holds
/// DoH off and accepts every save; each save is noted in [saved] first.
class _FakeStore implements DohSettingsStore {
  _FakeStore({
    Future<DohSettings> Function()? load,
    Future<void> Function(DohSettings settings)? save,
  }) : _load = load,
       _save = save;

  final Future<DohSettings> Function()? _load;
  final Future<void> Function(DohSettings settings)? _save;

  /// What each save was given, in order.
  final List<DohSettings> saved = [];

  /// How many times the store was asked to load.
  int loads = 0;

  @override
  Future<DohSettings> load() {
    loads++;
    return (_load ?? () async => const DohSettings())();
  }

  @override
  Future<void> save(DohSettings s) {
    saved.add(s);
    return (_save ?? (_) async {})(s);
  }

  @override
  Stream<DohSettings> get changes => changed.stream;

  /// What the test tells as somebody's change.
  final StreamController<DohSettings> changed = StreamController.broadcast();
}

/// A choice that differs from the default in every field.
const _chosen = DohSettings(
  enabled: true,
  provider: DohProvider.custom,
  customUrl: 'https://doh.example/q',
);

/// A container for the test, with [overrides], disposed when the test ends.
ProviderContainer _container([List<Override> overrides = const []]) {
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  return container;
}

/// Completes when [resolver] is ready. [DohResolver.ready] never completes
/// with an error, so the way this fails is the timeout.
Future<void> _ready(DohResolver resolver) =>
    resolver.ready.timeout(const Duration(seconds: 2));

/// The container of a launch that finds [prefs].
ProviderContainer _launch(Preferences prefs) =>
    _container([preferencesProvider.overrideWithValue(prefs)]);

/// A test whose lookups go straight to the stand-in on this machine, even where
/// the environment names a proxy.
void _directTest(String description, Future<void> Function() body) => test(
  description,
  () => HttpOverrides.runZoned(
    body,
    findProxyFromEnvironment: (_, _) => 'DIRECT',
  ),
);

void main() {
  // Every test starts from an empty v2 store of its own, so none reads the
  // platform channel, and none finds what an earlier one saved.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('dohResolverProvider', () {
    test("the resolver applies v2's settings on the first launch, and its own "
        'copy from its first read on every later one', () async {
      SharedPreferences.setMockInitialValues({
        'doh_enabled': true,
        'doh_provider': 'quad9',
      });
      const settings = DohSettings(enabled: true, provider: DohProvider.quad9);
      final prefs = await testPreferences();
      final first = _launch(prefs).read(dohResolverProvider);
      await _ready(first);
      expect(first.settings, settings);
      await pumpEventQueue();

      SharedPreferences.setMockInitialValues({});
      expect(_launch(prefs).read(dohResolverProvider).settings, settings);
      expect(_launch(prefs).read(dohSettingsProvider), settings);
      expect(_launch(prefs).read(dohStatusProvider), DohStatus.active);
    });

    test('nothing saved leaves DoH off, and the resolver ready', () async {
      final r = _launch(await testPreferences()).read(dohResolverProvider);
      await _ready(r);
      expect(r.settings, const DohSettings());
      expect(r.enabled, isFalse);
    });

    test('an unreadable store leaves DoH off but ready', () async {
      final c = _container([
        dohSettingsStoreProvider.overrideWithValue(
          _FakeStore(load: () => Future.error(StateError('unreadable'))),
        ),
      ]);
      final r = c.read(dohResolverProvider);
      await _ready(r);
      expect(r.settings, const DohSettings());
    });

    test('a store that throws at once leaves DoH off but ready', () async {
      // Not a failed future: the call itself throws. Building the resolver
      // still must not.
      final c = _container([
        dohSettingsStoreProvider.overrideWithValue(
          _FakeStore(load: () => throw StateError('unreadable')),
        ),
      ]);
      final r = c.read(dohResolverProvider);
      await _ready(r);
      expect(r.settings, const DohSettings());
    });

    test('a store that cannot be built leaves DoH off but ready', () async {
      final c = _container([
        dohSettingsStoreProvider.overrideWith(
          (ref) => throw StateError('no store'),
        ),
      ]);
      final r = c.read(dohResolverProvider);
      await _ready(r);
      expect(r.settings, const DohSettings());
    });

    test('a saved value of the wrong type leaves DoH off but ready', () async {
      SharedPreferences.setMockInitialValues({'doh_enabled': 'yes'});
      final r = _launch(await testPreferences()).read(dohResolverProvider);
      await _ready(r);
      expect(r.settings, const DohSettings());
    });

    test('the resolver is built without waiting for the store', () async {
      final answer = Completer<DohSettings>();
      final c = _container([
        dohSettingsStoreProvider.overrideWithValue(
          _FakeStore(load: () => answer.future),
        ),
      ]);

      final r = c.read(dohResolverProvider);

      var ready = false;
      unawaited(r.ready.then((_) => ready = true));
      await pumpEventQueue();
      expect(ready, isFalse, reason: 'the store has not answered');
      expect(r.settings, const DohSettings());

      answer.complete(_chosen);
      await _ready(r);
      expect(r.settings, _chosen);
    });

    test('the store is asked once', () async {
      final store = _FakeStore();
      final c = _container([dohSettingsStoreProvider.overrideWithValue(store)]);
      c.read(dohResolverProvider);
      c.read(dohResolverProvider);
      await _ready(c.read(dohResolverProvider));
      expect(store.loads, 1);
    });

    test(
      'a load that fails after a choice leaves the choice standing',
      () async {
        final answer = Completer<DohSettings>();
        final store = _FakeStore(load: () => answer.future);
        final c = _container([
          dohSettingsStoreProvider.overrideWithValue(store),
        ]);
        final r = c.read(dohResolverProvider);
        const choice = DohSettings(provider: DohProvider.google);
        store.changed.add(choice);
        await pumpEventQueue();
        expect(r.settings, choice);

        answer.completeError(StateError('unreadable'));
        await pumpEventQueue();

        expect(r.settings, choice);
      },
    );

    test('the providers are kept alive when nobody listens', () async {
      final c = _launch(await testPreferences());
      c.listen(dohSettingsStoreProvider, (_, _) {}).close();
      c.listen(dohResolverProvider, (_, _) {}).close();
      c.listen(dohSettingsProvider, (_, _) {}).close();
      c.listen(dohStatusProvider, (_, _) {}).close();
      await c.pump();
      expect(c.read(dohSettingsStoreProvider.exists), isTrue);
      expect(c.read(dohResolverProvider.exists), isTrue);
      expect(c.read(dohSettingsProvider.exists), isTrue);
      expect(c.read(dohStatusProvider.exists), isTrue);
    });

    test('disposing the container closes the resolver', () async {
      final c = ProviderContainer();
      final r = c.read(dohResolverProvider);
      await _ready(r);

      c.dispose();

      // A closed resolver ignores what it is given.
      r.apply(_chosen);
      expect(r.settings, const DohSettings());
    });
  });

  group('a change while the app runs', () {
    late TestDohServer dns;
    late Preferences prefs;

    /// The settings that ask the stand-in at [path], a service of its own.
    DohSettings asking([String path = '']) => DohSettings(
      enabled: true,
      provider: DohProvider.custom,
      customUrl: '${dns.endpoint}$path',
    );

    setUp(() async {
      dns = await TestDohServer.start(zone: {'example.com': '127.0.0.1'});
      addTearDown(dns.close);
      prefs = await testPreferences({'doh_enabled': false});
    });

    /// Waits until the service was asked [times] times, and hears the answer.
    Future<void> asked(int times) async {
      for (var i = 0; i < 200 && dns.questions.length < times; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(dns.questions, hasLength(times));
    }

    _directTest('applies at once, and asks the service once', () async {
      final c = _launch(prefs);
      final told = <DohSettings>[];
      c.listen(dohSettingsProvider, (_, next) => told.add(next));
      final status = <DohStatus>[];
      c.listen(dohStatusProvider, (_, next) => status.add(next));

      await c.read(dohSettingsStoreProvider).save(asking());
      await pumpEventQueue();

      expect(told, [asking()], reason: 'one save is one change');
      expect(c.read(dohResolverProvider).settings, asking());
      await asked(1);
      expect(dns.questions.single.name, 'example.com');
      expect(status, [DohStatus.active]);

      // Off is a change, with nobody to ask.
      await c
          .read(dohSettingsStoreProvider)
          .save(asking().copyWith(enabled: false));
      await asked(1);
      expect(status, [DohStatus.active, DohStatus.off]);
    });

    _directTest('to a service that gives no address says so', () async {
      final c = _launch(prefs);
      final status = <DohStatus>[];
      c.listen(dohStatusProvider, (_, next) => status.add(next));
      dns.zone.clear();
      await c.read(dohSettingsStoreProvider).save(asking());
      await asked(1);
      expect(status, [DohStatus.active, DohStatus.degraded]);
      expect(c.read(dohStatusProvider), DohStatus.degraded);
    });

    _directTest('is still in force after a Restart, and no launch asks the '
        'service', () async {
      final before = _launch(prefs);
      before.read(dohResolverProvider);
      await before.read(dohSettingsStoreProvider).save(asking());
      await asked(1);

      final after = _launch(prefs);
      expect(after.read(dohResolverProvider).settings, asking());
      await asked(1);
    });

    _directTest(
      "the copy of v2's settings is no change to ask about",
      () async {
        SharedPreferences.setMockInitialValues({
          'doh_enabled': true,
          'doh_provider': 'custom',
          'doh_custom_url': '${dns.endpoint}',
        });
        final fresh = await testPreferences();
        final r = _launch(fresh).read(dohResolverProvider);
        await _ready(r);
        expect(r.settings, asking());
        await asked(0);
        expect(fresh.peek(PrefKeys.dohEnabled), isTrue);
      },
    );
  });
}
