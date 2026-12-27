// "For you" as Home and its page hear it (batch 2, part E): the kept list shows,
// a new one is reckoned once Home has been still, and only from titles that may be
// looked up (4G-R1).
//
// - TMDB and ani.zip are answered out of a map, which notes every path that was
//   asked: what must not be looked up is told by that, and not by the list alone.
// - The scheduler runs its task when the test says so. Every wait of a run is a
//   thousandth as long, by the zone's own timers.
//
// Every title, extension, add-on and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        IdlePriority,
        MemoryPressureLevel,
        RamClass,
        SafeStartDecision,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        BookmarkStore,
        ExtensionIds,
        ForYouList,
        ForYouStore,
        ForYouTitle,
        HistoryStore,
        PrefKeys,
        Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        LaneLimits,
        LaneScheduler,
        StremioAddon,
        StremioAddress,
        StremioManifest,
        StremioRuntime,
        kStremioItemSource;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart'
    show stremioAddonRef;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/for_you/for_you.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, tmdbClientProvider;

import '../../app/support/test_preferences.dart';
import '../../support/fake_extension_http.dart';
import '../../support/first_profile.dart';
import '../../support/recording_idle_scheduler.dart';
import 'support/for_you_fakes.dart';

late DateTime _now;

/// The case [description], its clock at [forYouNow] until it moves [_now], and each
/// of its waits a thousandth as long.
void _case(String description, Future<void> Function() body) =>
    test(description, () {
      _now = forYouNow;
      return runZoned(
        () => withClock(Clock(() => _now), body),
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, run) =>
              parent.createTimer(zone, duration ~/ 1000, run),
        ),
      );
    });

StremioAddon _addon(String host, {bool adult = false, bool known = true}) {
  final url = 'https://$host/manifest.json';
  return StremioAddon(
    id: ExtensionIds.stremio(url),
    manifestUrl: StremioAddress.normalize(url),
    manifest: known
        ? StremioManifest.parse({
            'id': 'test.$host',
            'name': 'Add-on',
            'version': '1.0.0',
            'resources': ['meta'],
            'types': ['movie'],
            'catalogs': <Object?>[],
            'behaviorHints': {'adult': adult},
          })
        : null,
  );
}

String _refOf(String host) =>
    stremioAddonRef(ExtensionIds.stremio('https://$host/manifest.json'));

final class _Rig {
  _Rig._(this.preferences);

  static Future<_Rig> make({
    Map<String, Object> preferences = const {},
    List<StremioAddon> addons = const [],
    Map<String, bool?> adult = const {},
    bool skipExtensions = false,
    bool hasKey = true,
    ForYouList? kept,
    Future<void> Function(_Rig rig)? before,
  }) async {
    final rig = _Rig._(await testPreferences(preferences));
    rig.world.hasKey = hasKey;
    addTearDown(rig.db.close);
    await rig.history.warm();
    await rig.bookmarks.warm();
    if (kept != null) await rig.store.write(kept);
    await before?.call(rig);
    final container = rig.container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(rig.db),
        firstProfileOpen,
        preferencesProvider.overrideWithValue(rig.preferences),
        historyStoreProvider.overrideWithValue(rig.history),
        bookmarkStoreProvider.overrideWithValue(rig.bookmarks),
        dataReadyProvider.overrideWith((ref) async {}),
        idleSchedulerProvider.overrideWithValue(rig.scheduler),
        tmdbClientProvider.overrideWithValue(rig.world.tmdb),
        aniListClientProvider.overrideWithValue(rig.world.aniList),
        safeStartDecisionProvider.overrideWithValue(
          skipExtensions
              ? const SafeStartDecision(skipExtensions: true, failedStarts: 3)
              : SafeStartDecision.normal,
        ),
        searchableProvidersProvider.overrideWith((ref) => rig.views.stream),
        adultCheckProvider.overrideWithValue((plugin) async {
          rig.checked.add(plugin.id);
          if (!adult.containsKey(plugin.id)) throw StateError('unreadable');
          return adult[plugin.id];
        }),
        stremioRuntimeProvider.overrideWith((ref) {
          final scheduler = LaneScheduler(
            limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
          );
          final runtime = StremioRuntime(
            scheduler: scheduler,
            http: FakeExtensionHttp(),
            clearance: const AppClearanceAccess(),
            ramClass: RamClass.mid,
          )..setAddons(addons);
          ref.onDispose(() => unawaited(runtime.close()));
          ref.onDispose(scheduler.close);
          return runtime;
        }),
      ],
    );
    addTearDown(rig.views.close);
    addTearDown(container.dispose);
    rig.views.add(const SearchableProviders([]));
    container.listen(searchableProvidersProvider, (_, _) {});
    await container.read(dataReadyProvider.future);
    return rig;
  }

  final Preferences preferences;
  final AppDatabase db = AppDatabase.memory();
  late final HistoryStore history = HistoryStore(db);
  late final BookmarkStore bookmarks = BookmarkStore(db);
  late final ForYouStore store = ForYouStore(db);
  final RecordingIdleScheduler scheduler = RecordingIdleScheduler();
  final MetadataWorld world = MetadataWorld();
  final StreamController<SearchableProviders> views =
      StreamController.broadcast();
  late final ProviderContainer container;

  /// The extensions that were asked what they bring.
  final List<String> checked = [];

  ProviderSubscription<List<ForYouTitle>?>? _home;

  /// Home comes in view, as its controller listens.
  Future<void> show() async {
    _home = container.listen(forYouProvider, (_, _) {});
    await pumpEventQueue();
  }

  /// Another tab covers Home.
  Future<void> leave() async {
    _home?.close();
    await pumpEventQueue();
  }

  Future<void> homeGone() async {
    notifier.homeGone();
    await pumpEventQueue();
  }

  ForYou get notifier => container.read(forYouProvider.notifier);

  /// What shows, by TMDB's id.
  List<int>? get shown =>
      container.read(forYouProvider)?.map((it) => it.id).toList();

  Future<List<int>?> kept() async =>
      (await store.read(now: _now))?.titles.map((it) => it.id).toList();

  Future<void> reckon([FakeIdleContext? context]) async {
    await scheduler.run(kForYouTask, context: context);
    await pumpEventQueue();
  }

  /// Finishes the films [ids], and has TMDB know each, with [after] recommended.
  Future<void> finish(List<int> ids, {List<int> after = const []}) async {
    for (final id in ids) {
      await history.saveProgress(filmRow(id));
      await history.finish('tmdb:movie:$id', atMs: msAgo());
      world.film(id, after: after);
    }
  }
}

ForYouList _list(List<int> ids, {bool fromHistory = false, DateTime? at}) =>
    ForYouList(
      reckonedAt: at ?? forYouNow.subtract(const Duration(hours: 1)),
      seeds: const {'a'},
      fromHistory: fromHistory,
      titles: [for (final id in ids) suggestion(id)],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    final printed = debugPrint;
    debugPrint = (_, {wrapWidth}) {};
    addTearDown(() => debugPrint = printed);
  });

  group('what shows', () {
    _case('is what was kept, and nothing is asked for it', () async {
      final rig = await _Rig.make(kept: _list([1, 2]));
      expect(rig.shown, isNull);
      await rig.show();
      expect(rig.shown, [1, 2]);
      expect(await rig.notifier.known(), hasLength(2));
      expect(rig.world.asked, isEmpty);
    });

    _case('is nothing with the switch off or without a key, and comes back '
        'with the switch', () async {
      final keyless = await _Rig.make(kept: _list([1]), hasKey: false);
      await keyless.show();
      expect(keyless.shown, isEmpty);
      expect(keyless.scheduler.scheduled, isEmpty);

      final rig = await _Rig.make(
        kept: _list([1]),
        preferences: {PrefKeys.forYou.name: false},
      );
      await rig.show();
      expect(rig.shown, isEmpty);
      expect(rig.scheduler.scheduled, isEmpty);
      await forYouShown.save(rig.container.read, true);
      await pumpEventQueue();
      expect(rig.shown, [1]);
    });

    _case(
      'leaves out what has been watched or bookmarked since, once Home comes '
      'back',
      () async {
        final rig = await _Rig.make(kept: _list([1, 2, 3, 4]));
        await rig.show();
        await rig.bookmarks.add(filmBookmark(3));
        await pumpEventQueue();
        expect(rig.shown, [1, 2, 3, 4], reason: 'not under their eyes');
        await rig.leave();
        await rig.history.saveProgress(filmRow(1));
        await rig.finish([2]);
        await rig.show();
        expect(rig.shown, [4]);
      },
    );

    _case('and "Not interested", until it is taken back', () async {
      final rig = await _Rig.make(kept: _list([1, 2]));
      await rig.show();
      const title = TmdbTitle(TmdbKind.movie, 1);
      await rig.notifier.notInterested(title);
      await pumpEventQueue();
      expect(rig.shown, [2]);
      expect(rig.preferences.peek(PrefKeys.forYouNot), ['movie/1']);
      await rig.notifier.interestedAgain(title);
      await pumpEventQueue();
      expect(rig.shown, [1, 2]);
    });

    _case('of "Not interested" the newest 200 are kept', () async {
      final rig = await _Rig.make(
        preferences: {
          PrefKeys.forYouNot.name: [for (var id = 1; id <= 200; id++) 'tv/$id'],
        },
      );
      await rig.show();
      await rig.notifier.notInterested(const TmdbTitle(TmdbKind.tv, 200));
      await rig.notifier.notInterested(const TmdbTitle(TmdbKind.movie, 1));
      final not = rig.preferences.peek(PrefKeys.forYouNot);
      expect(not, hasLength(kForYouNotMax));
      expect(not.take(3), ['movie/1', 'tv/200', 'tv/1']);
      expect(not.last, 'tv/198');
    });

    _case('goes with the history that it came from, and stays when it came '
        'from bookmarks', () async {
      for (final fromHistory in [true, false]) {
        final rig = await _Rig.make(
          kept: _list([1], fromHistory: fromHistory),
          before: (rig) => rig.history.saveProgress(filmRow(50)),
        );
        await rig.show();
        expect(rig.shown, [1]);
        await rig.history.clear();
        await pumpEventQueue();
        expect(rig.shown, fromHistory ? isEmpty : [1]);
        expect(await rig.kept(), fromHistory ? isEmpty : [1]);
      }
    });

    _case('lets go of its list when memory runs low while nobody looks, and '
        'reads it again', () async {
      final rig = await _Rig.make(kept: _list([1]));
      await rig.show();
      await rig.leave();
      rig.container
          .read(memoryPressureBusProvider)
          .emit(MemoryPressureLevel.critical);
      await rig.store.write(_list([2]));
      await rig.show();
      expect(rig.shown, [2]);
    });
  });

  group('a reckoning', () {
    _case(
      'comes once Home has been still, by itself in the background',
      () async {
        final rig = await _Rig.make();
        await rig.show();
        final task = rig.scheduler.pending(kForYouTask)!;
        expect(task.priority, IdlePriority.low);
        expect(
          task.notBefore,
          forYouNow.add(const Duration(seconds: kForYouStillSeconds)),
        );
      },
    );

    _case(
      'suggests what TMDB recommends after the seeds, without what is known, '
      'and shows it once Home has gone',
      () async {
        final rig = await _Rig.make(
          preferences: {
            PrefKeys.forYouNot.name: ['movie/13'],
          },
        );
        await rig.finish([1, 2, 3], after: [2, 10, 11, 12, 13, 14]);
        await rig.history.saveProgress(filmRow(11));
        await rig.bookmarks.add(filmBookmark(12));
        rig.world.film(12, after: [15]);
        await rig.show();
        expect(rig.shown, isEmpty);

        await rig.reckon();
        expect(rig.shown, isEmpty, reason: 'no row comes in under the eyes');
        expect(await rig.kept(), [10, 14, 15]);
        await rig.homeGone();
        expect(rig.shown, [10, 14, 15]);
      },
    );

    _case(
      'of fewer than three titles asks TMDB nothing and suggests nothing',
      () async {
        final rig = await _Rig.make();
        await rig.finish([1, 2], after: [10]);
        await rig.show();
        await rig.reckon();
        await rig.homeGone();
        expect(rig.shown, isEmpty);
        expect(await rig.kept(), isEmpty);
        expect(rig.world.asked, isEmpty);
      },
    );

    _case('takes nothing from the history while it is off', () async {
      final rig = await _Rig.make(
        preferences: {PrefKeys.watchHistoryEnabled.name: false},
      );
      await rig.finish([1, 2, 3], after: [10]);
      await rig.show();
      await rig.reckon();
      expect(rig.world.asked, isEmpty);
    });

    _case('comes again after a day, or once three titles are others', () async {
      final rig = await _Rig.make();
      await rig.finish([1, 2, 3], after: [10]);
      await rig.show();
      await rig.reckon();
      expect(rig.world.asked, hasLength(3));
      expect(
        rig.scheduler.pending(kForYouTask)!.notBefore,
        forYouNow.add(kForYouLookEvery),
      );

      await rig.finish([4, 5], after: [11]);
      await rig.reckon();
      expect(rig.world.asked, hasLength(3));

      await rig.finish([6], after: [11]);
      await rig.reckon();
      expect(rig.world.asked, hasLength(3 + 6));

      _now = forYouNow.add(kForYouDay);
      await rig.reckon();
      expect(rig.world.asked, hasLength(3 + 6 + 6));
    });

    _case('steps aside while somebody uses the app', () async {
      final rig = await _Rig.make();
      await rig.finish([1, 2, 3], after: [10]);
      await rig.show();
      final context = FakeIdleContext(shouldYield: true);
      final run = rig.reckon(context);
      await context.whenWaiting();
      expect(rig.world.asked, isEmpty);
      context.shouldYield = false;
      await run;
      expect(await rig.kept(), [10]);
    });

    _case(
      'ends when Home is left, its request too, and the list stays',
      () async {
        final old = _list([1], at: forYouNow.subtract(const Duration(days: 2)));
        final rig = await _Rig.make(kept: old);
        await rig.finish([1, 2, 3], after: [10]);
        final asked = Completer<void>();
        rig.world.before = (path) {
          if (!asked.isCompleted) asked.complete();
          return Completer<void>().future;
        };
        await rig.show();
        final run = rig.reckon();
        await asked.future;
        await rig.leave();
        await run;
        expect(rig.world.cancelled, 1);
        expect(rig.world.asked, hasLength(1));
        expect(rig.scheduler.cancelled, contains(kForYouTask));
        expect(rig.scheduler.pending(kForYouTask), isNull);
        expect(await rig.kept(), [1]);
      },
    );

    _case('that fails leaves the list, and comes again in an hour', () async {
      final old = _list([9], at: forYouNow.subtract(const Duration(days: 2)));
      final rig = await _Rig.make(kept: old);
      await rig.finish([1, 2, 3], after: [10]);
      rig.world.before = (_) async => throw StateError('no network');
      await rig.show();
      await rig.reckon();
      await rig.homeGone();
      expect(rig.shown, [9]);
      expect(await rig.kept(), [9]);
      expect(
        rig.scheduler.pending(kForYouTask)!.notBefore,
        forYouNow.add(kForYouAfterFailure),
      );
    });

    _case('does not come in a launch without extensions', () async {
      final rig = await _Rig.make(kept: _list([1]), skipExtensions: true);
      await rig.show();
      expect(rig.shown, [1]);
      expect(rig.scheduler.scheduled, isEmpty);
    });
  });

  group('titles for adults', () {
    /// Three films of TMDB, and what a case adds: only the three may be asked.
    Future<_Rig> reckoned(
      Future<void> Function(_Rig rig) add, {
      Map<String, bool?> adult = const {},
      List<StremioAddon> addons = const [],
    }) async {
      final rig = await _Rig.make(adult: adult, addons: addons);
      await rig.finish([1, 2, 3], after: [10]);
      await add(rig);
      await rig.show();
      await rig.reckon();
      return rig;
    }

    const known = ['/3/movie/1', '/3/movie/2', '/3/movie/3'];

    _case('an extension that brings them, or has not said that it does not, is '
        'never looked up', () async {
      final rig = await reckoned(
        (rig) async {
          for (final (at, name) in [
            'brings',
            'silent',
            'unreadable',
            'clean',
          ].indexed) {
            await rig.history.saveProgress(
              siteRow(
                'https://$name.test/1',
                title: 'Of $name',
                provider: 'dev.skystream.test.$name',
                imdbId: 'tt000000$at',
                part: 0.9,
              ),
            );
            await rig.bookmarks.add(
              siteBookmark(
                'https://$name.test/2',
                title: 'Saved of $name',
                provider: 'dev.skystream.test.$name',
              ),
            );
          }
        },
        adult: {
          'dev.skystream.test.brings': true,
          'dev.skystream.test.silent': null,
          'dev.skystream.test.clean': false,
        },
      );
      expect(
        rig.world.asked,
        unorderedEquals([
          ...known,
          '/3/find/tt0000003',
          'search Saved of clean',
        ]),
      );
      expect(rig.checked.toSet(), hasLength(4));
      expect(rig.checked, hasLength(4), reason: 'each is asked once');
    });

    _case('an add-on that brings them, one that is not there any more and one '
        'without a manifest are never looked up', () async {
      final rig = await reckoned(
        (rig) async {
          for (final (at, host) in [
            'adult.test',
            'gone.test',
            'blank.test',
            'clean.test',
          ].indexed) {
            await rig.history.saveProgress(
              siteRow(
                'tt000000$at',
                title: 'Of $host',
                provider: null,
                source: kStremioItemSource,
                addonUrl: 'https://$host/manifest.json',
                part: 0.9,
              ),
            );
          }
          await rig.bookmarks.add(
            siteBookmark(
              'tt0000008',
              title: 'Of nobody',
              provider: null,
              source: kStremioItemSource,
            ),
          );
          await rig.bookmarks.add(
            siteBookmark(
              'tt0000009',
              title: 'Of adult.test',
              provider: null,
              source: kStremioItemSource,
              addonRef: _refOf('adult.test'),
            ),
          );
        },
        addons: [
          _addon('adult.test', adult: true),
          _addon('blank.test', known: false),
          _addon('clean.test'),
        ],
      );
      expect(rig.world.asked, unorderedEquals([...known, '/3/find/tt0000003']));
    });

    _case(
      'it waits for the extensions, to know what an older title is',
      () async {
        final rig = await _Rig.make(adult: {'dev.skystream.test.clean': false});
        const clean = ExtensionId(
          ExtensionSystem.skystream,
          'dev.skystream.test.clean',
        );
        SearchableProviders view(SearchableState state) => SearchableProviders([
          SearchableProvider(
            id: 'skystream:dev.skystream.test.clean',
            system: ExtensionSystem.skystream,
            plugin: clean,
            name: 'Clean Films',
            state: state,
          ),
        ]);
        rig.views.add(view(SearchableState.pending));
        await rig.finish([1, 2], after: [10]);
        // As v2 stamped some: by the extension's name.
        await rig.bookmarks.add(
          siteBookmark('no address', title: 'Old', provider: 'Clean Films'),
        );
        await rig.show();
        final run = rig.reckon();
        await Future<void>.delayed(const Duration(seconds: 12));
        expect(rig.world.asked, isEmpty);
        rig.views.add(view(SearchableState.ready));
        await run;
        expect(rig.world.asked, contains('search Old'));
      },
    );
  });

  group('is due', () {
    final kept = ForYouList(
      reckonedAt: forYouNow,
      seeds: const {'a', 'b', 'c', 'd'},
    );
    bool due(Set<String> marks, [Duration later = Duration.zero]) =>
        isForYouDue(kept, marks, forYouNow.add(later));

    test('after a day, or when the clock was put back', () {
      expect(due(kept.seeds, const Duration(hours: 23)), isFalse);
      expect(due(kept.seeds, kForYouDay), isTrue);
      expect(due(kept.seeds, const Duration(minutes: -1)), isTrue);
    });

    test('after three titles that came, or that went', () {
      expect(due({'a', 'b', 'x', 'y'}), isFalse);
      expect(due({'a', 'x', 'y', 'z'}), isTrue);
      expect(due({'a', 'b', 'c', 'd', 'x', 'y', 'z'}), isTrue);
      expect(due({'a'}), isTrue);
    });
  });
}
