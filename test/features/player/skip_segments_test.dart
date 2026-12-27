import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds, ExtensionPluginStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamProviderId,
        StremioAddon,
        StremioBuiltIns,
        StremioManifest,
        StremioRuntime,
        kStremioItemSource;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/features/player/domain/skip_segments.dart';
import 'package:skystream/features/skip/data/anime_skip_service.dart';
import 'package:skystream/features/skip/data/intro_db_service.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

import '../../app/support/test_cloudstream.dart' show testCloudStreamRuntime;
import '../../support/fake_extension_http.dart' show FakeExtensionHttp;
import '../../support/fake_watch_tracker.dart';
import '../../support/memory_preferences.dart';

/// AnimeSkip, which notes who asked for what.
class _AnimeSkip extends Fake implements AnimeSkipService {
  final List<(int?, int?)> asked = [];

  /// How long the last film that was asked for is said to be, in seconds.
  int? length;

  @override
  Future<List<SkipSegment>> getSkipSegments({
    int? tmdbId,
    String? imdbId,
    int? anilistId,
    String? title,
    required int season,
    required int episode,
    int? duration,
  }) async {
    expect(title, 'Frieren');
    asked.add((anilistId, episode));
    return [SkipSegment(startTime: 30, endTime: 90, type: SkipType.intro)];
  }

  @override
  Future<List<SkipSegment>> getFilmSkipSegments({
    required int anilistId,
    required String title,
    int? duration,
  }) async {
    expect(title, 'Frieren');
    length = duration;
    asked.add((anilistId, null));
    return [SkipSegment(startTime: 30, endTime: 90, type: SkipType.intro)];
  }
}

/// IntroDB, which notes what it is asked about and knows [segments].
class _IntroDb extends Fake implements IntroDbService {
  _IntroDb([this.segments = const []]);

  final List<SkipSegment> segments;
  final List<(String?, int, int)> calls = [];
  int get asked => calls.length;

  @override
  Future<List<SkipSegment>> getSkipSegments({
    int? tmdbId,
    String? imdbId,
    int? anilistId,
    required int season,
    required int episode,
    int? duration,
  }) async {
    calls.add((imdbId, season, episode));
    return segments;
  }
}

/// What each installed extension said of itself, by its id.
class _Installed extends Fake implements ExtensionPluginStore {
  _Installed(this.said);

  final Map<String, Object> said;

  @override
  Future<String?> details(ExtensionId id) async => switch (said[id.id]) {
    null => null,
    final said => jsonEncode(said),
  };
}

/// Looks up [id] for every title.
class _Lookup extends FakeWatchTracker {
  _Lookup(this.id);

  final String? id;
  int asked = 0;

  @override
  Future<String?> lookUpAniListId(MultimediaItem item, Episode? episode) async {
    asked++;
    return id;
  }
}

StremioAddon _addon(String url, {bool isAdult = false}) => StremioAddon(
  id: ExtensionIds.stremio(url),
  manifestUrl: url,
  manifest: StremioManifest.parse({
    'id': 'org.example',
    'name': 'Example',
    'version': '1.0.0',
    'resources': ['stream'],
    'types': ['series'],
    'catalogs': const <Object>[],
    if (isAdult) 'behaviorHints': {'adult': true},
  }),
);

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 8192,
);

void main() {
  SkipSegment seg(double start, double end, [SkipType type = SkipType.intro]) =>
      SkipSegment(startTime: start, endTime: end, type: type);

  group('AnimeSkip is asked', () {
    late _IntroDb introDb;
    late _AnimeSkip service;

    Future<(List<(int?, int?)>, int)> fetch({
      Map<String, String>? own,
      String? lookedUp = '154587',
      bool on = true,
      MultimediaContentType type = MultimediaContentType.series,
      int? number = 4,
      String url = 'tmdb:tv:209867',
      bool isAdult = false,
      int? minutes,
      Future<bool?> Function()? says,
    }) async {
      service = _AnimeSkip();
      final lookup = _Lookup(lookedUp);
      introDb = _IntroDb();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(
            MemoryPreferences({
              'animeskip_integration_enabled': on,
              'introdb_integration_enabled': true,
            }),
          ),
          introDbServiceProvider.overrideWithValue(introDb),
          animeSkipServiceProvider.overrideWithValue(service),
          watchTrackerProvider.overrideWithValue(lookup),
          adultCheckProvider.overrideWithValue(
            (_) => (says ?? () async => false)(),
          ),
          searchableProvidersProvider.overrideWith(
            (ref) => Stream.value(const SearchableProviders([])),
          ),
        ],
      );
      addTearDown(container.dispose);
      final found = await fetchSkipSegments(
        read: container.read,
        item: MultimediaItem(
          title: 'Frieren',
          url: url,
          posterUrl: '',
          contentType: type,
          tmdbId: 209867,
          imdbId: 'tt22248376',
          syncData: own,
          isAdult: isAdult,
          duration: minutes,
          provider: 'dev.example.alpha',
        ),
        episode: number == null
            ? null
            : Episode(name: 'E$number', url: 'e', season: 1, episode: number),
      );
      expect(found, hasLength(service.asked.length));
      return (service.asked, lookup.asked);
    }

    test(
      'by the id that the title brings, which nobody has to look up',
      () async {
        final (asked, lookups) = await fetch(own: {'anilistId': '7'});
        expect(asked, [(7, 4)]);
        expect(lookups, 0);
      },
    );

    test(
      'by a looked-up one for a title of the history, which has none',
      () async {
        final (asked, lookups) = await fetch();
        expect(asked, [(154587, 4)]);
        expect(lookups, 1);
      },
    );

    test('for a film only by the id that it brings, and nobody else is asked '
        'about one', () async {
      Future<(List<(int?, int?)>, int)> film({
        Map<String, String>? own,
        bool on = true,
        MultimediaContentType type = MultimediaContentType.movie,
      }) => fetch(own: own, on: on, type: type, number: null);

      expect((await film(own: {'anilistId': '7'})).$1, [(7, null)]);
      expect(introDb.asked, 0);
      for (final none in [
        await film(),
        await film(own: {'anilistId': '7'}, on: false),
        for (final type in [
          MultimediaContentType.livestream,
          MultimediaContentType.other,
          MultimediaContentType.series,
        ])
          await film(own: {'anilistId': '7'}, type: type),
      ]) {
        expect(none.$1, isEmpty);
        expect(none.$2, 0, reason: 'nobody was asked for an id');
        expect(introDb.asked, 0);
      }
    });

    test('for a film with the length that its page says', () async {
      const own = {'anilistId': '7'};
      const film = MultimediaContentType.movie;
      await fetch(own: own, type: film, number: null, minutes: 117);
      expect(service.length, 117 * 60);
      await fetch(own: own, type: film, number: null);
      expect(service.length, isNull);
    });

    test('for no film that is for adults, or may be: one of an extension that '
        'has not said that it brings none', () async {
      Future<List<(int?, int?)>> film({
        bool isAdult = false,
        Future<bool?> Function()? says,
      }) async => (await fetch(
        own: {'anilistId': '7'},
        type: MultimediaContentType.movie,
        number: null,
        url: 'https://films.example/1',
        isAdult: isAdult,
        says: says,
      )).$1;

      expect(await film(), [(7, null)]);
      expect(await film(isAdult: true), isEmpty);
      expect(await film(says: () async => true), isEmpty);
      expect(await film(says: () async => null), isEmpty);
      expect(await film(says: () async => throw StateError('no')), isEmpty);
    });

    test('not where nothing is found, and not while it is off', () async {
      expect((await fetch(lookedUp: null)).$1, isEmpty);
      expect(introDb.asked, 1);
      final (asked, lookups) = await fetch(on: false);
      expect(asked, isEmpty);
      expect(lookups, 0);
    });
  });

  group('IntroDB is asked', () {
    final intro = seg(30, 90);
    late _IntroDb introDb;

    /// What it is asked about as [episode] of [item] plays, where somebody has
    /// switched it on, or with [stored]. [installed] are the extensions with what they said of
    /// themselves, and [addons] those of Stremio.
    Future<List<(String?, int, int)>> asked(
      MultimediaItem item,
      Episode? episode, {
      Map<String, Object> stored = const {'introdb_integration_enabled': true},
      Map<String, Object> installed = const {},
      List<StremioAddon> addons = const [],
    }) async {
      introDb = _IntroDb([intro]);
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(MemoryPreferences({...stored})),
          introDbServiceProvider.overrideWithValue(introDb),
          animeSkipServiceProvider.overrideWithValue(_AnimeSkip()),
          watchTrackerProvider.overrideWithValue(_Lookup('7')),
          extensionPluginStoreProvider.overrideWithValue(_Installed(installed)),
          deviceFactsProvider.overrideWithValue(_phone),
          cloudStreamRuntimeProvider.overrideWith(testCloudStreamRuntime),
          stremioRuntimeProvider.overrideWith((ref) {
            final runtime = StremioRuntime(
              scheduler: ref.read(extensionSchedulerProvider),
              http: FakeExtensionHttp(),
              clearance: const AppClearanceAccess(),
              ramClass: _phone.ramClass,
            )..setAddons(addons);
            ref.onDispose(() => unawaited(runtime.close()));
            return runtime;
          }),
          searchableProvidersProvider.overrideWith(
            (ref) => Stream.value(const SearchableProviders([])),
          ),
        ],
      );
      addTearDown(container.dispose);
      final found = await fetchSkipSegments(
        read: container.read,
        item: item,
        episode: episode,
      );
      expect(found, hasLength(introDb.asked));
      return introDb.calls;
    }

    Episode episode({int season = 2, int number = 4}) =>
        Episode(name: 'E', url: 'e', season: season, episode: number);

    MultimediaItem title({
      String name = 'Hollow Peak',
      String? imdbId = 'tt1234567',
      MultimediaContentType type = MultimediaContentType.series,
      List<Episode>? episodes,
      String url = 'tmdb:tv:209867',
      String? source = kTmdbItemSource,
      String? provider,
      String? addonUrl,
      bool isAdult = false,
    }) => MultimediaItem(
      title: name,
      url: url,
      posterUrl: '',
      contentType: type,
      imdbId: imdbId,
      episodes: episodes,
      source: source,
      provider: provider,
      addonUrl: addonUrl,
      addonType: addonUrl == null ? null : 'series',
      isAdult: isAdult,
    );

    test('about an episode, by the numbers of its series, where somebody has '
        'switched it on', () async {
      const theirs = [('tt1234567', 2, 4)];
      expect(await asked(title(), episode()), theirs);
      expect(
        await asked(title(type: MultimediaContentType.anime), episode()),
        theirs,
      );
      expect(await asked(title(), episode(), stored: const {}), isEmpty);
    });

    test('about none without an IMDb id', () async {
      for (final id in [null, '', ' ', '0', 'tt0', 'tt12', '209867', 'x']) {
        expect(
          await asked(title(imdbId: id), episode()),
          isEmpty,
          reason: '$id',
        );
      }
    });

    test('about no film, no channel and nothing else', () async {
      const film = MultimediaContentType.movie;
      final only = episode(season: 1, number: 1);
      expect(await asked(title(type: film), null), isEmpty);
      // Some extensions hand a film over as a show of one episode.
      expect(await asked(title(type: film, episodes: [only]), only), isEmpty);
      const channel = MultimediaContentType.livestream;
      expect(await asked(title(type: channel), episode()), isEmpty);
      expect(await asked(title(type: channel), null), isEmpty);
      // One that lists several is a series that its extension gave no kind.
      expect(
        await asked(
          title(type: film, episodes: [only, episode(season: 1, number: 2)]),
          only,
        ),
        [('tt1234567', 1, 1)],
      );
      // And one that lists itself twice is a film in two copies.
      expect(
        await asked(title(type: film, episodes: [only, only]), only),
        isEmpty,
      );
    });

    test('about no episode without a number and no Special, which would get '
        "another one's intro", () async {
      expect(await asked(title(), episode(number: 0)), isEmpty);
      final placed = Episode(
        name: 'E',
        url: 'e',
        season: 1,
        episode: 4,
        numberIsPlace: true,
      );
      expect(await asked(title(), placed), isEmpty);
      expect(await asked(title(), episode(season: 0)), isEmpty);
      const other = 'https://films.example/1';
      final special = episode(season: 0);
      MultimediaItem listed(List<Episode> episodes) => title(
        url: other,
        source: null,
        provider: 'dev.example.one',
        episodes: episodes,
      );
      const installed = {
        'dev.example.one': {'name': 'One'},
      };
      expect(
        await asked(
          listed([special, episode()]),
          special,
          installed: installed,
        ),
        isEmpty,
      );
      // A list without any seasons is the first one's.
      expect(
        await asked(
          listed([special, episode(season: 0, number: 5)]),
          special,
          installed: installed,
        ),
        [('tt1234567', 1, 4)],
      );
    });

    test("about no episode of a title that is one season of a show and counts from 1 "
        'again', () async {
      Future<List<(String?, int, int)>> of(
        String name, {
        int season = 1,
        String url = 'tt1234567',
      }) => asked(
        title(
          name: name,
          url: url,
          source: kStremioItemSource,
          addonUrl: StremioBuiltIns.cinemetaUrl,
        ),
        episode(season: season),
      );

      expect(await of('Hollow Peak'), [('tt1234567', 1, 4)]);
      expect(await of('Hollow Peak Season 1'), [('tt1234567', 1, 4)]);
      expect(await of('Hollow Peak Season 3', season: 3), [
        ('tt1234567', 3, 4),
      ]);
      expect(await of('Hollow Peak Season 3'), isEmpty);
      expect(await of('Hollow Peak Season 3 Part 2', season: 3), isEmpty);
      expect(await of('Hollow Peak: The Final Season'), isEmpty);
      // Such a site has each season as a title of its own, whatever its name.
      expect(await of('Hollow Peak: Echoes', url: 'kitsu:46474'), isEmpty);
      expect(await of('Hollow Peak', url: 'tmdb:209867', season: 2), [
        ('tt1234567', 2, 4),
      ]);
      // TMDB counts as the show does, whatever the name says.
      expect(await asked(title(name: 'Hollow Peak Part 2'), episode()), [
        ('tt1234567', 2, 4),
      ]);
    });

    // Which kinds of title the rule for adults lets through: all, but for those that
    // say so, and those of which nobody can tell any more.
    test("about each kind of title that isn't for adults", () async {
      const page = 'https://shows.example/1';
      const addonUrl = 'https://addon.example/manifest.json';
      MultimediaItem of(String provider) =>
          title(url: page, source: null, provider: provider);
      final stremio = title(
        url: 'tt1234567',
        source: kStremioItemSource,
        addonUrl: addonUrl,
      );
      final cloudStream = CloudStreamProviderId.format(
        const ExtensionId(ExtensionSystem.cloudstream, 'repo-one/Shows'),
        'Shows',
      );
      const nothingSaid = {'name': 'One', 'version': 1};

      for (final (kind, item, installed, addons, isAsked)
          in <
            (
              String,
              MultimediaItem,
              Map<String, Object>,
              List<StremioAddon>,
              bool,
            )
          >[
            ('of TMDB', title(), {}, [], true),
            ('of TMDB, for adults', title(isAdult: true), {}, [], false),
            (
              'of a SkyStream extension that says nothing',
              of('dev.example.one'),
              {'dev.example.one': nothingSaid},
              [],
              true,
            ),
            (
              'of one for adults',
              of('dev.example.one'),
              {
                'dev.example.one': {
                  'categories': ['Series', 'NSFW'],
                },
              },
              [],
              false,
            ),
            (
              'of a CloudStream extension that says nothing',
              of(cloudStream),
              {'repo-one/Shows': nothingSaid},
              [],
              true,
            ),
            (
              'of one for adults',
              of(cloudStream),
              {
                'repo-one/Shows': {
                  'tvTypes': ['NSFW'],
                },
              },
              [],
              false,
            ),
            (
              'of an extension that was removed',
              of('dev.example.one'),
              {},
              [],
              false,
            ),
            ('of an add-on', stremio, {}, [_addon(addonUrl)], true),
            (
              "of Stremio's own",
              title(
                url: 'tt1234567',
                source: kStremioItemSource,
                addonUrl: StremioBuiltIns.cinemetaUrl,
              ),
              {},
              [],
              true,
            ),
            (
              'of an add-on beside one for adults',
              stremio,
              {},
              [
                _addon(addonUrl),
                _addon('https://other.example/manifest.json', isAdult: true),
              ],
              false,
            ),
            ('of an add-on that was removed', stremio, {}, [], false),
            (
              'a file of the device',
              title(url: '/films/1.mkv', source: null, provider: 'Local'),
              {},
              [],
              false,
            ),
          ]) {
        expect(
          await asked(item, episode(), installed: installed, addons: addons),
          isAsked ? hasLength(1) : isEmpty,
          reason: kind,
        );
      }
    });

    test(
      'neither is AnimeSkip told of an episode for adults, nor anybody asked '
      'for its id',
      () async {
        const both = {'animeskip_integration_enabled': true};
        final item = MultimediaItem(
          title: 'Frieren',
          url: 'tmdb:tv:209867',
          posterUrl: '',
          contentType: MultimediaContentType.anime,
          source: kTmdbItemSource,
          isAdult: true,
        );
        final animeSkip = _AnimeSkip();
        final lookup = _Lookup('7');
        final container = ProviderContainer(
          overrides: [
            preferencesProvider.overrideWithValue(MemoryPreferences({...both})),
            animeSkipServiceProvider.overrideWithValue(animeSkip),
            watchTrackerProvider.overrideWithValue(lookup),
            adultCheckProvider.overrideWithValue((_) async => false),
            searchableProvidersProvider.overrideWith(
              (ref) => Stream.value(const SearchableProviders([])),
            ),
          ],
        );
        addTearDown(container.dispose);
        expect(
          await fetchSkipSegments(
            read: container.read,
            item: item,
            episode: episode(),
          ),
          isEmpty,
        );
        expect(animeSkip.asked, isEmpty);
        expect(lookup.asked, 0);
      },
    );
  });

  group('segmentAt', () {
    final segments = <SkipSegment>[
      seg(30, 90),
      seg(1200, 1260, SkipType.outro),
    ];

    test('finds the segment containing the position', () {
      expect(
        segmentAt(segments, const Duration(seconds: 45))?.type,
        SkipType.intro,
      );
      expect(
        segmentAt(segments, const Duration(seconds: 1230))?.type,
        SkipType.outro,
      );
    });

    test('is null between segments', () {
      expect(segmentAt(segments, const Duration(seconds: 600)), isNull);
    });

    // Half-open: start is inside, end is not, so the button disappears exactly
    // when the seek would become a no-op.
    test('includes the start instant and excludes the end instant', () {
      expect(segmentAt(segments, const Duration(seconds: 30)), isNotNull);
      expect(segmentAt(segments, const Duration(seconds: 90)), isNull);
      expect(segmentAt(segments, const Duration(seconds: 89)), isNotNull);
    });

    test('handles sub-second positions', () {
      expect(segmentAt(segments, const Duration(milliseconds: 29999)), isNull);
      expect(
        segmentAt(segments, const Duration(milliseconds: 30001)),
        isNotNull,
      );
    });

    test('an empty list never matches', () {
      expect(
        segmentAt(const <SkipSegment>[], const Duration(seconds: 45)),
        isNull,
      );
    });
  });
}
