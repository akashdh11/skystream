// Plan 3F, Task 3F-4 (Rulings 3F-3 and 3F-4; Review Focus 2): the grid of an
// AniList section, as an Anime row's View all opens it. gridSourceProvider
// gives an AniListSectionGrid an AniListSectionGridSource:
// - page n asks AniList's page n + 1 of the section, with the target's genre,
//   year and least score; its items are aniListBrowseItemOf's in the target's
//   title language, English when it names none or one AniList has not, and
//   more is AniList's hasNextPage (R3-49);
// - its title is the target's name, else the row's title in the app's
//   language as it is read; two caption lines, no subtitle, no filter;
// - a section that names no AniListSection has UnavailableGridSource;
// - AniListOffline gives GridFetchFailed(offline), a not-found
//   GridUnavailable, as TMDB's does, and any other failure, AniListRateLimited
//   among them, GridFetchFailed(other);
// - a page asked under a scope that is cancelled while it waits AniList's
//   queue throws MetadataCancelled, and is never sent (Task 3F-4's fix round
//   1; Ruling 3F-49, M2);
// - it reads AniList's client at each call: a page asked after the client is
//   built again lands, through the new one (Task 3F-4's fix round 1; Ruling
//   3F-49, M1);
// - under the grid page's controller, a page 2 that fails keeps page 1, with
//   Retry (R3-49).
//
// Every case runs over AniList's stand-in on the loopback, with 120 anime
// whose quarters run back from 15 November 2026, through the app's own
// providers (metadataContainer), under test(): with a binding for the
// memory-pressure bus, its sockets held to the loopback, talker's history
// emptied before and after, and debugPrint silenced. AniList's client sends
// 2 s apart, so a case that asks one client twice takes 2 s; and a 429 holds
// its queue for its Retry-After, so it comes last in its case. Every title,
// address and figure is the stand-in's, made up.
import 'dart:convert' show jsonDecode;
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AniListSectionGrid, AniListTitle, MultimediaContentType;
import 'package:sky_data/sky_data.dart' show AniListSection, MetadataCancelled;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart' show AniListStandIn, StandInRequest;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/l10n/app_locale.dart'
    show AppLocale, appLocaleProvider;
import 'package:skystream/common/metadata/anilist_section_grid_source.dart';
import 'package:skystream/common/metadata/explore_row_titles.dart'
    show exploreAnimeRowTitleOf;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';

/// The app's language, which [moveTo] moves while the app runs, as Settings
/// would.
final class _AppLocale extends AppLocale {
  _AppLocale(this._first);

  final Locale _first;

  @override
  Locale build() => _first;

  /// Moves the app to [locale].
  void moveTo(Locale locale) => state = locale;
}

/// The grid's page [page], counted from 0, under [scope], as the grid page
/// asks it: after the 20 items of each page before it.
GridRequest _page(int page, {CallScope? scope}) => GridRequest(
  page: page,
  loaded: page * 20,
  filter: null,
  scope: scope ?? CallScope(),
);

/// What [future] failed with, or null when it gave a value.
Future<Object?> _failureOf(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (failure) {
    return failure;
  }
  return null;
}

/// A [GridFetchFailed] for [reason].
Matcher _fetchFailed(FailureReason reason) => isA<GridFetchFailed>().having(
  (failure) => failure.reason,
  'reason',
  reason,
);

/// The variables [request] sent AniList: its body's `variables`.
Map<String, Object?> _variablesOf(StandInRequest request) =>
    (jsonDecode(request.body!) as Map<String, Object?>)['variables']!
        as Map<String, Object?>;

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// The ids of the stand-in's Action titles of 2026 scored above 50, as
/// trending orders them, the newest quarter first, then the highest score:
/// 21 titles, the first 20 of which are page 1.
const _trendingAction2026 = [
  65, 4, 34, 99, 39, 104, 69, 40, 5, 70, //
  9, 74, 10, 75, 105, 15, 80, 45, 110, 14, //
  79,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AniListStandIn aniList;
  late RecordingClearanceHook hook;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    // flutter_test answers every HttpClient's request with a 400 once its
    // binding is up: the client gets real sockets, the loopback's alone.
    holdSocketsToLoopback();
    aniList = await AniListStandIn.start(now: DateTime(2026, 11, 15));
    addTearDown(aniList.close);
    hook = RecordingClearanceHook();
  });

  /// The app's providers over [aniList], in [locale] unless [language] is
  /// given to move it.
  ProviderContainer app({
    Locale locale = const Locale('en'),
    _AppLocale? language,
  }) => metadataContainer(
    aniList: aniList,
    hook: hook,
    overrides: [
      appLocaleProvider.overrideWith(() => language ?? _AppLocale(locale)),
    ],
  );

  /// [target]'s source, as gridSourceProvider gives it to the grid page:
  /// listened to for the rest of the test.
  GridSource sourceOf(ProviderContainer container, AniListSectionGrid target) =>
      container.listen(gridSourceProvider(target), (_, _) {}).read();

  test("page 0 asks the section's page 1 with the target's genre, year and "
      'minScore, gives its items in the title language, and more while '
      'hasNextPage', () async {
    final container = app();
    AniListSectionGrid trending(String? titleLanguage) => AniListSectionGrid(
      'trending',
      genre: 'Action',
      year: 2026,
      minScore: 50,
      titleLanguage: titleLanguage,
      name: 'Trending right now',
    );
    final source = sourceOf(container, trending('romaji'));
    final first = await source.fetch(_page(0));
    final request = aniList.requests.single;
    expect(request.method, 'POST');
    expect(
      (jsonDecode(request.body!) as Map<String, Object?>)['query'],
      startsWith(r'query Section($page: Int'),
    );
    expect(_variablesOf(request), {
      'page': 1,
      'perPage': 20,
      'sort': ['TRENDING_DESC'],
      'seasonYear': 2026,
      'genre': 'Action',
      'minScore': 50,
    });
    final firstIds = _trendingAction2026.take(20);
    expect(
      [for (final item in first.items) item.title],
      [for (final id in firstIds) 'Sutandoin $id'],
    );
    // Title 65 is a TV series that finished, as aniListBrowseItemOf gives it
    // in romaji; title 4 is a film.
    expect(
      first.items.first,
      BrowseItem(
        title: 'Sutandoin 65',
        target: const AniListTitle(65, name: 'Sutandoin 65'),
        posterUrl: '${aniList.graphQl}cover/65.png',
        backdropUrl: '${aniList.graphQl}banner/65.jpg',
        type: MultimediaContentType.anime,
        year: 2026,
        score: 9.3,
      ),
    );
    expect(first.items[1].type, MultimediaContentType.movie);
    expect(first.more, isTrue);

    // Page 1 of the grid is AniList's page 2: the last title, and no more.
    final second = await source.fetch(_page(1));
    expect(_variablesOf(aniList.requests.last), {
      'page': 2,
      'perPage': 20,
      'sort': ['TRENDING_DESC'],
      'seasonYear': 2026,
      'genre': 'Action',
      'minScore': 50,
    });
    expect([for (final item in second.items) item.title], ['Sutandoin 79']);
    expect(second.more, isFalse);
    expect(aniList.requests, hasLength(2));

    // The same page in each other title language, which AniList's memo
    // answers: English when none is named, or one AniList has not, a title
    // with no English one in romaji; native in Japanese script.
    final english = [
      for (final id in firstIds)
        id % 7 == 0 ? 'Sutandoin $id' : 'Stand-in Anime $id',
    ];
    for (final (titleLanguage, titles) in [
      (null, english),
      ('english', english),
      ('native', [for (final id in firstIds) 'テスト作品$id']),
      ('Romaji', english),
      ('klingon', english),
    ]) {
      final page = await sourceOf(
        container,
        trending(titleLanguage),
      ).fetch(_page(0));
      expect(
        [for (final item in page.items) item.title],
        titles,
        reason: '$titleLanguage',
      );
      expect(
        [for (final item in page.items) item.target],
        [
          for (final (index, id) in firstIds.indexed)
            AniListTitle(id, name: titles[index]),
        ],
        reason: '$titleLanguage',
      );
    }
    expect(aniList.requests, hasLength(2), reason: 'the memo answered');
  });

  test('an unknown section gives UnavailableGridSource', () async {
    final container = app();
    for (final target in const [
      AniListSectionGrid('Trending'),
      AniListSectionGrid('trending '),
      AniListSectionGrid('popular'),
      AniListSectionGrid('popularMovies'),
      AniListSectionGrid('thisSeason', genre: 'Action', year: 2026),
    ]) {
      final source = sourceOf(container, target);
      expect(source, isA<UnavailableGridSource>(), reason: '$target');
      expect(
        await _failureOf(source.fetch(_page(0))),
        isA<GridUnavailable>(),
        reason: '$target',
      );
    }
    // Each section's own name has a source of its own.
    for (final section in AniListSection.values) {
      expect(
        sourceOf(container, AniListSectionGrid(section.name)),
        isA<AniListSectionGridSource>(),
        reason: section.name,
      );
    }
    expect(aniList.requests, isEmpty, reason: 'nothing is asked');
  });

  test("the title is the target's name, else the row's title in the app's "
      'language; two caption lines, no subtitle, no filters', () {
    final language = _AppLocale(const Locale('en'));
    final container = app(language: language);
    final en = lookupAppLocalizations(const Locale('en'));
    final hi = lookupAppLocalizations(const Locale('hi'));

    final named = sourceOf(
      container,
      const AniListSectionGrid('trending', name: 'Hot this week'),
    );
    final unnamed = sourceOf(container, const AniListSectionGrid('trending'));
    expect(named.title, 'Hot this week');
    expect(unnamed.title, exploreAnimeRowTitleOf(AniListSection.trending, en));
    for (final source in [named, unnamed]) {
      expect(source.subtitle, isNull);
      expect(source.filters, isEmpty);
      expect(source.initialFilter, isNull);
      expect(source.captionLines, 2);
    }
    // Each section's own row title.
    for (final section in AniListSection.values) {
      expect(
        sourceOf(container, AniListSectionGrid(section.name)).title,
        exploreAnimeRowTitleOf(section, en),
        reason: section.name,
      );
    }

    // The app's language moves: the same source reads Hindi's title as it
    // is read, and a name stays as given.
    language.moveTo(const Locale('hi'));
    expect(unnamed.title, exploreAnimeRowTitleOf(AniListSection.trending, hi));
    expect(
      unnamed.title,
      isNot(exploreAnimeRowTitleOf(AniListSection.trending, en)),
    );
    expect(named.title, 'Hot this week');
    expect(aniList.requests, isEmpty, reason: 'a header asks nothing');
  });

  test('offline gives GridFetchFailed(offline), and a 429 '
      'GridFetchFailed(other)', () async {
    final container = app();
    final source = sourceOf(container, const AniListSectionGrid('trending'));
    Future<Object?> failure() => _failureOf(source.fetch(_page(0)));

    // An outage: a 500 that asks a longer wait than sky_net's retries take,
    // so none is sent again.
    aniList.failNext(500, headers: const {'retry-after': '30'});
    expect(await failure(), _fetchFailed(FailureReason.offline));
    // An answer the client can't read, AniListUnreadable: another failure.
    aniList.failNext(400);
    expect(await failure(), _fetchFailed(FailureReason.other));
    // AniList asks for fewer requests, longer than sky_net waits:
    // AniListRateLimited. Last, as it holds the queue for its 30 s.
    aniList.failNext(429, headers: const {'retry-after': '30'});
    expect(await failure(), _fetchFailed(FailureReason.other));
    expect(
      [for (final request in aniList.requests) request.status],
      [500, 400, 429],
    );
  });

  test("a not-found gives GridUnavailable, as TMDB's does", () async {
    final container = app();
    final source = sourceOf(container, const AniListSectionGrid('movies'));
    // AniList's 404, AniListNotFound.
    aniList.failNext(404);
    expect(await _failureOf(source.fetch(_page(0))), isA<GridUnavailable>());
    expect([for (final request in aniList.requests) request.status], [404]);
  });

  test('a page under a cancelled scope throws MetadataCancelled and asks '
      'nothing more', () async {
    final container = app();
    final source = sourceOf(container, const AniListSectionGrid('trending'));
    // Page 0 goes at once. Page 1, asked behind it under a scope of its own,
    // waits its turn in AniList's queue, 2 s after page 0's send.
    final first = source.fetch(_page(0));
    final scope = CallScope();
    final second = _failureOf(source.fetch(_page(1, scope: scope)));
    expect((await first).items, hasLength(20));
    expect(aniList.requests, hasLength(1));

    // The page cancels page 1's scope while it waits AniList's gap, as when
    // the page goes: it is cut in the queue, and never sent.
    scope.cancel();
    expect(await second, isA<MetadataCancelled>());
    // A scope cancelled before a page is asked: the same, though AniList's
    // memo holds the page.
    expect(
      await _failureOf(source.fetch(_page(0, scope: CallScope()..cancel()))),
      isA<MetadataCancelled>(),
    );
    expect(aniList.requests, hasLength(1), reason: 'nothing more is asked');
  });

  test(
    'page 1 lands after the client is built again, read at the call',
    () async {
      final container = app();
      final source = sourceOf(container, const AniListSectionGrid('trending'));
      final first = await source.fetch(_page(0));
      expect(first.items, hasLength(20));
      final client = container.read(aniListClientProvider);

      // AniList's client built again, as its provider is when its endpoints or
      // the memory-pressure bus change: the old client's provider is gone, so a
      // source that kept that client would fail its next page.
      container.invalidate(aniListClientProvider);
      expect(container.read(aniListClientProvider), isNot(same(client)));
      final second = await source.fetch(_page(1));
      expect(second.items, hasLength(20));
      expect(
        {for (final item in second.items) item.target},
        isNot(anyElement(isIn({for (final item in first.items) item.target}))),
      );
      expect(second.more, isTrue);
      expect(
        [
          for (final request in aniList.requests)
            (_variablesOf(request)['page'], request.status),
        ],
        [(1, 200), (2, 200)],
      );
    },
  );

  test("page 2's failure keeps page 1 under the grid page's controller, with "
      'Retry (R3-49)', () async {
    final container = app();
    const target = AniListSectionGrid('trending', name: 'Trending right now');
    final controller = gridPageControllerProvider(target, 'route-3f-4-anime');
    final page = container.listen(controller, (_, _) {});
    await _until(() => page.read().phase != GridPhase.loading);
    final one = page.read();
    expect(one.phase, GridPhase.loaded);
    expect(one.items, hasLength(20));
    expect(one.paging, GridPaging.more);

    // Page 2 fails: an outage, a 500 that asks a longer wait than sky_net's
    // retries take.
    aniList.failNext(500, headers: const {'retry-after': '30'});
    container.read(controller.notifier).loadMore();
    await _until(() => page.read().paging != GridPaging.loading);
    final failed = page.read();
    expect(failed.phase, GridPhase.loaded);
    expect(failed.items, one.items, reason: 'page 1 is kept');
    expect(failed.paging, GridPaging.failed);
    expect(failed.reason, FailureReason.offline);

    // Retry asks page 2 again, and it lands after page 1: 120 titles, so
    // more after it.
    container.read(controller.notifier).retry();
    await _until(() => page.read().paging != GridPaging.loading);
    final two = page.read();
    expect(two.phase, GridPhase.loaded);
    expect(two.items, hasLength(40));
    expect(two.items.take(20), one.items);
    expect(two.paging, GridPaging.more);
    expect(
      [
        for (final request in aniList.requests)
          (_variablesOf(request)['page'], request.status),
      ],
      [(1, 200), (2, 500), (2, 200)],
    );
  });
}
