// Plan 3D (Task 3D-6b, with Task 3D-7's part A; Ruling 3D-14's writes, with
// Rulings 3D-9, 3D-15 and 3D-35(a) and (b); M7, M11(e), M16(c) and (d)): what
// Home's feed writes. After a fetch that landed a section, the sections
// landed in it are its provider's snapshot, in live order, stamped with the
// clock's time, every address byte for byte; an empty answer, or a fetch
// that landed nothing, leaves the snapshot, and a save that fails changes
// nothing. At the first resolution of the choice, whenever the plugins the
// view lists change, and at each save, the snapshots of plugins with no
// installed row go, and a plugin-row read that fails, or finds none
// installed, deletes nothing. The stored name follows the name the view lists
// the chosen provider's ready entry under. And homeFeedBytesOf, the feed's
// estimate.
//
// - Each case is a testWidgets, the clock fixed at 2026-11-26 10:00.
// - The feed runs over homeContainer: FakeHomeSources, FakeHostChecks,
//   FakePluginRows, a Home-providers view the case gives through a stream,
//   and the real snapshot store over a database in memory, which notes each
//   save and retainPlugins asked of it (_Store).
// - In a case's comments, a section marked * landed in this fetch: live.
//
// Every package, plugin, provider, title and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        ProviderTitle,
        StremioTitle,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionPluginRecord,
        HomeSnapshot,
        HomeSnapshotStore,
        PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionCancelled, ExtensionFailed, ExtensionTimedOut;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';

import 'support/feed_helpers.dart';
import 'support/home_fakes.dart';

/// [provider]'s plugin's row, installed.
ExtensionPluginRecord _installed(HomeProvider provider) =>
    ExtensionPluginRecord(
      id: provider.plugin,
      name: provider.pluginName ?? provider.name,
      installedVersion: '1.0.0',
    );

/// [provider]'s plugin's row as an uninstall leaves it: kept, with no
/// installed version.
ExtensionPluginRecord _uninstalled(HomeProvider provider) =>
    ExtensionPluginRecord(
      id: provider.plugin,
      name: provider.pluginName ?? provider.name,
    );

/// A provider of a SkyStream plugin the person removed: its row is kept,
/// uninstalled.
const _goneSky = HomeProvider(
  id: 'skystream:dev.skystream.home.gone',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.home.gone'),
  name: 'Gone',
  registration: '1',
  state: SearchableState.ready,
);

/// A provider of a CloudStream plugin of which no row is left.
const _goneCs = HomeProvider(
  id: 'cs3:f0f0f0f0f0/GonePlugin/Gone Provider',
  plugin: ExtensionId(ExtensionSystem.cloudstream, 'f0f0f0f0f0/GonePlugin'),
  provider: 'Gone Provider',
  name: 'Gone Provider',
  registration: '1.0.0',
  state: SearchableState.ready,
);

/// The real snapshot store over [db], its worker inline, noting each [save]
/// and [retainPlugins] asked of it ([saves], [retained]). With [saveFailure]
/// set, each [save] fails with it and writes nothing: thrown at once while
/// [saveFailsAtOnce], else as its future's error.
final class _Store extends HomeSnapshotStore {
  _Store(super.db) : super(runInWorker: inlineWorker);

  /// Each snapshot [save] was asked for, in order.
  final saves = <HomeSnapshot>[];

  /// Each set of plugins [retainPlugins] was asked to keep, in order.
  final retained = <Set<String>>[];

  /// What each [save] fails with, when set.
  Object? saveFailure;

  /// Whether a failing [save] throws at once, rather than failing its future.
  bool saveFailsAtOnce = true;

  /// Each write asked of the real store, as a future that ends with it,
  /// however it ends.
  final _writes = <Future<void>>[];

  /// Ends once every write asked so far has ended.
  Future<void> settled() => Future.wait(_writes);

  @override
  Future<bool> save(HomeSnapshot snapshot) {
    saves.add(snapshot);
    if (saveFailure case final failure?) {
      if (saveFailsAtOnce) throw failure;
      return Future.error(failure);
    }
    final saved = super.save(snapshot);
    _writes.add(saved.then<void>((_) {}, onError: (Object _) {}));
    return saved;
  }

  @override
  Future<void> retainPlugins(Set<String> plugins) {
    retained.add({...plugins});
    final kept = super.retainPlugins(plugins);
    _writes.add(kept.then<void>((_) {}, onError: (Object _) {}));
    return kept;
  }
}

/// A store over a database in memory, closed at the case's end. Made before
/// the case's containers, so that they are disposed before it closes.
_Store _store() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  return _Store(db);
}

/// Lets the feed's writes land: [settle], then every write asked of [store]
/// so far.
Future<void> _written(WidgetTester tester, _Store store) async {
  await settle(tester);
  await store.settled();
}

void main() {
  feedTest('the snapshot is written after a fetch that landed a section, the '
      'sections landed in it alone; an empty answer leaves it', (tester) async {
    final store = _store();
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: store,
      providers: views.stream,
      plugins: FakePluginRows(records: [_installed(homeCs)]),
    );
    final snapshot = [
      storedSection('A', homeCs),
      storedSection('B', homeCs),
      storedSection('C', homeCs),
    ];
    await store.save(snapshotOf(homeCs, snapshot));
    store.saves.clear();
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    final feed = container.read(homeFeedProvider.notifier);

    // A and C land; B fails after them: [A*, B, C*], B's snapshot copy
    // shown, and the snapshot written of A and C alone (M16(d)).
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..answer(HomeAnswer(2, [liveSection('C', homeCs)]))
      ..fail(ExtensionFailed(homeCs.plugin, 'B broke'));
    await _written(tester, store);
    expect(shownIn(container).sections, [
      liveSection('A', homeCs),
      storedSection('B', homeCs),
      liveSection('C', homeCs),
    ]);
    expect(
      await store.read(homeCs.id),
      snapshotOf(homeCs, [
        liveSection('A', homeCs),
        liveSection('C', homeCs),
      ], at: ten),
    );

    // A Retry lands A, C and D, with no answer for request 1, and ends with
    // no failure: [A*, C*, D*], saved at 10:00, in live order.
    feed.retry();
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]))
      ..answer(HomeAnswer(2, [liveSection('C', homeCs, 3)]))
      ..answer(HomeAnswer(3, [liveSection('D', homeCs, 3)]))
      ..close();
    await _written(tester, store);
    final landed = [
      liveSection('A', homeCs, 3),
      liveSection('C', homeCs, 3),
      liveSection('D', homeCs, 3),
    ];
    expect(shownIn(container).sections, landed);
    final saved = snapshotOf(homeCs, landed, at: ten);
    expect(await store.read(homeCs.id), saved);
    expect(store.saves, hasLength(2));

    // An empty answer: loaded, nothing to show, and the snapshot left.
    feed.retry();
    await settle(tester);
    sources.close();
    await _written(tester, store);
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        phase: HomeFeedPhase.loaded,
        fetchedAt: ten,
      ),
    );
    expect(store.saves, hasLength(2), reason: 'nothing is saved');
    expect(await store.read(homeCs.id), saved);

    // A load that fails with nothing landed leaves it too.
    feed.retry();
    await settle(tester);
    sources.fail(ExtensionTimedOut(homeCs.plugin, const Duration(seconds: 30)));
    await _written(tester, store);
    expect(shownIn(container).phase, HomeFeedPhase.failed);
    expect(store.saves, hasLength(2), reason: 'nothing is saved');
    expect(await store.read(homeCs.id), saved);
  });

  feedTest('a resumed fetch saves what landed before its cut with what landed '
      'after; a refresh that lands a section saves too', (tester) async {
    final store = _store();
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: store,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);

    // Answers 0, 1 and 3, then a cancel the feed didn't ask for: cut, and
    // nothing saved yet.
    sources
      ..answer(
        HomeAnswer(0, [liveSection('A', homeCs), liveSection('B', homeCs)]),
      )
      ..answer(
        HomeAnswer(1, [liveSection('C', homeCs)], skipped: const {'Hidden'}),
      )
      ..answer(HomeAnswer(3, [liveSection('E', homeCs)]))
      ..fail(ExtensionCancelled(homeCs.plugin));
    await _written(tester, store);
    expect(store.saves, isEmpty, reason: 'a cut fetch has not ended');

    // Waiting, then ready: resumed at request 2; D lands, E again, the end.
    views.add(HomeProviders([pendingOf(homeCs)]));
    await settle(tester);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.from, 2);
    sources
      ..answer(HomeAnswer(2, [liveSection('D', homeCs)]))
      ..answer(HomeAnswer(3, [liveSection('E', homeCs, 3)]))
      ..close();
    await _written(tester, store);
    final whole = [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
      liveSection('C', homeCs),
      liveSection('D', homeCs),
      liveSection('E', homeCs, 3),
    ];
    expect(shownIn(container).sections, whole);
    expect(store.saves, hasLength(1));
    expect(await store.read(homeCs.id), snapshotOf(homeCs, whole, at: ten));

    // A new registration's refresh, at background, lands and ends as a load
    // does: saved.
    final updated = HomeProvider(
      id: homeCs.id,
      plugin: homeCs.plugin,
      provider: homeCs.provider,
      name: homeCs.name,
      registration: '1.1.0',
      state: homeCs.state,
    );
    views.add(HomeProviders([updated]));
    await settle(tester);
    expect(sources.calls, hasLength(3));
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs, 1)]))
      ..close();
    await _written(tester, store);
    expect(shownIn(container).sections, [liveSection('A', homeCs, 1)]);
    expect(store.saves, hasLength(2));
    expect(
      await store.read(homeCs.id),
      snapshotOf(homeCs, [liveSection('A', homeCs, 1)], at: ten),
    );
  });

  feedTest('the snapshot and the live answer keep every art address byte for '
      'byte', (tester) async {
    final store = _store();
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: store,
      providers: views.stream,
    );
    // A title whose art addresses hold a query, %20 and Ü, as the provider
    // sent them, and no header, which a snapshot keeps none of.
    const title = BrowseItem(
      title: 'Ünïcode ✓',
      target: ProviderTitle(
        ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/HomePlugin'),
        'https://home.test/title/Ü?id=1&q=a%20b',
        provider: 'Home Provider',
        name: 'Ünïcode ✓',
      ),
      posterUrl: 'https://img.home.test/Ü/poster.jpg?w=342&s=a%20b',
      backdropUrl: 'https://img.home.test/b%20d/Ü.jpg?x=1&y=%C3%9C',
      logoUrl: 'https://img.home.test/logo.png?t=Ü%20&v=2',
      type: MultimediaContentType.series,
      year: 2021,
      score: 8.5,
    );
    const live = HomeSection('Art', [title], live: true);
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    sources
      ..answer(const HomeAnswer(0, [live]))
      ..close();
    await _written(tester, store);

    // Saved and read back: each address exactly as it was sent.
    final item = (await store.read(homeCs.id))!.sections.single.items.single;
    expect(item.address, 'https://home.test/title/Ü?id=1&q=a%20b');
    expect(item.posterUrl, title.posterUrl);
    expect(item.backdropUrl, title.backdropUrl);
    expect(item.logoUrl, title.logoUrl);
    expect(item.posterUrl!.codeUnits, title.posterUrl!.codeUnits);

    // Shown again from the snapshot, as the next build shows it: the same
    // title as the live one, not live.
    container.invalidate(homeFeedProvider);
    await settle(tester);
    expect(shownIn(container).sections, [
      const HomeSection('Art', [title]),
    ]);
    expect(shownIn(container).sections.single.items.single, title);
  });

  feedTest("homeFeedBytesOf counts each title's own strings and headers, "
      "then its target's, and the objects", (tester) async {
    const target = ProviderTitle(
      ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/HomePlugin'),
      'https://home.test/dune',
      provider: 'Home Provider',
      name: 'Dune',
    );
    const section = HomeSection('Popular', [
      BrowseItem(
        title: 'Dune',
        target: target,
        posterUrl: 'https://img.test/p.jpg',
        backdropUrl: 'https://img.test/b.jpg',
        logoUrl: 'https://img.test/l.png',
        artHeaders: {'Referer': 'https://home.test'},
        type: MultimediaContentType.movie,
        year: 2021,
        score: 8.4,
      ),
    ], live: true);
    // The title's own strings: its title, 4 units, and its poster, backdrop
    // and logo, 22 each; its one header, 7 and 17; its target's plugin id
    // 21, address 22, provider 13 and name 4; 160 for the title; the
    // section's key, 7, and 64 for the section. Two bytes a unit.
    const own = 2 * (4 + 22 + 22 + 22);
    const headers = 2 * (7 + 17);
    const targets = 2 * (21 + 22 + 13 + 4);
    const expected = own + headers + targets + 160 + 2 * 7 + 64;
    expect(expected, 546);
    expect(homeFeedBytesOf([section]), expected);
    expect(homeFeedBytesOf([section, section]), 2 * expected);
    expect(homeFeedBytesOf(const []), 0);

    // A unit is UTF-16's: 'É🎬', of a letter and a surrogate pair, is three.
    // A title with none of its own art, and no header, counts its target.
    const plain = BrowseItem(
      title: 'É🎬',
      target: ProviderTitle(ExtensionId(ExtensionSystem.skystream, 'p'), 'a'),
    );
    expect(
      homeFeedBytesOf(const [
        HomeSection('K', [plain]),
      ]),
      2 * (3 + 1 + 1) + 160 + 2 * 1 + 64,
    );

    // Every address and word of any target: a Stremio title's type, id,
    // add-on ref and name; a TMDB or an AniList title's name.
    int targetBytes(BrowseItem item) =>
        homeFeedBytesOf([
          HomeSection('', [item]),
        ]) -
        2 * item.title.length -
        160 -
        64;
    expect(
      targetBytes(
        const BrowseItem(
          title: 't',
          target: StremioTitle(
            'movie',
            'tt0111161',
            addonRef: '0123456789abcdef',
            name: 'Dune',
          ),
        ),
      ),
      2 * (5 + 9 + 16 + 4),
    );
    expect(
      targetBytes(
        const BrowseItem(
          title: 't',
          target: TmdbTitle(TmdbKind.movie, 438631, name: 'Dune'),
        ),
      ),
      2 * 4,
    );
    expect(
      targetBytes(
        const BrowseItem(
          title: 't',
          target: AniListTitle(21, name: 'One Piece'),
        ),
      ),
      2 * 9,
    );
  });

  feedTest("the stored name follows the provider's name when the feed sees "
      'it', (tester) async {
    final store = _store();

    // The chosen provider, listed under the name stored: nothing written.
    final prefs = await chosen(homeCs, name: 'Home Provider');
    final names = <String?>[];
    final watching = prefs.watch(PrefKeys.activeProviderName).listen(names.add);
    addTearDown(watching.cancel);
    final views = homeViews();
    final container = homeContainer(
      preferences: prefs,
      snapshots: store,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(names, ['Home Provider'], reason: 'no write');

    // Listed under a new name: written, once.
    final renamed = entryOf(homeCs, name: 'Home Provider II');
    views.add(HomeProviders([alphaBase, renamed]));
    await settle(tester);
    expect(prefs.peek(PrefKeys.activeProviderName), 'Home Provider II');
    expect(names, ['Home Provider', 'Home Provider II']);
    views.add(HomeProviders([renamed]));
    await settle(tester);
    expect(names, ['Home Provider', 'Home Provider II']);

    // Gone from the view: the stored name stays, and names it (Ruling 3D-9).
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(
      container.read(homeFeedProvider),
      HomeFeedUnavailable(providerId: homeCs.id, name: 'Home Provider II'),
    );
    expect(names, ['Home Provider', 'Home Provider II']);

    // A choice with no stored name, as a migrated one has: the name the
    // view lists it under, the first time the feed sees it.
    final migrated = await chosen(alphaSub);
    final subViews = homeViews();
    homeContainer(
      preferences: migrated,
      snapshots: store,
      providers: subViews.stream,
    ).listen(homeFeedProvider, (_, _) {});
    subViews.add(const HomeProviders([alphaSub]));
    await settle(tester);
    expect(migrated.peek(PrefKeys.activeProviderName), 'Alpha One');

    // A failed plugin's entry, which the view still lists under the chosen
    // id, names the provider not available itself (Ruling 3D-9), and writes
    // nothing: the stored name is the ready entry's alone (Ruling 3D-35(a)).
    final failing = await chosen(alphaBase, name: 'Alpha');
    final failedViews = homeViews();
    final failed = homeContainer(
      preferences: failing,
      snapshots: store,
      providers: failedViews.stream,
    );
    listenToFeed(failed);
    failedViews.add(
      HomeProviders([
        entryOf(alphaBase, name: 'Alpha Listed', state: SearchableState.failed),
      ]),
    );
    await settle(tester);
    expect(
      failed.read(homeFeedProvider),
      HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha Listed'),
    );
    expect(failing.peek(PrefKeys.activeProviderName), 'Alpha');
  });

  feedTest('the stored name comes from the ready entry alone: a pending '
      "plugin-wide entry under its row's name writes nothing, the ready entry "
      "then the manifest's name, once; a failed entry writes nothing", (
    tester,
  ) async {
    final store = _store();
    // A SkyStream base provider chosen with no stored name, as a migrated
    // choice has one.
    final prefs = await chosen(alphaBase);
    final names = <String?>[];
    final watching = prefs.watch(PrefKeys.activeProviderName).listen(names.add);
    addTearDown(watching.cancel);
    final views = homeViews();
    final container = homeContainer(
      preferences: prefs,
      snapshots: store,
      providers: views.stream,
    );
    listenToFeed(container);
    await settle(tester);

    // At start-up its plugin isn't registered yet: the view lists the
    // plugin's one entry, pending, under its row's name and the base
    // provider's id. Nothing is written.
    views.add(
      HomeProviders([
        HomeProvider(
          id: alphaBase.id,
          plugin: alphaBase.plugin,
          name: 'Alpha Row',
          state: SearchableState.pending,
        ),
      ]),
    );
    await settle(tester);
    expect(prefs.peek(PrefKeys.activeProviderName), isNull);

    // Registered: the ready base provider, under its manifest's name, is
    // written once.
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(prefs.peek(PrefKeys.activeProviderName), 'Alpha');
    expect(names, [null, 'Alpha'], reason: 'one write');

    // Failed at its next registration: its entry, under its row's name,
    // names the provider not available, and writes nothing.
    views.add(
      HomeProviders([
        entryOf(alphaBase, name: 'Alpha Row', state: SearchableState.failed),
      ]),
    );
    await settle(tester);
    expect(
      container.read(homeFeedProvider),
      HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha Row'),
    );
    expect(names, [null, 'Alpha'], reason: 'a failed entry writes nothing');
  });

  feedTest("a removed plugin's snapshot is deleted when the feed resolves its "
      'choice', (tester) async {
    final store = _store();
    // Alpha's and HomePlugin's rows are installed; Gone's is kept
    // uninstalled; GonePlugin has no row.
    final rows = [
      _installed(homeCs),
      _installed(alphaSub),
      _uninstalled(_goneSky),
    ];
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: store,
      providers: views.stream,
      plugins: FakePluginRows(records: rows),
    );
    for (final provider in [homeCs, alphaSub, _goneSky, _goneCs]) {
      await store.save(snapshotOf(provider, [storedSection('A', provider)]));
    }
    Future<Set<String>> stored() async => {
      for (final provider in [homeCs, alphaSub, _goneSky, _goneCs])
        if (await store.read(provider.id) != null) provider.id,
    };

    // Before the view resolves the choice, nothing goes.
    listenToFeed(container);
    await _written(tester, store);
    expect(store.retained, isEmpty);
    expect(await stored(), {homeCs.id, alphaSub.id, _goneSky.id, _goneCs.id});

    // The view resolves it: the snapshots of plugins with an installed row
    // stay, each row's key formed as a snapshot's plugin.
    views.add(const HomeProviders([homeCs, alphaSub]));
    await _written(tester, store);
    expect(store.retained, [
      {homeCs.plugin.key, alphaBase.plugin.key},
    ]);
    expect(await stored(), {homeCs.id, alphaSub.id});

    // Alpha removed, then a save: the plugins are kept again at the save.
    rows[1] = _uninstalled(alphaSub);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await _written(tester, store);
    expect(store.retained.last, {homeCs.plugin.key});
    expect(await stored(), {homeCs.id});
  });

  feedTest('the plugins are kept at the first resolution, whenever the '
      "view's plugins change, and at each save; a view value with the same "
      'plugins reads no plugin row', (tester) async {
    final store = _store();
    final rows = [_installed(homeCs), _installed(alphaSub)];
    final plugins = FakePluginRows(records: rows);
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: store,
      providers: views.stream,
      plugins: plugins,
    );
    await store.save(snapshotOf(alphaSub, [storedSection('A', alphaSub)]));
    store.saves.clear();
    listenToFeed(container);

    // The first resolution after the start: both systems' rows read, and
    // the plugins with an installed row kept.
    views.add(HomeProviders([homeCs, pendingOf(alphaSub)]));
    await _written(tester, store);
    expect(plugins.reads, hasLength(2));
    expect(store.retained, [
      {homeCs.plugin.key, alphaBase.plugin.key},
    ]);

    // Values with the same plugins, an entry pending then ready and an
    // entry renamed, read no row and keep nothing.
    plugins.reads.clear();
    views.add(const HomeProviders([homeCs, alphaSub]));
    await _written(tester, store);
    final renamed = entryOf(homeCs, name: 'Home Provider II');
    views.add(HomeProviders([renamed, alphaSub]));
    await _written(tester, store);
    expect(plugins.reads, isEmpty, reason: 'the same plugins read no row');
    expect(store.retained, hasLength(1));
    expect(await store.read(alphaSub.id), isNotNull);

    // Alpha's entries leave the view, as its uninstall takes them: the rows
    // are read, the plugins kept, and Alpha's snapshot goes.
    rows[1] = _uninstalled(alphaSub);
    views.add(HomeProviders([renamed]));
    await _written(tester, store);
    expect(plugins.reads, hasLength(2));
    expect(store.retained, [
      {homeCs.plugin.key, alphaBase.plugin.key},
      {homeCs.plugin.key},
    ]);
    expect(await store.read(alphaSub.id), isNull);

    // A save keeps them too.
    plugins.reads.clear();
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await _written(tester, store);
    expect(store.saves, hasLength(1));
    expect(plugins.reads, hasLength(2));
    expect(store.retained, hasLength(3));
    expect(store.retained.last, {homeCs.plugin.key});
  });

  feedTest('a feed built over a view that resolves its choice already writes '
      'at that resolution', (tester) async {
    final store = _store();
    final prefs = await chosen(homeCs, name: 'Home Provider');
    final views = homeViews();
    final container = homeContainer(
      preferences: prefs,
      snapshots: store,
      providers: views.stream,
      plugins: FakePluginRows(
        records: [_installed(homeCs), _uninstalled(_goneSky)],
      ),
    );
    await store.save(snapshotOf(_goneSky, [storedSection('A', _goneSky)]));

    // The view, kept alive, has its value before the feed is first read, as
    // when a changed choice builds the feed again.
    container.listen(homeProvidersProvider, (_, _) {});
    views.add(HomeProviders([entryOf(homeCs, name: 'Home Provider II')]));
    await settle(tester);
    expect(store.retained, isEmpty);
    expect(prefs.peek(PrefKeys.activeProviderName), 'Home Provider');

    listenToFeed(container);
    await _written(tester, store);
    expect(prefs.peek(PrefKeys.activeProviderName), 'Home Provider II');
    expect(store.retained, [
      {homeCs.plugin.key},
    ]);
    expect(await store.read(_goneSky.id), isNull);
  });

  feedTest('a plugin-row read that fails, or finds no installed row, deletes '
      'no snapshot', (tester) async {
    final store = _store();
    final installed = [_installed(homeCs), _installed(alphaSub)];
    final failure = StateError('the disk failed');
    for (final (what, plugins) in [
      (
        'every read failing',
        FakePluginRows(records: installed, failure: failure),
      ),
      (
        "CloudStream's read failing",
        FakePluginRows(
          records: installed,
          failure: failure,
          failing: {ExtensionSystem.cloudstream},
        ),
      ),
      (
        "SkyStream's read failing",
        FakePluginRows(
          records: installed,
          failure: failure,
          failing: {ExtensionSystem.skystream},
        ),
      ),
      (
        'no row installed',
        FakePluginRows(records: [_uninstalled(homeCs), _uninstalled(alphaSub)]),
      ),
      ('no row at all', FakePluginRows()),
    ]) {
      for (final provider in [homeCs, alphaSub, _goneSky]) {
        await store.save(snapshotOf(provider, [storedSection('A', provider)]));
      }
      store.retained.clear();
      final sources = FakeHomeSources();
      final views = homeViews();
      final container = homeContainer(
        preferences: await chosen(homeCs),
        sources: sources,
        snapshots: store,
        providers: views.stream,
        plugins: plugins,
      );
      listenToFeed(container);
      // A resolution of the choice, and a save.
      views.add(const HomeProviders([homeCs, alphaSub]));
      await settle(tester);
      sources
        ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
        ..close();
      await _written(tester, store);

      expect(plugins.reads, isNotEmpty, reason: what);
      expect(store.retained, isEmpty, reason: '$what: nothing is kept');
      for (final provider in [homeCs, alphaSub, _goneSky]) {
        expect(
          await store.read(provider.id),
          isNotNull,
          reason: "$what: ${provider.id}'s snapshot stays",
        );
      }
    }
  });

  feedTest('a snapshot save that fails changes nothing on screen, and no '
      'error escapes', (tester) async {
    final store = _store();
    for (final atOnce in [true, false]) {
      store
        ..saveFailure = null
        ..saves.clear();
      final before = snapshotOf(homeCs, [
        storedSection('A', homeCs),
        storedSection('B', homeCs),
      ]);
      await store.save(before);
      store
        ..saveFailure = StateError('the disk is full')
        ..saveFailsAtOnce = atOnce
        ..saves.clear();
      final sources = FakeHomeSources();
      final views = homeViews();
      final container = homeContainer(
        preferences: await chosen(homeCs),
        sources: sources,
        snapshots: store,
        providers: views.stream,
      );
      final states = listenToFeed(container);
      views.add(const HomeProviders([homeCs]));
      await settle(tester);
      sources
        ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
        ..close();
      await _written(tester, store);

      final loaded = HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: [liveSection('A', homeCs)],
        phase: HomeFeedPhase.loaded,
        fetchedAt: ten,
      );
      final reason = atOnce ? 'thrown at once' : 'a failed future';
      expect(store.saves, hasLength(1), reason: '$reason: the save was asked');
      expect(states.last, loaded, reason: reason);
      final heard = states.length;
      await _written(tester, store);
      expect(states, hasLength(heard), reason: '$reason: nothing more shows');
      expect(await store.read(homeCs.id), before, reason: reason);

      // The feed goes on: a Retry loads, and lands.
      container.read(homeFeedProvider.notifier).retry();
      await settle(tester);
      sources
        ..answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]))
        ..close();
      await _written(tester, store);
      expect(shownIn(container).sections, [
        liveSection('A', homeCs, 3),
      ], reason: reason);
      expect(shownIn(container).phase, HomeFeedPhase.loaded, reason: reason);
    }
  });

  feedTest('a write after an await lands only while the feed is open and its '
      'start current', (tester) async {
    final store = _store();
    final plugins = FakePluginRows(records: [_installed(homeCs)])
      ..hold = Completer<void>();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      snapshots: store,
      providers: views.stream,
      plugins: plugins,
    );
    await store.save(snapshotOf(_goneSky, [storedSection('A', _goneSky)]));

    // Resolved ready, then not available, then ready again (a start again):
    // three resolutions, whose plugin-row reads are held.
    listenToFeed(container);
    for (final view in const [
      HomeProviders([homeCs]),
      HomeProviders([alphaBase]),
      HomeProviders([homeCs]),
    ]) {
      views.add(view);
      await settle(tester);
    }
    expect(
      plugins.reads.where((system) => system == ExtensionSystem.skystream),
      hasLength(3),
      reason: 'each resolution reads the rows',
    );
    plugins.hold!.complete();
    await _written(tester, store);
    expect(store.retained, [
      {homeCs.plugin.key},
    ], reason: 'only the current start keeps the plugins');
    expect(await store.read(_goneSky.id), isNull);

    // A read held while the feed closes keeps nothing after it.
    await store.save(snapshotOf(_goneSky, [storedSection('A', _goneSky)]));
    store.retained.clear();
    plugins.hold = Completer<void>();
    views.add(const HomeProviders([homeCs, alphaBase]));
    await settle(tester);
    await container.read(homeChoiceProvider.notifier).chooseNothing();
    await settle(tester);
    expect(container.read(homeFeedProvider), const HomeFeedIdle(nothing: true));
    plugins.hold!.complete();
    await _written(tester, store);
    expect(store.retained, isEmpty);
    expect(await store.read(_goneSky.id), isNotNull);
  });
}
