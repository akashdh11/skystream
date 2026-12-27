// Nuvio's catalog (plan 2H-4; Rulings 2H-1, 2H-3, 2H-4, 2H-10, 2H-11, 2H-14
// and 2H-16): a repository is its row, whose listing is its manifest as
// served; the person's choices are Nuvio's only plugin rows; a removal
// deletes the repository's code files and clears only the settings no other
// active repository shares; and its step of the update pass fetches every
// active repository again, conditional on its etag, writes each check by
// itself (plan 6C-3), reports v2's diff and the case clashes, and prunes the
// code files no active manifest names, but those a run holds (Review Focus 5).
//
// The stores are 2H-2's rig's. The code store is over the rig's folder, or
// is the runtime's own (nuvio_rig.dart) where a run takes part.
//
// Ported from v2: test/core/nuvio/nuvio_test.dart's diff cases ("plugin
// updates", 3), and nuvio_repository_update_test.dart's "a repository checked
// a minute ago is still refreshed" and "a scraper the repository lists for
// the first time is named under it", whose second pass names nothing. Hosts
// are synthetic (`*.test`), and every manifest is a Dart map.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/nuvio_catalog.dart'
    show NuvioManifestDiff, debugNuvioListingsReadOn, debugNuvioManifestReadOn;

import '../nuvio/fake_secrets.dart';
import '../nuvio/nuvio_rig.dart'
    show kRepoUrl, movie, neverAnswers, nuvioRig, oneStream, respond;
import '../nuvio/were_there_before.dart';
import 'catalog_rig.dart';
import 'removed_as_before.dart';

const _nuvio = ExtensionSystem.nuvio;
const _active = ExtensionRepository.activeState;
const _removed = ExtensionRepository.removedState;

/// The repository a test seeds or adds unless it names another: the one the
/// runtime's rig registers its scrapers from.
const _repo = kRepoUrl;

/// The time the catalog under test reads: every check it writes is at it.
final _now = DateTime.utc(2026, 11, 18, 12);

/// When the rows a test starts with were written.
final _earlier = DateTime.utc(2026, 11, 1, 8);

/// A scraper's code, as a test keeps it on disk.
const _code = 'module.exports = { getStreams: function () { return []; } };';

/// The stores of 2H-2's rig, a code store over its folder unless [code] is
/// given, and the catalog under test over them, for [platform], its clock
/// stopped at [_now], or at the [_Rig.time] a test gives. With [db], another
/// rig's, the stores are over it, so the test has one database.
final class _Rig {
  _Rig({this.platform = 'android', NuvioCodeStore? code, AppDatabase? db})
    : stores = catalogRig(db: db),
      _givenCode = code;

  final CatalogRig stores;
  final String platform;
  final NuvioCodeStore? _givenCode;

  /// Whether Nuvio is switched on, read at each pass.
  bool switchedOn = true;

  /// What the clock says: [_now] until a test moves it on, as one does whose
  /// listing changes twice.
  DateTime time = _now;

  /// The catalog's log lines, and its code store's.
  final logs = <String>[];

  late final NuvioCodeStore code =
      _givenCode ??
      NuvioCodeStore(
        Directory('${stores.root.path}/nuvio_plugins'),
        http: stores.http,
        scheduler: stores.scheduler,
        log: (line, {warning = false}) => logs.add(line),
      );

  late final ExtensionDataStore data = ExtensionDataStore(stores.db);
  final FakeSecrets secrets = FakeSecrets();
  late final NuvioSettingsVault vault = NuvioSettingsVault(
    secrets: secrets,
    rows: NuvioSettingsStore(stores.db),
    log: (line, {warning = false}) => logs.add(line),
  );

  late final NuvioCatalog catalog = NuvioCatalog(
    fetcher: stores.fetcher,
    code: () => code,
    repositories: () => stores.repositories,
    plugins: () => stores.plugins,
    vault: () => vault,
    writes: () => stores.writes,
    enabled: () => switchedOn,
    platform: platform,
    log: (line, {warning = false}) => logs.add(line),
    clock: Clock(() => time),
  );

  FakeCatalogHttp get http => stores.http;

  /// Serves [manifest] at [url], as JSON.
  void serve(Map<String, Object?> manifest, {String url = _repo}) =>
      http.answer(Uri.parse(url), FakeAnswer.json(manifest));

  /// The repository row at [url], as 2C's import or an earlier add left it:
  /// written at [_earlier], or checked at [checkedAt], with [manifest]
  /// encoded as its listing. With no [manifest] it has neither a listing
  /// nor a check.
  Future<void> seed(
    Map<String, Object?>? manifest, {
    String url = _repo,
    int position = 0,
    String state = _active,
    String? etag,
    DateTime? checkedAt,
  }) async {
    final isBefore = state == _removed && manifest != null;
    await stores.repositories.upsert(
      ExtensionRepository(
        system: _nuvio,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: isBefore ? _active : state,
        addedAt: _earlier,
        position: position,
        etag: etag,
      ),
    );
    if (manifest == null) return;
    await stores.repositories.recordCheck(
      _nuvio,
      url,
      at: checkedAt ?? _earlier,
      listingJson: jsonEncode(manifest),
      updatedAt: _earlier,
    );
    if (isBefore) await removedAsBefore(stores.db, _nuvio, url);
  }

  /// The row at [url], also of one that was removed there.
  Future<ExtensionRepository> row({String url = _repo}) async =>
      (await stores.repositories.at(_nuvio, url))!;

  /// The listing stored for [url].
  Future<String?> listing({String url = _repo}) =>
      stores.repositories.listing(_nuvio, url);

  /// Every Nuvio repository row with its listing, in order.
  Future<List<(ExtensionRepository, String?)>> snapshot() async => [
    for (final (:row, :listingJson) in await stores.repositories.withListings(
      _nuvio,
    ))
      (row, listingJson),
  ];

  /// The person's choices: every Nuvio plugin row, by id.
  Future<Map<ExtensionId, bool>> choices() async => {
    for (final row in await stores.plugins.list(_nuvio)) row.id: row.enabled,
  };

  /// The code file of the scraper [id] at [version] of the repository at
  /// [url], kept on disk.
  File keepCode(String id, {String url = _repo, String version = '1.0.0'}) =>
      File(
          '${code.folder.path}/'
          '${nuvioCodeFileName(ExtensionIds.nuvioSlug(url), id, version)}',
        )
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(_code);

  /// A pass over [reach], a minute after the last one.
  Future<CatalogSystemReport> check({
    CatalogReach reach = const CatalogReachAll(),
  }) {
    time = time.add(const Duration(minutes: 1));
    return catalog.update(_pass(reach: reach));
  }

  /// The scrapers of the repository at [url] that are new, by their ids.
  Future<Set<String>> news({String url = _repo}) async => {
    for (final view in await catalog.repositories())
      if (view.url == url)
        for (final package in view.packages)
          if (package.isNew) ExtensionIds.nuvioParts(package.id).scraperId,
  };

  /// The addresses the port was asked, in order.
  List<String> get asked => [for (final q in http.requests) '${q.url}'];
}

/// A manifest named [name] at [version], listing [scrapers].
Map<String, Object?> _manifest(
  List<Map<String, Object?>> scrapers, {
  String name = 'Repo',
  String version = '1.0.0',
}) => {'name': name, 'version': version, 'scrapers': scrapers};

/// The scraper [id] at [version], named its id in capitals unless [name] is
/// given, its code at `<id>.js`, with [extra] over those.
Map<String, Object?> _scraper(
  String id, {
  String version = '1.0.0',
  String? name,
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'name': name ?? id.toUpperCase(),
  'version': version,
  'filename': '$id.js',
  ...extra,
};

/// A pass at [priority] under [scope], whose [beforeStep] lets every step
/// run unless given.
CatalogPass _pass({
  CallScope? scope,
  CallPriority priority = CallPriority.background,
  Future<bool> Function()? beforeStep,
  CatalogReach reach = const CatalogReachAll(),
}) => CatalogPass(
  reach: reach,
  scope: scope ?? CallScope(),
  priority: priority,
  beforeStep: beforeStep ?? () async => true,
);

/// What [future] failed with. One that answers fails the test.
Future<Object> _caught(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// v2's manifest in `nuvio_repository_update_test.dart`: `Test Repo` at
/// [version], listing `Scraper One` at [version], and `Scraper Two` at 1.0.0
/// [withSecond].
Map<String, Object?> _v2Manifest(String version, {bool withSecond = false}) =>
    _manifest(
      [
        _scraper(
          'one',
          name: 'Scraper One',
          version: version,
          extra: {
            'supportedTypes': ['movie'],
          },
        ),
        if (withSecond)
          _scraper(
            'two',
            name: 'Scraper Two',
            extra: {
              'supportedTypes': ['movie'],
            },
          ),
      ],
      name: 'Test Repo',
      version: version,
    );

void main() {
  group("the diff (v2's nuvio_test.dart, plugin updates)", () {
    NuvioManifest manifest(
      List<Map<String, Object?>> scrapers,
      String version,
    ) => NuvioManifest.parse(
      _manifest(scrapers, version: version),
      repositoryUrl: _repo,
    )!;
    Map<String, Object?> entry(String id, String version) => {
      'id': id,
      'name': id,
      'version': version,
      'filename': 'providers/$id.js',
    };

    test('spots the versions a developer published', () {
      final diff = NuvioManifestDiff.of(
        manifest([
          entry('a', '1.0.0'),
          entry('b', '1.0.0'),
          entry('gone', '1.0.0'),
        ], '1.0.0'),
        manifest([
          entry('a', '1.0.0'),
          entry('b', '1.0.5'),
          entry('new', '2.0.0'),
        ], '1.1.0'),
      );
      expect(diff.updated.single.scraper.scraperId, 'b');
      expect(diff.updated.single.from, '1.0.0');
      expect(diff.updated.single.to, '1.0.5');
      expect(diff.added.single.scraperId, 'new');
      expect(diff.removed, ['gone']);
    });

    test('no changes means nothing added, updated or removed', () {
      final same = manifest([entry('a', '1.0.0')], '1.0.0');
      final diff = NuvioManifestDiff.of(same, same);
      expect(diff.added, isEmpty);
      expect(diff.updated, isEmpty);
      expect(diff.removed, isEmpty);
    });

    test('a first look counts every scraper as new', () {
      final diff = NuvioManifestDiff.of(
        null,
        manifest([entry('a', '1.0.0'), entry('b', '1.0.0')], '1.0.0'),
      );
      expect(diff.added, hasLength(2));
      expect(diff.updated, isEmpty);
      expect(diff.removed, isEmpty);
    });
  });

  group("the pass (v2's nuvio_repository_update_test.dart)", () {
    test('a recent check is still refreshed', () async {
      final r = _Rig();
      // Checked a minute ago: v2's six-hour interval would have skipped it.
      await r.seed(
        _v2Manifest('1.0.0'),
        checkedAt: _now.subtract(const Duration(minutes: 1)),
      );
      r.serve(_v2Manifest('1.1.0'));

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['Scraper One']);
      expect(report.newPlugins, isEmpty);
      expect(r.asked, [_repo]);
      final listing = jsonDecode((await r.listing())!) as Map<String, Object?>;
      expect(listing['version'], '1.1.0');
    });

    test('a new scraper is named once', () async {
      final r = _Rig();
      await r.seed(_v2Manifest('1.0.0'));
      r.serve(_v2Manifest('1.0.0', withSecond: true));

      final report = await r.catalog.update(_pass());

      expect(report.newPlugins, {
        'Test Repo': ['Scraper Two'],
      });
      expect(report.updated, isEmpty);

      // Said once: the next pass diffs against what this one stored.
      final again = await r.catalog.update(_pass());
      expect(again.newPlugins, isEmpty);
      expect(again.updated, isEmpty);
      expect(r.asked, [_repo, _repo]);
    });
  });

  group('the pass', () {
    test('a pass skips Nuvio while it is off', () async {
      final r = _Rig()..switchedOn = false;
      await r.seed(_manifest([_scraper('a')]));
      r.serve(_manifest([_scraper('a', version: '2.0.0')]));
      final orphan = r.keepCode('orphan');
      final before = await r.snapshot();
      var steps = 0;

      final report = await r.catalog.update(
        _pass(beforeStep: () async => ++steps > 0),
      );

      expect(report.system, _nuvio);
      expect(report.skipped, CatalogSkip.switchedOff);
      expect(report.stopped, isFalse);
      expect(report.updated, isEmpty);
      expect(steps, 0);
      expect(r.http.requests, isEmpty);
      expect(r.stores.scheduler.calls, isEmpty);
      expect(await r.snapshot(), before);
      expect(orphan.existsSync(), isTrue, reason: 'nothing pruned');

      // Switched on, the next pass runs.
      r.switchedOn = true;
      final next = await r.catalog.update(_pass());
      expect(next.skipped, isNull);
      expect(next.updated, ['A']);
      expect(orphan.existsSync(), isFalse);
    });

    test('a downgrade is an update', () async {
      final r = _Rig();
      await r.seed(
        _manifest([
          _scraper('a', version: '1.2'),
          _scraper('b', version: '1.0'),
        ]),
      );
      r.serve(
        _manifest([
          _scraper('a', version: '1.1'),
          _scraper('b', version: '1.0.0'),
        ]),
      );

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['A'], reason: '1.0 and 1.0.0 are one version');
    });

    test('an unchanged manifest moves only lastCheckedAt', () async {
      final r = _Rig();
      final manifest = _manifest([_scraper('a')]);
      await r.seed(manifest);
      // Served pretty-printed: the listing is the manifest re-encoded.
      r.http.answer(
        Uri.parse(_repo),
        FakeAnswer.text(
          const JsonEncoder.withIndent('  ').convert(manifest),
          headers: jsonHeaders,
        ),
      );

      final report = await r.catalog.update(_pass());

      final row = await r.row();
      expect(row.lastCheckedAt, _now);
      expect(row.lastUpdatedAt, _earlier);
      expect(row.lastError, isNull);
      expect(await r.listing(), jsonEncode(manifest));
      expect(report.updated, isEmpty);
      expect(report.newPlugins, isEmpty);
      expect(report.failures, isEmpty);
    });

    test('a 304 moves only lastCheckedAt', () async {
      final r = _Rig();
      final manifest = _manifest([_scraper('a')]);
      await r.seed(manifest, etag: '"e1"');
      r.http.route(
        Uri.parse(_repo),
        (request) => request.headers['If-None-Match'] == '"e1"'
            ? FakeAnswer(status: 304)
            : FakeAnswer.json(_manifest([_scraper('a', version: '9.0.0')])),
      );

      final report = await r.catalog.update(_pass());

      expect(r.http.requests.single.headers, {'If-None-Match': '"e1"'});
      final row = await r.row();
      expect(row.lastCheckedAt, _now);
      expect(row.lastUpdatedAt, _earlier);
      expect(row.etag, '"e1"');
      expect(row.lastError, isNull);
      expect(await r.listing(), jsonEncode(manifest));
      expect(report.updated, isEmpty);
      expect(report.failures, isEmpty);
    });

    test('a pass fetches each active repository at its priority, '
        "conditional on its etag, and keeps the answer's etag", () async {
      final r = _Rig();
      const b = 'https://b.test/manifest.json';
      const gone = 'https://gone.test/manifest.json';
      await r.seed(_manifest([_scraper('a')]), etag: '"a1"');
      // Its listing is missing: no 304 could stand for it.
      await r.seed(null, url: b, position: 1, etag: '"b1"');
      await r.seed(
        _manifest([_scraper('g')]),
        url: gone,
        position: 2,
        state: _removed,
      );
      r.http.answer(
        Uri.parse(_repo),
        FakeAnswer.json(
          _manifest([_scraper('a')]),
          headers: {
            ...jsonHeaders,
            'etag': ['"a2"'],
          },
        ),
      );
      r.serve(_manifest([_scraper('b')]), url: b);

      final report = await r.catalog.update(
        _pass(priority: CallPriority.onScreen),
      );

      expect(r.asked, [_repo, b], reason: 'a removed one is not checked');
      expect(r.http.requests[0].headers, {'If-None-Match': '"a1"'});
      expect(r.http.requests[1].headers, isEmpty);
      for (final request in r.http.requests) {
        expect(request.personWaiting, isTrue);
        expect(request.maxBytes, kCatalogListingMaxBytes);
      }
      expect(
        [for (final call in r.stores.scheduler.calls) call.priority],
        [CallPriority.onScreen, CallPriority.onScreen],
      );
      expect(
        [for (final call in r.stores.scheduler.calls) call.extension.label],
        ['nuvio:repo.test', 'nuvio:b.test'],
      );
      expect(r.stores.scheduler.calls.first.lane, ExtensionLane.http);
      expect(
        r.stores.scheduler.calls.first.timeout,
        kCatalogPersonFetchTimeout,
      );
      expect((await r.row()).etag, '"a2"');
      expect((await r.row(url: b)).name, 'Repo');
      expect(report.newPlugins, {
        'Repo': ['B'],
      }, reason: "a first look names every scraper, as v2's diff did");
      expect((await r.row(url: gone)).lastCheckedAt, _earlier);

      await r.catalog.update(_pass());
      expect(r.http.requests[2].headers, {'If-None-Match': '"a2"'});
      expect(r.http.requests.last.personWaiting, isFalse);
    });

    test('a failed check keeps the listing and stores its error, the pass '
        'goes on, and no key reaches a log, lastError or error', () async {
      final r = _Rig();
      const keyed = 'https://keyed.test/k3y5ecret/manifest.json';
      const ok = 'https://ok.test/manifest.json';
      final kept = _manifest([_scraper('a')]);
      await r.seed(kept, url: keyed);
      await r.seed(_manifest([_scraper('b')]), url: ok, position: 1);
      r.http.route(
        Uri.parse(keyed),
        (_) => throw const ExtensionHttpException(
          'connection refused by https://keyed.test/k3y5ecret/manifest.json',
        ),
      );
      r.serve(_manifest([_scraper('b', version: '2.0.0')]), url: ok);

      final report = await r.catalog.update(_pass());

      final failure = report.failures.single;
      expect(
        failure,
        isA<CatalogUnreachable>().having(
          (e) => e.subject,
          'subject',
          'nuvio:keyed.test',
        ),
      );
      expect(failure.message, isNot(contains('k3y5ecret')));
      final row = await r.row(url: keyed);
      expect(row.lastError, failure.stored);
      expect(
        catalogFaultOf(row.lastError!),
        CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: CatalogFaultCode.unexpected,
          host: 'keyed.test',
        ),
      );
      expect(row.lastCheckedAt, _now);
      expect(row.lastUpdatedAt, _earlier);
      expect(await r.listing(url: keyed), jsonEncode(kept));
      expect(report.updated, ['B'], reason: 'the pass went on');
      expect(await r.stores.failures.list(), isEmpty, reason: 'no row');
      expect(r.logs.join('\n'), isNot(contains('k3y5ecret')));
      for (final call in r.stores.scheduler.calls) {
        expect(call.extension.label, isNot(contains('k3y5ecret')));
      }
      for (final request in r.http.requests) {
        expect(request.checkSource, isNot(contains('k3y5ecret')));
      }

      // A manifest that is no Nuvio manifest fails its check alone too.
      r.http.answer(Uri.parse(keyed), FakeAnswer.json({'name': 'No scrapers'}));
      final again = await r.catalog.update(_pass());
      expect(again.failures.single, isA<CatalogNotARepository>());
      expect(await r.listing(url: keyed), jsonEncode(kept));
    });

    // Plan 2J (Ruling 2J-18): the check keeps the error's text, its kind
    // first, so a screen can say the kind in the person's language.
    test('a failed check stores its kind with its message', () async {
      // Nothing answers at the address, which holds a key.
      const keyed = 'https://keyed.test/k3y5ecret/manifest.json';
      final r = _Rig();
      await r.seed(_manifest([_scraper('a')]), url: keyed);

      final report = await r.catalog.update(_pass());

      final failure = report.failures.single;
      expect(failure, isA<CatalogUnreachable>());
      final stored = (await r.row(url: keyed)).lastError!;
      expect(stored, startsWith('unreachable: '));
      expect(stored, failure.stored);
      expect(catalogErrorKindOf(stored), 'unreachable');
      expect(stored, isNot(contains('k3y5ecret')));
    });

    test('no plugin row is written by the pass', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('a'), _scraper('gone')]));
      // The person's choice of a scraper the manifest will drop stays.
      await r.stores.plugins.setEnabled(
        ExtensionIds.nuvio(_repo, 'gone'),
        false,
      );
      r.serve(
        _manifest([
          _scraper('a', version: '2.0.0'),
          _scraper('new'),
          _scraper('off', extra: {'enabled': false}),
        ]),
      );
      final before = await r.stores.plugins.list(_nuvio);

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['A']);
      expect(report.newPlugins, {
        'Repo': ['NEW', 'OFF'],
      });
      expect(await r.stores.plugins.list(_nuvio), before);
      expect(before, hasLength(1));
    });

    test('newPlugins names the scrapers this platform runs, once each, '
        'under the name the manifest just gave', () async {
      final r = _Rig(platform: 'ios');
      await r.seed(_manifest([_scraper('a')], name: 'Old Name'));
      r.serve(
        _manifest([
          _scraper('a', version: '2.0.0'),
          _scraper('a', version: '2.0.0', extra: {'filename': 'a-2.js'}),
          _scraper(
            'droid',
            extra: {
              'supportedPlatforms': ['android'],
            },
          ),
          _scraper(
            'both',
            extra: {
              'filename': 'both-android.js',
              'supportedPlatforms': ['android'],
            },
          ),
          _scraper('both', name: 'Both', extra: {'filename': 'both-ios.js'}),
        ], name: 'New Name'),
      );

      final report = await r.catalog.update(_pass());

      expect(report.updated, ['A']);
      expect(report.newPlugins, {
        'New Name': ['Both'],
      });
      expect((await r.row()).name, 'New Name');
    });

    // One test a platform, each with its one database.
    group('a case clash is left out on every platform', () {
      for (final platform in ['android', 'ios', 'macos', 'windows', 'linux']) {
        test(platform, () async {
          final r = _Rig(platform: platform);
          final clashing = _manifest([
            _scraper('Foo', name: 'Foo'),
            _scraper('foo', name: 'foo'),
            // Two variants of one id and version share a file: no clash.
            _scraper('x', extra: {'filename': 'x-one.js'}),
            _scraper('x', extra: {'filename': 'x-two.js'}),
          ]);
          await r.seed(_manifest([_scraper('x')]));
          r.serve(clashing);
          final upper = ExtensionIds.nuvio(_repo, 'Foo');
          final lower = ExtensionIds.nuvio(_repo, 'foo');

          final report = await r.catalog.update(_pass());

          expect(
            report.failures.single,
            isA<CatalogNameClash>().having(
              (e) => e.subject,
              'subject',
              lower.label,
            ),
            reason: platform,
          );
          expect(report.failures.single.kind, 'nameClash');
          expect(report.failures.single.fault.code, CatalogFaultCode.nameClash);
          final row = await r.row();
          expect(row.lastError, isNull, reason: 'never the check error');
          expect(row.lastUpdatedAt, _now);
          expect(await r.listing(), jsonEncode(clashing));
          final picked = pickNuvioScrapers(
            [
              NuvioRepository(
                manifestUrl: _repo,
                manifest: NuvioManifest.parse(clashing, repositoryUrl: _repo),
              ),
            ],
            const {},
            platform: platform,
          );
          expect([for (final s in picked.active) s.scraperId], ['Foo', 'x']);
          expect([for (final s in picked.clashes) s.id], [lower]);

          // With Foo switched off by a choice row, foo is picked and nothing
          // is reported.
          await r.catalog.setEnabled(upper, false);
          final again = await r.catalog.update(_pass());
          expect(again.failures, isEmpty, reason: platform);
          final repicked = pickNuvioScrapers(
            [
              NuvioRepository(
                manifestUrl: _repo,
                manifest: NuvioManifest.parse(clashing, repositoryUrl: _repo),
              ),
            ],
            await r.choices(),
            platform: platform,
          );
          expect([for (final s in repicked.active) s.scraperId], ['foo', 'x']);
          expect(repicked.clashes, isEmpty);
        });
      }
    });

    test('a shared file serves both variants', () async {
      final r = _Rig();
      final ios = _scraper(
        'x',
        extra: {
          'filename': 'x-ios.js',
          'supportedPlatforms': ['ios'],
        },
      );
      final android = _scraper(
        'x',
        extra: {
          'filename': 'x-android.js',
          'supportedPlatforms': ['android'],
        },
      );
      final both = _manifest([ios, android]);
      final [iosEntry, androidEntry] = NuvioManifest.parse(
        both,
        repositoryUrl: _repo,
      )!.scrapers;
      expect(r.code.fileNameOf(iosEntry), r.code.fileNameOf(androidEntry));
      final shared = r.keepCode('x');
      expect(shared.uri.pathSegments.last, r.code.fileNameOf(iosEntry));

      // Each variant's code is the one file's, with no request.
      expect(await r.code.codeFor(iosEntry, scope: CallScope()), _code);
      expect(await r.code.codeFor(androidEntry, scope: CallScope()), _code);
      expect(r.http.requests, isEmpty);

      // A prune keeps it while either is listed.
      await r.seed(both);
      r.serve(both);
      await r.catalog.update(_pass());
      expect(shared.existsSync(), isTrue);
      r.serve(_manifest([ios]));
      await r.catalog.update(_pass());
      expect(shared.existsSync(), isTrue, reason: 'the iOS variant names it');
      r.serve(_manifest([_scraper('y')]));
      r.time = _now.add(const Duration(hours: 1));
      await r.catalog.update(_pass());
      expect(shared.existsSync(), isFalse);
    });

    test('the pass prunes the code files no active manifest names', () async {
      final r = _Rig();
      const other = 'https://other.test/manifest.json';
      await r.seed(_manifest([_scraper('a'), _scraper('b')]));
      await r.seed(_manifest([_scraper('c')]), url: other, position: 1);
      r.serve(_manifest([_scraper('a', version: '2.0.0'), _scraper('b')]));
      // The other repository fails its check: its stored manifest stands.
      final current = r.keepCode('a', version: '2.0.0');
      final old = r.keepCode('a');
      final kept = r.keepCode('b');
      final theirs = r.keepCode('c', url: other);
      final orphan = r.keepCode('z', url: 'https://removed.test/manifest.json');

      final report = await r.catalog.update(_pass());

      expect(report.failures.single, isA<CatalogUnreachable>());
      expect(current.existsSync(), isTrue);
      expect(old.existsSync(), isFalse, reason: 'its version is no more');
      expect(kept.existsSync(), isTrue);
      expect(theirs.existsSync(), isTrue);
      expect(orphan.existsSync(), isFalse);
    });

    test('prune keeps a file a run holds', () async {
      // The runtime's rig: a real pool, its code store and the runtime, on
      // two js workers, so its gate lets one run through at a time.
      final run = nuvioRig();
      final r = _Rig(code: run.code, db: run.db);
      final a = run.scraper('a', oneStream('a'));
      final slow = run.scraper('slow', neverAnswers);
      final [aId, slowId] = run.register([a, slow]);
      await r.seed(_manifest([a, slow]));

      // A run of `slow` takes the gate's one place, and never answers.
      final slowScope = CallScope();
      final slowRun = run.fanOut(movie('1'), scope: slowScope, only: {slowId});
      await run.eventually(() => run.bridge.opened.contains(slowId));

      // A run of `a` whose code fetch is held.
      final release = Completer<void>();
      run.http.route('https://repo.test/a.js', (request, scope) async {
        await release.future;
        return respond(request, body: oneStream('a'));
      });
      final aRun = run.fanOut(movie('1'), only: {aId});
      await run.eventually(
        () => run.http.sent.any((sent) => sent.request.url.path == '/a.js'),
      );
      // Its code comes, and it waits at the gate, holding its file: its
      // fetch is over, so the hold alone keeps the file.
      release.complete();
      final file = File(
        '${run.code.folder.path}/'
        '${run.code.fileNameOf(run.runtime.scrapers.first)}',
      );
      await run.eventually(() => run.runtime.debugGate.debugWaiting == 1);
      expect(file.existsSync(), isTrue);

      // A pass drops `a` from the manifest, and prunes.
      r.serve(_manifest([slow]));
      final report = await r.catalog.update(_pass());
      expect(report.failures, isEmpty);
      expect(file.existsSync(), isTrue, reason: 'the run holds it');

      // The run gets through, reads its file, and answers.
      slowScope.cancel();
      await slowRun;
      final snapshots = await aRun;
      expect(snapshots.last.streams.single.name, 'a');
      expect(
        run.http.sent.where((sent) => sent.request.url.path == '/a.js'),
        hasLength(1),
        reason: 'its file was there to read',
      );

      // Let go of, it goes at the next prune.
      await r.catalog.update(_pass());
      expect(file.existsSync(), isFalse);
    });

    test('a removal leaves a file a run holds, and the next pass prunes it: '
        "a removed repository's manifest names no file", () async {
      final run = nuvioRig();
      final r = _Rig(code: run.code, db: run.db);
      final a = run.scraper('a', oneStream('a'));
      final slow = run.scraper('slow', neverAnswers);
      final [aId, slowId] = run.register([a, slow]);
      await r.seed(_manifest([a, slow]));
      final file = File(
        '${run.code.folder.path}/'
        '${run.code.fileNameOf(run.runtime.scrapers.first)}',
      );

      // `slow` takes the gate's one place; `a` fetches its file, then waits
      // at the gate, holding it.
      final slowScope = CallScope();
      final slowRun = run.fanOut(movie('1'), scope: slowScope, only: {slowId});
      await run.eventually(() => run.bridge.opened.contains(slowId));
      final aRun = run.fanOut(movie('1'), only: {aId});
      await run.eventually(() => run.runtime.debugGate.debugWaiting == 1);

      // The person removes the repository: its files go, but the held one.
      await r.catalog.removeRepository(_repo);
      expect((await r.row()).state, _removed);
      expect(file.existsSync(), isTrue, reason: 'the run holds it');

      // The run reads its file, and answers.
      slowScope.cancel();
      await slowRun;
      expect((await aRun).last.streams.single.name, 'a');
      expect(
        run.http.sent.where((sent) => sent.request.url.path == '/a.js'),
        hasLength(1),
        reason: 'its file was there to read',
      );

      // No repository is active, and the removed one has no listing, which
      // would name no file to keep either: the file goes.
      final report = await r.catalog.update(_pass());
      expect(report.updated, isEmpty);
      expect(await r.listing(), isNull);
      expect(file.existsSync(), isFalse);
    });

    // Plan 6C-3, R6 (Ruling 2H-10 held the lock for each fetch, so each waited
    // for the one under way).
    test("a person's choice and order wait for no host, and survive the "
        'pass', () async {
      final r = _Rig();
      const a = 'https://a.test/manifest.json';
      const b = 'https://b.test/manifest.json';
      const c = 'https://c.test/manifest.json';
      await r.seed(_manifest([_scraper('x')], name: 'A'), url: a);
      await r.seed(_manifest([_scraper('y')], name: 'B'), url: b, position: 1);
      await r.seed(_manifest([_scraper('z')], name: 'C'), url: c, position: 2);
      final heldA = r.http.hold(Uri.parse(a));
      final heldB = r.http.hold(Uri.parse(b));
      r.serve(
        _manifest([_scraper('z', version: '2.0.0')], name: 'C'),
        url: c,
      );
      final x = ExtensionIds.nuvio(a, 'x');

      final passing = r.catalog.update(_pass());
      await heldA.reached;
      await r.catalog.setEnabled(x, false);
      expect(await r.choices(), {x: false}, reason: 'A is still asked');
      heldA.release.complete(
        FakeAnswer.json(
          _manifest([_scraper('x', version: '2.0.0')], name: 'A'),
        ),
      );

      await heldB.reached;
      await r.catalog.reorderRepositories([c, a, b]);
      heldB.release.complete(
        FakeAnswer.json(
          _manifest([_scraper('y', version: '2.0.0')], name: 'B'),
        ),
      );
      final report = await passing;

      expect(report.stopped, isFalse);
      expect(report.updated, ['X', 'Y', 'Z']);
      expect(
        [for (final v in await r.catalog.repositories()) v.url],
        [c, a, b],
      );
      expect(await r.choices(), {x: false});
      final listing = jsonDecode((await r.listing(url: a))!) as Map;
      expect(
        (listing['scrapers'] as List).single,
        containsPair('version', '2.0.0'),
      );
    });

    test('a repository removed or added again during a pass keeps what the '
        'person did', () async {
      final r = _Rig();
      const a = 'https://a.test/manifest.json';
      const b = 'https://b.test/manifest.json';
      const c = 'https://c.test/manifest.json';
      final bStored = _manifest([_scraper('y')], name: 'B');
      await r.seed(_manifest([_scraper('x')], name: 'A'), url: a);
      await r.seed(bStored, url: b, position: 1);
      await r.seed(_manifest([_scraper('z')], name: 'C'), url: c, position: 2);
      final heldA = r.http.hold(Uri.parse(a));
      r.serve(
        _manifest([_scraper('y', version: '2.0.0')], name: 'B'),
        url: b,
      );
      final cAdded = _manifest([_scraper('z', version: '2.0.0')], name: 'C');
      final cLater = _manifest([_scraper('z', version: '3.0.0')], name: 'C');
      final heldC = r.http.hold(Uri.parse(c));

      final passing = r.catalog.update(_pass());
      await heldA.reached;
      await r.catalog.removeRepository(b);
      heldA.release.complete(
        FakeAnswer.json(
          _manifest([_scraper('x', version: '2.0.0')], name: 'A'),
        ),
      );
      await heldC.reached;
      // The person's re-add of C is answered before the pass's check of it.
      r.serve(cAdded, url: c);
      await r.catalog.removeRepository(c);
      await r.catalog.addRepository(c, scope: CallScope());
      heldC.release.complete(FakeAnswer.json(cLater));
      final report = await passing;

      expect(r.asked, [a, c, c], reason: 'one removed is not asked');
      final bRow = await r.row(url: b);
      expect(bRow.state, _removed);
      expect(bRow.lastCheckedAt, _earlier, reason: 'its check is not written');
      expect(await r.listing(url: b), isNull, reason: 'it went with its row');
      expect((await r.row(url: c)).state, _active);
      expect(
        await r.listing(url: c),
        jsonEncode(cAdded),
        reason: "the add's check stands",
      );
      expect(report.updated, ['X'], reason: 'only checks that were written');
    });

    test('what a person does while the last repository is asked lands first: '
        'its check is judged by it, and overwrites none of it', () async {
      final r = _Rig();
      const a = 'https://a.test/manifest.json';
      const b = 'https://b.test/manifest.json';
      const c = 'https://c.test/manifest.json';
      await r.seed(_manifest([_scraper('x')], name: 'A'), url: a);
      await r.seed(_manifest([_scraper('y')], name: 'B'), url: b, position: 1);
      r.serve(
        _manifest([_scraper('x', version: '2.0.0')], name: 'A'),
        url: a,
      );
      r.serve(_manifest([_scraper('z')]), url: c);
      final heldB = r.http.hold(Uri.parse(b));
      final upper = ExtensionIds.nuvio(b, 'Foo');
      final passing = r.catalog.update(_pass());

      // While B is asked the person adds C, switches B's Foo off, and removes
      // A, whose check is written already.
      await heldB.reached;
      await r.catalog.addRepository(c, scope: CallScope());
      await r.catalog.setEnabled(upper, false);
      await r.catalog.removeRepository(a);
      // B's new manifest updates y, and has a case clash.
      heldB.release.complete(
        FakeAnswer.json(
          _manifest([
            _scraper('y', version: '2.0.0'),
            _scraper('Foo', name: 'Foo'),
            _scraper('foo', name: 'foo'),
          ], name: 'B'),
        ),
      );
      final report = await passing;

      expect((await r.row(url: a)).state, _removed);
      expect(report.updated, ['X', 'Y'], reason: "A's was written before");
      // Foo was switched off before the pass read the choices: no clash.
      expect(report.failures, isEmpty);
      expect(await r.choices(), {upper: false});
      final bListing = jsonDecode((await r.listing(url: b))!) as Map;
      expect(bListing['scrapers'], hasLength(3), reason: "B's check stands");
      expect((await r.row(url: c)).state, _active);
    });

    // Plan 6C-3: a pass writes as it goes. Ruling 2H-8 had one commit at its
    // end, and a pass that stopped wrote nothing.
    test('a pass cancelled in a step, or stopped before one, keeps what it '
        'wrote, writes nothing more, and prunes nothing', () async {
      final r = _Rig();
      const b = 'https://b.test/manifest.json';
      await r.seed(_manifest([_scraper('a')]));
      await r.seed(_manifest([_scraper('b')]), url: b, position: 1);
      r.serve(_manifest([_scraper('a', version: '2.0.0')]));
      final heldB = r.http.hold(Uri.parse(b));
      final orphan = r.keepCode('orphan');
      final before = await r.snapshot();
      final scope = CallScope();

      final passing = r.catalog.update(_pass(scope: scope));
      await heldB.reached;
      scope.cancel();
      final report = await passing;

      expect(report.stopped, isTrue);
      expect(report.updated, ['A']);
      expect(report.failures, isEmpty);
      final after = await r.snapshot();
      expect(after.first.$1.lastCheckedAt, _now);
      expect(after.skip(1), before.skip(1));
      expect(orphan.existsSync(), isTrue);

      var asked = 0;
      final stopped = await r.catalog.update(
        _pass(beforeStep: () async => ++asked < 2),
      );
      expect(stopped.stopped, isTrue);
      expect(asked, 2);
      expect(await r.snapshot(), after);
      expect(orphan.existsSync(), isTrue);
    });

    test("a manifest's listing is built inside the app's one gate", () async {
      final r = _Rig()..serve(_manifest([_scraper('a')]));
      await expectBuiltInsideGate(
        () => r.catalog.addRepository(_repo, scope: CallScope()),
      );
      expect(await r.listing(), jsonEncode(_manifest([_scraper('a')])));
    });

    // The construction rule (the final review's Stage 3): a manifest's read
    // encodes its listing, so it runs on the worker whatever its size; the
    // stored listings' read only decodes, and keeps the 16 KiB rule.
    test('a manifest is read, and its listing built, on the worker, of 16 '
        'KiB or more and of a few bytes alike; stored listings under 16 KiB '
        'are read in place', () async {
      final r = _Rig();
      final large = _manifest([
        _scraper('a', extra: {'description': 'd' * kExtensionHttpHeadBytes}),
      ]);
      r.serve(large);
      debugNuvioManifestReadOn = null;
      await r.catalog.addRepository(_repo, scope: CallScope());
      expect(debugNuvioManifestReadOn, 'nuvio manifest');
      expect(await r.listing(), jsonEncode(large));

      final small = _manifest([_scraper('a', version: '2.0.0')]);
      r.serve(small);
      r.time = _now.add(const Duration(hours: 1));
      debugNuvioManifestReadOn = null;
      debugNuvioListingsReadOn = null;
      final report = await r.catalog.update(_pass());
      expect(debugNuvioManifestReadOn, 'nuvio manifest');
      expect(debugNuvioListingsReadOn, isNotNull);
      expect(report.updated, ['A']);
      expect(await r.listing(), jsonEncode(small));

      await r.catalog.repositories();
      expect(debugNuvioListingsReadOn, Isolate.current.debugName);
    });
  });

  group('adding', () {
    test('an add fetches at onScreen and appends the repository', () async {
      final r = _Rig();
      const one = 'https://one.test/manifest.json';
      const two = 'https://two.test/manifest.json';
      const url = 'https://new.test/repo/manifest.json';
      await r.seed(_manifest([_scraper('one')]), url: one);
      await r.seed(_manifest([_scraper('two')]), url: two, position: 4);
      final manifest = _manifest([
        _scraper('a'),
        _scraper('b', extra: {'enabled': false}),
      ], name: 'New Repo');
      r.http.answer(
        Uri.parse(url),
        FakeAnswer.text(
          const JsonEncoder.withIndent('  ').convert(manifest),
          headers: {
            ...jsonHeaders,
            'etag': ['"n1"'],
          },
        ),
      );

      final view = await r.catalog.addRepository(
        '  new.test/repo  ',
        scope: CallScope(),
      );

      final request = r.http.requests.single;
      expect('${request.url}', url, reason: "v2's normalising");
      expect(request.personWaiting, isTrue);
      expect(request.maxBytes, kCatalogListingMaxBytes);
      expect(request.headers, isEmpty);
      final call = r.stores.scheduler.calls.single;
      expect(call.priority, CallPriority.onScreen);
      expect(call.lane, ExtensionLane.http);
      expect(call.extension.label, 'nuvio:new.test');

      final row = await r.row(url: url);
      expect(row.kind, ExtensionRepository.repositoryKind);
      expect(row.state, _active);
      expect(row.position, 5);
      expect(row.enabled, isTrue);
      expect(row.name, 'New Repo');
      expect(row.addedAt, _now);
      expect(row.lastCheckedAt, _now);
      expect(row.lastUpdatedAt, _now);
      expect(row.etag, '"n1"');
      expect(row.lastError, isNull);
      expect(
        await r.listing(url: url),
        jsonEncode(manifest),
        reason: 'the manifest as served, re-encoded',
      );

      expect(view.url, url);
      expect(view.kind, ExtensionRepository.repositoryKind);
      expect(view.name, 'New Repo');
      expect(view.position, 5);
      expect(view.lastCheckedAt, _now);
      expect(
        [for (final p in view.packages) p.id],
        [ExtensionIds.nuvio(url, 'a'), ExtensionIds.nuvio(url, 'b')],
      );
      expect([for (final p in view.packages) p.enabled], [true, false]);
      expect(await r.stores.plugins.list(_nuvio), isEmpty, reason: 'no choice');
      expect(r.code.folder.existsSync(), isFalse, reason: 'code stays lazy');
    });

    test('an active address is already added; a removed one is re-added in '
        'place', () async {
      final r = _Rig();
      const b = 'https://b.test/manifest.json';
      await r.seed(_manifest([_scraper('a')]));
      await r.seed(_manifest([_scraper('b')]), url: b, position: 1);

      expect(
        await _caught(r.catalog.addRepository('repo.test', scope: CallScope())),
        isA<CatalogAlreadyAdded>().having(
          (e) => e.subject,
          'subject',
          'nuvio:repo.test',
        ),
      );
      expect(r.http.requests, isEmpty, reason: 'nothing is fetched');

      await r.catalog.removeRepository(_repo);
      await r.stores.repositories.setEnabled(_nuvio, _repo, false);
      r.serve(_manifest([_scraper('a'), _scraper('c')], version: '1.1.0'));
      final view = await r.catalog.addRepository(_repo, scope: CallScope());

      final row = await r.row();
      expect(row.state, _active);
      expect(row.position, 0, reason: 'its place is kept');
      expect(row.enabled, isFalse, reason: 'its switch is kept');
      expect(row.addedAt, _earlier);
      expect(row.lastCheckedAt, _now);
      expect(row.lastUpdatedAt, _now, reason: 'its listing changed');
      expect(view.packages, hasLength(2));
      final listing = jsonDecode((await r.listing())!) as Map<String, Object?>;
      expect(listing['version'], '1.1.0');
      expect((await r.row(url: b)).position, 1);
    });

    // Plan 6C, 6C-R20: a removed one keeps no list to compare with.
    test('a re-add reads its list anew, and what it had before is no '
        'news', () async {
      final r = _Rig();
      final manifest = _manifest([_scraper('a'), _scraper('b')]);
      await r.seed(manifest);
      await r.catalog.removeRepository(_repo);
      expect(await r.listing(), isNull);
      expect((await r.row()).name, isNull);

      r.serve(_manifest([_scraper('a')]));
      await r.catalog.addRepository(_repo, scope: CallScope());
      final row = await r.row();
      expect(row.state, _active);
      expect(row.lastCheckedAt, _now);
      expect(row.lastUpdatedAt, _now, reason: 'its list came anew');
      expect(await r.listing(), jsonEncode(_manifest([_scraper('a')])));

      r
        ..serve(manifest)
        ..time = _now.add(const Duration(hours: 1));
      final report = await r.catalog.update(_pass());
      expect(report.newPlugins, isEmpty, reason: 'it was seen before');
    });

    test("a re-add keeps the person's choices", () async {
      final r = _Rig();
      r.serve(
        _manifest([
          _scraper('x'),
          _scraper('y', extra: {'enabled': false}),
          _scraper('z'),
        ]),
      );
      await r.catalog.addRepository(_repo, scope: CallScope());
      final x = ExtensionIds.nuvio(_repo, 'x');
      final y = ExtensionIds.nuvio(_repo, 'y');
      final z = ExtensionIds.nuvio(_repo, 'z');
      await r.catalog.setEnabled(x, false);
      await r.catalog.setEnabled(y, true);

      await r.catalog.removeRepository(_repo);
      expect((await r.row()).state, _removed);
      expect(await r.choices(), {x: false, y: true});
      r.time = _now.add(const Duration(minutes: 1));
      await r.catalog.addRepository(_repo, scope: CallScope());

      expect((await r.row()).state, _active);
      expect(await r.choices(), {x: false, y: true});
      final view = (await r.catalog.repositories()).single;
      expect(
        {for (final p in view.packages) p.id: p.enabled},
        {x: false, y: true, z: true},
      );
    });

    test("an add's failures are typed, and a cancel passes through", () async {
      final r = _Rig();
      r.http
        ..answer(
          Uri.parse('https://text.test/manifest.json'),
          FakeAnswer.text('{not json', headers: jsonHeaders),
        )
        ..answer(
          Uri.parse('https://list.test/manifest.json'),
          FakeAnswer.json([1, 2]),
        )
        ..answer(
          Uri.parse('https://bare.test/manifest.json'),
          FakeAnswer.json({
            'name': 'Bare',
            'scrapers': [_scraper('a')],
          }),
        )
        ..answer(
          Uri.parse('https://none.test/manifest.json'),
          FakeAnswer.json(
            _manifest([
              {'id': 'a', 'name': 'No file'},
            ]),
          ),
        );
      for (final (host, kind) in const [
        ('text.test', 'notARepository'),
        ('list.test', 'notARepository'),
        ('bare.test', 'notARepository'),
        ('none.test', 'notARepository'),
        ('gone.test', 'unreachable'),
      ]) {
        final error = await _caught(
          r.catalog.addRepository(host, scope: CallScope()),
        );
        expect(
          error,
          isA<CatalogError>()
              .having((e) => e.kind, 'kind', kind)
              .having((e) => e.subject, 'subject', 'nuvio:$host'),
          reason: host,
        );
      }
      expect(
        await _caught(r.catalog.addRepository('  ', scope: CallScope())),
        isA<CatalogNotARepository>(),
      );
      expect(await r.stores.repositories.list(_nuvio), isEmpty);

      final hold = r.http.hold(Uri.parse('https://slow.test/manifest.json'));
      final scope = CallScope();
      final adding = r.catalog.addRepository('slow.test', scope: scope);
      await hold.reached;
      scope.cancel();
      expect(await _caught(adding), isA<ExtensionCancelled>());
      expect(await r.stores.repositories.list(_nuvio), isEmpty);
    });
  });

  // Rulings 2H-78 and 2H-79, (b): every listing the catalog writes is at most
  // 8 MiB, at one choke point. A manifest's listing is its JSON encoded
  // again, which can write it several times longer: `1e20` as
  // `100000000000000000000.0`.
  group('a listing as written is at most 8 MiB', () {
    // A manifest of one scraper, with `1e20` [count] times and a text of
    // [pad] characters beside it, as served.
    String growing(int count, int pad) =>
        '{"name":"Repo","version":"1.0.0","scrapers":'
        '[{"id":"a","name":"A","version":"1.0.0","filename":"a.js"}],'
        '"n":[${List.filled(count, '1e20').join(',')}],'
        '"pad":"${'x' * pad}"}';

    // Its listing, as the catalog encodes it.
    String listingOf(String served) => jsonEncode(jsonDecode(served));

    test('a manifest whose listing writes exactly 8 MiB is added; one '
        'character more is too large, and the add writes no row', () async {
      const count = 349000;
      const other = 'https://other.test/nuvio/manifest.json';
      final base = listingOf(growing(count, 0)).length;
      final pad = kCatalogListingFetchMaxBytes - base;
      expect(pad, greaterThan(0));
      final exact = growing(count, pad);
      expect(listingOf(exact).length, kCatalogListingFetchMaxBytes);
      expect(exact.length, lessThan(2 * 1024 * 1024));
      final r = _Rig();
      r.http
        ..answer(Uri.parse(_repo), FakeAnswer.text(exact, headers: jsonHeaders))
        ..answer(
          Uri.parse(other),
          FakeAnswer.text(growing(count, pad + 1), headers: jsonHeaders),
        );

      await r.catalog.addRepository(_repo, scope: CallScope());

      expect(await r.listing(), listingOf(exact));

      final error = await _caught(
        r.catalog.addRepository(other, scope: CallScope()),
      );

      expect(
        error,
        isA<CatalogTooLarge>()
            .having((e) => e.limitBytes, 'limit', kCatalogListingFetchMaxBytes)
            .having(
              (e) => e.subject,
              'subject',
              const ExtensionId(_nuvio, other).label,
            ),
      );
      expect([for (final (row, _) in await r.snapshot()) row.url], [_repo]);
    });

    test('at a pass, a manifest whose listing would pass 8 MiB fails its '
        'check, typed, and keeps the listing stored', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('a')]));
      final stored = await r.listing();
      r.http.answer(
        Uri.parse(_repo),
        FakeAnswer.text(growing(360000, 0), headers: jsonHeaders),
      );

      final report = await r.catalog.update(_pass());

      expect(
        report.failures.single,
        isA<CatalogTooLarge>().having(
          (e) => e.limitBytes,
          'limit',
          kCatalogListingFetchMaxBytes,
        ),
      );
      expect(await r.listing(), stored);
      expect((await r.row()).lastError, isNotNull);
    });
  });

  group('removing', () {
    test('removing clears of what v2 left only what nobody shares', () async {
      final r = _Rig();
      const other = 'https://other.test/manifest.json';
      const old = 'https://old.test/manifest.json';
      await r.seed(_manifest([_scraper('x'), _scraper('y'), _scraper('w')]));
      await r.seed(_manifest([_scraper('x')]), url: other, position: 1);
      // A removed repository lists y: it shares nothing.
      await r.seed(
        _manifest([_scraper('y')]),
        url: old,
        position: 2,
        state: _removed,
      );
      for (final id in ['x', 'y', 'w', 'v']) {
        await r.data.setOwned('nuvio/$id', '{"k":"$id"}', owner: 'nuvio/$id');
      }
      await wereThereBefore(r.stores.db);

      await r.catalog.removeRepository(_repo);

      expect(
        await r.data.get('nuvio/x'),
        '{"k":"x"}',
        reason: 'another one that was there then lists x',
      );
      expect(await r.data.get('nuvio/y'), isNull);
      expect(await r.data.get('nuvio/w'), isNull);
      expect(
        await r.data.get('nuvio/v'),
        isNull,
        reason: 'no list named it, and whoever names it later has its own',
      );
      expect((await r.row()).state, _removed);

      await r.catalog.removeRepository(other);
      expect(await r.data.get('nuvio/x'), isNull, reason: 'nobody is left');
    });

    test('removing clears nothing while an active list can not be '
        'read', () async {
      final r = _Rig();
      const unread = 'https://unread.test/manifest.json';
      await r.seed(_manifest([_scraper('mine')]));
      // As v2's import leaves one, until its first check.
      await r.seed(null, url: unread, position: 1);
      for (final id in ['mine', 'whose']) {
        await r.data.setOwned('nuvio/$id', '{"k":"$id"}', owner: 'nuvio/$id');
      }
      await wereThereBefore(r.stores.db);
      await r.catalog.removeRepository(_repo);
      for (final id in ['mine', 'whose']) {
        expect(
          await r.data.get('nuvio/$id'),
          isNotNull,
          reason: 'the other one may list $id',
        );
      }
      await r.catalog.removeRepository(unread);
      for (final id in ['mine', 'whose']) {
        expect(await r.data.get('nuvio/$id'), isNull, reason: 'none is left');
      }
    });

    test("removing deletes the repository's code files", () async {
      final r = _Rig();
      const other = 'https://other.test/manifest.json';
      final manifest = _manifest([_scraper('a')]);
      await r.seed(manifest);
      await r.seed(_manifest([_scraper('a')]), url: other, position: 1);
      final mine = r.keepCode('a');
      final older = r.keepCode('a', version: '0.9.0');
      final theirs = r.keepCode('a', url: other);
      final choice = ExtensionIds.nuvio(_repo, 'a');
      await r.catalog.setEnabled(choice, false);

      await r.catalog.removeRepository(_repo);

      expect(mine.existsSync(), isFalse);
      expect(older.existsSync(), isFalse);
      expect(theirs.existsSync(), isTrue, reason: 'only those of its slug');
      final row = await r.row();
      expect(row.state, _removed);
      expect(row.position, 0);
      expect(await r.listing(), isNull, reason: 'it goes, too');
      expect(await r.choices(), {choice: false}, reason: 'its choices stay');
      expect(r.http.requests, isEmpty, reason: 'a removal never fetches');
    });

    test('removing an address with no row writes nothing', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('a')]));
      final kept = r.keepCode('a');
      final before = await r.snapshot();
      await r.catalog.removeRepository('https://none.test/manifest.json');
      expect(await r.snapshot(), before);
      expect(kept.existsSync(), isTrue);
    });
  });

  group("the settings' passwords", () {
    // Made up, and compared as truth values.
    const values = '{"apiKey":"made-up-key-5b2","quality":"1080p"}';

    Future<bool> lies(_Rig r, String id) async =>
        (await r.data.get('nuvio/$id'))!.contains('made-up-key-5b2');

    test('a pass encrypts what v2 left, for scrapers that are off, or no '
        "repository's, and while Nuvio is off too", () async {
      for (final on in [true, false]) {
        final r = _Rig()..switchedOn = on;
        await r.seed(_manifest([_scraper('a')]));
        r.serve(_manifest([_scraper('a')]));
        await r.catalog.setEnabled(ExtensionIds.nuvio(_repo, 'a'), false);
        for (final id in ['a', 'dropped']) {
          await r.data.setOwned('nuvio/$id', values, owner: 'nuvio/$id');
        }
        await r.catalog.update(_pass());
        // Whoever shares them all reads them as they were.
        await wereThereBefore(r.stores.db);
        for (final id in ['a', 'dropped']) {
          expect(await lies(r, id), isFalse, reason: '$id, $on');
          final saved = await r.vault.open(ExtensionIds.nuvio(_repo, id));
          expect(
            jsonEncode(saved.values) == values,
            isTrue,
            reason: '$id, $on',
          );
        }
        expect(r.secrets.count('write'), 1);
        // The next one asks for nothing.
        r.secrets.calls.clear();
        await r.catalog.update(_pass());
        expect(r.secrets.calls, isEmpty);
      }
    });

    test('a pass that was cancelled encrypts nothing', () async {
      final r = _Rig();
      await r.data.setOwned('nuvio/a', values, owner: 'nuvio/a');
      final scope = CallScope()..cancel();
      try {
        await r.catalog.update(_pass(scope: scope));
      } on Object {
        // As the pass ends, whatever it says.
      }
      expect(await lies(r, 'a'), isTrue);
      expect(r.secrets.calls, isEmpty);
    });

    test('a pass cancelled while the store is silent ends at once', () async {
      final r = _Rig();
      await r.data.setOwned('nuvio/a', values, owner: 'nuvio/a');
      final silence = r.secrets.silence = Completer<void>();
      final scope = CallScope();
      final pass = r.catalog
          .update(_pass(scope: scope))
          .then(
            (_) => true,
            // As the pass ends, whatever it says.
            onError: (_) => true,
          );
      await pumpEventQueue();
      expect(r.secrets.calls, isNotEmpty, reason: 'it waits for the key');
      scope.cancel();
      expect(await pass, isTrue);
      expect(silence.isCompleted, isFalse);
      silence.complete();
    });

    test("a person's check leaves them to the background's pass", () async {
      final r = _Rig();
      await r.data.setOwned('nuvio/a', values, owner: 'nuvio/a');
      await r.catalog.update(_pass(priority: CallPriority.onScreen));
      expect(await lies(r, 'a'), isTrue);
      expect(r.secrets.calls, isEmpty, reason: 'nobody waits for the store');
    });

    test("a page's reading leaves them to it too", () async {
      final r = _Rig();
      await r.data.setOwned('nuvio/a', values, owner: 'nuvio/a');
      await r.catalog.update(
        CatalogPass(
          scope: CallScope(),
          priority: CallPriority.background,
          beforeStep: () async => true,
          reach: CatalogReachUnread(),
        ),
      );
      expect(await lies(r, 'a'), isTrue);
      expect(r.secrets.calls, isEmpty, reason: 'a page waits for its lists');
    });

    test('a store that refuses, or fails, does not stop the pass', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('a')]));
      r.serve(_manifest([_scraper('a'), _scraper('b')]));
      await r.data.setOwned('nuvio/a', values, owner: 'nuvio/a');
      await wereThereBefore(r.stores.db);
      r.secrets.refuses = true;
      await r.catalog.update(_pass());
      expect(await lies(r, 'a'), isTrue);
      expect(
        jsonEncode(
              (await r.vault.open(ExtensionIds.nuvio(_repo, 'a'))).values,
            ) ==
            values,
        isTrue,
        reason: 'a run gets it as ever',
      );
      expect((await r.listing())!.contains('"b"'), isTrue);
    });
  });

  group('the settings of a removed repository', () {
    const other = 'https://other.test/manifest.json';

    /// What v2 left for [ids], for the repositories there are.
    Future<void> save(_Rig r, Iterable<String> ids) async {
      for (final id in ids) {
        await r.data.setOwned('nuvio/$id', '{"k":"$id"}', owner: 'nuvio/$id');
      }
      await wereThereBefore(r.stores.db);
    }

    /// The ids of which that is still there.
    Future<Set<String>> saved(_Rig r) async => {
      for (final row in await NuvioSettingsStore(r.stores.db).rows())
        if (row.isShared) row.scraperId,
    };

    test('go once the list of every active one reads again, but for those it '
        'has', () async {
      for (final reach in [
        const CatalogReachAll(),
        const CatalogReachOne(other),
      ]) {
        final r = _Rig();
        await r.seed(_manifest([_scraper('mine'), _scraper('shared')]));
        await r.seed(_manifest([_scraper('shared')]), url: other, position: 1);
        await r.stores.repositories.recordCheck(
          _nuvio,
          other,
          at: _earlier,
          listingJson: 'cut short',
          updatedAt: _earlier.add(const Duration(minutes: 1)),
        );
        await save(r, ['mine', 'shared', 'nobodys']);
        await r.catalog.removeRepository(_repo);
        expect(await saved(r), {'mine', 'shared', 'nobodys'});

        // It fails first, and the app is started again before it comes.
        await r.check(reach: reach);
        expect(await saved(r), hasLength(3), reason: '$reach');
        final later = _Rig(db: r.stores.db)
          ..serve(_manifest([_scraper('shared')]), url: other);
        await later.check(reach: reach);
        expect(await saved(later), {'shared'}, reason: '$reach');
      }
    });

    test('go at once beside one that v2 left as well and nobody has opened, '
        'but for what that one lists, whatever else it is noted to have '
        'had', () async {
      for (final isNoted in [false, true]) {
        final r = _Rig();
        await r.seed(
          _manifest([_scraper('mine'), _scraper('both'), _scraper('had')]),
        );
        await r.seed(
          _manifest([_scraper('both'), _scraper('theirs')]),
          url: other,
          position: 1,
        );
        expect(await r.stores.repositories.seenPackages(_nuvio), isEmpty);
        await save(r, ['mine', 'both', 'had', 'theirs']);
        if (isNoted) {
          await r.stores.repositories.markPackagesSeen(_nuvio, other, ['had']);
        }
        await r.catalog.removeRepository(_repo);
        expect(await saved(r), {'both', 'theirs'}, reason: '$isNoted');
      }
    });

    test('stay for one that an active one has dropped for a while', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('x'), _scraper('mine')]));
      await r.seed(
        _manifest([_scraper('x'), _scraper('y')]),
        url: other,
        position: 1,
      );
      await save(r, ['x', 'mine']);
      r
        ..serve(_manifest([_scraper('x'), _scraper('mine')]))
        ..serve(_manifest([_scraper('y')]), url: other);
      await r.check();

      await r.catalog.removeRepository(_repo);
      expect(await saved(r), {'x'});
      await r.check();
      expect(await saved(r), {'x'});
      // Back, it is no news, and has what was entered.
      r.serve(_manifest([_scraper('x'), _scraper('y')]), url: other);
      await r.check();
      expect(await r.news(url: other), isEmpty);
      expect(await saved(r), {'x'});
      await r.catalog.removeRepository(other);
      expect(await saved(r), isEmpty);
    });

    test('all go with the last repository, also when the app ends before they '
        'could', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('mine')]), state: _removed);
      await save(r, ['mine', 'droppedLongAgo']);
      await r.check();
      expect(await saved(r), isEmpty);

      // None that it lists is left, only an older one.
      await save(r, ['droppedLongAgo']);
      await r.check();
      expect(await saved(r), isEmpty);
    });

    test('go though the same id was added again meanwhile, and that one has '
        'none', () async {
      for (final again in [_repo, 'https://third.test/manifest.json']) {
        final r = _Rig();
        await r.seed(_manifest([_scraper('mine'), _scraper('gone')]));
        await r.seed(_manifest([_scraper('theirs')]), url: other, position: 1);
        // It can't be read when the first one is removed.
        await r.stores.repositories.recordCheck(
          _nuvio,
          other,
          at: _earlier,
          listingJson: 'cut short',
          updatedAt: _earlier.add(const Duration(minutes: 1)),
        );
        await save(r, ['mine', 'gone']);
        await r.catalog.removeRepository(_repo);
        r
          ..serve(_manifest([_scraper('mine')]), url: again)
          ..serve(_manifest([_scraper('theirs')]), url: other);
        await r.catalog.addRepository(again, scope: CallScope());
        final mine = ExtensionIds.nuvio(again, 'mine');
        expect(await saved(r), {'mine', 'gone'}, reason: 'the other waits');
        expect((await r.vault.open(mine)).values, isEmpty, reason: again);
        await r.check();
        expect(await saved(r), isEmpty, reason: again);
        expect((await r.vault.open(mine)).values, isEmpty, reason: again);
      }
    });
  });

  test('a removal takes the failures of its scrapers, and none is told of them '
      'after', () async {
    final r = _Rig();
    const other = 'https://other.test/manifest.json';
    await r.seed(_manifest([_scraper('a')]));
    await r.seed(_manifest([_scraper('a')]), url: other, position: 1);
    final mine = ExtensionIds.nuvio(_repo, 'a');
    final theirs = ExtensionIds.nuvio(other, 'a');
    Future<void> fail(ExtensionId id) => r.stores.failures.record(
      id,
      ExtensionFailureKinds.load,
      storedLoadFailure(ExtensionTooLarge(id, 512, 256)),
    );
    await fail(mine);
    await fail(theirs);
    await r.catalog.removeRepository(_repo);
    // A run that ends only now.
    await fail(mine);
    expect(
      [for (final row in await r.stores.failures.list()) row.id],
      [theirs],
    );
  });

  test('the daily upkeep encrypts what v2 left, fetches nothing, and ends '
      'when it is told to', () async {
    for (final on in [true, false]) {
      final r = _Rig()..switchedOn = on;
      await r.seed(_manifest([_scraper('a')]));
      await r.data.setOwned('nuvio/a', '{"pin":"739"}', owner: 'nuvio/a');
      Future<bool> lies() async =>
          (await r.data.get('nuvio/a'))!.contains('"739"');
      await r.catalog.upkeep(stop: () => true);
      expect(await lies(), isTrue);
      await r.catalog.upkeep(stop: () => false);
      expect(await lies(), isFalse);
      expect(r.asked, isEmpty);
    }
  });

  group('what is new (6G-R4)', () {
    /// Three that a later check brings: one that is off by its manifest, and
    /// one this device can't run.
    final later = [
      _scraper('c'),
      _scraper('d', extra: {'enabled': false}),
      _scraper(
        'e',
        extra: {
          'supportedPlatforms': ['ios'],
        },
      ),
    ];
    final first = [_scraper('a'), _scraper('b')];

    test('is nothing after the import, and what a later check brought, until '
        'it is seen, over a restart too', () async {
      // Whether the first check after the import finds the list as it was.
      for (final unchanged in [true, false]) {
        final r = _Rig();
        await r.seed(_manifest(first));
        expect(await r.news(), isEmpty);
        if (unchanged) {
          r.serve(_manifest(first));
          await r.check();
          expect(await r.news(), isEmpty);
        }
        r.serve(_manifest([...first, ...later]));
        final report = await r.check();
        expect(report.newPlugins, {
          'Repo': ['C', 'D'],
        });
        expect(await r.news(), {'c', 'd'});

        final restarted = _Rig(db: r.stores.db)
          ..serve(_manifest([...first, ...later]));
        await restarted.check();
        expect(await restarted.news(), {'c', 'd'});
        await restarted.catalog.markSeen(_repo);
        expect(await restarted.news(), isEmpty);
        expect(await _Rig(db: r.stores.db).news(), isEmpty);
      }
    });

    test('is nothing of the first list, by a check or by an add, nor of one '
        'that is added again', () async {
      final r = _Rig();
      const added = 'https://added.test/manifest.json';
      await r.seed(null);
      // Nothing was read: nothing can be seen.
      await r.catalog.markSeen(_repo);
      await r.catalog.markSeen('https://none.test/manifest.json');
      for (final url in [_repo, added]) {
        r.serve(_manifest(first), url: url);
      }
      expect((await r.check()).changes, isEmpty);
      final view = await r.catalog.addRepository(added, scope: CallScope());
      expect(view.packages.any((package) => package.isNew), isFalse);
      for (final url in [_repo, added]) {
        expect(await r.news(url: url), isEmpty);
        r.serve(_manifest([...first, ...later]), url: url);
      }
      await r.check();
      for (final url in [_repo, added]) {
        expect(await r.news(url: url), {'c', 'd'});
      }

      // Away while its list grew.
      await r.catalog.removeRepository(added);
      r.time = r.time.add(const Duration(minutes: 1));
      r.serve(
        _manifest([...first, ...later, _scraper('meanwhile')]),
        url: added,
      );
      await r.catalog.addRepository(added, scope: CallScope());
      expect(await r.news(url: added), isEmpty);
      r.serve(
        _manifest([...first, ...later, _scraper('meanwhile'), _scraper('f')]),
        url: added,
      );
      await r.check();
      expect(await r.news(url: added), {'f'});
      expect(await r.news(), {'c', 'd'}, reason: 'the other one is itself');
    });

    test('is nothing that a list had, dropped and has again', () async {
      final r = _Rig();
      await r.seed(_manifest(first));
      for (final list in [
        [_scraper('a')],
        first,
        [_scraper('a')],
        first,
      ]) {
        r.serve(_manifest(list));
        final report = await r.check();
        expect(await r.news(), isEmpty);
        expect(report.newPlugins, isEmpty);
        expect([for (final one in report.changes) ...one.added], isEmpty);
      }
    });
  });

  test('what a check changed is told by id, for each repository whose list '
      'did', () async {
    final r = _Rig();
    const same = 'https://same.test/manifest.json';
    const unread = 'https://unread.test/manifest.json';
    final away = {
      'supportedPlatforms': ['ios'],
    };
    await r.seed(
      _manifest([
        _scraper('a'),
        _scraper('gone'),
        _scraper('goneAway', extra: away),
        _scraper('stillAway', extra: away),
      ]),
    );
    await r.seed(_manifest([_scraper('a')]), url: same, position: 1);
    await r.seed(null, url: unread, position: 2);
    r
      ..serve(
        _manifest([
          _scraper('a', version: '1.1.0'),
          _scraper('b'),
          _scraper('bAway', extra: away),
          _scraper('stillAway', version: '1.1.0', extra: away),
        ]),
      )
      ..serve(_manifest([_scraper('a')]), url: same)
      ..serve(_manifest([_scraper('a')]), url: unread);
    final change = (await r.check()).changes.single;
    ExtensionId id(String scraper) => ExtensionIds.nuvio(_repo, scraper);
    expect(change.url, _repo);
    expect(change.updated, {id('a'): '1.1.0'});
    expect(change.added, {id('b')});
    expect(change.removed, {id('gone')});
    expect('$change', isNot(contains('repo.test')));
    expect((await r.check()).changes, isEmpty);
  });

  test('all on and all off are one write each, of those it switches', () async {
    final r = _Rig();
    const other = 'https://other.test/manifest.json';
    final many = [
      for (var i = 0; i < 200; i++)
        _scraper('s$i', extra: {'enabled': i.isEven}),
    ];
    await r.seed(
      _manifest([
        ...many,
        _scraper(
          'away',
          extra: {
            'enabled': false,
            'supportedPlatforms': ['ios'],
          },
        ),
      ]),
    );
    await r.seed(_manifest([_scraper('theirs')]), url: other, position: 1);
    final theirs = ExtensionIds.nuvio(other, 'theirs');
    var told = -1;
    final heard = r.stores.plugins.watch(_nuvio).listen((_) => told++);
    addTearDown(heard.cancel);
    await pumpEventQueue();
    expect(told, 0);

    expect(await r.catalog.setAllEnabled(true), 100);
    await pumpEventQueue();
    expect(told, 1);
    expect(await r.choices(), {
      for (var i = 1; i < 200; i += 2) ExtensionIds.nuvio(_repo, 's$i'): true,
    });
    expect(await r.catalog.setAllEnabled(false, url: _repo), 200);
    await pumpEventQueue();
    expect(told, 2);
    expect((await r.choices()).containsKey(theirs), isFalse);
    expect(await r.catalog.setAllEnabled(false), 1);
    expect((await r.choices())[theirs], isFalse);
    expect(await r.catalog.setAllEnabled(false), 0);
    expect(
      (await r.choices()).keys,
      isNot(contains(ExtensionIds.nuvio(_repo, 'away'))),
    );
    expect(r.asked, isEmpty);
  });

  group('choices, order and views', () {
    test('install and uninstall write explicit choices', () async {
      final r = _Rig();
      await r.seed(
        _manifest([
          _scraper('a', extra: {'enabled': false}),
        ]),
      );
      final a = ExtensionIds.nuvio(_repo, 'a');

      await r.catalog.install(a, repositoryUrl: _repo, scope: CallScope());
      expect(await r.choices(), {a: true});
      expect((await r.stores.plugins.get(a))!.installed, isFalse);
      await r.catalog.uninstall(a);
      expect(await r.choices(), {a: false});
      await r.catalog.setEnabled(a, true);
      expect(await r.choices(), {a: true});
      expect(r.http.requests, isEmpty, reason: 'its code stays lazy');
      expect(r.code.folder.existsSync(), isFalse);
    });

    test('reorderRepositories sets the positions', () async {
      final r = _Rig();
      const b = 'https://b.test/manifest.json';
      const c = 'https://c.test/manifest.json';
      await r.seed(_manifest([_scraper('a')]));
      await r.seed(_manifest([_scraper('b')]), url: b, position: 1);
      await r.seed(_manifest([_scraper('c')]), url: c, position: 2);

      await r.catalog.reorderRepositories([c, _repo, b]);

      final views = await r.catalog.repositories();
      expect([for (final v in views) v.url], [c, _repo, b]);
      expect([for (final v in views) v.position], [0, 1, 2]);
    });

    test('marking a repository seen writes no choice, and leaves its '
        'row', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('a')]));
      final before = await r.snapshot();
      await r.catalog.markSeen(_repo);
      expect(await r.stores.plugins.list(_nuvio), isEmpty);
      expect(await r.snapshot(), before);
    });

    test('reading the views fetches nothing, and reads a large listing off '
        'the UI isolate', () async {
      final r = _Rig();
      const b = 'https://b.test/manifest.json';
      await r.seed(
        _manifest([
          _scraper('a', extra: {'description': 'd' * kExtensionHttpHeadBytes}),
          _scraper('off', extra: {'enabled': false}),
          _scraper('on', extra: {'enabled': false}),
        ], name: 'Big'),
      );
      await r.seed(null, url: b, position: 1);
      await r.seed(
        _manifest([_scraper('c')]),
        url: 'https://removed.test/manifest.json',
        position: 2,
        state: _removed,
      );
      final on = ExtensionIds.nuvio(_repo, 'on');
      await r.stores.plugins.setEnabled(on, true);
      debugNuvioListingsReadOn = null;

      final views = await r.catalog.repositories();

      expect(r.http.requests, isEmpty);
      expect(debugNuvioListingsReadOn, 'nuvio listings');
      expect([for (final v in views) v.url], [_repo, b]);
      final big = views.first;
      expect(big.name, 'Big', reason: "its manifest's, the row having none");
      expect(big.lastCheckedAt, _earlier);
      expect([for (final p in big.packages) p.name], ['A', 'OFF', 'ON']);
      expect([for (final p in big.packages) p.enabled], [true, false, true]);
      for (final p in big.packages) {
        expect(p.version, '1.0.0');
        expect(p.installedVersion, isNull);
        expect(p.isNew, isFalse);
        expect(p.updateAvailable, isFalse);
      }
      expect(views.last.packages, isEmpty, reason: 'no listing yet');
      expect(views.last.name, isNull);

      await r.stores.repositories.recordCheck(
        _nuvio,
        _repo,
        at: _now,
        listingJson: jsonEncode(_manifest([_scraper('a')])),
        updatedAt: _now,
      );
      debugNuvioListingsReadOn = null;
      await r.catalog.repositories();
      expect(debugNuvioListingsReadOn, Isolate.current.debugName);
    });
  });

  // Ruling 2H-57 M1: the commit reads the pass's cancel first, under the
  // lock, as CloudStream's does.
  test('a cancel that lands while the commit waits for the lock writes '
      'nothing, and prunes nothing', () async {
    const other = 'https://other.test/nuvio/manifest.json';
    final r = _Rig();
    final stored = _manifest([_scraper('alpha')]);
    await r.seed(stored);
    final heldStep = r.http.hold(Uri.parse(_repo));
    final scope = CallScope();

    final passing = r.catalog.update(_pass(scope: scope));
    await heldStep.reached;
    // A person's add asks for the lock while the step holds it, so it comes
    // before the commit, and holds it, waiting on its manifest.
    final heldAdd = r.http.hold(Uri.parse(other));
    final adding = r.catalog.addRepository(other, scope: CallScope());
    heldStep.release.complete(
      FakeAnswer.json(_manifest([_scraper('alpha', version: '2.0.0')])),
    );
    await heldAdd.reached;
    scope.cancel();
    heldAdd.release.complete(
      FakeAnswer.json(_manifest([_scraper('bravo')], name: 'Other')),
    );
    await adding;
    final report = await passing;

    expect(report.stopped, isTrue);
    final row = await r.row();
    expect(row.lastCheckedAt, _earlier, reason: "the step's check is lost");
    expect(
      await r.stores.repositories.listing(_nuvio, _repo),
      jsonEncode(stored),
    );
    expect((await r.row(url: other)).state, _active);
  });

  // M2: Nuvio's add and removal end as their writes left them.
  group('an add or a removal that has landed', () {
    String described(CatalogRepositoryView view) => [
      view.url,
      view.kind,
      view.name,
      view.position,
      view.enabled,
      view.lastCheckedAt,
      view.lastError,
      for (final package in view.packages)
        '${package.id} ${package.name} ${package.version} '
            '${package.installedVersion} ${package.enabled} '
            'new=${package.isNew} update=${package.updateAvailable}',
    ].join(' | ');

    // A catalog over [r]'s stores whose getters [repositories] and [code],
    // and whose [clock], stand in for the rig's when given.
    NuvioCatalog catalogOf(
      _Rig r, {
      ExtensionRepositoryStore Function()? repositories,
      NuvioCodeStore Function()? code,
      Clock? clock,
    }) => NuvioCatalog(
      fetcher: r.stores.fetcher,
      code: code ?? () => r.code,
      repositories: repositories ?? () => r.stores.repositories,
      plugins: () => r.stores.plugins,
      vault: () => r.vault,
      writes: () => r.stores.writes,
      enabled: () => r.switchedOn,
      platform: r.platform,
      log: (line, {warning = false}) => r.logs.add(line),
      clock: clock ?? Clock.fixed(_now),
    );

    test("on the app's kind of clock, local time to the microsecond, the "
        "view an add's failed read-back falls back on gives the store's "
        'times, UTC to the millisecond (NR3-1)', () async {
      final r = _Rig();
      r.serve(_manifest([_scraper('alpha')]));
      var reads = 0;
      final catalog = catalogOf(
        r,
        repositories: () {
          if (++reads >= 4) throw StateError('the rows cannot be read');
          return r.stores.repositories;
        },
        clock: Clock.fixed(DateTime(2026, 11, 18, 12, 0, 0, 0, 123)),
      );

      final view = await catalog.addRepository(_repo, scope: CallScope());

      expect(reads, 4);
      final read = (await r.catalog.repositories()).singleWhere(
        (one) => one.url == _repo,
      );
      expect(view.lastCheckedAt, read.lastCheckedAt);
      expect(view.lastCheckedAt!.isUtc, isTrue);
    });

    test('an add whose read-back fails after its commit returns the view its '
        'batch wrote, and its row stays written', () async {
      const other = 'https://other.test/nuvio/manifest.json';
      final r = _Rig();
      await r.seed(_manifest([_scraper('beta')]), url: other, position: 4);
      r.serve(_manifest([_scraper('alpha')], name: 'Alpha Repo'));
      var reads = 0;
      // Its rows are read once before the fetch, once for the commit, which
      // is handed the store as well, then again for the view: that fails.
      final catalog = catalogOf(
        r,
        repositories: () {
          if (++reads >= 4) throw StateError('the rows cannot be read');
          return r.stores.repositories;
        },
      );

      final view = await catalog.addRepository(_repo, scope: CallScope());

      expect(reads, 4);
      final read = (await r.catalog.repositories()).singleWhere(
        (one) => one.url == _repo,
      );
      expect(described(view), described(read));
      expect(view.position, 5);
      expect(
        r.logs,
        contains(
          'Nuvio: ${const ExtensionId(_nuvio, _repo).label} was added; its '
          'view could not be read back (StateError)',
        ),
      );
      expect((await r.row()).state, _active);
    });

    test("an add fails typed: a throw that is no catalog error is "
        "CatalogUnexpected, named by the address's label", () async {
      final r = _Rig();
      final catalog = catalogOf(
        r,
        repositories: () => throw StateError('the store is closed'),
      );

      final error = await _caught(
        catalog.addRepository(_repo, scope: CallScope()),
      );

      expect(
        error,
        isA<CatalogUnexpected>()
            .having(
              (e) => e.subject,
              'subject',
              const ExtensionId(_nuvio, _repo).label,
            )
            .having((e) => e.cause, 'cause', isA<StateError>()),
      );
    });

    test('a removal whose clean-up fails after its write warns, and returns '
        'normally', () async {
      final r = _Rig();
      await r.seed(_manifest([_scraper('alpha')]));
      final catalog = catalogOf(
        r,
        code: () => throw StateError('the code store is closed'),
      );

      await catalog.removeRepository(_repo);

      expect((await r.row()).state, _removed);
      expect(
        r.logs,
        contains(
          'Nuvio: ${const ExtensionId(_nuvio, _repo).label} was removed; its code '
          'files could not be deleted (StateError)',
        ),
      );
    });
  });
}
