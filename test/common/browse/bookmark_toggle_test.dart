// Plan 3E (Task 3E-5; Ruling 3E-11; R3-15; 3D's M16(b), 3K's M8): a card's
// bookmark, through the toggle, over a real BookmarkStore on a database in
// memory and a scripted TitleService.
//
// - The key: a Stremio or a TMDB title's is titleKeyOf, at once; a provider
//   title's is its details address, which its load gives, asked under a scope
//   made from the add's; an AniList title's is the TMDB title its
//   checked load opened, and one that opened on AniList's own details is
//   keyed by its address, anilist:<id>, the form v2's rows used (plan 3F,
//   Ruling 3F-51).
// - The row: the card's title, art and type, the loaded item's stamp, the
//   time of the add, and madeFrom, the address the card lists the title by,
//   always; and what opens it from Library (plan 5A, 5A-R17). One that is
//   there already keeps its place (5A-R16).
// - The add answers at once: until the load has told the key the bookmark is
//   under its card's address, and it stays there with a provider that isn't
//   ready, a load that fails or answers nothing, and a scope cancelled
//   meanwhile. Nothing is written, and the add answers false, for a cancelled
//   scope and for no key. A load that throws is logged once, by its type alone
//   (Ruling 3E-42, M3), unless its scope was cancelled.
// - remove, and bookmarkMadeFromProvider, which follows the newest bookmark
//   made from an address.
//
// The scripted TitleService resolves as the app's own does, and each load
// waits until the case answers it (test/features/title/support). Every
// address is synthetic.
import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, Bookmark, BookmarkStore;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionCancelled, ExtensionTimedOut;
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/listing_address.dart';
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as tk show LogLevel, TalkerData;

import '../../features/title/support/title_fakes.dart';

/// The time every add here is made at.
final _now = DateTime.utc(2026, 11, 27, 12);

/// A SkyStream plugin's sub-provider, ready.
final _entry = skyEntry('com.example.plugin', sub: 'sub1');

/// A title of [_entry]'s, at its listing address, as a card lists it: with
/// art, a year and no type.
final _providerItem = BrowseItem(
  title: 'Dune',
  target: ProviderTitle(
    _entry.plugin,
    'https://site.test/listing/dune',
    provider: 'sub1',
    name: 'Dune',
  ),
  posterUrl: 'https://img.test/dune.jpg',
  backdropUrl: 'https://img.test/dune-wide.jpg',
  year: 2021,
);

/// [_providerItem]'s title as its load gives it: at its details address,
/// stamped with its package and sub-provider, a series.
final _providerLoaded = LoadedTitle(
  MultimediaItem(
    title: 'Dune (details)',
    url: 'https://site.test/details/dune',
    posterUrl: 'https://img.test/details.jpg',
    contentType: MultimediaContentType.series,
    provider: 'com.example.plugin::sub1',
  ),
  ProviderOrigin(plugin: _entry.plugin, provider: 'sub1'),
);

/// A Stremio title a catalog lists, a film.
const _stremioItem = BrowseItem(
  title: 'Arrival',
  target: StremioTitle('movie', 'tt2543164', name: 'Arrival'),
  posterUrl: 'https://img.test/arrival.jpg',
  backdropUrl: 'https://img.test/arrival-wide.jpg',
  type: MultimediaContentType.movie,
  year: 2016,
);

/// A TMDB series a listing gives with no type and no art.
const _tmdbItem = BrowseItem(
  title: 'A Series',
  target: TmdbTitle(TmdbKind.tv, 1399, name: 'A Series'),
);

/// An AniList title, typed as AniList's formats type it: an anime, which the
/// format's first guess (tmdbTitleOfAniList) takes for a TMDB series.
const _aniListItem = BrowseItem(
  title: 'An Anime',
  target: AniListTitle(21, name: 'An Anime'),
  posterUrl: 'https://img.test/anime.jpg',
  type: MultimediaContentType.anime,
);

/// [_aniListItem] as its checked load opened it: not the series the format
/// guesses, but the film TMDB's `/find` of ani.zip's IMDb id named, 4242.
final _aniListLinked = LoadedTitle(
  MultimediaItem(
    title: 'An Anime: The Film',
    url: 'tmdb:movie:4242',
    posterUrl: '',
    contentType: MultimediaContentType.movie,
    tmdbId: 4242,
    syncData: const {'anilist': '21'},
    source: 'tmdb',
  ),
  const TmdbOrigin(kind: TmdbKind.movie, id: 4242),
);

/// [_aniListItem] shown from AniList's own details: ani.zip links it to no
/// TMDB title. Its address is the one `aniListItemOf` gives, `anilist:<id>`.
final _aniListUnlinked = LoadedTitle(
  MultimediaItem(title: 'An Anime', url: 'anilist:21', posterUrl: ''),
  const AniListOrigin(id: 21, why: AniListNoSources.notLinked),
);

/// What a case runs over: a real store on a database in memory, closed at
/// the case's end, the scripted service, the view the toggle reads, and the
/// toggle over all three.
final class _Rig {
  _Rig() {
    addTearDown(db.close);
  }

  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );

  late final store = BookmarkStore(db);

  final titles = FakeTitleService();

  /// The searchable-providers view as the toggle reads it: [_entry], ready,
  /// unless a case sets another, or none.
  SearchableProviders? view = viewOf([_entry]);

  late final toggle = AppBookmarkToggle(
    bookmarks: () => store,
    titles: () => titles,
    view: () => view,
  );

  /// Adds [item] made from [madeFrom], at [_now], under [scope] or a scope of
  /// its own; the load it asks, if any, is the case's to answer.
  Future<bool> add(BrowseItem item, String madeFrom, {CallScope? scope}) =>
      withClock(
        Clock.fixed(_now),
        () => toggle.add(item, madeFrom: madeFrom, scope: scope ?? CallScope()),
      );
}

/// Lets the microtasks of an add run: its resolve, its load's ask, and,
/// once a load has an answer, its write.
Future<void> _settle() => pumpEventQueue();

/// The warnings talker has logged since the case began, each record whole.
List<tk.TalkerData> _warnings() => [
  for (final data in talker.history)
    if (data.logLevel == tk.LogLevel.warning) data,
];

void main() {
  test('a Stremio or a TMDB title is added at once under titleKeyOf, made '
      "from the card's address", () async {
    final rig = _Rig();
    expect(
      await rig.add(_stremioItem, 'https://catalog.test/top/tt2543164'),
      isTrue,
    );
    expect(await rig.add(_tmdbItem, 'tmdb:tv:1399'), isTrue);
    // Nothing loaded: the target holds the key.
    expect(rig.titles.loads, isEmpty);
    expect(await rig.store.all(), [
      // Newest first; both at one time, so in key order.
      Bookmark(
        url: 'tmdb:tv:1399',
        title: 'A Series',
        posterUrl: '',
        // No type from the card, and no load to give one.
        contentType: 'other',
        addedAtMs: _now.millisecondsSinceEpoch,
        madeFrom: 'tmdb:tv:1399',
        source: 'tmdb',
      ),
      Bookmark(
        url: 'tt2543164',
        title: 'Arrival',
        posterUrl: 'https://img.test/arrival.jpg',
        bannerUrl: 'https://img.test/arrival-wide.jpg',
        contentType: 'movie',
        addedAtMs: _now.millisecondsSinceEpoch,
        madeFrom: 'https://catalog.test/top/tt2543164',
        source: 'addon',
        addonType: 'movie',
      ),
    ]);
  });

  test('a bookmark keeps what opens its title from Library: here an add-on, '
      'its own type for the title, and which one it is', () async {
    final rig = _Rig();
    const target = StremioTitle(
      'anime.movie',
      'kitsu:7',
      addonRef: '0123456789abcdef',
      name: 'Seven',
    );
    await rig.add(const BrowseItem(title: 'Seven', target: target), 'card');
    final bookmark = (await rig.store.all()).single;
    expect(savedTitleTarget(SavedTitle.ofBookmark(bookmark)), target);
  });

  test('a title that is bookmarked already keeps its place, and the card that '
      'was pressed shows it', () async {
    final rig = _Rig();
    final old = Bookmark(
      url: 'tt2543164',
      title: 'Its name in v2',
      posterUrl: 'https://img.test/v2.jpg',
      contentType: 'movie',
      addedAtMs: 1,
    );
    await rig.store.add(old);
    for (final card in ['card/1', 'card/2']) {
      expect(await rig.add(_stremioItem, card), isTrue);
      final kept = (await rig.store.all()).single;
      expect((kept.title, kept.addedAtMs), (old.title, old.addedAtMs));
      expect(await rig.store.watchMadeFrom(card).first, kept);
    }
  });

  test(
    "a provider title is added at once under its card's address, and goes "
    'under its details address, stamped as its load stamps it, as that lands',
    () async {
      final rig = _Rig();
      final scope = CallScope();
      expect(
        await rig.add(
          _providerItem,
          'https://site.test/listing/dune',
          scope: scope,
        ),
        isTrue,
      );
      final early = (await rig.store.all()).single;
      expect(
        (early.url, early.title, early.posterUrl, early.provider),
        (
          'https://site.test/listing/dune',
          'Dune',
          'https://img.test/dune.jpg',
          'com.example.plugin::sub1',
        ),
      );
      expect(early.madeFrom, 'https://site.test/listing/dune');
      // The load, asked of the ready entry (the service's load of a provider title
      // runs at onScreen).
      final load = rig.titles.loads.single;
      expect(load.target, _providerItem.target);
      expect(load.ready, ResolutionReady(provider: _entry));
      expect(load.scope.isCancelled, isFalse);

      load.answer(_providerLoaded);
      await _settle();
      // Its work is over: the caller's cancel reaches it no more.
      scope.cancel();
      expect(load.scope.isCancelled, isFalse);
      expect(await rig.store.all(), [
        Bookmark(
          url: 'https://site.test/details/dune',
          // The card's title and art; its type, which the card left out, the
          // load's.
          title: 'Dune',
          posterUrl: 'https://img.test/dune.jpg',
          bannerUrl: 'https://img.test/dune-wide.jpg',
          contentType: 'series',
          provider: 'com.example.plugin::sub1',
          addedAtMs: _now.millisecondsSinceEpoch,
          madeFrom: 'https://site.test/listing/dune',
        ),
      ]);
    },
  );

  test(
    "an AniList title is added under its checked load's TMDB key, and under "
    "its address, anilist:<id>, when shown from AniList's own details",
    () async {
      final rig = _Rig()..view = viewOf(const []);
      var added = rig.add(_aniListItem, 'anilist:21');
      await _settle();
      expect(rig.titles.loads.single.target, _aniListItem.target);
      expect(rig.titles.loads.single.ready, const ResolutionReady());
      expect(await added, isTrue);
      expect((await rig.store.all()).single.url, 'anilist:21');
      rig.titles.loads.single.answer(_aniListLinked);
      await _settle();
      // The film the check opened, never the series the format guesses.
      expect(await rig.store.all(), [
        Bookmark(
          url: 'tmdb:movie:4242',
          title: 'An Anime',
          posterUrl: 'https://img.test/anime.jpg',
          contentType: 'anime',
          addedAtMs: _now.millisecondsSinceEpoch,
          madeFrom: 'anilist:21',
          source: 'tmdb',
        ),
      ]);

      // Shown from AniList's own details, it has no TMDB key: it is added
      // under its address, anilist:<id>, the form v2's rows used, since
      // nothing plays it (plan 3F, Ruling 3F-51), with the card's title, art
      // and type, made from the card's address.
      added = rig.add(_aniListItem, 'anilist:21');
      await _settle();
      rig.titles.loads.last.answer(_aniListUnlinked);
      expect(await added, isTrue);
      await _settle();
      expect(await rig.store.all(), [
        // Both added at one time, so in URL order.
        Bookmark(
          url: 'anilist:21',
          title: 'An Anime',
          posterUrl: 'https://img.test/anime.jpg',
          contentType: 'anime',
          addedAtMs: _now.millisecondsSinceEpoch,
          madeFrom: 'anilist:21',
          source: 'anilist',
        ),
        Bookmark(
          url: 'tmdb:movie:4242',
          title: 'An Anime',
          posterUrl: 'https://img.test/anime.jpg',
          contentType: 'anime',
          addedAtMs: _now.millisecondsSinceEpoch,
          madeFrom: 'anilist:21',
          source: 'tmdb',
        ),
      ]);
    },
  );

  test(
    "an AniList title met by TMDB's 403 is added under its address",
    () async {
      // TMDB unreachable (plan 3F, Ruling 3F-35): the load shows the title from
      // AniList's own details, so it is added under its address, anilist:<id>,
      // as every title shown from them is (Ruling 3F-51).
      final rig = _Rig()..view = viewOf(const []);
      final added = rig.add(_aniListItem, 'anilist:21');
      await _settle();
      expect(rig.titles.loads.single.target, _aniListItem.target);
      rig.titles.loads.single.answer(
        LoadedTitle(
          _aniListUnlinked.item,
          const AniListOrigin(id: 21, why: AniListNoSources.tmdbUnreachable),
        ),
      );
      expect(await added, isTrue);
      await _settle();
      expect(await rig.store.all(), [
        Bookmark(
          url: 'anilist:21',
          title: 'An Anime',
          posterUrl: 'https://img.test/anime.jpg',
          contentType: 'anime',
          addedAtMs: _now.millisecondsSinceEpoch,
          madeFrom: 'anilist:21',
          source: 'anilist',
        ),
      ]);
    },
  );

  // The site is slow or gone, or the person has gone on to Library: what they
  // bookmarked is there.
  test("with a provider that isn't ready, a load that fails, or a scope "
      "cancelled meanwhile it stays under its card's address", () async {
    // Its failed load logs a line (Ruling 3E-42, M3), which its own case
    // reads: talker's printing is kept out of the run (Ruling 3E-44, M1).
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = originalDebugPrint);
    final rig = _Rig();
    const listing = 'https://site.test/listing/dune';
    Future<void> isThere(String why) async {
      await _settle();
      expect((await rig.store.all()).map((b) => b.url), [listing], reason: why);
      await rig.store.remove(listing);
    }

    // Not ready: pending, failed, missing from the view, no view yet, and
    // a launch with extensions off. Nothing is loaded.
    for (final (name, view) in <(String, SearchableProviders?)>[
      (
        'pending',
        viewOf([
          skyEntry(
            'com.example.plugin',
            sub: 'sub1',
            state: SearchableState.pending,
          ),
        ]),
      ),
      (
        'failed',
        viewOf([
          skyEntry(
            'com.example.plugin',
            sub: 'sub1',
            state: SearchableState.failed,
          ),
        ]),
      ),
      ('missing', viewOf([skyEntry('com.example.other')])),
      ('no view', null),
      ('safe start', const SearchableProviders([], safeStart: true)),
    ]) {
      rig.view = view;
      expect(await rig.add(_providerItem, listing), isTrue, reason: name);
      expect(rig.titles.loads, isEmpty, reason: name);
      await isThere(name);
    }
    rig.view = viewOf([_entry]);

    // A load that fails, and one that answers nothing.
    for (final (name, end) in <(String, void Function(FakeTitleLoad))>[
      (
        'fails',
        (load) => load.fail(
          ExtensionTimedOut(_entry.plugin, const Duration(seconds: 15)),
        ),
      ),
      ('answers nothing', (load) => load.answer(null)),
    ]) {
      expect(await rig.add(_providerItem, listing), isTrue, reason: name);
      end(rig.titles.loads.last);
      await isThere(name);
    }
    final asked = rig.titles.loads.length;

    // A scope cancelled before the add asks nothing and writes nothing,
    // whatever the kind.
    for (final item in [_providerItem, _stremioItem, _tmdbItem]) {
      expect(
        await rig.add(
          item,
          'https://site.test/a',
          scope: CallScope()..cancel(),
        ),
        isFalse,
      );
    }
    expect(rig.titles.loads, hasLength(asked));
    expect(await rig.store.all(), isEmpty);

    // A scope cancelled while the load runs: its answer changes nothing.
    final scope = CallScope();
    expect(await rig.add(_providerItem, listing, scope: scope), isTrue);
    scope.cancel();
    expect(rig.titles.loads.last.scope.isCancelled, isTrue);
    rig.titles.loads.last.answer(_providerLoaded);
    await isThere('cancelled');

    // Taken out while the load runs: nothing comes back.
    expect(await rig.add(_providerItem, listing), isTrue);
    await rig.toggle.remove((await rig.store.all()).single);
    rig.titles.loads.last.answer(_providerLoaded);
    await _settle();
    expect(await rig.store.all(), isEmpty);

    // No key: a TMDB id no key holds.
    expect(
      await rig.add(
        const BrowseItem(
          title: 'Nothing',
          target: TmdbTitle(TmdbKind.movie, 0),
        ),
        'tmdb:movie:0',
      ),
      isFalse,
    );
    expect(await rig.store.all(), isEmpty);
  });

  test('a load that throws is logged once, by the title\'s kind and the '
      "failure's type alone; a load no longer wanted, or one that answers "
      'nothing, logs nothing (Ruling 3E-42, M3)', () async {
    // Talker prints outside a release build: the printing is kept out of
    // the run, and the case reads talker's history.
    talker.cleanHistory();
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = originalDebugPrint);
    final rig = _Rig();
    await rig.add(_providerItem, 'https://site.test/listing/dune');
    rig.titles.loads.last.fail(
      ExtensionTimedOut(_entry.plugin, const Duration(seconds: 15)),
    );
    await _settle();
    final logged = _warnings();
    expect(logged, hasLength(1));
    final line = logged.single.message ?? '';
    expect(line, contains('ProviderTitle'));
    expect(line, contains('ExtensionTimedOut'));
    for (final kept in [
      'https://site.test/listing/dune',
      'site.test',
      'Dune',
      'com.example.plugin',
      'sub1',
    ]) {
      expect(line, isNot(contains(kept)), reason: kept);
    }
    expect(logged.single.exception, isNull, reason: 'no exception handed over');
    expect(logged.single.error, isNull, reason: 'no error handed over');

    // A load that answers nothing, and one ended by its scope's cancel: no
    // failure of anyone's, and nothing logged.
    talker.cleanHistory();
    await rig.add(_providerItem, 'https://site.test/listing/dune');
    rig.titles.loads.last.answer(null);
    await _settle();
    final scope = CallScope();
    await rig.add(
      _providerItem,
      'https://site.test/listing/dune',
      scope: scope,
    );
    scope.cancel();
    rig.titles.loads.last.fail(ExtensionCancelled(_entry.plugin));
    await _settle();
    expect(_warnings(), isEmpty);
  });

  test('remove removes the bookmark by its address', () async {
    final rig = _Rig();
    await rig.add(_stremioItem, 'https://catalog.test/top/tt2543164');
    await rig.add(_tmdbItem, 'tmdb:tv:1399');
    final arrival = (await rig.store.all()).firstWhere(
      (bookmark) => bookmark.url == 'tt2543164',
    );
    await rig.toggle.remove(arrival);
    expect([for (final b in await rig.store.all()) b.url], ['tmdb:tv:1399']);
  });

  test("remove takes both of v2's bookmarks of one title", () async {
    final rig = _Rig();
    const listing = 'https://site.test/listing/dune';
    const details = 'https://site.test/details/dune';
    Bookmark kept(String url, {String? madeFrom}) => Bookmark(
      url: url,
      title: 'Dune',
      posterUrl: '',
      contentType: 'movie',
      addedAtMs: 1,
      madeFrom: madeFrom,
    );
    await rig.store.add(kept(listing));
    await rig.store.add(kept(details, madeFrom: listing));
    await rig.toggle.remove((await rig.store.watchMadeFrom(listing).first)!);
    expect(await rig.store.all(), isEmpty);
  });

  test('bookmarkMadeFromProvider follows the newest bookmark made from an '
      'address', () async {
    final rig = _Rig();
    final container = ProviderContainer(
      overrides: [bookmarkStoreProvider.overrideWithValue(rig.store)],
    );
    addTearDown(container.dispose);
    const address = 'https://site.test/listing/dune';
    final seen = <Bookmark?>[];
    container.listen(
      bookmarkMadeFromProvider(address),
      (_, next) => seen.add(next.value),
      fireImmediately: true,
    );
    Bookmark made(String url, int at, {String from = address}) => Bookmark(
      url: url,
      title: url,
      posterUrl: '',
      contentType: 'movie',
      addedAtMs: at,
      madeFrom: from,
    );
    Future<Bookmark?> now() async {
      await pumpEventQueue();
      return container.read(bookmarkMadeFromProvider(address)).value;
    }

    expect(await now(), isNull);
    final older = made('https://site.test/details/a', 1);
    final newer = made('https://site.test/details/b', 2);
    await rig.store.add(older);
    expect(await now(), older);
    await rig.store.add(newer);
    expect(await now(), newer);
    // One made from another address changes nothing.
    await rig.store.add(made('https://site.test/details/c', 3, from: 'x'));
    expect(await now(), newer);
    await rig.store.remove(newer.url);
    expect(await now(), older);
    await rig.store.remove(older.url);
    expect(await now(), isNull);
    expect(seen.whereType<Bookmark>().toSet(), {older, newer});
  });

  test("before its load a title's bookmark is under its card's address, and "
      'opens the same title from there', () {
    const sky = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');
    const cloud = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Plugin');
    const url = 'https://site.test/list/1';
    for (final target in const <TitleTarget>[
      ProviderTitle(sky, url, name: 'A Title'),
      ProviderTitle(sky, url, provider: 'sub1', name: 'A Title'),
      ProviderTitle(cloud, url, provider: 'Home', name: 'A Title'),
      AniListTitle(21, name: 'A Title'),
    ]) {
      final key = earlyBookmarkKeyOf(target)!;
      expect(key.url, listingAddressOf(target));
      final row = bookmarkOf(
        target,
        key,
        title: 'A Title',
        posterUrl: null,
        bannerUrl: null,
        type: null,
        madeFrom: key.url,
      );
      expect(savedTitleTarget(SavedTitle.ofBookmark(row)), target);
    }
    // Known without a load.
    for (final target in const <TitleTarget>[
      TmdbTitle(TmdbKind.tv, 1399),
      StremioTitle('movie', 'tt2543164'),
    ]) {
      expect(earlyBookmarkKeyOf(target), bookmarkKeyOf(target, null));
    }
  });

  test('no add writes a bookmark with no madeFrom', () async {
    // Every kind's add carries the address it is given.
    final rig = _Rig();
    expect(await rig.add(_stremioItem, 'stremio-card'), isTrue);
    expect(await rig.add(_tmdbItem, 'tmdb-card'), isTrue);
    var added = rig.add(_providerItem, 'https://site.test/listing/dune');
    await _settle();
    rig.titles.loads.last.answer(_providerLoaded);
    expect(await added, isTrue);
    rig.view = viewOf(const []);
    added = rig.add(_aniListItem, 'anilist:21');
    await _settle();
    rig.titles.loads.last.answer(_aniListLinked);
    expect(await added, isTrue);
    await _settle();
    expect(
      {for (final b in await rig.store.all()) b.url: b.madeFrom},
      {
        'tt2543164': 'stremio-card',
        'tmdb:tv:1399': 'tmdb-card',
        'https://site.test/details/dune': 'https://site.test/listing/dune',
        'tmdb:movie:4242': 'anilist:21',
      },
    );

    // A re-add replaces the whole row, and the row keeps an address: the
    // card's it was added from now.
    expect(await rig.add(_stremioItem, 'stremio-card-2'), isTrue);
    expect(
      (await rig.store.all())
          .singleWhere((bookmark) => bookmark.url == 'tt2543164')
          .madeFrom,
      'stremio-card-2',
    );

    // A blank address is none: nothing more is asked or written.
    final asked = rig.titles.loads.length;
    final written = await rig.store.all();
    for (final madeFrom in ['', '   ']) {
      for (final item in [_stremioItem, _tmdbItem, _providerItem]) {
        expect(await rig.add(item, madeFrom), isFalse);
      }
    }
    expect(rig.titles.loads, hasLength(asked));
    expect(await rig.store.all(), written);
  });
}
