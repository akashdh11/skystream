// Plan 7B, Task 1: the first provider that is ready fills Home by itself when
// nobody has chosen one. The view is a test's own stream; the choice is the real
// one over preferences in memory. Every extension is made up.
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionPluginStore,
        ImportMissing,
        ImportStep,
        PrefKeys,
        Preferences,
        V2Importer;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamPluginSource, CloudStreamProviderInfo;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider, v2ImporterProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_starter.dart';

import '../../app/support/test_cloudstream.dart' show testCloudStreamRuntime;
import '../../app/support/test_preferences.dart';
import 'support/home_fakes.dart';

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 8192,
);

/// A SkyStream plugin's entry [name], where it stands [state].
HomeProvider _sky(
  String name, [
  SearchableState state = SearchableState.ready,
]) => HomeProvider(
  id: 'skystream:dev.example.$name',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.example.$name'),
  name: name,
  state: state,
);

/// What each extension's details say, by its id, or the error reading them gives.
final class _Details extends Fake implements ExtensionPluginStore {
  _Details(this.said);

  final Map<String, Object?> said;
  final asked = <String>[];

  /// While set, each read waits for it.
  Completer<void>? hold;

  @override
  Future<String?> details(ExtensionId id) async {
    asked.add(id.id);
    await hold?.future;
    final details = said[id.id];
    if (details is Error) throw details;
    return details is String? ? details : jsonEncode(details);
  }
}

final class _Importer extends Fake implements V2Importer {
  bool isDone = true;

  /// The parts of version 2's data that were given up.
  Set<ImportStep> givenUp = const {};

  @override
  bool peekDone() => isDone;

  @override
  Future<ImportMissing> missing() async => ImportMissing(steps: givenUp);
}

/// Nothing chosen, and no choice can be stored.
final class _BrokenChoice extends HomeChoice {
  @override
  HomeChoiceState build() => const HomeUnchosen();

  @override
  Future<void> choose(HomeProvider provider) async => throw StateError('full');
}

/// A launch: its container, with the starter not begun yet.
final class _Launch {
  _Launch._(
    this.container,
    this.prefs,
    this.details,
    this.importer,
    this._view,
  );

  static Future<_Launch> over(
    Map<String, Object> stored, {
    Map<String, Object?> details = const {},
    List<Override> overrides = const [],
  }) async {
    final prefs = await testPreferences(stored);
    // As the real view: it hears nothing while nobody listens.
    final view = StreamController<HomeProviders>();
    final store = _Details(details);
    final importer = _Importer();
    final container = homeContainer(
      preferences: prefs,
      providers: view.stream,
      overrides: [
        extensionPluginStoreProvider.overrideWithValue(store),
        v2ImporterProvider.overrideWithValue(importer),
        // CloudStream's runtime asks for them.
        deviceFactsProvider.overrideWithValue(_phone),
        cloudStreamRuntimeProvider.overrideWith(testCloudStreamRuntime),
        ...overrides,
      ],
    );
    addTearDown(() => unawaited(view.close()));
    return _Launch._(container, prefs, store, importer, view);
  }

  final ProviderContainer container;
  final Preferences prefs;
  final _Details details;
  final _Importer importer;
  final StreamController<HomeProviders> _view;

  bool get isViewHeard => _view.hasListener && !_view.isPaused;

  HomeChoiceState get choice => container.read(homeChoiceProvider);

  void start() => container.read(homeStarterProvider).start();

  /// Whether Home waits for the starter over [providers].
  bool waitsOver(List<HomeProvider> providers) =>
      container.read(homeStartProvider).mayChooseFrom(HomeProviders(providers));

  void add(List<HomeProvider> providers) => _view.add(HomeProviders(providers));

  /// The view gives [providers], and what follows from it lands.
  Future<void> view(List<HomeProvider> providers) async {
    add(providers);
    await pumpEventQueue();
  }
}

void main() {
  test('the first ready provider becomes the choice, stored as a person '
      'picks it', () async {
    final launch = await _Launch.over({});
    launch.start();
    await launch.view(const []);
    expect(launch.choice, const HomeUnchosen());

    await launch.view([_sky('one'), _sky('two')]);
    expect(launch.choice, const HomeChosen('skystream:dev.example.one'));
    expect(
      launch.prefs.peek(PrefKeys.activeProviderId),
      'skystream:dev.example.one',
    );
    expect(launch.prefs.peek(PrefKeys.activeProviderName), 'one');
  });

  test('the order is the view\'s: one before it that still loads is waited '
      'for, one that failed is not', () async {
    final launch = await _Launch.over({});
    launch.start();
    await launch.view([_sky('one', SearchableState.pending), _sky('two')]);
    expect(launch.choice, const HomeUnchosen());

    await launch.view([
      _sky('one', SearchableState.failed),
      _sky('two'),
      _sky('three', SearchableState.pending),
    ]);
    expect(launch.choice, const HomeChosen('skystream:dev.example.two'));
  });

  test('a choice is never replaced, and then nothing listens', () async {
    for (final (stored, choice) in [
      (
        'skystream:dev.example.gone',
        const HomeChosen('skystream:dev.example.gone'),
      ),
      (PrefKeys.noActiveProvider, const HomeShowsNothing()),
    ]) {
      final launch = await _Launch.over({'active_provider_id': stored});
      launch.start();
      await pumpEventQueue();
      expect(launch.isViewHeard, isFalse, reason: '$choice');
      await launch.view([_sky('one')]);
      expect(launch.choice, choice);
      expect(launch.details.asked, isEmpty);
    }
  });

  test('once it has chosen it listens no more, and a later "none" '
      'stays', () async {
    final launch = await _Launch.over({});
    launch.start();
    await pumpEventQueue();
    expect(launch.isViewHeard, isTrue);
    await launch.view([_sky('one')]);
    expect(launch.isViewHeard, isFalse);

    await launch.container.read(homeChoiceProvider.notifier).chooseNothing();
    await launch.view([_sky('one'), _sky('two')]);
    expect(launch.choice, const HomeShowsNothing());
  });

  test("a person's pick while it still looks wins", () async {
    final launch = await _Launch.over({});
    final hold = launch.details.hold = Completer<void>();
    launch.start();
    await launch.view([_sky('one'), _sky('two')]);
    expect(launch.details.asked, ['dev.example.one']);

    await launch.container
        .read(homeChoiceProvider.notifier)
        .choose(_sky('two'));
    hold.complete();
    await pumpEventQueue();
    expect(launch.choice, const HomeChosen('skystream:dev.example.two'));
  });

  test('a provider that goes while it looks is not chosen', () async {
    final launch = await _Launch.over({});
    final hold = launch.details.hold = Completer<void>();
    launch.start();
    await launch.view([_sky('one')]);
    await launch.view([_sky('two')]);
    hold.complete();
    await pumpEventQueue();
    expect(launch.choice, const HomeChosen('skystream:dev.example.two'));
  });

  test("nothing is chosen while version 2's data isn't here", () async {
    final launch = await _Launch.over({});
    launch.importer.isDone = false;
    launch.start();
    await launch.view([_sky('one')]);
    expect(launch.choice, const HomeUnchosen());
    expect(launch.prefs.peek(PrefKeys.activeProviderId), isNull);
  });

  test("nor while version 2's settings are missing, whose own choice may "
      'still come; any other missing part keeps nothing back', () async {
    for (final (step, choice) in [
      (ImportStep.settings, const HomeUnchosen()),
      (ImportStep.history, const HomeChosen('skystream:dev.example.one')),
    ]) {
      final launch = await _Launch.over({});
      launch.importer.givenUp = {step};
      launch.start();
      await launch.view([_sky('one')]);
      expect(launch.choice, choice, reason: step.name);
      expect(
        launch.prefs.peek(PrefKeys.activeProviderId),
        choice is HomeChosen ? choice.providerId : isNull,
        reason: step.name,
      );
    }
  });

  group('Home waits for it', () {
    test('until it has begun, no', () async {
      final launch = await _Launch.over({});
      expect(launch.waitsOver([_sky('one')]), isFalse);
      launch.start();
      expect(launch.waitsOver([_sky('one')]), isTrue);
    });

    test('while one that comes first still loads, and while its words are '
        'read', () async {
      final launch = await _Launch.over({});
      launch.start();
      final pending = [_sky('one', SearchableState.pending), _sky('two')];
      await launch.view(pending);
      expect(launch.waitsOver(pending), isTrue);

      final hold = launch.details.hold = Completer<void>();
      final ready = [_sky('one'), _sky('two')];
      await launch.view(ready);
      expect(launch.waitsOver(ready), isTrue);
      hold.complete();
      await pumpEventQueue();
      expect(launch.choice, const HomeChosen('skystream:dev.example.one'));
    });

    test('not over a view it found nothing in, and again over the '
        'next', () async {
      final launch = await _Launch.over(
        {},
        details: {
          'dev.example.one': {
            'categories': ['NSFW'],
          },
        },
      );
      launch.start();
      for (final nothing in [
        <HomeProvider>[],
        [_sky('one')],
        [_sky('one'), _sky('two', SearchableState.failed)],
      ]) {
        await launch.view(nothing);
        expect(launch.waitsOver(nothing), isFalse, reason: '$nothing');
      }
      expect(
        launch.waitsOver([_sky('one'), _sky('two', SearchableState.pending)]),
        isTrue,
      );
    });

    test('no longer than its patience, counted for each from when it began; '
        'then the first that is ready is chosen', () {
      fakeAsync((time) {
        late _Launch launch;
        unawaited(_Launch.over({}).then((it) => launch = it));
        time.flushMicrotasks();
        launch.start();
        const early = Duration(seconds: 6);
        void view(List<HomeProvider> providers) {
          launch.add(providers);
          time.flushMicrotasks();
        }

        final one = [_sky('one', SearchableState.pending)];
        view(one);
        time.elapse(early);
        // A newer view begins no wait anew, but for what is new in it.
        final both = [...one, _sky('two', SearchableState.pending)];
        view(both);
        time.elapse(HomeStarter.patience - early);
        expect(launch.waitsOver(both), isTrue);
        expect(time.pendingTimers, hasLength(1));
        time.elapse(early);
        expect(launch.waitsOver(both), isFalse, reason: 'Home asks');
        expect(launch.choice, const HomeUnchosen());

        // One that got ready behind them is as good.
        view([...both, _sky('three')]);
        expect(launch.choice, const HomeChosen('skystream:dev.example.three'));
        expect(time.pendingTimers, isEmpty);
      });
    });

    test('and one that gets ready after it was given up is chosen', () {
      fakeAsync((time) {
        late _Launch launch;
        unawaited(_Launch.over({}).then((it) => launch = it));
        time.flushMicrotasks();
        launch.start();
        launch.add([_sky('one', SearchableState.pending)]);
        time.elapse(const Duration(minutes: 5));
        expect(launch.choice, const HomeUnchosen());

        launch.add([_sky('one')]);
        time.flushMicrotasks();
        expect(launch.choice, const HomeChosen('skystream:dev.example.one'));
      });
    });

    test('and nothing is waited for any more once somebody has chosen, or the '
        'app has gone', () {
      for (final leave in <void Function(_Launch launch)>[
        (launch) => unawaited(
          launch.container.read(homeChoiceProvider.notifier).chooseNothing(),
        ),
        (launch) => launch.container.dispose(),
      ]) {
        fakeAsync((time) {
          late _Launch launch;
          unawaited(_Launch.over({}).then((it) => launch = it));
          time.flushMicrotasks();
          launch.start();
          launch.add([_sky('one', SearchableState.pending)]);
          time.flushMicrotasks();
          expect(time.pendingTimers, hasLength(1));
          leave(launch);
          time.flushMicrotasks();
          expect(time.pendingTimers, isEmpty);
        });
      }
    });

    test('and one that is ready behind it is chosen once that time is '
        'over', () {
      fakeAsync((time) {
        late _Launch launch;
        unawaited(_Launch.over({}).then((it) => launch = it));
        time.flushMicrotasks();
        launch.start();
        launch.add([_sky('one', SearchableState.pending), _sky('two')]);
        time.elapse(HomeStarter.patience - const Duration(seconds: 1));
        expect(launch.choice, const HomeUnchosen());
        time.elapse(const Duration(seconds: 1));
        expect(launch.choice, const HomeChosen('skystream:dev.example.two'));
      });
    });

    test("not while version 2's data isn't here: Home asks", () async {
      final launch = await _Launch.over({});
      launch.importer.isDone = false;
      launch.start();
      await launch.view([_sky('one')]);
      expect(launch.waitsOver([_sky('one')]), isFalse);
    });

    test("not once the choice couldn't be made", () async {
      final launch = await _Launch.over(
        {},
        overrides: [homeChoiceProvider.overrideWith(_BrokenChoice.new)],
      );
      launch.start();
      await launch.view([_sky('one')]);
      expect(launch.choice, const HomeUnchosen());
      expect(launch.waitsOver([_sky('one')]), isFalse);
    });
  });

  group('an adult provider is passed over', () {
    test('SkyStream: by its manifest', () async {
      final launch = await _Launch.over(
        {},
        details: {
          'dev.example.one': {
            'packageName': 'dev.example.one',
            'categories': ['Movies', 'NSFW'],
          },
          'dev.example.two': {
            'packageName': 'dev.example.two',
            'categories': ['Movies'],
          },
        },
      );
      launch.start();
      await launch.view([_sky('one'), _sky('two')]);
      expect(launch.choice, const HomeChosen('skystream:dev.example.two'));
    });

    test('CloudStream: by what its providers said as they loaded, though only '
        'another one of the extension is adult', () async {
      final launch = await _Launch.over({});
      launch.container
          .read(cloudStreamRuntimeProvider)
          .register(
            CloudStreamPluginSource(
              id: homeCs.plugin,
              name: 'HomePlugin',
              version: '1.0.0',
              repositoryUrl: 'https://repo.example.test/plugins.json',
              filePath: '/data/example/HomePlugin.cs3',
              providers: const [
                CloudStreamProviderInfo(
                  name: 'Home Provider',
                  types: ['Movie'],
                  hasMainPage: true,
                ),
                CloudStreamProviderInfo(name: 'Other', types: ['NSFW']),
              ],
            ),
          );
      launch.start();
      await launch.view([homeCs]);
      expect(launch.choice, const HomeUnchosen());

      await launch.view([homeCs, _sky('two')]);
      expect(launch.choice, const HomeChosen('skystream:dev.example.two'));
    });

    test("CloudStream: by its repository's listing", () async {
      final launch = await _Launch.over(
        {},
        details: {
          homeCs.plugin.id: {
            'internalName': 'HomePlugin',
            'tvTypes': ['NSFW'],
          },
        },
      );
      launch.start();
      await launch.view([homeCs]);
      expect(launch.choice, const HomeUnchosen());
    });

    test(
      'one with nothing stored has said neither, and Home takes it',
      () async {
        final launch = await _Launch.over(
          {},
          details: {
            'dev.example.two': {'name': 'Two'},
          },
        );
        final check = launch.container.read(adultCheckProvider);
        expect(await check(_sky('one').plugin), isNull);
        expect(await check(_sky('two').plugin), isFalse);
        launch.start();
        await launch.view([_sky('one')]);
        expect(launch.choice, const HomeChosen('skystream:dev.example.one'));
      },
    );

    test('an extension whose own words can\'t be read, too, and the next one '
        'comes', () async {
      final launch = await _Launch.over(
        {},
        details: {
          'dev.example.one': '{"cut',
          'dev.example.two': StateError(''),
        },
      );
      launch.start();
      await launch.view([_sky('one'), _sky('two'), _sky('three')]);
      expect(launch.choice, const HomeChosen('skystream:dev.example.three'));
    });
  });
}
