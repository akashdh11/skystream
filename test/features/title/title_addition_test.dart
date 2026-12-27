// Plan 4D (4D-R8; Task 4D-7b): what TMDB adds to a Stremio title comes to its page
// in the background, after everything the add-on said, and moves nothing that is
// read or has the focus. What it fills is tmdb_addition_test.dart's.
import 'dart:async' show Completer;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbNoKey, TmdbOffline;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/title_ids.dart';
import 'package:skystream/common/metadata/tmdb_key.dart' show keepTmdbKey;
import 'package:skystream/features/title/application/title_addition.dart'
    show TitleAdded;
import 'package:skystream/features/title/application/title_trailers.dart';
import 'package:skystream/features/title/presentation/title_cast.dart';

import '../../app/support/test_preferences.dart';
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

const _ids = TitleIds(tmdbId: 7, imdbId: 'tt0000001');

/// What TMDB has: eight people with photos, a trailer, a company and where the
/// film stands.
final _added = TmdbAddition(
  facts: const TitleFacts(
    source: TmdbSource(),
    status: 'Released',
    companies: [CompanyFacts('Their Films')],
    trailers: [TitleTrailer('theirs-one1', name: 'Their trailer')],
  ),
  cast: _people(8),
  ids: _ids,
);

List<Actor> _people(int count) => [
  for (var i = 0; i < count; i++)
    Actor(name: 'Person $i', image: 'https://img.test/face-$i.jpg'),
];

/// A film of an add-on with two names for a cast and, unless it [isBare], a
/// trailer of its own.
LoadedTitle _film({
  bool isBare = true,
  bool isAdult = false,
  StremioAddon? listedBy,
}) {
  final meta = StremioMeta(
    id: 'tt0000001',
    type: 'movie',
    name: 'Hollow Peak',
    imdbIdField: 'tt0000001',
    yearField: 2014,
    description: 'A rescue pilot climbs.',
    country: 'India',
    castMembers: const [
      StremioCastMember(name: 'Person 0', character: ''),
      StremioCastMember(name: 'Person 1', character: ''),
    ],
    trailers: isBare
        ? const []
        : const [
            StremioTrailer(key: 'own-trailer', type: 'Trailer', name: 'Own'),
          ],
  );
  return LoadedTitle(
    meta.toMultimediaItem(addonUrl: cinema.manifestUrl, addonName: cinema.name),
    StremioOrigin(
      meta: meta,
      addon: isAdult ? _adultAddon : cinema,
      listedBy: listedBy,
    ),
    facts: stremioFactsOf(meta, addonName: cinema.name),
  );
}

/// The same add-on with [manifest].
StremioAddon _addonOf(StremioManifest manifest) => StremioAddon(
  id: cinema.id,
  manifestUrl: cinema.manifestUrl,
  manifest: manifest,
);

/// One whose manifest says that it is for adults.
final _adultAddon = _addonOf(
  const StremioManifest(behaviorHints: StremioBehaviorHints(adult: true)),
);

/// A provider's film with [people], a trailer or none, and [similar] titles.
LoadedTitle _provided({
  int people = 0,
  bool hasTrailer = false,
  int similar = 0,
}) {
  final title = skyLoaded(title: 'Hollow Peak');
  return LoadedTitle(
    title.item.copyWith(
      cast: _people(people),
      trailers: [
        if (hasTrailer)
          Trailer(url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
      ],
      recommendations: [
        for (var i = 0; i < similar; i++)
          MultimediaItem(
            title: 'Alike $i',
            url: 'https://site.test/alike/$i',
            posterUrl: '',
          ),
      ],
    ),
    title.origin,
  );
}

void main() {
  group('the ask', () {
    late FakeTitleService service;
    late FakeTitleIds ids;

    Future<HeldPage> open(LoadedTitle title, {AdultCheck? adultCheck}) async {
      service = FakeTitleService();
      ids = FakeTitleIds();
      final views = viewStream();
      final page = openPageOf(
        targetOf(title).target,
        service,
        views,
        ids: ids,
        adultCheck: adultCheck,
        more: [
          ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
          preferencesProvider.overrideWithValue(await testPreferences({})),
        ],
      );
      await give(views, viewOf([skyEntry('com.example.plugin')]));
      service.loads.single.answer(title);
      await pumpEventQueue();
      return page;
    }

    TitleAdded of(HeldPage page) => page.container.read(page.key.addition);

    test('goes out once, when the title has loaded, and what comes stays '
        'with the page', () async {
      final page = await open(_film());
      expect(of(page), (addition: null, isDue: true, isRefused: false));
      service.additions.single.answer(_added);
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
      page.cover();
      await pumpEventQueue();
      page.uncover();
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
      expect(service.additions, hasLength(1));
    });

    test("is for a provider's title too, where a part is missing, and nothing "
        'waits for it', () async {
      final page = await open(skyLoaded());
      expect(of(page), (addition: null, isDue: false, isRefused: false));
      service.additions.single.answer(_added);
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
    });

    test(
      "is not for a provider's title that came with every part, nor for one of "
      "TMDB's own",
      () async {
        for (final title in [
          _provided(people: 1, hasTrailer: true, similar: 1),
          LoadedTitle(
            MultimediaItem(title: 'Hollow Peak', url: 'tmdb:7', posterUrl: ''),
            const TmdbOrigin(kind: TmdbKind.movie, id: 7),
          ),
        ]) {
          final page = await open(title);
          expect(service.additions, isEmpty, reason: '${title.origin}');
          expect(of(page), (addition: null, isDue: false, isRefused: false));
        }
        LoadedTitle series(double score) {
          final whole = _provided(people: 1, hasTrailer: true, similar: 1);
          return LoadedTitle(
            whole.item.copyWith(
              contentType: MultimediaContentType.series,
              episodes: [
                for (final (number, rating) in [(1, 8.1), (2, score)])
                  Episode(
                    name: 'Name $number',
                    url: 'https://site.test/$number',
                    season: 1,
                    episode: number,
                    rating: rating,
                  ),
              ],
            ),
            whole.origin,
          );
        }

        await open(series(8.4));
        expect(service.additions, isEmpty, reason: 'its episodes have scores');
        for (final title in [
          series(0),
          _provided(hasTrailer: true, similar: 1),
          _provided(people: 1, similar: 1),
          _provided(people: 1, hasTrailer: true),
        ]) {
          await open(title);
          expect(service.additions, hasLength(1));
        }
      },
    );

    test(
      'is never for a title for adults, or of an extension that brings them, '
      'has not said, or can not be read',
      () async {
        final asked = <ExtensionId>[];
        await open(
          LoadedTitle(
            skyLoaded().item.copyWith(isAdult: true),
            skyLoaded().origin,
          ),
          adultCheck: (plugin) async {
            asked.add(plugin);
            return false;
          },
        );
        expect(service.additions, isEmpty, reason: 'the title says it');
        expect(asked, isEmpty);
        for (final AdultCheck check in [
          (_) async => true,
          (_) async => null,
          (_) async => throw const FormatException('made up'),
        ]) {
          final page = await open(skyLoaded(), adultCheck: check);
          expect(service.additions, isEmpty);
          expect(of(page), (addition: null, isDue: false, isRefused: true));
          page.container.read(page.key.load.notifier).reload();
          await pumpEventQueue();
          expect(of(page).isRefused, isTrue, reason: 'while it loads again');
        }
        for (final (adults, what) in [
          (_film(isAdult: true), 'the add-on says it'),
          (
            _film(listedBy: _adultAddon),
            'the add-on that listed it says it, though another described it',
          ),
          (
            _film(
              listedBy: _addonOf(
                const StremioManifest(
                  types: ['movie'],
                  catalogs: [
                    StremioCatalog(type: 'NSFW', id: 'late', name: 'Late'),
                  ],
                ),
              ),
            ),
            'one of its lists says it',
          ),
        ]) {
          final page = await open(adults);
          expect(service.additions, isEmpty, reason: what);
          expect(ids.asked, isEmpty, reason: what);
          expect(of(page), (addition: null, isDue: false, isRefused: false));
        }
        await open(_film(listedBy: cinema));
        expect(service.additions, hasLength(1));
      },
    );

    test('does not go out once the page has gone, or is covered, while the '
        'extension is still being read', () async {
      for (final isClosed in [true, false]) {
        final said = Completer<bool?>();
        final page = await open(_provided(), adultCheck: (_) => said.future);
        isClosed ? page.close() : page.cover();
        await pumpEventQueue();
        said.complete(false);
        await pumpEventQueue();
        expect(service.additions, isEmpty);
        if (isClosed) continue;
        page.uncover();
        await pumpEventQueue();
        expect(service.additions, hasLength(1));
      }
    });

    test('that fails says nothing and is not sent again', () async {
      for (final failure in const [TmdbNoKey(), TmdbOffline()]) {
        final page = await open(_film());
        service.additions.single.fail(failure);
        // Longer than Riverpod waits before it tries a failed provider again.
        await Future<void>.delayed(const Duration(milliseconds: 600));
        expect(of(page), (addition: null, isDue: false, isRefused: false));
        page.cover();
        await pumpEventQueue();
        page.uncover();
        await pumpEventQueue();
        expect(service.additions, hasLength(1));
      }
    });

    test('goes out again for another TMDB key, once the page is there, where '
        'nothing has come', () async {
      addTearDown(() => TmdbConfig.setUserApiKey(null));
      final page = await open(_film());
      service.additions.single.fail(const TmdbNoKey());
      await pumpEventQueue();
      page.cover();
      await keepTmdbKey(page.container.read, 'fixture-one');
      await pumpEventQueue();
      expect(service.additions, hasLength(1), reason: 'the page is covered');
      page.uncover();
      await pumpEventQueue();
      expect(service.additions, hasLength(2));
      // The page stands: nothing on it waits for this one.
      expect(of(page), (addition: null, isDue: false, isRefused: false));

      // Another while it is out: the answer is to be the last key's.
      await keepTmdbKey(page.container.read, 'fixture-other');
      await pumpEventQueue();
      expect(service.additions[1].scope.isCancelled, isTrue);
      service.additions.last.answer(_added);
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
      expect(service.additions, hasLength(3));

      await keepTmdbKey(page.container.read, 'fixture-one');
      await pumpEventQueue();
      expect(service.additions, hasLength(3), reason: 'it has them');
    });

    test('ends when the page is covered, and goes out again after', () async {
      final page = await open(_film());
      page.cover();
      await pumpEventQueue();
      expect(service.additions.single.scope.isCancelled, isTrue);
      service.additions.single.answer(_added);
      await pumpEventQueue();
      page.uncover();
      await pumpEventQueue();
      expect(of(page), (addition: null, isDue: true, isRefused: false));
      expect(service.additions, hasLength(2));
      service.additions.last.answer(_added);
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
    });

    test('stays while the same title loads again, and where TMDB says nothing '
        'then', () async {
      final page = await open(_film());
      service.additions.single.answer(_added);
      await pumpEventQueue();
      page.container.read(page.key.load.notifier).reload();
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
      service.loads.last.answer(_film());
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
      expect(service.additions, hasLength(2));
      service.additions.last.fail(const TmdbOffline());
      await pumpEventQueue();
      expect(of(page), (addition: _added, isDue: false, isRefused: false));
    });

    test('ends with the page', () async {
      final page = await open(_film());
      page.close();
      await pumpEventQueue();
      expect(service.additions.single.scope.isCancelled, isTrue);
      service.additions.single.answer(_added);
      await pumpEventQueue();
    });

    test("brings the ids, and an anime's own is looked for by them", () async {
      final page = await open(_film());
      TitleIds? found() => page.container.read(page.key.foundIds);
      expect(ids.asked.single.isAnime, isFalse);
      service.additions.single.answer(
        TmdbAddition(facts: _added.facts, ids: _ids, isOneAnimeEntry: true),
      );
      await pumpEventQueue();
      expect(found(), _ids);
      expect(ids.asked, hasLength(2));
      expect(ids.asked.last.isAnime, isTrue);
      expect(ids.asked.last.item.tmdbId, 7);
      ids.asked.last.finds(const TitleIds(aniListId: 9));
      await pumpEventQueue();
      expect(
        found(),
        const TitleIds(tmdbId: 7, imdbId: 'tt0000001', aniListId: 9),
      );
    });

    test('brings trailers where the add-on sent none', () async {
      for (final (isBare, keys) in [
        (true, ['theirs-one1']),
        (false, ['own-trailer']),
      ]) {
        final page = await open(_film(isBare: isBare));
        final trailers = titleTrailersProvider(
          page.key.target,
          page.key.routeKey,
        );
        page.container.listen(trailers, (_, _) {});
        service.additions.single.answer(_added);
        await pumpEventQueue();
        expect([
          for (final trailer in page.container.read(trailers)) trailer.key,
        ], keys);
        expect(service.trailerLoads, isEmpty);
      }
    });
  });

  group('on the page', () {
    Future<OpenPage> open(
      WidgetTester tester, {
      FormFactorPreset? preset,
      Size? window,
      bool isBare = true,
    }) async {
      final page = await openTitle(
        tester,
        _film(isBare: isBare),
        preset: preset,
        window: window,
      );
      await page.land();
      return page;
    }

    Future<void> land(OpenPage page, {TmdbAddition? added}) async {
      page.service.additions.single.answer(added ?? _added);
      await letLand(page.tester);
    }

    testWidgets('photos, a trailer, a company and the status join what the '
        'add-on said, and nothing above them moves', (tester) async {
      final page = await open(tester, window: const Size(390, 2600));
      expect(find.byType(TitleCastLine), findsOneWidget);
      expect(find.text('Their Films'), findsNothing);
      final story = tester.getRect(find.text('A rescue pilot climbs.'));
      final button = tester.getRect(findStop('title-find-streams'));
      final offset = tester.getTopLeft(find.byType(TitleCastLine)).dy;
      await land(page);
      expect(find.byType(TitleCastLine), findsNothing);
      expect(tester.getTopLeft(find.byType(TitleCast)).dy, offset);
      expect(find.text('Person 0'), findsOneWidget);
      expect(find.text('Their trailer'), findsOneWidget);
      expect(find.text('Their Films'), findsOneWidget);
      expect(find.text('Released'), findsOneWidget);
      expect(find.text('India'), findsOneWidget);
      expect(tester.getRect(find.text('A rescue pilot climbs.')), story);
      expect(tester.getRect(findStop('title-find-streams')), button);
    });

    testWidgets("on a TV what has the focus under the cast stays where it is", (
      tester,
    ) async {
      final page = await open(
        tester,
        preset: FormFactorPreset.tv,
        isBare: false,
      );
      const trailer = 'title-trailers.0';
      for (var i = 0; i < 8 && focusedStopId() != trailer; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expectFocus(trailer);
      final before = tester.getRect(findStop(trailer));
      // More than fit in the width: such a cast can be walked.
      await land(
        page,
        added: TmdbAddition(facts: _added.facts, cast: _people(20), ids: _ids),
      );
      expectFocus(trailer);
      expect(tester.getRect(findStop(trailer)), before);
      // The cast is there, one press away.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(focusedStopId(), startsWith('title-cast.'));
    });

    testWidgets('a page that has gone hears nothing of it', (tester) async {
      final page = await open(tester);
      page.isOpen.value = false;
      await tester.pump();
      expect(page.service.additions.single.scope.isCancelled, isTrue);
      await land(page);
      expect(tester.takeException(), isNull);
    });
  });
}
