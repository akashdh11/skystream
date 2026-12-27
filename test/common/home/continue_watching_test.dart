// Plan 3D (Task 3D-8; Rulings 3D-17 and 3D-18, with 3D-16's low memory and
// 3D-20; I1, I5, M8, M9 and N1; HOME-13, HOME-14 and HOME-22): Continue
// watching. Each history row that can reopen its title gets the target of
// its own kind, the rest have no card; the list holds the newest 20 rows that
// open, each with its provider's label, read from a window of the newest rows
// that grows while too few open, never past 1,000, and keeps the size it
// reached until the list is built again. It is empty while watch history is
// off, gives an equal list once, reads nothing before the data layer is
// ready, and drops its rows at a critical warning while nobody watches it.
//
// Task 3D-8's review fixes (Ruling 3D-39): a row stamped with a provider's
// display name, as released v2 wrote some, opens and is labelled by the one
// provider of that name in the view, never a guess between two; nothing reads
// history while nobody watches the list; the drop tells its listeners before
// it invalidates; a provider gone from the view loses its label; an
// `anilist:` key opens AniList's title only on an AniList row; a window is
// doubled only when it came back full, and nothing is given until it
// settles; and a last stream's magnet link stays out of an item's toString.
//
// - historyTargetOf and ContinueWatchingItem's toString run over hand-made
//   rows.
// - The list runs over homeContainer: its database in memory under a history
//   store that notes each window it is asked for, `testPreferences`, a
//   searchable view the case gives through a stream, and the app's own
//   memory-pressure bus, told through its emit. The data layer's case runs
//   over realViewContainer: the real searchable view, on a database that
//   counts what reaches it.
// - Continue watching is heard through a weak listener from before its first
//   build, which neither builds it nor keeps it watched, and watched while a
//   listener of the case's holds (_Rail).
//
// Every package, plugin, provider, add-on, title and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show SizedBox, TickerMode, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ExtensionId,
        ExtensionSystem,
        MemoryPressureLevel,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show ExtensionIds, HistoryEntry, HistoryStore, PrefKeys, Preferences;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, historyStoreProvider;
import 'package:skystream/common/extensions/provider_labels.dart'
    show providerLabelOf;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/test_preferences.dart';
import 'support/feed_helpers.dart' show settle, ten;
import 'support/home_fakes.dart';

/// The labels' view: `Alpha`, its sub-provider `Alpha One`, and
/// CloudStream's `Home Provider`.
final _labels = SearchableProviders([
  searchableEntryOf(alphaBase),
  searchableEntryOf(alphaSub),
  searchableEntryOf(homeCs),
]);

/// The add-on the add-on rows came from, and the name it gave them.
const _addonUrl = 'https://addon.test/manifest.json';
const _addonName = 'Local Add-on';

/// The history row at [key], written [at] minutes past 10:00, so a larger
/// [at] is newer: its title `Title <at>` unless [title] is given.
HistoryEntry _row(
  int at, {
  required String key,
  String? title,
  String contentType = 'movie',
  String? provider,
  String? source,
  String? addonUrl,
  String? addonType,
  String? lastStreamUrl,
}) => HistoryEntry(
  titleUrl: key,
  title: title ?? 'Title $at',
  posterUrl: 'https://art.test/poster/$at.jpg',
  contentType: contentType,
  provider: provider,
  source: source,
  addonUrl: addonUrl,
  addonType: addonType,
  positionMs: 600000,
  durationMs: 3600000,
  lastStreamUrl: lastStreamUrl,
  updatedAtMs: ten.add(Duration(minutes: at)).millisecondsSinceEpoch,
);

/// A row that reopens its title: the row, its target and its label in
/// [_labels].
typedef _Played = ({HistoryEntry row, TitleTarget target, String? label});

/// A play of `Alpha`'s, SkyStream's base provider, [at] minutes past 10:00.
_Played _skyStream(int at) {
  final row = _row(
    at,
    key: 'https://alpha.test/title/$at',
    provider: 'dev.skystream.home.alpha',
  );
  return (
    row: row,
    target: ProviderTitle(alphaBase.plugin, row.titleUrl, name: row.title),
    label: 'Alpha',
  );
}

/// A play of `Alpha One`'s, `Alpha`'s sub-provider.
_Played _subProvider(int at) {
  final row = _row(
    at,
    key: 'https://alpha.test/sub/$at',
    provider: 'dev.skystream.home.alpha::sub1',
  );
  return (
    row: row,
    target: ProviderTitle(
      alphaSub.plugin,
      row.titleUrl,
      provider: 'sub1',
      name: row.title,
    ),
    label: 'Alpha One',
  );
}

/// A play of CloudStream's `Home Provider`.
_Played _cloudStream(int at) {
  final row = _row(
    at,
    key: 'https://home.test/title/$at',
    provider: 'cs3:a1b2c3d4e5/HomePlugin/Home Provider',
  );
  return (
    row: row,
    target: ProviderTitle(
      homeCs.plugin,
      row.titleUrl,
      provider: 'Home Provider',
      name: row.title,
    ),
    label: 'Home Provider',
  );
}

/// A play of a series of the add-on's, stamped with its name.
_Played _addon(int at) {
  final row = _row(
    at,
    key: 'tt${'$at'.padLeft(7, '0')}',
    contentType: 'series',
    provider: _addonName,
    source: 'addon',
    addonUrl: _addonUrl,
    addonType: 'series',
  );
  return (
    row: row,
    target: StremioTitle(
      'series',
      row.titleUrl,
      addonRef: stremioAddonRef(ExtensionIds.stremio(_addonUrl)),
      name: row.title,
    ),
    label: _addonName,
  );
}

/// A play of a TMDB film's, stamped `Unknown` as the player stamps one: no
/// label.
_Played _tmdb(int at) {
  final row = _row(
    at,
    key: 'tmdb:movie:$at',
    provider: 'Unknown',
    source: 'tmdb',
  );
  return (
    row: row,
    target: TmdbTitle(TmdbKind.movie, at, name: row.title),
    label: null,
  );
}

/// Each origin of a row that reopens its title.
const _origins = [_skyStream, _subProvider, _cloudStream, _addon, _tmdb];

/// A local file's play, which reopens nothing.
HistoryEntry _local(int at) =>
    _row(at, key: '/storage/emulated/0/Movies/clip-$at.mp4', provider: 'Local');

/// Continue watching's items for [played], in that order.
List<ContinueWatchingItem> _itemsOf(Iterable<_Played> played) => [
  for (final (:row, :target, :label) in played)
    ContinueWatchingItem(row, target, providerLabel: label),
];

/// The history store of the list's cases: the real one, bounded to 2,000
/// titles so that a case can hold more than 1,000, noting the window of each
/// [watchRecent] it is asked for, and how many of those streams are listened
/// to now ([active]).
final class _Windows extends HistoryStore {
  _Windows(super.db) : super(maxTitles: 2000);

  /// The `limit` of each [watchRecent], in order.
  final limits = <int>[];

  /// How many [watchRecent] streams are listened to now: one from each
  /// listen until its cancel (Ruling 3D-39, I1).
  var active = 0;

  @override
  Stream<List<HistoryEntry>> watchRecent({int limit = 20}) {
    limits.add(limit);
    final rows = super.watchRecent(limit: limit);
    StreamSubscription<List<HistoryEntry>>? reading;
    late final StreamController<List<HistoryEntry>> out;
    out = StreamController<List<HistoryEntry>>(
      onListen: () {
        active++;
        reading = rows.listen(
          out.add,
          onError: out.addError,
          onDone: out.close,
        );
      },
      onPause: () => reading?.pause(),
      onResume: () => reading?.resume(),
      onCancel: () {
        active--;
        return reading?.cancel();
      },
    );
    return out.stream;
  }
}

/// What a case holds: its container, the searchable view it gives, its
/// history store and its preferences.
typedef _Case = ({
  ProviderContainer container,
  StreamController<SearchableProviders> views,
  _Windows history,
  Preferences prefs,
});

/// A case over homeContainer, with preferences holding [prefs], a
/// searchable view the case gives, and the history store [_Windows].
Future<_Case> _case([Map<String, Object> prefs = const {}]) async {
  final preferences = await testPreferences(prefs);
  final views = StreamController<SearchableProviders>();
  addTearDown(() => unawaited(views.close()));
  final container = homeContainer(
    preferences: preferences,
    overrides: [
      searchableProvidersProvider.overrideWith((ref) => views.stream),
      historyStoreProvider.overrideWith(
        (ref) => _Windows(ref.watch(appDatabaseProvider)),
      ),
    ],
  );
  return (
    container: container,
    views: views,
    history: container.read(historyStoreProvider) as _Windows,
    prefs: preferences,
  );
}

/// Writes [rows] to [history], oldest first.
Future<void> _write(HistoryStore history, Iterable<HistoryEntry> rows) async {
  for (final row in rows) {
    await history.saveProgress(row);
  }
}

/// Continue watching in [container] as a case drives it: every value it
/// gives, heard from before its first build through a weak listener, which
/// neither builds it nor keeps it watched; and watched while the case's own
/// listener holds ([watch]), until it goes ([leave]).
final class _Rail {
  _Rail(this.container) {
    container.listen<AsyncValue<List<ContinueWatchingItem>>>(
      continueWatchingProvider,
      (_, next) => values.add(next),
      weak: true,
    );
  }

  final ProviderContainer container;

  /// Each value the list gave, in order.
  final values = <AsyncValue<List<ContinueWatchingItem>>>[];

  ProviderSubscription<AsyncValue<List<ContinueWatchingItem>>>? _watcher;

  /// The list's items now, or null while it has none.
  List<ContinueWatchingItem>? get items => values.lastOrNull?.value;

  /// Each value the list gave after its first [count].
  List<AsyncValue<List<ContinueWatchingItem>>> after(int count) =>
      values.sublist(count);

  /// A watcher comes: the list is listened to, as Home watches it.
  void watch() =>
      _watcher = container.listen(continueWatchingProvider, (_, _) {});

  /// Its watcher goes.
  void leave() {
    _watcher?.close();
    _watcher = null;
  }
}

/// Zero-time pumps until [done] holds, 200 at most: a window's growth reads
/// once per size, and drift's streams answer a few turns on.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var turn = 0; turn < 200 && !done(); turn++) {
    await tester.pump(Duration.zero);
  }
  expect(done(), isTrue, reason: 'it held within 200 turns');
}

/// Tells the app's memory-pressure bus a warning at [level], as the platform
/// does, with talker's line for it kept off the console.
void _warn(ProviderContainer container, MemoryPressureLevel level) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    container.read(memoryPressureBusProvider).emit(level);
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

/// An empty list, given.
final _emptyList = isA<AsyncData<List<ContinueWatchingItem>>>().having(
  (value) => value.value,
  'value',
  isEmpty,
);

/// Home's controller as HomeController listens: an auto-dispose provider
/// that listens to the list.
final _controller = Provider.autoDispose<void>((ref) {
  ref.listen(continueWatchingProvider, (_, _) {}, fireImmediately: true);
});

/// Home's screen in [container]'s scope: a Consumer that watches
/// [_controller], under a TickerMode that is off while a page has [covered]
/// it, as Flutter builds a route an opaque one covers. Each call is a new
/// screen, so a pump of it builds the Consumer again.
Widget _homeScreen(ProviderContainer container, {bool covered = false}) =>
    UncontrolledProviderScope(
      container: container,
      child: TickerMode(
        enabled: !covered,
        child: Consumer(
          builder: (_, ref, _) {
            ref.watch(_controller);
            return const SizedBox();
          },
        ),
      ),
    );

void main() {
  test("historyTargetOf: each origin's row opens its own kind", () {
    const skyStream = ExtensionSystem.skystream;
    final alpha = _row(
      1,
      key: 'https://alpha.test/title/1',
      title: 'Alpha Film',
      provider: 'dev.skystream.home.alpha',
    );
    expect(
      historyTargetOf(alpha),
      const ProviderTitle(
        ExtensionId(skyStream, 'dev.skystream.home.alpha'),
        'https://alpha.test/title/1',
        name: 'Alpha Film',
      ),
    );
    final sub = _row(
      2,
      key: 'https://alpha.test/sub/2',
      title: 'Sub Film',
      provider: 'dev.skystream.home.alpha::sub1',
    );
    expect(
      historyTargetOf(sub),
      const ProviderTitle(
        ExtensionId(skyStream, 'dev.skystream.home.alpha'),
        'https://alpha.test/sub/2',
        provider: 'sub1',
        name: 'Sub Film',
      ),
    );
    final cloudStream = _row(
      3,
      key: 'https://home.test/title/3',
      title: 'Home Film',
      provider: 'cs3:a1b2c3d4e5/HomePlugin/Home Provider',
    );
    expect(
      historyTargetOf(cloudStream),
      const ProviderTitle(
        ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/HomePlugin'),
        'https://home.test/title/3',
        provider: 'Home Provider',
        name: 'Home Film',
      ),
    );
    final addon = _row(
      4,
      key: 'tt0000002',
      title: 'Night Train',
      contentType: 'series',
      provider: _addonName,
      source: 'addon',
      addonUrl: 'https://addon.test/manifest.json',
      addonType: 'series',
    );
    expect(
      historyTargetOf(addon),
      StremioTitle(
        'series',
        'tt0000002',
        addonRef: stremioAddonRef(
          ExtensionIds.stremio('https://addon.test/manifest.json'),
        ),
        name: 'Night Train',
      ),
    );
    final film = _row(
      5,
      key: 'tmdb:movie:1',
      title: 'A Film',
      provider: 'Unknown',
      source: 'tmdb',
    );
    expect(
      historyTargetOf(film),
      const TmdbTitle(TmdbKind.movie, 1, name: 'A Film'),
    );
    final series = _row(
      6,
      key: 'tmdb:tv:1001',
      title: 'A Series',
      contentType: 'series',
      provider: 'Unknown',
      source: 'tmdb',
    );
    expect(
      historyTargetOf(series),
      const TmdbTitle(TmdbKind.tv, 1001, name: 'A Series'),
    );
    final aniList = _row(
      7,
      key: 'anilist:21',
      title: 'An Anime',
      contentType: 'anime',
      provider: 'Unknown',
      source: 'anilist',
    );
    expect(
      historyTargetOf(aniList),
      const AniListTitle(21, name: 'An Anime'),
      reason: "v2's AniList rows",
    );
  });

  test('historyTargetOf: no target for a row nothing can reopen', () {
    const alpha = 'dev.skystream.home.alpha';
    final rows = {
      "a key ''": _row(1, key: '', provider: alpha),
      'Unknown': _row(2, key: 'https://alpha.test/2', provider: 'Unknown'),
      'Local': _row(3, key: '/storage/clip-3.mp4', provider: 'Local'),
      'Torrent': _row(4, key: 'magnet:?xt=urn:btih:4', provider: 'Torrent'),
      'Remote': _row(5, key: 'https://cast.test/5.mp4', provider: 'Remote'),
      'Add-on, on a row of no add-on': _row(
        6,
        key: 'https://alpha.test/6',
        provider: 'Add-on',
      ),
      'no stamp': _row(7, key: 'https://alpha.test/7'),
      'a blank stamp': _row(8, key: 'https://alpha.test/8', provider: '   '),
      'cs3:bad': _row(9, key: 'https://home.test/9', provider: 'cs3:bad'),
      '::sub': _row(10, key: 'https://alpha.test/10', provider: '::sub'),
      'pkg::': _row(11, key: 'https://alpha.test/11', provider: 'pkg::'),
      "a CloudStream provider's blank name": _row(
        12,
        key: 'https://home.test/12',
        provider: 'cs3:a1b2c3d4e5/HomePlugin/   ',
      ),
      'an add-on row with a blank key': _row(
        13,
        key: '   ',
        provider: _addonName,
        source: 'addon',
        addonUrl: _addonUrl,
        addonType: 'movie',
      ),
      'tmdb:movie:1 with no source': _row(
        14,
        key: 'tmdb:movie:1',
        provider: 'Unknown',
      ),
      'anilist:x': _row(
        15,
        key: 'anilist:x',
        provider: 'Unknown',
        source: 'anilist',
      ),
      'anilist:021, a leading zero': _row(
        16,
        key: 'anilist:021',
        provider: 'Unknown',
        source: 'anilist',
      ),
      'anilist:1234567890, ten digits': _row(
        17,
        key: 'anilist:1234567890',
        provider: 'Unknown',
        source: 'anilist',
      ),
      "tmdb:tv:1001:1:2, an episode's key, as a title's": _row(
        18,
        key: 'tmdb:tv:1001:1:2',
        contentType: 'series',
        provider: 'Unknown',
        source: 'tmdb',
      ),
      // Step 4 reads an `anilist:` key on an AniList row alone (Ruling
      // 3D-39, M3).
      'anilist:21 with no source': _row(
        19,
        key: 'anilist:21',
        provider: 'Unknown',
      ),
    };
    for (final MapEntry(key: name, value: row) in rows.entries) {
      expect(historyTargetOf(row), isNull, reason: name);
    }
  });

  test('an add-on row with no address opens its title with no add-on, and '
      'its type follows its content when it names none', () {
    TitleTarget? targetOf({
      String? addonUrl,
      String? addonType,
      String contentType = 'movie',
    }) => historyTargetOf(
      _row(
        1,
        key: 'tt0000002',
        title: 'Night Train',
        contentType: contentType,
        provider: _addonName,
        source: 'addon',
        addonUrl: addonUrl,
        addonType: addonType,
      ),
    );
    expect(
      targetOf(addonType: 'series'),
      const StremioTitle('series', 'tt0000002', name: 'Night Train'),
      reason: 'no address: no add-on ref',
    );
    expect(
      targetOf(addonUrl: '   ', addonType: 'series'),
      const StremioTitle('series', 'tt0000002', name: 'Night Train'),
      reason: 'a blank address: no add-on ref',
    );
    String? typeOf({String? addonType, required String contentType}) =>
        switch (targetOf(addonType: addonType, contentType: contentType)) {
          StremioTitle(:final type) => type,
          _ => null,
        };
    expect(typeOf(contentType: 'series'), 'series');
    expect(typeOf(contentType: 'anime'), 'series');
    expect(typeOf(contentType: 'movie'), 'movie');
    expect(typeOf(contentType: 'other'), 'movie');
    expect(
      typeOf(addonType: '  ', contentType: 'series'),
      'series',
      reason: 'a blank type follows the content too',
    );
    expect(
      typeOf(addonType: 'tv', contentType: 'movie'),
      'tv',
      reason: 'a type the add-on named is kept as it is',
    );
  });

  test("historyTargetOf with the view: a row stamped with a provider's "
      'display name opens the one provider of that name, labelled by it; two '
      "of that name, or no view, take the six steps' target", () {
    // `Alpha One`, the display name of `Alpha`'s sub-provider, as released
    // v2 stamped a title opened from a details page's provider search.
    final sub = _row(
      1,
      key: 'https://alpha.test/sub/1',
      title: 'Sub Film',
      provider: 'Alpha One',
    );
    expect(
      historyTargetOf(sub, view: _labels),
      ProviderTitle(
        alphaSub.plugin,
        'https://alpha.test/sub/1',
        provider: 'sub1',
        name: 'Sub Film',
      ),
    );
    expect(providerLabelOf('Alpha One', view: _labels), 'Alpha One');

    // A CloudStream provider's name.
    final home = _row(
      2,
      key: 'https://home.test/title/2',
      title: 'Home Film',
      provider: 'Home Provider',
    );
    expect(
      historyTargetOf(home, view: _labels),
      ProviderTitle(
        homeCs.plugin,
        'https://home.test/title/2',
        provider: 'Home Provider',
        name: 'Home Film',
      ),
    );
    expect(providerLabelOf('Home Provider', view: _labels), 'Home Provider');

    // Two entries named `Alpha One`: no guess, so no label, and the six
    // steps' target, the stamp read as a package name.
    const sixSteps = ProviderTitle(
      ExtensionId(ExtensionSystem.skystream, 'Alpha One'),
      'https://alpha.test/sub/1',
      name: 'Sub Film',
    );
    final twice = SearchableProviders([
      ..._labels.providers,
      const SearchableProvider(
        id: 'skystream:dev.skystream.home.beta::one',
        system: ExtensionSystem.skystream,
        plugin: ExtensionId(
          ExtensionSystem.skystream,
          'dev.skystream.home.beta',
        ),
        provider: 'one',
        name: 'Alpha One',
        state: SearchableState.ready,
      ),
    ]);
    expect(historyTargetOf(sub, view: twice), sixSteps);
    expect(providerLabelOf('Alpha One', view: twice), isNull);

    // No view: the six steps, as written.
    expect(historyTargetOf(sub), sixSteps);
  });

  test("historyTargetOf with the view: a row stamped with a pending or a "
      "failed entry's display name opens that entry's plugin, as a ready "
      "one's opens its own; a pending entry of a ready one's name leaves the "
      "six steps' target", () {
    // A one-provider package's one plugin-wide entry while it loads at
    // start-up, and once its load failed, each named as the package is.
    SearchableProvider pluginWide(
      String packageName,
      String name,
      SearchableState state,
    ) => SearchableProvider(
      id: 'skystream:$packageName',
      system: ExtensionSystem.skystream,
      plugin: ExtensionId(ExtensionSystem.skystream, packageName),
      name: name,
      state: state,
    );
    final pending = pluginWide(
      'dev.skystream.home.delta',
      'Delta',
      SearchableState.pending,
    );
    final failed = pluginWide(
      'dev.skystream.home.epsilon',
      'Epsilon',
      SearchableState.failed,
    );
    final view = SearchableProviders([..._labels.providers, pending, failed]);
    for (final (at, entry) in [(4, pending), (5, failed)]) {
      final row = _row(
        at,
        key: 'https://plugin.test/title/$at',
        title: '${entry.name} Film',
        provider: entry.name,
      );
      expect(
        historyTargetOf(row, view: view),
        ProviderTitle(entry.plugin, row.titleUrl, name: row.title),
        reason: '${entry.name}, ${entry.state.name}',
      );
      expect(providerLabelOf(entry.name, view: view), entry.name);
    }

    // A pending entry named `Alpha One`, as the ready sub-provider is: no
    // guess, so the six steps' target, the stamp read as a package name.
    final sub = _row(
      1,
      key: 'https://alpha.test/sub/1',
      title: 'Sub Film',
      provider: 'Alpha One',
    );
    final shared = SearchableProviders([
      ..._labels.providers,
      pluginWide(
        'dev.skystream.home.zeta',
        'Alpha One',
        SearchableState.pending,
      ),
    ]);
    expect(
      historyTargetOf(sub, view: shared),
      const ProviderTitle(
        ExtensionId(ExtensionSystem.skystream, 'Alpha One'),
        'https://alpha.test/sub/1',
        name: 'Sub Film',
      ),
    );
  });

  test('historyTargetOf with the view: a stamp that is a package id opens '
      'its own provider first, even when another entry is named as it is', () {
    final alpha = _row(
      3,
      key: 'https://alpha.test/title/3',
      title: 'Alpha Film',
      provider: 'dev.skystream.home.alpha',
    );
    final named = SearchableProviders([
      const SearchableProvider(
        id: 'skystream:dev.skystream.home.gamma',
        system: ExtensionSystem.skystream,
        plugin: ExtensionId(
          ExtensionSystem.skystream,
          'dev.skystream.home.gamma',
        ),
        name: 'dev.skystream.home.alpha',
        state: SearchableState.ready,
      ),
      ..._labels.providers,
    ]);
    expect(
      historyTargetOf(alpha, view: named),
      ProviderTitle(
        alphaBase.plugin,
        'https://alpha.test/title/3',
        name: 'Alpha Film',
      ),
    );
    expect(providerLabelOf(alpha.provider, view: named), 'Alpha');
  });

  testWidgets('Continue watching lists the newest rows that can be opened, '
      'at most 20, each with its target and label', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    // 45 rows, every third a local play with no target, the others of each
    // origin in turn.
    final played = <_Played>[];
    for (var at = 1; at <= 45; at++) {
      if (at % 3 == 0) {
        await history.saveProgress(_local(at));
        continue;
      }
      final play = _origins[at % _origins.length](at);
      played.add(play);
      await history.saveProgress(play.row);
    }
    final rail = _Rail(container)..watch();
    // Before the view's first value, no list: none goes out unlabelled.
    await settle(tester);
    await settle(tester);
    expect(history.limits, [40], reason: 'the rows are read');
    expect(rail.items, isNull);
    views.add(_labels);
    await _until(tester, () => rail.items != null);

    expect(rail.items, _itemsOf(played.reversed.take(20)));
    expect(
      {for (final item in rail.items!) item.providerLabel},
      {'Alpha', 'Alpha One', 'Home Provider', _addonName, null},
      reason: 'each origin labelled from the view, a TMDB row with none',
    );
    expect(history.limits, [40], reason: '40 rows hold 26 that open');
  });

  testWidgets('Continue watching reads further back while too few rows can '
      'be opened, and keeps the window it reached', (tester) async {
    final (:container, :views, :history, :prefs) = await _case();
    // 100 rows: the oldest 30 open, the newest 70 are local plays.
    final opening = [for (var at = 1; at <= 30; at++) _skyStream(at)];
    await _write(history, [for (final play in opening) play.row]);
    await _write(history, [for (var at = 31; at <= 100; at++) _local(at)]);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);

    // 40 rows hold none that open, 80 hold 10, and 160 hold all 30.
    expect(history.limits, [40, 80, 160]);
    final shown = opening.reversed.take(20).toList();
    expect(rail.items, _itemsOf(shown));

    // A write re-reads at 160, never at 40 again.
    final newest = _skyStream(101);
    await history.saveProgress(newest.row);
    await _until(tester, () => rail.items?.first.row == newest.row);
    expect(rail.items, _itemsOf([newest, ...shown.take(19)]));
    expect(history.limits, [40, 80, 160]);

    // The switch off and on again: read again at 160.
    await prefs.set(PrefKeys.watchHistoryEnabled, false);
    await settle(tester);
    expect(rail.items, isEmpty);
    await prefs.set(PrefKeys.watchHistoryEnabled, true);
    await _until(tester, () => rail.items?.isNotEmpty ?? false);
    expect(rail.items, _itemsOf([newest, ...shown.take(19)]));
    expect(history.limits, [40, 80, 160, 160]);

    // Nobody watching, then a watcher back: read again at 160.
    rail.leave();
    await settle(tester);
    rail.watch();
    await settle(tester);
    expect(history.limits, [40, 80, 160, 160, 160]);
    expect(rail.items, _itemsOf([newest, ...shown.take(19)]));

    // Built again, the window starts at 40: 1,200 rows of which none opens
    // give nothing, the window stopped at 1,000.
    rail.leave();
    await settle(tester);
    await history.clear();
    await _write(history, [for (var at = 1; at <= 1200; at++) _local(at)]);
    container.invalidate(continueWatchingProvider);
    history.limits.clear();
    rail.watch();
    await _until(tester, () => rail.items?.isEmpty ?? false);
    expect(history.limits, [40, 80, 160, 320, 640, 1000]);
    await settle(tester);
    expect(history.limits, hasLength(6), reason: 'nothing past 1,000');
  });

  testWidgets('Continue watching is empty while watch history is off, and '
      'comes back when it is on', (tester) async {
    final (:container, :views, :history, :prefs) = await _case({
      'watch_history_enabled': false,
    });
    final played = [_skyStream(1), _cloudStream(2), _addon(3)];
    await _write(history, [for (final play in played) play.row]);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    expect(rail.items, isEmpty);
    expect(history.limits, isEmpty, reason: 'off, history is not read');

    await prefs.set(PrefKeys.watchHistoryEnabled, true);
    await _until(tester, () => rail.items?.isNotEmpty ?? false);
    expect(rail.items, _itemsOf(played.reversed));

    await prefs.set(PrefKeys.watchHistoryEnabled, false);
    await settle(tester);
    expect(rail.items, isEmpty);

    await prefs.set(PrefKeys.watchHistoryEnabled, true);
    await _until(tester, () => rail.items?.isNotEmpty ?? false);
    expect(rail.items, _itemsOf(played.reversed));
  });

  testWidgets('a write to history updates the list, and an equal list is '
      'not given again', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    final first = _skyStream(1);
    await history.saveProgress(first.row);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    expect(rail.items, _itemsOf([first]));

    // A play of a title that opens leads the list.
    final second = _cloudStream(2);
    await history.saveProgress(second.row);
    await _until(tester, () => rail.items?.length == 2);
    expect(rail.items, _itemsOf([second, first]));
    final given = rail.values.length;

    // A local play: the rows read change, the list does not, and nothing is
    // given.
    await history.saveProgress(_local(3));
    await settle(tester);
    expect(rail.values, hasLength(given));

    // A view with an entry no row names: the same labels, nothing given.
    const other = SearchableProvider(
      id: 'skystream:dev.skystream.home.other',
      system: ExtensionSystem.skystream,
      plugin: ExtensionId(
        ExtensionSystem.skystream,
        'dev.skystream.home.other',
      ),
      name: 'Other',
      state: SearchableState.ready,
    );
    views.add(SearchableProviders([..._labels.providers, other]));
    await settle(tester);
    expect(rail.values, hasLength(given));

    // `Alpha` renamed: the list again, its label the new name.
    views.add(
      SearchableProviders([
        SearchableProvider(
          id: alphaBase.id,
          system: ExtensionSystem.skystream,
          plugin: alphaBase.plugin,
          name: 'Alpha Prime',
          state: SearchableState.ready,
        ),
        searchableEntryOf(homeCs),
      ]),
    );
    await settle(tester);
    expect(rail.values, hasLength(given + 1));
    expect(rail.items, [
      ContinueWatchingItem(
        second.row,
        second.target,
        providerLabel: 'Home Provider',
      ),
      ContinueWatchingItem(
        first.row,
        first.target,
        providerLabel: 'Alpha Prime',
      ),
    ]);
  });

  testWidgets('a searchable view that fails before its first value gives '
      "the rows with no provider's label; after it, the labels stay", (
    tester,
  ) async {
    final (:container, :views, :history, prefs: _) = await _case();
    final played = [_skyStream(1), _addon(2)];
    await _write(history, [for (final play in played) play.row]);
    final rail = _Rail(container)..watch();
    views.addError(StateError('the view failed'));
    await _until(tester, () => rail.items != null);
    expect(rail.items, [
      ContinueWatchingItem(
        played[1].row,
        played[1].target,
        providerLabel: _addonName,
      ),
      ContinueWatchingItem(played[0].row, played[0].target),
    ]);

    // Its first value labels them; a failure after it changes nothing.
    views.add(_labels);
    await _until(tester, () => rail.items?.last.providerLabel != null);
    expect(rail.items, _itemsOf(played.reversed));
    final given = rail.values.length;
    views.addError(StateError('the view failed again'));
    await settle(tester);
    expect(rail.values, hasLength(given));
    expect(rail.items, _itemsOf(played.reversed));
  });

  testWidgets('nothing is read before the data layer is ready', (tester) async {
    final ready = Completer<void>();
    final (:container, :statements) = realViewContainer(
      preferences: await testPreferences(),
      dataReady: ready.future,
    );
    final played = [_skyStream(1), _addon(2), _tmdb(3)];
    await _write(container.read(historyStoreProvider), [
      for (final play in played) play.row,
    ]);
    // The rows went in through the counted database: its count starts again.
    statements.opens = 0;
    statements.statements.clear();

    final rail = _Rail(container)..watch();
    await settle(tester);
    expect(statements.opens, 0, reason: 'nothing asks for the database');
    expect(
      statements.statements,
      isEmpty,
      reason: 'no history read, and no searchable view built',
    );
    expect(container.read(continueWatchingProvider).hasValue, isFalse);
    expect(rail.values.where((value) => value.hasValue), isEmpty);

    ready.complete();
    await _until(tester, () => rail.items != null);
    // Nothing is installed: no provider's label, but the add-on's own name.
    expect(rail.items, [
      for (final (:row, :target, :label) in played.reversed)
        ContinueWatchingItem(
          row,
          target,
          providerLabel: label == _addonName ? label : null,
        ),
    ]);
    expect(
      statements.statements.where(
        (statement) =>
            statement.startsWith('SELECT') &&
            statement.contains('"history_entries"'),
      ),
      isNotEmpty,
      reason: 'the rows are read once the data layer is ready',
    );
  });

  testWidgets("a critical warning drops an unwatched list's rows: it gives "
      'an empty list first, and its next watcher reads them again', (
    tester,
  ) async {
    final (:container, :views, :history, prefs: _) = await _case();
    // The window grows to 160 first, so the next watcher's start at 40
    // shows.
    final opening = [for (var at = 1; at <= 30; at++) _skyStream(at)];
    await _write(history, [for (final play in opening) play.row]);
    await _write(history, [for (var at = 31; at <= 100; at++) _local(at)]);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    final items = _itemsOf(opening.reversed.take(20));
    expect(rail.items, items);
    expect(history.limits, [40, 80, 160]);
    rail.leave();
    await settle(tester);
    final heard = rail.values.length;

    // The warning: an empty list first, at once; nothing builds while
    // nobody watches.
    _warn(container, MemoryPressureLevel.critical);
    expect(rail.after(heard), [_emptyList]);
    await settle(tester);
    expect(rail.after(heard), [_emptyList]);
    expect(history.limits, [40, 80, 160]);

    // Its next watcher reads the rows again, the window from 40.
    rail.watch();
    await _until(tester, () => rail.items?.isNotEmpty ?? false);
    expect(rail.items, items);
    expect(history.limits, [40, 80, 160, 40, 80, 160]);
  });

  testWidgets('a critical warning while the list is watched waits: it drops '
      'once its last watcher goes; a background warning keeps it', (
    tester,
  ) async {
    final (:container, :views, :history, prefs: _) = await _case();
    final played = [_skyStream(1), _tmdb(2)];
    await _write(history, [for (final play in played) play.row]);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    final items = _itemsOf(played.reversed);
    expect(rail.items, items);
    final heard = rail.values.length;

    // Watched: the warning drops nothing yet.
    _warn(container, MemoryPressureLevel.critical);
    await settle(tester);
    expect(rail.values, hasLength(heard));

    // Its last watcher gone: the list drops.
    rail.leave();
    await settle(tester);
    expect(rail.after(heard), [_emptyList]);
    rail.watch();
    await _until(tester, () => rail.items?.isNotEmpty ?? false);
    expect(rail.items, items);

    // A background warning while nobody watches keeps the list.
    rail.leave();
    await settle(tester);
    final kept = rail.values.length;
    _warn(container, MemoryPressureLevel.background);
    await settle(tester);
    expect(rail.values, hasLength(kept));
    rail.watch();
    await settle(tester);
    expect(rail.values, hasLength(kept), reason: 'the same list, not given');
    expect(rail.items, items);
  });

  testWidgets("Continue watching opens a row stamped with a provider's display "
      'name at that provider, through its view, and makes the target again as '
      'the view changes', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    final row = _row(1, key: 'https://alpha.test/sub/1', provider: 'Alpha One');
    await history.saveProgress(row);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    expect(rail.items, [
      ContinueWatchingItem(
        row,
        ProviderTitle(
          alphaSub.plugin,
          row.titleUrl,
          provider: 'sub1',
          name: row.title,
        ),
        providerLabel: 'Alpha One',
      ),
    ]);

    // A second entry of that name: the six steps' target, and no label.
    views.add(
      SearchableProviders([
        ..._labels.providers,
        const SearchableProvider(
          id: 'skystream:dev.skystream.home.beta::one',
          system: ExtensionSystem.skystream,
          plugin: ExtensionId(
            ExtensionSystem.skystream,
            'dev.skystream.home.beta',
          ),
          provider: 'one',
          name: 'Alpha One',
          state: SearchableState.ready,
        ),
      ]),
    );
    await settle(tester);
    expect(rail.items, [
      ContinueWatchingItem(
        row,
        ProviderTitle(
          const ExtensionId(ExtensionSystem.skystream, 'Alpha One'),
          row.titleUrl,
          name: row.title,
        ),
      ),
    ]);
  });

  testWidgets("v2.8's plays from Stremio, which name no source, are there with "
      "their add-on's name, as long as something can open them", (
    tester,
  ) async {
    final (:container, :views, :history, prefs: _) = await _case();
    // The oldest 30 open whatever is installed. Of the newer ones two do, by
    // their IMDb id and by the player's word for an add-on without a name, and
    // 25 only while their add-on is there.
    final certain = [for (var at = 1; at <= 30; at++) _skyStream(at)];
    ContinueWatchingItem play(int at, String key, String stamp, String? label) {
      final row = _row(at, key: key, provider: stamp);
      return ContinueWatchingItem(
        row,
        StremioTitle('movie', key, name: row.title),
        providerLabel: label,
      );
    }

    final byName = [
      for (var at = 31; at <= 55; at++)
        play(at, 'kitsu:$at', _addonName, _addonName),
    ];
    final byId = [
      play(56, 'tt0000056', 'Long Gone', 'Long Gone'),
      play(57, 'kitsu:57', 'Add-on', null),
    ];
    await _write(history, [
      for (final play in certain) play.row,
      for (final item in [...byName, ...byId]) item.row,
    ]);
    final rail = _Rail(container)..watch();
    views.add(
      SearchableProviders([
        ..._labels.providers,
        SearchableProvider(
          id: 'stremio:0123456789abcdef',
          system: ExtensionSystem.stremio,
          plugin: ExtensionIds.stremio(_addonUrl),
          name: _addonName,
          state: SearchableState.ready,
        ),
      ]),
    );
    await _until(tester, () => rail.items != null);
    expect(rail.items, [...byId.reversed, ...byName.reversed.take(18)]);

    views.add(_labels);
    await settle(tester);
    expect(rail.items, [
      ...byId.reversed,
      ..._itemsOf(certain.reversed.take(18)),
    ]);
  });

  testWidgets('nothing reads history while nobody watches the list: a write '
      'meanwhile is read at its next watcher, at the window it reached, the '
      'new row first', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    // 100 rows: the oldest 30 open, the newest 70 are local plays.
    final opening = [for (var at = 1; at <= 30; at++) _skyStream(at)];
    await _write(history, [for (final play in opening) play.row]);
    await _write(history, [for (var at = 31; at <= 100; at++) _local(at)]);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    final shown = _itemsOf(opening.reversed.take(20));
    expect(rail.items, shown);
    expect(history.limits, [40, 80, 160]);
    expect(history.active, 1, reason: 'one window read while watched');

    // Nobody watching: no history stream is listened to, and a write is
    // read by nobody.
    rail.leave();
    await settle(tester);
    expect(history.active, 0, reason: 'no history read while unwatched');
    final newest = _skyStream(101);
    await history.saveProgress(newest.row);
    await settle(tester);
    expect(history.limits, [40, 80, 160], reason: 'nothing read meanwhile');

    // Its next watcher: the held list first, then one read at 160, the new
    // row first.
    rail.watch();
    expect(
      container.read(continueWatchingProvider).value,
      shown,
      reason: 'the held list shows first',
    );
    await _until(tester, () => rail.items?.first.row == newest.row);
    expect(history.limits, [40, 80, 160, 160]);
    expect(history.active, 1);
  });

  testWidgets('the drop tells its listeners the empty list before it '
      'invalidates the list: a read when told builds nothing', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    await history.saveProgress(_skyStream(1).row);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    rail.leave();
    await settle(tester);
    AsyncValue<List<ContinueWatchingItem>>? readWhenTold;
    container.listen<AsyncValue<List<ContinueWatchingItem>>>(
      continueWatchingProvider,
      (_, next) {
        if (next.value?.isEmpty ?? false) {
          readWhenTold = container.read(continueWatchingProvider);
        }
      },
      weak: true,
    );

    _warn(container, MemoryPressureLevel.critical);
    expect(
      readWhenTold,
      isA<AsyncData<List<ContinueWatchingItem>>>()
          .having((value) => value.isLoading, 'isLoading', isFalse)
          .having((value) => value.value, 'value', isEmpty),
      reason:
          'told the empty list before the invalidation: the read built '
          'nothing',
    );
    await settle(tester);
    expect(history.limits, [40], reason: 'nothing read while nobody watches');
  });

  // Ruling 3G-119 (the final review's lens A, Q1): the covered screen's
  // rebuild after a drop builds the list again with no listener coming or
  // going, so Riverpod never pauses its stream there, and it would read
  // history under the page. PressureDrop's priming closes a momentary listen
  // of it, whose cancel pauses the stream.
  testWidgets('a drop under a covering page, then a covered rebuild: the '
      "list built again reads no history under the page once the priming's "
      'close pauses its stream, and reads it at the pop', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    await history.saveProgress(_skyStream(1).row);
    final rail = _Rail(container);
    try {
      await tester.pumpWidget(_homeScreen(container));
      views.add(_labels);
      await _until(tester, () => rail.items?.isNotEmpty ?? false);
      expect(history.limits, [40]);

      // A page covers Home, and a critical warning under it drops the list.
      await tester.pumpWidget(_homeScreen(container, covered: true));
      await settle(tester);
      final heard = rail.values.length;
      _warn(container, MemoryPressureLevel.critical);
      expect(rail.after(heard), [_emptyList]);
      await settle(tester);
      expect(history.active, 0);

      // The covered screen builds again: its watch builds the list again
      // while nothing watches it. Once the priming's close has paused its
      // stream, no history is read, and a write meanwhile is read by nobody.
      await tester.pumpWidget(_homeScreen(container, covered: true));
      await settle(tester);
      expect(history.active, 0, reason: 'no history read under the page');
      final newest = _skyStream(2);
      await history.saveProgress(newest.row);
      await settle(tester);
      expect(history.limits, [40], reason: 'nothing read under the page');

      // The page pops: the list reads history again, the new row first.
      await tester.pumpWidget(_homeScreen(container));
      await _until(tester, () => rail.items?.firstOrNull?.row == newest.row);
      expect(history.limits, [40, 40]);
      expect(history.active, 1);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a provider that leaves the view loses its label', (
    tester,
  ) async {
    final (:container, :views, :history, prefs: _) = await _case();
    final play = _subProvider(1);
    await history.saveProgress(play.row);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    expect(rail.items, _itemsOf([play]));

    // `Alpha One` gone from the view: its row's card has no label.
    views.add(
      SearchableProviders([
        searchableEntryOf(alphaBase),
        searchableEntryOf(homeCs),
      ]),
    );
    await settle(tester);
    expect(rail.items, [ContinueWatchingItem(play.row, play.target)]);
  });

  testWidgets('a window that comes back short is not doubled, however few of '
      'its rows open', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    final play = _skyStream(1);
    await _write(history, [play.row, _local(2), _local(3)]);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    await settle(tester);
    expect(rail.items, _itemsOf([play]));
    expect(history.limits, [
      40,
    ], reason: '3 rows where 40 were asked: the window is not doubled');
  });

  testWidgets('nothing is given until the window settles: one list, once it '
      'has grown to 160', (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    // 100 rows: the oldest 30 open, the newest 70 are local plays.
    final opening = [for (var at = 1; at <= 30; at++) _skyStream(at)];
    await _write(history, [for (final play in opening) play.row]);
    await _write(history, [for (var at = 31; at <= 100; at++) _local(at)]);
    // The view first, so that each window's rows meet it.
    views.add(_labels);
    final rail = _Rail(container)..watch();
    await _until(tester, () => rail.items != null);
    expect(history.limits, [40, 80, 160]);
    expect(
      [for (final value in rail.values) ?value.value],
      [_itemsOf(opening.reversed.take(20))],
      reason: 'no list of the windows of 40 and 80',
    );
  });

  testWidgets('a case that ends with the list left tears down: the test '
      "support's databases close their streams at once", (tester) async {
    final (:container, :views, :history, prefs: _) = await _case();
    final play = _skyStream(1);
    await history.saveProgress(play.row);
    final rail = _Rail(container)..watch();
    views.add(_labels);
    await _until(tester, () => rail.items != null);
    expect(rail.items, _itemsOf([play]));
    // The last step: the list left, which cancels its history stream. The
    // tear-down's close of the database then waits for no timer, which the
    // fake clock would never run (Ruling 3D-39, M6).
    rail.leave();
  });

  test('toString names the title, the target and the label, and no address '
      'whole', () {
    final addon = _row(
      1,
      key: 'tt0000002',
      title: 'Night Train',
      contentType: 'series',
      provider: _addonName,
      source: 'addon',
      addonUrl: 'https://addon.test/a1b2/manifest.json',
      addonType: 'series',
      lastStreamUrl: 'https://cdn.test/s/1.m3u8?sig=x',
    );
    final target = historyTargetOf(addon)!;
    final text = ContinueWatchingItem(
      addon,
      target,
      providerLabel: _addonName,
    ).toString();
    expect(text, contains('Night Train'));
    expect(text, contains(_addonName));
    expect(text, contains('$target'));
    for (final part in ['/a1b2/', '1.m3u8', 'sig=']) {
      expect(text, isNot(contains(part)), reason: part);
    }

    // Every address in it cut to its host: a provider title's, and one a
    // title holds.
    final clip = _row(
      2,
      key: 'https://alpha.test/title/secret-2',
      title: 'Clip https://cdn.test/t/secret-3',
      provider: 'dev.skystream.home.alpha',
    );
    final cut = ContinueWatchingItem(
      clip,
      historyTargetOf(clip)!,
      providerLabel: 'Alpha',
    ).toString();
    expect(cut, contains('https://alpha.test/…'));
    expect(cut, contains('https://cdn.test/…'));
    expect(cut, contains('Alpha'));
    expect(cut, isNot(contains('secret')));

    // A last stream that was a magnet link, its tracker's address
    // percent-encoded: no `scheme://` address, so cutting addresses alone
    // would let it through. Only leaving the row's own toString out keeps it
    // off (Ruling 3D-39, M5).
    final magnet = _row(
      3,
      key: 'https://alpha.test/title/3',
      title: 'Film 3',
      provider: 'dev.skystream.home.alpha',
      lastStreamUrl:
          'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567'
          '&tr=udp%3A%2F%2Ftracker.test%3A1337%2Fpasskey',
    );
    final kept = ContinueWatchingItem(
      magnet,
      historyTargetOf(magnet)!,
      providerLabel: 'Alpha',
    ).toString();
    for (final part in ['tracker.test', 'btih', 'HistoryEntry(']) {
      expect(kept, isNot(contains(part)), reason: part);
    }
  });

  test("an item goes on where it was left by the player's rule: not one barely "
      'begun, a finished one, one of no length or a live channel; and by the '
      'place of another device where that is newer', () {
    const hour = 3600000;
    // The last: by this device's place alone, which another player is told.
    for (final (why, at, length, type, elsewhere, goesOn, here) in const [
      ('ten minutes of an hour', 600000, hour, 'movie', null, true, true),
      ('its first seconds', 20000, hour, 'movie', null, false, false),
      ('its credits', 3300000, hour, 'movie', null, false, false),
      ('no length', 600000, 0, 'movie', null, false, false),
      ('a live channel', 600000, hour, 'livestream', null, false, false),
      ('further on elsewhere', 0, 0, 'movie', 0.4, true, false),
      ('its last minutes elsewhere', 600000, hour, 'movie', 0.9, true, true),
      ('finished elsewhere', 600000, hour, 'movie', 0.95, false, true),
      // The page goes on with the next one.
      ('a finished episode', 3200000, hour, 'series', null, false, false),
    ]) {
      final item = ContinueWatchingItem(
        HistoryEntry(
          titleUrl: 'https://alpha.test/title/1',
          title: 'Title 1',
          posterUrl: '',
          contentType: type,
          positionMs: at,
          durationMs: length,
          updatedAtMs: 1,
        ),
        _skyStream(1).target,
        elsewhere: elsewhere,
      );
      expect(item.resumes, goesOn, reason: why);
      expect(item.resumesHere, here, reason: why);
    }
  });
}
