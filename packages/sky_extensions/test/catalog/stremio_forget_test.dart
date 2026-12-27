// Forgetting an add-on that is removed, and one that a new setup replaced; what a
// cut-off left; an add-on that needs its website first; and moving one by one
// place (6G-R8 to 6G-R11).
//
// An address can hold a person's key, and so do these, made up as they are: no
// matcher gets one. Ask with a bool and name the place.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import '../../../sky_data/test/support/open_file.dart';
import '../../../sky_data/test/support/rows_text.dart';
import '../stremio/stremio_rig.dart' show FakeStremioAnswer, RigAddon;
import '../stremio/stremio_runtime_rig.dart';
import 'catalog_rig.dart' show CatalogRig, catalogRig;

const _stremio = ExtensionSystem.stremio;
const _active = ExtensionRepository.activeState;
const _removed = ExtensionRepository.removedState;

/// What both of the first two addresses hold, and what each does.
const _anyKey = 'made-up';
const _firstKey = 'made-up-first';

const _one = 'https://one.invalid/$_firstKey/manifest.json';
const _two = 'https://one.invalid/made-up-second/manifest.json?k=made-up-too';
const _other = 'https://other.invalid/manifest.json';
const _cinemeta = StremioBuiltIns.cinemetaUrl;
const _cinemetaId = 'com.linvo.cinemeta';

final _earlier = DateTime.utc(2026, 11, 1, 8);
final _now = DateTime.utc(2026, 11, 2, 8);

RigAddon _addon(String url, {String id = 'invalid.one', bool setup = false}) =>
    RigAddon(url, {
      'id': id,
      'name': 'Addon $id',
      'version': '1.0.0',
      'resources': ['stream'],
      'types': ['movie'],
      if (setup) 'behaviorHints': {'configurationRequired': true},
    });

/// A store that couldn't be reached: the app ended here.
final class _Ended implements Exception {}

final class _Rig {
  _Rig({AppDatabase? db})
    : stores = catalogRig(db: db),
      runtime = runtimeRig(laneLimit: 2);

  final CatalogRig stores;
  final RuntimeRig runtime;

  /// The app's stores, new ones after [restart].
  late var history = HistoryStore(stores.db);
  late var downloads = DownloadRecordStore(stores.db);

  /// How often the downloads are still looked for before the app ends; null for
  /// an app that goes on.
  int? looksLeft;

  DownloadRecordStore _look() {
    if (looksLeft case final left?) {
      if (left == 0) throw _Ended();
      looksLeft = left - 1;
    }
    return downloads;
  }

  /// The addresses that the sites' checks were told to forget, and their hosts.
  final addresses = <String>[];
  List<String> get hosts => [
    for (final address in addresses) Uri.parse(address).host,
  ];

  /// Whether the database's log can't be emptied.
  bool isLogHeld = false;

  /// What the catalog said in the log.
  final log = <String>[];

  late var catalog = _start();

  StremioAddonCatalog _start() => StremioAddonCatalog(
    runtime: () => runtime.runtime,
    repositories: () => stores.repositories,
    writes: () => stores.writes,
    places: StremioAddressPlaces(
      history: () => history,
      downloads: _look,
      siteCheck: (address) async => addresses.add(address),
      dropReplaced: () async {
        if (isLogHeld) throw _Ended();
        await ExtensionDataStore(stores.db).dropReplaced();
      },
    ),
    log: (line, {bool warning = false}) => log.add(line),
    clock: Clock.fixed(_now),
  );

  /// The app is there again, and knows only what is stored.
  void restart() {
    looksLeft = null;
    history = HistoryStore(stores.db);
    downloads = DownloadRecordStore(stores.db);
    catalog = _start();
  }

  void serve(RigAddon addon) =>
      runtime.http.json(Uri.parse(addon.manifestUrl), addon.manifest);

  Future<void> seed(
    RigAddon addon, {
    int position = 0,
    bool enabled = true,
    String state = _active,
  }) async {
    serve(addon);
    await stores.repositories.upsert(
      ExtensionRepository(
        system: _stremio,
        url: addon.manifestUrl,
        kind: ExtensionRepository.addonKind,
        state: state,
        addedAt: _earlier,
        position: position,
        enabled: enabled,
      ),
    );
    await stores.repositories.recordCheck(
      _stremio,
      addon.manifestUrl,
      at: _earlier,
      listingJson: addon.manifestText,
      updatedAt: _earlier,
    );
  }

  /// A failure of every kind that is stored, with the address in its row.
  Future<void> fail(String url) async {
    for (final kind in [
      ExtensionFailureKinds.load,
      ExtensionFailureKinds.install,
      ExtensionFailureKinds.update,
      ExtensionFailureKinds.repository,
    ]) {
      await stores.failures.record(ExtensionIds.stremio(url), kind, 'it broke');
    }
  }

  Future<CatalogRepositoryView> add(RigAddon addon) {
    serve(addon);
    return catalog.addRepository(addon.manifestUrl, scope: CallScope());
  }

  Future<CatalogSystemReport> check({bool goesOn = true}) => catalog.update(
    CatalogPass(
      scope: CallScope(),
      priority: CallPriority.background,
      beforeStep: () async => goesOn,
    ),
  );

  Future<void> watch(String? url, {required String id}) => history.saveProgress(
    HistoryEntry(
      titleUrl: id,
      title: 'Title $id',
      posterUrl: '',
      contentType: 'movie',
      source: 'stremio',
      addonUrl: url,
      addonType: 'movie',
      positionMs: 1,
      durationMs: 100,
      updatedAtMs: 1,
    ),
  );

  Future<void> download(String? url, {required String id, String? from}) =>
      downloads.save(
        DownloadRecord.of(
          taskId: 'd-$id',
          item: MultimediaItem(
            title: 'Title $id',
            url: id,
            posterUrl: '',
            source: 'stremio',
            addonUrl: url,
            streamAddonUrl: from ?? url,
            addonType: 'movie',
          ),
          createdAtMs: 1,
        ),
      );

  /// A title watched and one downloaded from the add-on at [url].
  Future<void> use(String url, {String id = 'tt1'}) async {
    await watch(url, id: id);
    await download(url, id: id);
  }

  /// Whether the history's row of [id] and both columns of its download are
  /// [url].
  Future<bool> isUsedFrom(String? url, {String id = 'tt1'}) async {
    final title = (await downloads.record('d-$id'))!.title;
    return (await history.title(id))!.addonUrl == url &&
        title.addonUrl == url &&
        title.streamAddonUrl == url;
  }

  Future<Set<String>> holding(String text) => columnsHolding(stores.db, text);

  /// Whether the database's file, or the log beside it, holds [text].
  Future<bool> isOnDisk(String text) async {
    final names = await stores.db.customSelect('PRAGMA database_list').get();
    final path = names.first.read<String>('file');
    return [path, '$path-wal']
        .map(File.new)
        .any(
          (file) =>
              file.existsSync() &&
              latin1.decode(file.readAsBytesSync()).contains(text),
        );
  }

  /// The state of the row at [url]; null for none.
  Future<String?> stateAt(String url) async => {
    for (final row in await stores.repositories.list(_stremio))
      row.url: row.state,
  }[url];

  Future<void> refuse(String event, String table, {String when = '1'}) =>
      stores.db.customStatement(
        'CREATE TRIGGER refuse_${event}_$table BEFORE $event ON $table '
        "WHEN $when BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
  Future<void> allow(String event, String table) =>
      stores.db.customStatement('DROP TRIGGER refuse_${event}_$table');

  /// The active add-ons' names, in their order.
  Future<List<String?>> order() async => [
    for (final view in await catalog.repositories()) view.name,
  ];
}

/// What [future] failed with; null when it didn't.
Future<Object?> _errorOf(Future<Object?> future) async {
  try {
    await future;
    return null;
  } on Object catch (error) {
    return error;
  }
}

void main() {
  group('an add-on that is forgotten', () {
    test('leaves its address nowhere, and "Add again" puts it back where it '
        'was, and nowhere else', () async {
      final r = _Rig();
      await r.seed(_addon(_other, id: 'invalid.other'));
      await r.seed(_addon(_one), position: 1, enabled: false);
      await r.seed(
        _addon('https://last.invalid/manifest.json', id: 'z'),
        position: 2,
      );
      await r.fail(_one);
      await r.use(_one);
      await r.use(_other, id: 'tt2');
      await r.watch(null, id: 'tt3');
      await r.download(null, id: 'tt3', from: _one);
      final before = await r.order();
      expect(await r.holding(_firstKey), {
        'extension_repositories.url',
        'extension_failures.package_name',
        'history_entries.addon_url',
        'download_titles.addon_url',
        'download_titles.stream_addon_url',
      }, reason: 'where it stands before');

      final gone = await r.catalog.forget(_one);
      expect(await r.holding(_anyKey), isEmpty);
      expect(await r.isUsedFrom(null), isTrue);
      expect(await r.isUsedFrom(_other, id: 'tt2'), isTrue);
      expect(r.hosts, ['one.invalid']);
      expect(r.addresses.single == _one, isTrue, reason: 'the whole address');
      expect(gone?.name, isNull, reason: 'its row had none');
      expect('$gone'.contains(_anyKey), isFalse, reason: 'its text');
      expect(await r.order(), ['Addon invalid.other', 'Addon z']);

      final again = await r.catalog.addAgain(gone!, scope: CallScope());
      expect(again.enabled, isFalse, reason: 'its switch');
      expect(again.replaced, isFalse);
      expect(await r.order(), before, reason: 'its place');
      expect(await r.isUsedFrom(_one), isTrue);
      expect(await r.isUsedFrom(_other, id: 'tt2'), isTrue);
      final third = (await r.downloads.record('d-tt3'))!.title;
      expect(
        (third.addonUrl == null, third.streamAddonUrl == _one),
        (true, true),
        reason: 'the column that had it, alone',
      );
      expect((await r.history.title('tt3'))!.addonUrl == null, isTrue);
      expect(r.log.any((line) => line.contains(_anyKey)), isFalse);
    });

    for (final (how, go) in <(String, Future<void> Function(_Rig r))>[
      ('removed', (r) => r.catalog.forget(_one)),
      ('replaced', (r) => r.add(_addon(_two))),
      (
        'forgotten by the pass',
        (r) async {
          await r.stores.repositories.setState(_stremio, _one, _removed);
          await r.check();
        },
      ),
    ]) {
      test('is not on the disk any more: $how', () async {
        final r = _Rig(db: openFile('forget.db'));
        await r.seed(_addon(_other, id: 'invalid.other'));
        await r.seed(_addon(_one), position: 1);
        await r.fail(_one);
        await r.use(_one);
        expect(await r.isOnDisk(_firstKey), isTrue, reason: 'before');
        await go(r);
        expect(await r.stateAt(_one), isNull);
        expect(await r.isOnDisk(_firstKey), isFalse);
        expect(await r.isOnDisk('other.invalid'), isTrue, reason: 'looked at');
      });
    }

    test(
      'is forgotten also when the log on the disk can not be emptied',
      () async {
        final r = _Rig()..isLogHeld = true;
        await r.seed(_addon(_one));
        await r.use(_one);
        expect(await r.catalog.forget(_one) == null, isFalse);
        expect(await r.holding(_anyKey), isEmpty);
        expect(r.log, hasLength(1));
        expect(r.log.single.contains(_anyKey), isFalse);
      },
    );

    test('is there no second time, whoever asks', () async {
      final r = _Rig();
      await r.seed(_addon(_one));
      final both = await [r.catalog.forget(_one), r.catalog.forget(_one)].wait;
      expect([for (final gone in both) gone == null], [false, true]);
      expect(await r.catalog.forget(_two) == null, isTrue);
    });

    for (final (event, table) in [
      ('UPDATE', 'history_entries'),
      ('INSERT', 'download_titles'),
      ('DELETE', 'extension_failures'),
      ('DELETE', 'extension_repositories'),
    ]) {
      test('stopped at $table is still there, with all that was watched from '
          'it, and can be removed again', () async {
        final r = _Rig();
        await r.seed(_addon(_one));
        await r.fail(_one);
        await r.use(_one);
        await r.refuse(event, table);
        final error = await _errorOf(r.catalog.forget(_one));
        await r.allow(event, table);
        expect(error is DataStoreException, isTrue, reason: 'it says so');
        expect('$error'.contains(_anyKey), isFalse, reason: 'its text');
        expect(await r.catalog.repositories(), hasLength(1));
        expect(await r.stores.failures.list(), hasLength(4));
        expect(await r.isUsedFrom(_one), isTrue);
        await r.download(_one, id: 'tt4');
        expect(
          (await r.downloads.record('d-tt4'))!.title.addonUrl == _one &&
              r.history.addressNow(_one) == _one,
          isTrue,
          reason: 'what is saved later keeps it',
        );

        await r.catalog.forget(_one);
        expect(await r.holding(_anyKey), isEmpty);
      });
    }

    test('stopped for good keeps what is downloaded later, even when what was '
        'watched could not be put back', () async {
      final r = _Rig();
      await r.seed(_addon(_one));
      await r.use(_one);
      await r.refuse('DELETE', 'extension_repositories');
      await r.refuse(
        'UPDATE',
        'history_entries',
        when: 'new.addon_url IS NOT NULL',
      );
      expect(await _errorOf(r.catalog.forget(_one)) == null, isFalse);
      expect(r.log, hasLength(1));
      expect(r.log.single.contains(_anyKey), isFalse, reason: 'its line');
      await r.allow('UPDATE', 'history_entries');
      await r.download(_one, id: 'tt4');
      expect(
        (await r.downloads.record('d-tt4'))!.title.addonUrl == _one,
        isTrue,
      );
    });

    test('is put back at the second try when the first one was not '
        'answered', () async {
      final r = _Rig();
      await r.seed(_addon(_one), enabled: false);
      await r.use(_one);
      final gone = await r.catalog.forget(_one);
      r.runtime.http.fail(Uri.parse(_one));
      final error = await _errorOf(
        r.catalog.addAgain(gone!, scope: CallScope()),
      );
      expect(error is CatalogError, isTrue);
      expect(await r.holding(_anyKey), isEmpty, reason: 'nothing came back');
      r.serve(_addon(_one));
      await r.catalog.addAgain(gone, scope: CallScope());
      expect(await r.isUsedFrom(_one), isTrue);
      expect((await r.catalog.repositories()).single.enabled, isFalse);
    });

    test('is not brought back by a check that was under way', () async {
      final r = _Rig();
      await r.seed(_addon(_one));
      await r.use(_one);
      final asked = Completer<void>();
      final answer = Completer<FakeStremioAnswer>();
      r.runtime.http.route(Uri.parse(_one), (_) {
        asked.complete();
        return answer.future;
      });
      final checking = r.check();
      await asked.future;
      await r.catalog.forget(_one);
      answer.complete(FakeStremioAnswer.json(_addon(_one).manifest));
      final report = await checking;
      expect(await r.holding(_anyKey), isEmpty);
      expect((report.checked, report.failures.length), (0, 0));
    });

    test(
      'is only noted as removed when it is a built-in: what was watched from '
      'it stays, and it comes back on',
      () async {
        final r = _Rig();
        await r.seed(_addon(_cinemeta, id: _cinemetaId), enabled: false);
        await r.use(_cinemeta);
        final gone = await r.catalog.forget(_cinemeta);
        expect(await r.stateAt(_cinemeta), _removed);
        expect(await r.isUsedFrom(_cinemeta), isTrue);
        expect(r.hosts, isEmpty);

        final again = await r.catalog.addAgain(gone!, scope: CallScope());
        expect(again.enabled, isTrue);
        expect(await r.stateAt(_cinemeta), _active);
      },
    );

    test(
      'that is a copy of a built-in goes whole, and its own address is noted, '
      'but not when it had to stay',
      () async {
        final r = _Rig();
        await r.seed(_addon(_one, id: _cinemetaId));
        await r.use(_one);
        await r.refuse(
          'DELETE',
          'extension_repositories',
          when: "old.url <> '$_cinemeta'",
        );
        expect(await _errorOf(r.catalog.forget(_one)) == null, isFalse);
        expect(await r.stateAt(_cinemeta) == null, isTrue, reason: 'no note');
        await r.allow('DELETE', 'extension_repositories');
        await r.catalog.forget(_one);
        expect(await r.holding(_anyKey), isEmpty);
        expect(await r.stateAt(_cinemeta), _removed);
      },
    );
  });

  group('a new setup of an add-on', () {
    test('takes its place, in what was watched and downloaded too, and says '
        'so', () async {
      final r = _Rig();
      await r.seed(_addon(_one), enabled: false);
      await r.fail(_one);
      await r.seed(_addon(_other, id: 'invalid.other'), position: 1);
      await r.use(_one);
      final view = await r.add(_addon(_two));
      expect(view.replaced, isTrue);
      expect(view.enabled, isFalse);
      expect(await r.order(), ['Addon invalid.one', 'Addon invalid.other']);
      expect(await r.isUsedFrom(_two), isTrue);
      expect(await r.holding(_firstKey), isEmpty);
      expect(r.hosts, ['one.invalid']);
      expect(r.log, isEmpty);
    });

    test('gives way to the first one again', () async {
      final r = _Rig();
      await r.seed(_addon(_one));
      await r.use(_one);
      await r.add(_addon(_two));
      expect((await r.add(_addon(_one))).replaced, isTrue);
      expect(await r.isUsedFrom(_one), isTrue);
      expect(await r.holding('made-up-second'), isEmpty);
      await r.download(_one, id: 'tt4');
      expect(
        (await r.downloads.record('d-tt4'))!.title.addonUrl == _one,
        isTrue,
        reason: 'it is written again',
      );
    });

    test('that is a copy of a built-in leaves the row that says it was '
        'removed', () async {
      final r = _Rig();
      await r.seed(_addon(_cinemeta, id: _cinemetaId));
      await r.use(_cinemeta);
      expect((await r.add(_addon(_one, id: _cinemetaId))).replaced, isTrue);
      expect(await r.stateAt(_cinemeta), _removed);
      expect(await r.isUsedFrom(_one), isTrue);
    });

    test('is not said of one that replaced nothing', () async {
      final r = _Rig();
      await r.seed(_addon(_other, id: 'invalid.other'));
      expect((await r.add(_addon(_one))).replaced, isFalse);
      expect(
        (await r.catalog.repositories()).any((view) => view.replaced),
        isFalse,
        reason: 'nor in a list',
      );
    });
  });

  group('what was left of an add-on that is gone', () {
    for (final (looks, point) in [(0, 'before'), (1, 'in the middle of')]) {
      test(
        'by an app that ended $point forgetting the one that was replaced goes '
        'with the next pass, and the new setup has what was watched',
        () async {
          final r = _Rig();
          await r.seed(_addon(_one));
          await r.fail(_one);
          await r.use(_one);
          r.looksLeft = looks;
          final view = await r.add(_addon(_two));
          expect(view.replaced, isTrue, reason: 'the add stands');
          expect(await r.stateAt(_one), _removed);
          expect(r.log, hasLength(1));
          expect(r.log.single.contains(_anyKey), isFalse, reason: 'its line');

          r.restart();
          r.runtime.http.sent.clear();
          await r.check();
          expect(await r.holding(_firstKey), isEmpty);
          expect(await r.isUsedFrom(_two), isTrue);
          expect(await r.catalog.repositories(), hasLength(1));
          expect(
            [
              for (final one in r.runtime.http.sent)
                '${one.request.url}' == _two,
            ],
            [true],
            reason: 'it asked the add-on that is there, and nobody else',
          );
          expect(r.log, hasLength(1));
        },
      );
    }

    test('goes though the pass asks nobody, and leaves no address where no '
        'add-on took its place', () async {
      final r = _Rig();
      await r.seed(_addon(_one), state: _removed);
      await r.seed(_addon(_other, id: 'invalid.other'), position: 1);
      await r.use(_one);
      expect((await r.check(goesOn: false)).stopped, isTrue);
      expect(await r.holding(_anyKey), isEmpty);
      expect(await r.isUsedFrom(null), isTrue);
      expect(r.hosts, ['one.invalid']);
      expect(r.runtime.http.sent, isEmpty);
    });

    test('is nothing for a built-in that was removed, and then nothing is '
        'written', () async {
      final r = _Rig();
      await r.seed(_addon(_cinemeta, id: _cinemetaId), state: _removed);
      await r.seed(_addon(_other, id: 'invalid.other'), position: 1);
      await r.use(_cinemeta);
      final writes = [
        for (final table in [
          'extension_repositories',
          'extension_failures',
          'history_entries',
          'download_titles',
          'download_records',
        ])
          for (final event in ['INSERT', 'UPDATE', 'DELETE']) (event, table),
      ];
      for (final (event, table) in writes) {
        await r.refuse(event, table);
      }
      expect((await r.check(goesOn: false)).stopped, isTrue);
      expect(r.log, isEmpty, reason: 'no write was refused');
      expect(r.hosts, isEmpty);
      expect(await r.stateAt(_cinemeta), _removed);
    });

    test(
      'says at the built-in\'s own address that a copy was removed',
      () async {
        final r = _Rig();
        await r.seed(_addon(_one, id: _cinemetaId), state: _removed);
        await r.check();
        expect(await r.holding(_anyKey), isEmpty);
        expect(await r.stateAt(_cinemeta), _removed);
      },
    );

    test('stops no check when it has to stay, and goes with the pass after '
        'it', () async {
      final r = _Rig();
      await r.seed(_addon(_one), state: _removed);
      await r.seed(_addon(_other, id: 'invalid.other'), position: 1);
      await r.use(_one);
      await r.refuse('INSERT', 'download_titles');
      expect((await r.check()).checked, 1);
      expect(r.log, hasLength(1));
      expect(r.log.single.contains(_anyKey), isFalse, reason: 'its line');
      await r.allow('INSERT', 'download_titles');
      await r.check();
      expect(await r.holding(_anyKey), isEmpty);
    });

    test('is no reason to drop an add of it that is under way', () async {
      final r = _Rig();
      await r.seed(_addon(_one), state: _removed);
      final asked = Completer<void>();
      final answer = Completer<FakeStremioAnswer>();
      r.runtime.http.route(Uri.parse(_one), (_) {
        asked.complete();
        return answer.future;
      });
      final adding = r.catalog.addRepository(_one, scope: CallScope());
      await asked.future;
      await r.check(goesOn: false);
      expect(await r.stateAt(_one) == null, isTrue);
      answer.complete(FakeStremioAnswer.json(_addon(_one).manifest));
      expect((await adding).enabled, isTrue);
      await r.use(_one);
      expect(await r.isUsedFrom(_one), isTrue, reason: 'it is written again');
    });
  });

  test('an add-on that needs its website first says so', () async {
    final r = _Rig();
    await r.seed(_addon(_other, id: 'invalid.other'));
    expect((await r.add(_addon(_one, setup: true))).needsSetup, isTrue);
    expect(
      [for (final view in await r.catalog.repositories()) view.needsSetup],
      [false, true],
    );
  });

  test('an add-on that has catalogs alone says so as it is added, and in no '
      'list', () async {
    final r = _Rig();
    final view = await r.add(
      const RigAddon(_one, {
        'id': 'invalid.one',
        'name': 'One',
        'version': '1.0.0',
        'resources': ['catalog', 'meta'],
        'types': ['movie'],
        'catalogs': [
          {'type': 'movie', 'id': 'top', 'name': 'Top'},
        ],
      }),
    );
    expect(view.onlyBrowses, isTrue);
    expect((await r.add(_addon(_other, id: 'b'))).onlyBrowses, isFalse);
    expect(
      [for (final view in await r.catalog.repositories()) view.onlyBrowses],
      [false, false],
    );
  });

  group('moving', () {
    const first = 'https://a.invalid/manifest.json';
    Future<_Rig> three() async {
      final r = _Rig();
      await r.seed(_addon(first, id: 'a'));
      // A built-in that was removed keeps its place between them.
      await r.seed(
        _addon(_cinemeta, id: _cinemetaId),
        position: 1,
        state: _removed,
      );
      await r.seed(_addon(_other, id: 'b'), position: 2);
      await r.seed(_addon(_one, id: 'c'), position: 3);
      return r;
    }

    test('goes by one place among the active ones, past one that was removed, '
        'which keeps its own', () async {
      final r = await three();
      expect(await r.catalog.move(_other, by: -1), (place: 1, of: 3));
      expect(await r.order(), ['Addon b', 'Addon a', 'Addon c']);
      final rows = await r.stores.repositories.list(_stremio);
      expect(rows[1].state, _removed);
      expect(await r.catalog.move(_other, by: 1), (place: 2, of: 3));
      expect(await r.order(), ['Addon a', 'Addon b', 'Addon c']);
    });

    test('goes several places at once, past one that was removed, which keeps '
        'its own', () async {
      final r = await three();
      expect(await r.catalog.move(first, by: 2), (place: 3, of: 3));
      expect(await r.order(), ['Addon b', 'Addon c', 'Addon a']);
      final rows = await r.stores.repositories.list(_stremio);
      expect(rows[1].state, _removed);
      expect(await r.catalog.move(first, by: -2), (place: 1, of: 3));
      expect(await r.order(), ['Addon a', 'Addon b', 'Addon c']);
      expect(await r.catalog.move(_other, by: 9), (place: 3, of: 3));
      expect(await r.order(), ['Addon a', 'Addon c', 'Addon b']);
      await expectLater(
        () => r.catalog.move(_other, by: 0),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('goes no further than the ends, and moves none that is not '
        'there', () async {
      final r = await three();
      expect(await r.catalog.move(first, by: -1), (place: 1, of: 3));
      expect(await r.catalog.move(_one, by: 1), (place: 3, of: 3));
      expect(await r.order(), ['Addon a', 'Addon b', 'Addon c']);
      expect(await r.catalog.move(_cinemeta, by: 1) == null, isTrue);
      expect(await r.catalog.move(_two, by: 1) == null, isTrue);
    });

    test('undoes no add, no removal and no check at the same time', () async {
      final r = await three();
      const last = 'https://d.invalid/manifest.json';
      r.serve(_addon(last, id: 'd'));
      await [
        r.check(),
        r.catalog.addRepository(last, scope: CallScope()),
        r.catalog.move(_one, by: -1),
        r.catalog.forget(first),
        r.catalog.move(_one, by: -1),
      ].wait;
      expect(await r.order(), ['Addon c', 'Addon b', 'Addon d']);
      expect(
        [
          for (final row in await r.stores.repositories.list(_stremio))
            if (row.url == _one || row.url == _other) row.lastCheckedAt == _now,
        ],
        [true, true],
        reason: 'the check',
      );
    });
  });
}
