// The provider of a hub's shelf (plan 6C-4), over the real stores with a
// database in memory: a whole view after each change, one reading at a time;
// nothing read while nobody listens; and freed two minutes after the last
// listener went, on a fake clock.
import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider;
import 'package:skystream/common/data/data_providers.dart' as data;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioPlatformName;

const _sky = ExtensionSystem.skystream;
const _a = 'https://a.test/repo.json';

ExtensionId _id(String name) => ExtensionId(_sky, name);

String _listing(List<String> plugins) => jsonEncode({
  'manifest': {
    'name': 'A',
    'id': 'a',
    'pluginLists': ['https://a.test/l.json'],
  },
  'lists': [
    {
      'url': 'https://a.test/l.json',
      'plugins': [
        for (final id in plugins) {'packageName': id, 'version': 1},
      ],
    },
  ],
});

final class _App {
  _App() : db = AppDatabase.memory() {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        data.extensionRepositoryStoreProvider.overrideWithValue(
          _Repositories(db, this),
        ),
        data.extensionPluginStoreProvider.overrideWithValue(_Plugins(db, this)),
        extensionLogProvider.overrideWithValue(
          (line, {warning = false}) => log.add(line),
        ),
      ],
    );
  }

  final AppDatabase db;
  late final ProviderContainer container;

  /// What the extension log got.
  final log = <String>[];

  /// How often the shelf asked which repositories there are, which each of its
  /// readings does, and how often for the list of one.
  int readings = 0;
  int listsAsked = 0;

  /// How often the plugins' rows were read, by a watch or for themselves.
  int pluginReads = 0;

  /// While set, a reading that needs the details of what is installed waits
  /// for it; [atDetails] says that one does.
  Completer<void>? holdDetails;
  final atDetails = Completer<void>();

  /// The errors a test puts among what the watch of the plugins gives, and
  /// what a reading of the repositories fails with, when set.
  final watchErrors = StreamController<Object>.broadcast();
  Object? readError;

  /// Every view a listener heard.
  final heard = <ShelfView>[];

  ExtensionPluginStore get plugins =>
      container.read(data.extensionPluginStoreProvider);
  ExtensionRepositoryStore get repositories =>
      container.read(data.extensionRepositoryStoreProvider);
  ExtensionFailureStore get failures =>
      container.read(data.extensionFailureStoreProvider);

  ProviderSubscription<AsyncValue<ShelfView>> listen() =>
      container.listen(extensionShelfProvider(_sky), (_, next) {
        if (next case AsyncData(:final value)) heard.add(value);
      }, fireImmediately: true);

  /// Waits for a view that [test] holds of, the last one heard.
  Future<ShelfView> until(
    bool Function(ShelfView view) test, {
    Duration within = const Duration(seconds: 30),
  }) async {
    final end = DateTime.now().add(within);
    while (heard.isEmpty || !test(heard.last)) {
      if (DateTime.now().isAfter(end)) fail('it did not come');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return heard.last;
  }

  Future<void> repository(List<String> plugins, {required int minute}) async {
    final at = DateTime.utc(2026, 1, 1, 0, minute);
    await repositories.upsert(
      ExtensionRepository(
        system: _sky,
        url: _a,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2025),
      ),
    );
    await repositories.recordCheck(
      _sky,
      _a,
      at: at,
      updatedAt: at,
      listingJson: _listing(plugins),
    );
  }
}

final class _Repositories extends ExtensionRepositoryStore {
  _Repositories(super.db, this._app);

  final _App _app;

  @override
  Future<List<ExtensionRepository>> list(ExtensionSystem system) async {
    _app.readings++;
    if (_app.readError case final error?) throw error;
    return super.list(system);
  }

  @override
  Future<({ExtensionRepository row, String? listingJson})?> withListing(
    ExtensionSystem system,
    String url,
  ) {
    _app.listsAsked++;
    return super.withListing(system, url);
  }
}

final class _Plugins extends ExtensionPluginStore {
  _Plugins(super.db, this._app);

  final _App _app;

  @override
  Future<List<ExtensionPluginRecord>> list(ExtensionSystem system) {
    _app.pluginReads++;
    return super.list(system);
  }

  @override
  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) {
    late final StreamSubscription<Object?> rows;
    late final StreamSubscription<Object> errors;
    late final StreamController<List<ExtensionPluginRecord>> both;
    both = StreamController(
      onListen: () {
        rows = super.watch(system).listen((rows) {
          _app.pluginReads++;
          both.add(rows);
        });
        errors = _app.watchErrors.stream.listen(both.addError);
      },
      onCancel: () async {
        await rows.cancel();
        await errors.cancel();
      },
    );
    return both.stream;
  }

  @override
  Future<List<(ExtensionPluginRecord, String?)>> installedWithDetails(
    ExtensionSystem system,
  ) async {
    if (_app.holdDetails case final hold?) {
      if (!_app.atDetails.isCompleted) _app.atDetails.complete();
      await hold.future;
    }
    return super.installedWithDetails(system);
  }
}

_App _app() {
  final app = _App();
  addTearDown(() async {
    app.container.dispose();
    await app.db.close();
  });
  return app;
}

Future<void> _eventually(bool Function() test) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (!test()) {
    if (DateTime.now().isAfter(end)) fail('it did not come');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('a change of a repository, an extension or a failure gives a view of '
      'it, and no row goes meanwhile', () async {
    final app = _app();
    await app.repository(['x.one'], minute: 1);
    app.listen();
    await app.until((view) => view.repositories?.length == 1);

    await app.plugins.setInstalled(_id('x.one'), version: '1');
    await app.until((view) => view.installed.length == 1);
    await app.failures.record(_id('x.one'), 'load', 'it threw');
    await app.until((view) => view.installed.single.failure != null);
    // The same failure again: only its count moves.
    await app.failures.record(_id('x.one'), 'load', 'it threw');
    await app.until((view) => view.installed.single.failure!.attempts == 2);
    await app.repository(['x.one', 'x.two'], minute: 2);
    await app.until((view) => view.repositories!.single.items!.length == 2);

    final whole = app.heard.indexWhere((view) => view.repositories != null);
    for (final view in app.heard.skip(whole)) {
      expect(view.repositories, hasLength(1));
      expect(view.repositories!.single.items, isNotEmpty);
    }
  });

  test("another system's rows give no view", () async {
    final app = _app();
    await app.repository(['x.one'], minute: 1);
    app.listen();
    await app.until((view) => view.repositories != null);
    final before = app.heard.length;

    const other = ExtensionId(ExtensionSystem.cloudstream, 'x/one');
    await app.plugins.setInstalled(other, version: '1');
    await app.failures.record(other, 'load', 'it threw');
    // A change of its own comes after them, and is the one view.
    await app.plugins.setInstalled(_id('x.one'), version: '1');
    await app.until((view) => view.installed.isNotEmpty);

    expect(app.heard.length, before + 1);
  });

  test('a change that comes while a reading runs is read after it', () async {
    final app = _app();
    await app.repository(['x.one'], minute: 1);
    // No repository lists it, so the reading ends with its details: by then it
    // has the repositories it tells of.
    await app.plugins.setInstalled(
      _id('x.gone'),
      version: '1',
      detailsJson: '{"name": "Gone"}',
    );
    final hold = app.holdDetails = Completer<void>();
    app.listen();
    await app.atDetails.future;

    await app.repository(['x.one', 'x.two'], minute: 2);
    // The change is heard before the reading goes on.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    hold.complete();

    await app.until(
      (view) => view.repositories?.single.items?.length == 2,
      within: const Duration(seconds: 5),
    );
  });

  test('a change of what is installed reads its rows once', () async {
    final app = _app();
    await app.repository(['x.one'], minute: 1);
    app.listen();
    await app.until((view) => view.repositories?.length == 1);
    app.pluginReads = 0;

    await app.plugins.setInstalled(_id('x.one'), version: '1');
    await app.until((view) => view.installed.length == 1);

    expect(app.pluginReads, 1);
  });

  group('a database that fails', () {
    // Riverpod makes a provider that failed anew after 200 ms.
    const retried = Duration(milliseconds: 500);
    final error = StateError('no rows of https://a.test/k3y7q2m9x/repo.json');

    Future<_App> opened() async {
      final app = _app();
      await app.repository(['x.one'], minute: 1);
      app.listen();
      await app.until((view) => view.repositories?.length == 1);
      app.listsAsked = 0;
      return app;
    }

    Future<void> goesOn(_App app) async {
      final whole = app.heard.length;
      await Future<void>.delayed(retried);
      final now = app.container.read(extensionShelfProvider(_sky));
      expect(now.hasError, isFalse);
      expect(app.heard, hasLength(whole), reason: 'the view stands');
      expect(app.log.single, 'skystream shelf: not read (StateError)');

      app.readError = null;
      await app.plugins.setInstalled(_id('x.one'), version: '1');
      final view = await app.until((view) => view.installed.length == 1);
      expect(view.repositories!.single.items, hasLength(1));
      expect(app.listsAsked, 0, reason: 'and no list is read again');
    }

    test(
      'under a watch leaves the view, and the next change is read',
      () async {
        final app = await opened();
        app.watchErrors.add(error);
        await goesOn(app);
      },
    );

    test('in a reading leaves the view, and the next change is read', () async {
      final app = await opened();
      app.readError = error;
      await app.failures.record(_id('x.one'), 'load', 'it threw');
      await _eventually(() => app.log.isNotEmpty);
      await goesOn(app);
    });
  });

  test("CloudStream's hub has its own rows, and none of SkyStream's", () async {
    const url = 'https://b.test/repo.json';
    final app = _app();
    await app.repository(['x.one'], minute: 1);
    await app.plugins.setInstalled(_id('x.one'), version: '1');
    await app.repositories.upsert(
      ExtensionRepository(
        system: ExtensionSystem.cloudstream,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        name: 'B',
        addedAt: DateTime.utc(2025),
      ),
    );
    final id = ExtensionId(
      ExtensionSystem.cloudstream,
      '${ExtensionIds.cloudStreamSlug(url)}/Beta',
    );
    await app.plugins.setInstalled(
      id,
      version: '3',
      repositoryUrl: url,
      name: 'Beta',
    );
    ShelfView? shown;
    app.container.listen(
      extensionShelfProvider(ExtensionSystem.cloudstream),
      (_, next) => shown = next.value ?? shown,
      fireImmediately: true,
    );
    await _eventually(() => shown?.repositories != null);
    expect(shown!.installed.single.item.id, id);
    expect(shown!.repositories!.single.name, 'B');
  });

  test("Nuvio's hub hears a switch, and what was seen", () async {
    const nuvio = ExtensionSystem.nuvio;
    const url = 'https://c.test/manifest.json';
    final app = _app();
    await app.repositories.upsert(
      ExtensionRepository(
        system: nuvio,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2025),
      ),
    );
    await app.repositories.markPackagesSeen(nuvio, url, ['one']);
    final at = DateTime.utc(2026);
    await app.repositories.recordCheck(
      nuvio,
      url,
      at: at,
      updatedAt: at,
      listingJson: jsonEncode({
        'name': 'C',
        'version': '1.0.0',
        'scrapers': [
          for (final id in ['one', 'two']) {'id': id, 'filename': '$id.js'},
          {
            'id': 'away',
            'filename': 'away.js',
            'disabledPlatforms': [nuvioPlatformName()],
          },
        ],
      }),
    );
    ShelfView? shown;
    app.container.listen(
      extensionShelfProvider(nuvio),
      (_, next) => shown = next.value ?? shown,
      fireImmediately: true,
    );
    List<String> on() => [
      for (final one in shown?.installed ?? const <ShelfInstalled>[])
        one.item.name,
    ];
    int fresh() =>
        shown!.repositories!.single.items!.where((item) => item.isNew).length;
    await _eventually(() => on().length == 2);
    expect(on(), ['one', 'two']);
    expect(fresh(), 1);

    await app.plugins.setAllEnabled({ExtensionIds.nuvio(url, 'one'): false});
    await _eventually(() => on().length == 1);
    expect(on(), ['two']);
    expect(fresh(), 1);

    await app.repositories.markPackagesSeen(nuvio, url, ['two']);
    await _eventually(() => fresh() == 0);
    expect(on(), ['two']);
  });

  test("Stremio's says each add-on, off or on, and follows a switch and a "
      'move', () async {
    const stremio = ExtensionSystem.stremio;
    const one = 'https://one.invalid/manifest.json';
    const two = 'https://two.invalid/manifest.json';
    final app = _app();
    final at = DateTime.utc(2026);
    for (final (position, url) in [one, two].indexed) {
      await app.repositories.upsert(
        ExtensionRepository(
          system: stremio,
          url: url,
          kind: ExtensionRepository.addonKind,
          state: ExtensionRepository.activeState,
          addedAt: at,
          position: position,
          enabled: position == 0,
        ),
      );
      await app.repositories.recordCheck(
        stremio,
        url,
        at: at,
        updatedAt: at,
        listingJson: jsonEncode({
          'id': 'invalid.$position',
          'name': 'Add-on $position',
          'resources': ['stream'],
        }),
      );
    }
    ShelfView? shown;
    app.container.listen(
      extensionShelfProvider(stremio),
      (_, next) => shown = next.value,
      fireImmediately: true,
    );
    List<String?> names() => [
      for (final one in shown?.repositories ?? const <ShelfRepository>[])
        one.name,
    ];
    await _eventually(() => names().length == 2);
    expect(names(), ['Add-on 0', 'Add-on 1']);
    expect(shown!.installed, hasLength(1));

    await app.repositories.setEnabled(stremio, two, true);
    await _eventually(() => shown!.installed.length == 2);

    await app.repositories.reorder(stremio, [two, one]);
    await _eventually(() => names().first == 'Add-on 1');
    expect(names(), ['Add-on 1', 'Add-on 0']);
  });

  group('nobody listens', () {
    test('it is kept for two minutes, then freed', () {
      fakeAsync((time) {
        final app = _App();
        unawaited(app.plugins.setInstalled(_id('x.one'), version: '1'));
        time.flushMicrotasks();
        final provider = extensionShelfProvider(_sky);
        final hub = app.listen();
        time.elapse(const Duration(seconds: 1));
        expect(app.heard.last.installed, hasLength(1));

        hub.close();
        time.elapse(const Duration(minutes: 1, seconds: 59));
        expect(app.container.read(provider.exists), isTrue);
        // Back in time: the clock starts anew when that one goes.
        final again = app.listen();
        expect(app.heard.last.installed, hasLength(1));
        time.elapse(const Duration(minutes: 5));
        expect(app.container.read(provider.exists), isTrue);
        again.close();
        time.elapse(const Duration(minutes: 1, seconds: 59));
        expect(app.container.read(provider.exists), isTrue);
        time.elapse(const Duration(seconds: 2));
        expect(app.container.read(provider.exists), isFalse);

        app.container.dispose();
        unawaited(app.db.close());
        time.elapse(const Duration(seconds: 1));
      });
    });

    // As under another page, whose route pauses what is below it.
    test('one that was paused for longer is kept for two minutes too, once it '
        'goes', () {
      fakeAsync((time) {
        final app = _App();
        unawaited(app.plugins.setInstalled(_id('x.one'), version: '1'));
        time.flushMicrotasks();
        final provider = extensionShelfProvider(_sky);
        final hub = app.listen();
        time.elapse(const Duration(seconds: 1));

        hub.pause();
        time.elapse(const Duration(minutes: 3));
        expect(app.container.read(provider.exists), isTrue);
        hub.resume();
        time.elapse(const Duration(seconds: 1));
        hub.close();
        time.elapse(const Duration(minutes: 1, seconds: 59));
        expect(app.container.read(provider.exists), isTrue);
        time.elapse(const Duration(seconds: 2));
        expect(app.container.read(provider.exists), isFalse);

        app.container.dispose();
        unawaited(app.db.close());
        time.elapse(const Duration(seconds: 1));
      });
    });

    test('nothing is read, and who comes back hears what changed', () async {
      final app = _app();
      await app.plugins.setInstalled(_id('x.one'), version: '1');
      final hub = app.listen();
      await app.until((view) => view.installed.length == 1);
      hub.close();
      await pumpEventQueue();
      // A closed listener hears nothing in any case: what counts is that the
      // stores are left alone.
      app
        ..readings = 0
        ..pluginReads = 0;

      await app.plugins.setInstalled(_id('x.two'), version: '1');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((app.readings, app.pluginReads), (0, 0));

      app.listen();
      expect(app.heard.last.installed, hasLength(1), reason: 'as it was');
      await app.until((view) => view.installed.length == 2);
    });
  });
}
