// Plan 3S (Task 3S-9; decisions 23 and 25): the source of the grid of one
// add-on's catalog, found by the add-on's ref alone.
//
// - Its layout: the catalog's title, the add-on's name and icon, the genres
//   the catalog lists.
// - Its pages: asked by how many entries the add-on has sent, those that gave
//   no title too; each title once; an empty page and one with nothing new end
//   the list; a catalog that takes no skip has one page.
// - It waits while the add-on registers, says when it is off or gone, and is
//   made again for its own catalog's change only.
//
// The add-ons, their addresses and the key in them are made up
// (stremio_catalog_fakes.dart).
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/browse/kept_place.dart' show titleIdOf;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;

import '../../support/stremio_catalog_fakes.dart';
import '../home/support/home_fakes.dart' show FakeHostChecks;

/// A catalog that takes `skip`, as [catalogOf] makes one.
Map<String, Object?> _paged(
  String type,
  String id, {
  String? name,
  List<String> genres = const [],
}) => catalogOf(
  type,
  id,
  name: name,
  genres: genres,
  extra: const [
    {'name': 'skip'},
  ],
);

StremioAddon _films({
  String name = 'Films',
  String? logo,
  bool enabled = true,
  List<Map<String, Object?>>? catalogs,
}) => addonAt(
  'films.test',
  name: name,
  logo: logo,
  enabled: enabled,
  catalogs: catalogs ?? [_paged('movie', 'top', name: 'Popular')],
);

final _other = addonAt('other.test', catalogs: [catalogOf('movie', 'top')]);

/// A rig over [addons], the app in the language [locale] gives, else English.
CatalogRig _rig({
  List<StremioAddon> addons = const [],
  bool viewKnown = true,
  Locale Function()? locale,
}) => CatalogRig(
  addons: addons,
  viewKnown: viewKnown,
  overrides: [
    appLocaleProvider.overrideWithBuild(
      (ref, _) => locale?.call() ?? const Locale('en'),
    ),
  ],
);

StremioCatalogGrid _target({
  String type = 'movie',
  String id = 'top',
  String? genre,
  String? name,
}) => StremioCatalogGrid(
  addonRefAt('films.test'),
  type,
  id,
  genre: genre,
  name: name,
);

/// Every source [target]'s grid has in [rig], the first at once: a new one
/// only where the page would start again.
List<GridSource> _follow(CatalogRig rig, [StremioCatalogGrid? target]) =>
    _followIn(rig.container, target);

List<GridSource> _followIn(
  ProviderContainer container, [
  StremioCatalogGrid? target,
]) {
  final sources = <GridSource>[];
  container.listen(
    gridSourceProvider(target ?? _target()),
    (_, next) => sources.add(next),
    fireImmediately: true,
  );
  return sources;
}

/// What the pager asks for page [page], after a list of [before] that took
/// [sent] entries.
GridRequest _ask({
  int page = 0,
  int sent = 0,
  List<BrowseItem> before = const [],
  String? filter,
  CallScope? scope,
  bool background = false,
}) {
  final held = {for (final item in before) titleIdOf(item.target)};
  return GridRequest(
    page: page,
    loaded: before.length,
    filter: filter,
    scope: scope ?? CallScope(),
    background: background,
    sent: sent,
    holds: (title) => held.contains(titleIdOf(title)),
  );
}

/// The ids of [items]' titles.
List<String> _ids(List<BrowseItem> items) => [
  for (final item in items) (item.target as StremioTitle).id,
];

void main() {
  group('its layout', () {
    test('is the title a row would have, the add-on, and what the catalog '
        'lists', () {
      const logo = 'https://films.test/$kMadeUpAddonKey/icon.png';
      final rig = _rig(
        addons: [
          _films(
            name: ' Films ',
            logo: ' $logo ',
            catalogs: [
              _paged(
                'movie',
                'top',
                name: 'Popular',
                genres: ['Drama', ' ', ' Comedy ', 'Drama', ''],
              ),
              catalogOf('series', 'top', name: 'Popular'),
              catalogOf('anime', 'season', name: 'This season'),
            ],
          ),
        ],
      );
      final source = _follow(rig).single;
      expect(source, isA<AddonGridSource>());
      expect(source.title, 'Popular · Movies');
      expect(source.subtitle, 'Films');
      // To a truth value, here and below: a failure prints no key.
      expect((source as AddonGridSource).addonIcon == logo, isTrue);
      expect(
        [for (final filter in source.filters) (filter.id, filter.label)],
        [('Drama', 'Drama'), ('Comedy', 'Comedy')],
      );
      expect(source.initialFilter, isNull);
      expect(source.captionLines, 2);

      final series = _follow(rig, _target(type: 'series')).single;
      expect(series.title, 'Popular · Series');
      expect(series.filters, isEmpty);
      final anime = _follow(rig, _target(type: 'anime', id: 'season')).single;
      expect(anime.title, 'This season');
    });

    test('has no icon for an add-on that names none', () {
      for (final logo in [null, '', '  ']) {
        final source = _follow(_rig(addons: [_films(logo: logo)])).single;
        expect((source as AddonGridSource).addonIcon, isNull, reason: '$logo');
      }
    });

    test("is in the app's language as it is read", () {
      var locale = const Locale('en');
      final rig = _rig(addons: [_films()], locale: () => locale);
      final sources = _follow(rig);
      expect(sources.single.title, 'Popular · Movies');
      locale = const Locale('hi');
      rig.container.invalidate(appLocaleProvider);
      expect(sources.single.title, startsWith('Popular · '));
      expect(sources.single.title, isNot('Popular · Movies'));
    });

    test("opens under the target's genre while the catalog lists it", () {
      final rig = _rig(
        addons: [
          _films(
            catalogs: [
              _paged('movie', 'top', genres: ['Drama', 'Comedy']),
            ],
          ),
        ],
      );
      expect(
        _follow(rig, _target(genre: 'Comedy')).single.initialFilter,
        'Comedy',
      );
      expect(
        _follow(rig, _target(genre: 'Western')).single.initialFilter,
        isNull,
        reason: 'one it no longer lists: All',
      );
    });
  });

  group('its pages', () {
    test('are asked by how many entries the add-on has sent, page 0 as its '
        'row asks it', () async {
      final rig = _rig(
        addons: [
          _films(
            catalogs: [
              _paged('movie', 'top', genres: ['Drama']),
            ],
          ),
        ],
      );
      final source = _follow(rig).single;
      rig.http
        ..give('films.test movie/top', entriesOf(100))
        ..give('films.test movie/top skip=100', entriesOf(20, prefix: 'b'))
        ..give('films.test movie/top skip=120', entriesOf(97, prefix: 'c'))
        ..give('films.test movie/top genre=Drama', entriesOf(7))
        ..give(
          'films.test movie/top genre=Drama&skip=7',
          entriesOf(2, prefix: 'b'),
        );

      final first = await source.fetch(_ask());
      expect((first.items.length, first.sent, first.more), (100, 100, true));
      final second = await source.fetch(
        _ask(page: 1, sent: 100, before: first.items),
      );
      expect((second.items.length, second.sent, second.more), (20, 20, true));
      final third = await source.fetch(
        _ask(page: 2, sent: 120, before: [...first.items, ...second.items]),
      );
      expect((third.items.length, third.sent, third.more), (97, 97, true));

      await source.fetch(_ask(filter: 'Drama'));
      await source.fetch(_ask(page: 1, sent: 7, filter: 'Drama'));
      expect(rig.http.asked, [
        'films.test movie/top',
        'films.test movie/top skip=100',
        'films.test movie/top skip=120',
        'films.test movie/top genre=Drama',
        'films.test movie/top genre=Drama&skip=7',
      ]);
    });

    test("hold each title as the add-on's card, once, and count every entry "
        'sent', () async {
      final rig = _rig(addons: [_films()]);
      final source = _follow(rig).single;
      rig.http.give('films.test movie/top', [
        entryOf('tt1', {
          'releaseInfo': '2021-2024',
          'posterShape': 'landscape',
        }),
        // Nothing to show: the parser drops it.
        {'type': 'movie', 'name': 'No id'},
        entryOf('tt2'),
        entryOf('tt1', {'name': 'The same, called something else'}),
        // Another title of the same id.
        entryOf('tt2', {'type': 'series'}),
      ]);
      final page = await source.fetch(_ask());
      expect(_ids(page.items), ['tt1', 'tt2', 'tt2']);
      expect((page.sent, page.more), (5, true));
      final item = page.items.first;
      expect((item.years, item.landscape), ('2021-2024', true));
      expect((item.target as StremioTitle).addonRef, addonRefAt('films.test'));
    });

    test('leave out the titles the list has, and go on after them', () async {
      final rig = _rig(addons: [_films()]);
      final source = _follow(rig).single;
      rig.http
        ..give('films.test movie/top', entriesOf(3))
        ..give('films.test movie/top skip=3', [
          entryOf('tt3'),
          entryOf('tt4'),
          entryOf('tt1'),
        ]);
      final first = await source.fetch(_ask());
      final second = await source.fetch(
        _ask(page: 1, sent: 3, before: first.items),
      );
      expect(_ids(second.items), ['tt4']);
      expect((second.sent, second.more), (3, true));
    });

    test('end at an empty one, and at one that brings nothing new', () async {
      final rig = _rig(addons: [_films()]);
      final source = _follow(rig).single;
      rig.http
        ..give('films.test movie/top', entriesOf(3))
        // The same page over again: it takes no notice of the skip.
        ..give('films.test movie/top skip=3', entriesOf(3))
        ..give('films.test movie/top skip=6', const []);
      final first = await source.fetch(_ask());
      final again = await source.fetch(
        _ask(page: 1, sent: 3, before: first.items),
      );
      expect((again.items.length, again.more), (0, false));
      final none = await source.fetch(
        _ask(page: 1, sent: 6, before: first.items),
      );
      expect((none.items.length, none.more), (0, false));
    });

    test(
      'are one, with nothing in it, when the first gives no title',
      () async {
        for (final entries in [
          <Map<String, Object?>>[],
          [
            {'type': 'movie', 'name': 'No id'},
          ],
        ]) {
          final rig = _rig(addons: [_films()]);
          rig.http.give('films.test movie/top', entries);
          final page = await _follow(rig).single.fetch(_ask());
          expect(
            (page.items.length, page.sent, page.more),
            (0, entries.length, false),
          );
        }
      },
    );

    test('are one for a catalog that takes no skip, however long', () async {
      final rig = _rig(
        addons: [
          _films(catalogs: [catalogOf('movie', 'top')]),
        ],
      );
      final source = _follow(rig).single;
      rig.http.give('films.test movie/top', entriesOf(100));
      final first = await source.fetch(_ask());
      expect((first.items.length, first.more), (100, false));
      final next = await source.fetch(
        _ask(page: 1, sent: 100, before: first.items),
      );
      expect((next.items.length, next.more), (0, false));
      expect(rig.http.asked, ['films.test movie/top'], reason: 'asked once');
    });

    test('yield to a person while nobody waits for them', () async {
      final rig = _rig(addons: [_films()]);
      final source = _follow(rig).single;
      rig.http
        ..give('films.test movie/top', entriesOf(3))
        ..give('films.test movie/top skip=3', entriesOf(3, prefix: 'b'));
      final scheduler = rig.container.read(extensionSchedulerProvider)..pause();
      final behind = source.fetch(_ask(background: true));
      await source.fetch(_ask(page: 1, sent: 3));
      expect(rig.http.asked, ['films.test movie/top skip=3']);
      scheduler.resume();
      expect((await behind).items, hasLength(3));
    });

    test("end with the page's scope, and fail as the add-on fails", () async {
      final rig = _rig(addons: [_films()]);
      final source = _follow(rig).single;
      rig.http.hold('films.test movie/top');
      final scope = CallScope();
      final page = source.fetch(_ask(scope: scope));
      await pumpEventQueue();
      scope.cancel();
      await expectLater(page, throwsA(isA<ExtensionCancelled>()));
      expect(rig.http.last('films.test movie/top').cancelled, isTrue);

      rig.http.fail('films.test movie/top');
      await expectLater(
        source.fetch(_ask()),
        throwsA(
          isA<ExtensionFailure>().having(
            failureReasonOf,
            'reason',
            FailureReason.offline,
          ),
        ),
      );
    });
  });

  // Plan 3S, Task 3S-16. The add-on is on a subdomain of its site, by which a
  // check is filed and passed.
  test('a page whose add-on waits for a check has the host of that check, on '
      'every page, while a person can pass it', () async {
    final checks = FakeHostChecks();
    final rig = CatalogRig(
      addons: [
        addonAt('addon.site.test', catalogs: [_paged('movie', 'top')]),
        _other,
      ],
      overrides: [
        hostChecksProvider.overrideWithValue(checks),
        appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
      ],
    );
    final source = _follow(
      rig,
      StremioCatalogGrid(addonRefAt('addon.site.test'), 'movie', 'top'),
    ).single;
    HostCheck check(String host, HostCheckState state, int minute, String of) {
      final at = DateTime(2026, 12, 23, 9, minute);
      return HostCheck(
        host: host,
        state: state,
        since: at,
        metAt: at,
        sources: {'stremio:$of'},
      );
    }

    Future<Object> failure(GridRequest request) async {
      try {
        await source.fetch(request);
      } on Object catch (failure) {
        return failure;
      }
      fail('it gave a page');
    }

    rig.http
      ..wantCheck('addon.site.test movie/top')
      ..wantCheck('addon.site.test movie/top skip=2');
    for (final (state, host) in [
      (HostCheckState.needsPerson, 'site.test'),
      (HostCheckState.checking, 'site.test'),
      (HostCheckState.cleared, null),
      (HostCheckState.blocked, null),
    ]) {
      checks.checks
        ..clear()
        ..add(check('site.test', state, 1, 'addon.site.test'))
        ..add(check('other.test', HostCheckState.needsPerson, 2, 'other.test'));
      for (final request in [_ask(), _ask(page: 1, sent: 2)]) {
        final why = '$state, $request';
        final given = await failure(request);
        host == null
            ? expect(given, isA<ExtensionNeedsPerson>(), reason: why)
            : expect((given as GridFetchFailed).host, host, reason: why);
        if (given case GridFetchFailed(:final reason)) {
          expect(reason, FailureReason.needsCheck);
        }
      }
    }
  });

  group('where its add-on stands', () {
    test('it waits while the add-on registers, and asks nothing', () async {
      final rig = _rig(viewKnown: false);
      final target = _target(name: 'Popular · Movies', genre: 'Drama');
      final sources = _follow(rig, target);
      final waiting = sources.single;
      expect(waiting, isNot(isA<UnavailableGridSource>()));
      expect(waiting.title ?? target.name, 'Popular · Movies');
      expect(waiting.filters, isEmpty);
      var answered = false;
      waiting.fetch(_ask()).whenComplete(() => answered = true).ignore();

      // Known now, and still registering: the same wait, so nothing restarts.
      rig.view(pending: ['films.test']);
      await pumpEventQueue();
      expect(sources, hasLength(1));
      expect(answered, isFalse);

      rig.register([_films()]);
      await pumpEventQueue();
      expect(sources, hasLength(2));
      expect(sources.last.title, 'Popular · Movies');
      rig.http.give('films.test movie/top', entriesOf(3));
      expect((await sources.last.fetch(_ask())).items, hasLength(3));
      expect(answered, isFalse);
    });

    test('it says so once the add-on is off or gone, and lists it again when '
        'it is back', () async {
      final rig = _rig(addons: [_films(), _other]);
      final sources = _follow(rig);
      rig.register([_films(enabled: false), _other]);
      await pumpEventQueue();
      expect(sources.last, isA<AddonGoneGridSource>());
      expect(() => sources.last.fetch(_ask()), throwsA(isA<GridUnavailable>()));
      rig.register([_films(), _other]);
      await pumpEventQueue();
      expect(sources.last, isA<AddonGridSource>());
      rig.register([_other]);
      await pumpEventQueue();
      expect(sources.last, isA<AddonGoneGridSource>());
      expect(rig.http.asked, isEmpty);
    });

    test('it says so on a launch that leaves extensions out, and builds no '
        'runtime', () {
      var built = 0;
      final container = ProviderContainer.test(
        overrides: [
          safeStartDecisionProvider.overrideWithValue(
            const SafeStartDecision(skipExtensions: true, failedStarts: 2),
          ),
          stremioRuntimeProvider.overrideWith((ref) {
            built++;
            throw StateError('left out');
          }),
        ],
      );
      expect(_followIn(container).single, isA<AddonGoneGridSource>());
      expect(built, 0);
    });

    test('a catalog the add-on has no more, or keeps for a search, is '
        'unavailable, which is no word of the add-on', () async {
      final rig = _rig(addons: [_films()]);
      final sources = _follow(rig);
      rig.register([
        _films(catalogs: [catalogOf('movie', 'new')]),
      ]);
      await pumpEventQueue();
      expect(sources.last, const UnavailableGridSource());
      expect(sources.last, isNot(isA<AddonGoneGridSource>()));

      const search = {'name': 'search', 'isRequired': true};
      rig.register([
        _films(
          catalogs: [
            catalogOf('movie', 'top', extra: const [search]),
          ],
        ),
      ]);
      await pumpEventQueue();
      expect(sources.last, const UnavailableGridSource());

      // Listed for a search and for browsing: the one its row is of.
      rig.register([
        _films(
          catalogs: [
            catalogOf('movie', 'top', name: 'Found', extra: const [search]),
            catalogOf('movie', 'top', name: 'Popular'),
          ],
        ),
      ]);
      await pumpEventQueue();
      expect(sources.last.title, 'Popular · Movies');
    });

    test('only a change of its own catalog makes it anew', () async {
      final rig = _rig(addons: [_films(), _other]);
      final sources = _follow(rig);
      for (final same in [
        [_films(), _other],
        [_other, _films()],
        [_films()],
        [_films(name: 'Films, renamed')],
        [_films(logo: 'https://img.test/icon.png')],
        [
          _films(
            catalogs: [
              catalogOf('movie', 'new'),
              _paged('movie', 'top', name: 'Popular'),
            ],
          ),
        ],
      ]) {
        rig.register(same);
        await pumpEventQueue();
        expect(sources, hasLength(1));
      }
      rig.register([
        _films(
          catalogs: [
            _paged('movie', 'top', name: 'Popular', genres: ['Drama']),
          ],
        ),
      ]);
      await pumpEventQueue();
      expect(sources, hasLength(2));
      expect(sources.last.filters, hasLength(1));
    });

    test('its grid pages on with it after the add-on has a new name, and asks '
        'none that has just gone', () async {
      final rig = _rig(addons: [_films()]);
      final sources = _follow(rig);
      final source = sources.single;
      rig.http
        ..give('films.test movie/top', entriesOf(3))
        ..give('films.test movie/top skip=3', entriesOf(3, prefix: 'b'));
      await source.fetch(_ask());
      rig.register([_films(name: 'Films, renamed')]);
      await pumpEventQueue();
      expect(sources, hasLength(1), reason: 'built again, and equal');
      final next = await source.fetch(_ask(page: 1, sent: 3));
      expect(next.items, hasLength(3));
      // Before anything has heard of it.
      rig.register([_other]);
      await expectLater(
        source.fetch(_ask(page: 2, sent: 6)),
        throwsA(isA<GridUnavailable>()),
      );
      expect(rig.http.asked, [
        'films.test movie/top',
        'films.test movie/top skip=3',
      ]);
    });
  });

  test('nothing it says of itself holds the address, or the key in it', () {
    final rig = _rig(
      addons: [_films(logo: 'https://films.test/$kMadeUpAddonKey/icon.png')],
    );
    final words = [
      '${_follow(rig).single}',
      '${_follow(_rig(viewKnown: false)).single}',
      '${_follow(_rig()).single}',
    ].join('\n');
    expect(words.contains(addonRefAt('films.test')), isTrue);
    expect(words.contains(kMadeUpAddonKey), isFalse);
    expect(words.contains('films.test'), isFalse);
  });
}
