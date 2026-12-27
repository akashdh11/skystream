// Stremio's catalog (plan 2H-3; Rulings 2H-4, 2H-10, 2H-11 and 2H-12): an
// add-on is its row, added from its manifest, removed, switched and moved;
// and its step of the update pass, which fetches every add-on again and
// writes only their checks, each by itself (plan 6C-3), so that a person's
// switch and order made during it survive it (Review Focus 3, v2's Stremio lost
// update).
//
// The stores are 2H-2's rig's; the runtime is 2G's, over its fake port.
//
// Ported from v2: test/core/addons/addon_repository_update_test.dart (2):
// every add-on fetched again and only the moved versions named; reading the
// add-ons fetches nothing. Hosts are synthetic (`*.test`).

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/stremio/stremio_addon.dart'
    show debugStremioListingsReadOn;

import '../stremio/stremio_rig.dart'
    show FakeStremioAnswer, FakeStremioHttp, RigAddon;
import '../stremio/stremio_runtime_rig.dart';
import 'catalog_rig.dart' show CatalogRig, catalogRig;
import 'stremio_address_places.dart';

const _stremio = ExtensionSystem.stremio;
const _active = ExtensionRepository.activeState;
const _removed = ExtensionRepository.removedState;

/// The time the catalog under test reads: every check it writes is at it.
final _now = DateTime.utc(2026, 11, 18, 12);

/// When the rows a test starts with were written.
final _earlier = DateTime.utc(2026, 11, 1, 8);

/// The stores of 2H-2's rig, 2G's runtime over its fakes, and the catalog
/// under test over both, its clock stopped at [_now]. Its log is the
/// runtime's.
final class _Rig {
  // The stores' rig first, so that it closes last, after the runtime. The
  // catalog's bound on a listing is [listingMaxBytes], its own unless given.
  // Its requests go out one at a time, unless [laneLimit] says how many may.
  _Rig({this.listingMaxBytes = kCatalogListingFetchMaxBytes, int laneLimit = 1})
    : stores = catalogRig(),
      runtime = runtimeRig(laneLimit: laneLimit);

  final CatalogRig stores;
  final RuntimeRig runtime;
  final int listingMaxBytes;

  late final StremioAddonCatalog catalog = StremioAddonCatalog(
    runtime: () => runtime.runtime,
    repositories: () => stores.repositories,
    writes: () => stores.writes,
    places: addressPlaces(stores.db),
    log: runtime.rig.log.call,
    clock: Clock.fixed(_now),
    listingMaxBytes: listingMaxBytes,
  );

  FakeStremioHttp get http => runtime.http;

  /// Serves [addon]'s manifest at its address.
  void serve(RigAddon addon) =>
      http.json(Uri.parse(addon.manifestUrl), addon.manifest);

  /// [addon]'s row, as 2C's import or an earlier add left it: written at
  /// [_earlier], with no name, and its manifest as its listing unless
  /// [listing] is given. With [withListing] false it has none, nor a check,
  /// as 2C imports an add-on v2 kept without a manifest. [lastError], with
  /// no listing (a check that succeeds clears it), is its last check's
  /// failure.
  Future<void> seed(
    RigAddon addon, {
    int position = 0,
    bool enabled = true,
    String state = _active,
    String? name,
    String? listing,
    bool withListing = true,
    String? lastError,
  }) async {
    await stores.repositories.upsert(
      ExtensionRepository(
        system: _stremio,
        url: addon.manifestUrl,
        kind: ExtensionRepository.addonKind,
        state: state,
        addedAt: _earlier,
        name: name,
        position: position,
        enabled: enabled,
        lastError: lastError,
      ),
    );
    if (!withListing) return;
    await stores.repositories.recordCheck(
      _stremio,
      addon.manifestUrl,
      at: _earlier,
      listingJson: listing ?? addon.manifestText,
      updatedAt: _earlier,
    );
  }

  /// [addon]'s row.
  Future<ExtensionRepository> row(RigAddon addon) async =>
      (await stores.repositories.list(_stremio))
          .singleWhere((row) => row.url == addon.manifestUrl);

  /// Whether [addon] has a row, whatever its state.
  Future<bool> has(RigAddon addon) async =>
      (await stores.repositories.list(_stremio))
          .any((row) => row.url == addon.manifestUrl);

  /// [addon]'s stored listing.
  Future<String?> listing(RigAddon addon) =>
      stores.repositories.listing(_stremio, addon.manifestUrl);

  /// Every Stremio row with its listing, in order.
  Future<List<(ExtensionRepository, String?)>> snapshot() async => [
    for (final (:row, :listingJson) in await stores.repositories.withListings(
      _stremio,
    ))
      (row, listingJson),
  ];

  /// The addresses the port was asked, in order.
  List<String> get asked => [for (final q in http.requests) '${q.url}'];
}

/// A pass at [priority] under [scope], whose [beforeStep] lets every step
/// run unless given.
CatalogPass _pass({
  CallScope? scope,
  CallPriority priority = CallPriority.background,
  Future<bool> Function()? beforeStep,
}) => CatalogPass(
  scope: scope ?? CallScope(),
  priority: priority,
  beforeStep: beforeStep ?? () async => true,
);

/// Every request to [addon]'s address, held until [release], then answered
/// with [manifest].
final class _Held {
  _Held(FakeStremioHttp http, RigAddon addon, Map<String, Object?>? manifest) {
    http.route(Uri.parse(addon.manifestUrl), (_) async {
      if (!_reached.isCompleted) _reached.complete();
      await _released.future;
      if (manifest == null) throw const ExtensionHttpException('no connection');
      return FakeStremioAnswer.json(manifest);
    });
  }

  final _reached = Completer<void>();
  final _released = Completer<void>();

  /// Completes when the first request is held.
  Future<void> get reached => _reached.future;

  void release() => _released.complete();
}

/// What [future] failed with. One that answers fails the test.
Future<Object> _caught(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// One configuration of the add-on whose manifest id is `invalid.rig.cfg`:
/// its address carries [query], its manifest is named [name].
RigAddon _configured(String query, {String name = 'Configured'}) =>
    RigAddon('https://cfg.test/manifest.json?$query', {
      'id': 'invalid.rig.cfg',
      'name': name,
      'version': '1.0.0',
      'resources': ['stream'],
      'types': ['movie'],
      'idPrefixes': ['tt'],
    });

/// An add-on at [host] whose manifest has no id, only a resource.
RigAddon _idless(String host) => RigAddon('https://$host/manifest.json', {
  'name': host,
  'version': '1.0.0',
  'resources': ['stream'],
  'types': ['movie'],
});

void main() {
  test('an add fetches at onScreen and appends the add-on', () async {
    final r = _Rig();
    await r.seed(rigAddonAt('one.test'));
    await r.seed(rigAddonAt('two.test'), position: 4);
    final added = rigAddonAt('new.test', name: 'New Add-on');
    r.serve(added);

    final view = await r.catalog.addRepository('new.test', scope: CallScope());

    final request = r.http.requests.single;
    expect('${request.url}', 'https://new.test/manifest.json');
    expect(request.personWaiting, isTrue);
    expect(
      r.runtime.rig.scheduler.calls.single.priority,
      CallPriority.onScreen,
    );
    final row = await r.row(added);
    expect(row.kind, ExtensionRepository.addonKind);
    expect(row.state, _active);
    expect(row.position, 5, reason: "the system's highest position + 1");
    expect(row.enabled, isTrue);
    expect(row.name, 'New Add-on');
    expect(row.lastCheckedAt, _now);
    expect(row.lastUpdatedAt, _now);
    expect(row.lastError, isNull);
    expect(await r.listing(added), added.manifestText);
    expect(view.url, added.manifestUrl);
    expect(view.kind, ExtensionRepository.addonKind);
    expect(view.name, 'New Add-on');
    expect(view.position, 5);
    expect(view.enabled, isTrue);
    expect(view.lastCheckedAt, _now);
    expect(view.lastError, isNull);
    expect(view.packages, isEmpty);
  });

  test('a pasted stremio:// link adds the add-on at its https '
      'address', () async {
    final r = _Rig();
    final addon = rigAddonAt('pasted.test', name: 'Pasted');
    r.serve(addon);
    final view = await r.catalog.addRepository(
      addon.manifestUrl.replaceFirst('https://', 'stremio://'),
      scope: CallScope(),
    );
    expect(view.url, addon.manifestUrl);
    expect(r.asked, [addon.manifestUrl]);
  });

  test('an active address is already added', () async {
    final r = _Rig();
    final addon = rigAddonAt('a.test');
    await r.seed(addon);
    r.serve(addon);
    final before = await r.snapshot();

    final error = await _caught(
      r.catalog.addRepository('https://a.test/', scope: CallScope()),
    );

    expect(
      error,
      isA<CatalogAlreadyAdded>()
          .having((e) => e.system, 'system', _stremio)
          .having((e) => e.subject, 'subject', 'stremio:a.test'),
    );
    expect(r.http.sent, isEmpty, reason: 'nothing is fetched');
    expect(await r.snapshot(), before);
  });

  test('a removed one is re-added in place', () async {
    final r = _Rig();
    final addon = rigAddonAt('a.test', name: 'Old Name');
    await r.seed(rigAddonAt('b.test'));
    await r.seed(addon, position: 3, enabled: false, state: _removed);
    await r.seed(rigAddonAt('c.test'), position: 7);
    final served = rigAddonAt('a.test', name: 'New Name', version: '2.0.0');
    r.serve(served);

    final view = await r.catalog.addRepository(
      addon.manifestUrl,
      scope: CallScope(),
    );

    final row = await r.row(addon);
    expect(row.state, _active);
    expect(row.position, 3);
    expect(row.enabled, isFalse);
    expect(row.name, 'New Name');
    expect(row.lastCheckedAt, _now);
    expect(row.lastUpdatedAt, _now, reason: 'its listing changed');
    expect(await r.listing(addon), served.manifestText);
    expect(view.position, 3);
    expect(view.enabled, isFalse);
    expect(view.name, 'New Name');
    expect(await r.stores.repositories.list(_stremio), hasLength(3));
    expect(r.http.requests.single.personWaiting, isTrue);
  });

  test('a second configuration replaces the first', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    final b = rigAddonAt('b.test');
    final c = rigAddonAt('c.test');
    await r.seed(b);
    await r.seed(english, position: 2, enabled: false);
    await r.seed(c, position: 5);
    r.serve(french);

    final view = await r.catalog.addRepository(
      french.manifestUrl,
      scope: CallScope(),
    );

    final added = await r.row(french);
    expect(added.state, _active);
    expect(added.position, 2, reason: "the first's position");
    expect(added.enabled, isFalse, reason: "the first's switch");
    expect(await r.listing(french), french.manifestText);
    expect(view.position, 2);
    expect(view.enabled, isFalse);
    expect(await r.has(english), isFalse);
    expect(
      [for (final v in await r.catalog.repositories()) v.url],
      [b.manifestUrl, french.manifestUrl, c.manifestUrl],
    );
  });

  group('one that a directory lists', () {
    test('is added at the end, as any new one', () async {
      final r = _Rig();
      final b = rigAddonAt('b.test');
      final listed = _configured('lang=en');
      await r.seed(b, position: 3);
      r.serve(listed);

      final view = await r.catalog.addListed(
        listed.manifestUrl,
        scope: CallScope(),
      );

      expect(view.replaced, isFalse);
      expect((await r.row(listed)).position, 4);
    });

    // Its server alone says which add-on it is.
    for (final isRead in [true, false]) {
      test(
        "never takes the place of the person's own, "
        '${isRead ? 'whose manifest is known' : 'which is looked up'}',
        () async {
          final r = _Rig();
          final own = _configured('lang=en');
          final listed = _configured('lang=fr', name: 'Something else');
          await r.seed(own, position: 2, enabled: false, withListing: isRead);
          r
            ..serve(own)
            ..serve(listed);

          await expectLater(
            r.catalog.addListed(listed.manifestUrl, scope: CallScope()),
            throwsA(
              isA<CatalogAlreadyAdded>().having(
                (error) => error.url == own.manifestUrl,
                'names the one that is there',
                isTrue,
              ),
            ),
          );

          expect(await r.has(listed), isFalse);
          final kept = await r.row(own);
          expect(kept.state, _active);
          expect(kept.position, 2);
          expect(kept.enabled, isFalse);
        },
      );
    }
  });

  test('re-adding the first address replaces the second', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    final b = rigAddonAt('b.test');
    await r.seed(b);
    await r.seed(english, position: 2, enabled: false);
    r
      ..serve(english)
      ..serve(french);

    await r.catalog.addRepository(french.manifestUrl, scope: CallScope());
    await r.catalog.addRepository(english.manifestUrl, scope: CallScope());

    final readded = await r.row(english);
    expect(readded.state, _active);
    expect(readded.position, 2);
    expect(readded.enabled, isFalse);
    expect(readded.lastCheckedAt, _now);
    expect(readded.lastUpdatedAt, _now, reason: 'its row is a new one');
    expect(await r.has(french), isFalse);
    final views = await r.catalog.repositories();
    expect(
      [for (final v in views) v.url],
      [b.manifestUrl, english.manifestUrl],
    );
    expect(views.last.enabled, isFalse);
  });

  test("a re-added first configuration takes the second's place and "
      'switch', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    final b = rigAddonAt('b.test');
    final c = rigAddonAt('c.test');
    // Positions with gaps, as appends past removed rows leave them, so the
    // first configuration's old place, 4, is no other row's.
    await r.seed(b);
    await r.seed(english, position: 4);
    await r.seed(c, position: 8);
    r
      ..serve(english)
      ..serve(french);
    await r.catalog.addRepository(french.manifestUrl, scope: CallScope());
    // The person moves the second configuration first, and switches it off.
    await r.catalog.reorderRepositories([
      french.manifestUrl,
      b.manifestUrl,
      c.manifestUrl,
    ]);
    await r.catalog.setEnabled(french.id, false);
    expect(await r.has(english), isFalse, reason: 'nor its old place');

    final view = await r.catalog.addRepository(
      english.manifestUrl,
      scope: CallScope(),
    );

    final readded = await r.row(english);
    expect(readded.state, _active);
    expect(readded.enabled, isFalse, reason: "the second's switch");
    expect(readded.position, 0, reason: "the second's place");
    expect(await r.has(french), isFalse);
    expect(
      [for (final v in await r.catalog.repositories()) v.url],
      [english.manifestUrl, b.manifestUrl, c.manifestUrl],
    );
    expect(view.position, 0);
    expect(view.enabled, isFalse);
  });

  test('a watcher of the active add-ons never sees a re-added add-on '
      'switched on when the person had it off', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    final b = rigAddonAt('b.test');
    final c = rigAddonAt('c.test');
    await r.seed(b);
    await r.seed(english, position: 4);
    await r.seed(c, position: 8);
    r
      ..serve(english)
      ..serve(french);
    await r.catalog.addRepository(french.manifestUrl, scope: CallScope());
    await r.catalog.reorderRepositories([
      french.manifestUrl,
      b.manifestUrl,
      c.manifestUrl,
    ]);
    await r.catalog.setEnabled(french.id, false);
    // What the runtime is given of each emission: the active add-ons, in
    // order, each with its switch; a change is kept once.
    String shown(RigAddon addon, bool enabled) =>
        '${addon.manifestUrl} ${enabled ? 'on' : 'off'}';
    final seen = <String>[];
    final watching = r.stores.repositories.watch(_stremio).listen((rows) {
      final given = [
        for (final row in rows)
          if (row.state == _active) '${row.url} ${row.enabled ? 'on' : 'off'}',
      ].join(', ');
      if (seen.isEmpty || seen.last != given) seen.add(given);
    });
    addTearDown(watching.cancel);
    await pumpEventQueue();

    await r.catalog.addRepository(english.manifestUrl, scope: CallScope());
    await pumpEventQueue();

    expect(seen, [
      [shown(french, false), shown(b, true), shown(c, true)].join(', '),
      [shown(english, false), shown(b, true), shown(c, true)].join(', '),
    ], reason: 'what the runtime is given changes once');
  });

  test('an empty manifest id is never a second configuration', () async {
    final r = _Rig();
    final one = _idless('one.test');
    final two = _idless('two.test');
    r
      ..serve(one)
      ..serve(two);

    await r.catalog.addRepository(one.manifestUrl, scope: CallScope());
    await r.catalog.addRepository(two.manifestUrl, scope: CallScope());

    final first = await r.row(one);
    final second = await r.row(two);
    expect(first.state, _active);
    expect(second.state, _active);
    expect([first.position, second.position], [0, 1]);
  });

  test('an add-on whose stored manifest is unknown is fetched to learn its '
      'id', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    final other = rigAddonAt('other.test');
    await r.seed(other, listing: '{"id": "broken');
    await r.seed(english, position: 2, enabled: false, withListing: false);
    r
      ..serve(other)
      ..serve(english)
      ..serve(french);

    await r.catalog.addRepository(french.manifestUrl, scope: CallScope());

    expect(r.asked, [
      french.manifestUrl,
      other.manifestUrl,
      english.manifestUrl,
    ], reason: 'the none and the unreadable listing, after the add');
    final added = await r.row(french);
    expect(added.position, 2, reason: "the first's position");
    expect(added.enabled, isFalse, reason: "the first's switch");
    expect(await r.has(english), isFalse);
    final kept = await r.row(other);
    expect(kept.state, _active, reason: 'another id');
    expect(kept.lastCheckedAt, _now, reason: 'what the lookup learnt is kept');
    expect(await r.listing(other), other.manifestText);
  });

  test('a second add sends no lookup for an add-on the first add '
      'learnt', () async {
    final r = _Rig();
    final unknown = rigAddonAt('unknown.test');
    final x = rigAddonAt('x.test');
    final y = rigAddonAt('y.test');
    await r.seed(unknown, withListing: false);
    r
      ..serve(unknown)
      ..serve(x)
      ..serve(y);

    await r.catalog.addRepository(x.manifestUrl, scope: CallScope());
    await r.catalog.addRepository(y.manifestUrl, scope: CallScope());

    expect(r.asked, [
      x.manifestUrl,
      unknown.manifestUrl,
      y.manifestUrl,
    ], reason: 'looked up once');
    expect(await r.listing(unknown), unknown.manifestText);
    expect((await r.row(unknown)).state, _active);
  });

  test('a lookup waits on nobody', () async {
    final r = _Rig();
    final unknown = rigAddonAt('unknown.test');
    final checked = rigAddonAt('checked.test');
    final x = rigAddonAt('x.test');
    await r.seed(unknown, withListing: false);
    await r.seed(checked, position: 1, withListing: false);
    r
      ..serve(unknown)
      ..serve(x);
    // A check stands before the other add-on, which only a person can pass.
    r.http.answer(
      Uri.parse(checked.manifestUrl),
      FakeStremioAnswer.text(
        '<script src="/.within.website/x/a.mjs"></script>',
        headers: const {
          'content-type': ['text/html; charset=utf-8'],
        },
      ),
    );

    final view = await r.catalog.addRepository(
      x.manifestUrl,
      scope: CallScope(),
    );

    expect(r.asked, [x.manifestUrl, unknown.manifestUrl, checked.manifestUrl]);
    expect(
      [for (final q in r.http.requests) q.personWaiting],
      [true, false, false],
      reason: 'the add, then its two lookups',
    );
    expect(
      [for (final call in r.runtime.rig.scheduler.calls) call.priority],
      [CallPriority.onScreen, CallPriority.background, CallPriority.background],
    );
    final pageChecks = r.runtime.rig.clearance.pageChecks;
    expect(pageChecks, isNotEmpty);
    expect(pageChecks.every((check) => !check.personWaiting), isTrue);
    expect(view.position, 2, reason: 'the add goes on');
    final left = await r.row(checked);
    expect(left.state, _active);
    expect(left.lastError, isNull, reason: 'a failed lookup writes nothing');
  });

  test('an add-on whose last check failed is not looked up', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    await r.seed(
      english,
      position: 2,
      enabled: false,
      withListing: false,
      lastError: 'stremio:cfg.test could not be reached',
    );
    r
      ..serve(english)
      ..serve(french);

    await r.catalog.addRepository(french.manifestUrl, scope: CallScope());

    expect(r.asked, [french.manifestUrl], reason: 'no lookup of the dead one');
    final left = await r.row(english);
    expect(left.state, _active, reason: 'left as it is');
    final added = await r.row(french);
    expect(added.state, _active);
    expect(added.position, 3, reason: 'appended');
  });

  test('an add-on whose stored manifest is unknown and that cannot be '
      'fetched is left as it is', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    await r.seed(english, position: 2, enabled: false, withListing: false);
    r
      ..serve(french)
      ..http.fail(Uri.parse(english.manifestUrl));

    final view = await r.catalog.addRepository(
      french.manifestUrl,
      scope: CallScope(),
    );

    expect(r.asked, [french.manifestUrl, english.manifestUrl]);
    final left = await r.row(english);
    expect(left.state, _active);
    expect(left.lastError, isNull, reason: 'the add writes nothing of it');
    expect(left.lastCheckedAt, isNull);
    final added = await r.row(french);
    expect(added.state, _active);
    expect(added.position, 3, reason: 'appended');
    expect(added.enabled, isTrue);
    expect(view.position, 3);
  });

  test('a cancel while an unknown add-on is fetched cancels the add', () async {
    final r = _Rig();
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    await r.seed(english, position: 2, enabled: false, withListing: false);
    r.serve(french);
    final held = _Held(r.http, english, english.manifest);
    final before = await r.snapshot();
    final scope = CallScope();

    final adding = r.catalog.addRepository(french.manifestUrl, scope: scope);
    await held.reached;
    scope.cancel();

    expect(await _caught(adding), isA<ExtensionCancelled>());
    expect(await r.snapshot(), before, reason: 'nothing is written');
  });

  test(
    'the pass refetches every add-on and names only moved versions',
    () async {
      final r = _Rig();
      final moved = rigAddonAt('moved.test', name: 'Moved Add-on');
      final same = rigAddonAt(
        'same.test',
        name: 'Same Add-on',
        version: '3.0.0',
      );
      final gone = rigAddonAt('gone.test', name: 'Gone Add-on');
      await r.seed(moved);
      await r.seed(same, position: 1, enabled: false);
      await r.seed(gone, position: 2);
      final movedNow = rigAddonAt(
        'moved.test',
        name: 'Moved Add-on',
        version: '1.1.0',
      );
      r
        ..serve(movedNow)
        ..serve(same);
      r.http.fail(Uri.parse(gone.manifestUrl));
      final emissions = <List<ExtensionRepository>>[];
      final watching = r.stores.repositories
          .watch(_stremio)
          .listen(emissions.add);
      addTearDown(watching.cancel);
      await pumpEventQueue();
      expect(emissions, hasLength(1));
      var steps = 0;

      final report = await r.catalog.update(
        _pass(beforeStep: () async => ++steps > 0),
      );
      await pumpEventQueue();

      expect(r.asked, [
        moved.manifestUrl,
        same.manifestUrl,
        gone.manifestUrl,
      ], reason: 'every add-on, the one switched off too');
      expect(steps, 3);
      expect(report.system, _stremio);
      expect(report.updated, ['Moved Add-on']);
      expect(report.stopped, isFalse);
      expect(report.skipped, isNull);
      expect(
        report.failures.single,
        isA<CatalogUnreachable>().having(
          (e) => e.subject,
          'subject',
          'stremio:gone.test',
        ),
      );

      final movedRow = await r.row(moved);
      expect(await r.listing(moved), movedNow.manifestText);
      expect(movedRow.name, 'Moved Add-on');
      expect(movedRow.lastCheckedAt, _now);
      expect(movedRow.lastUpdatedAt, _now, reason: 'its listing changed');
      expect(movedRow.lastError, isNull);

      final sameRow = await r.row(same);
      expect(await r.listing(same), same.manifestText);
      expect(sameRow.lastCheckedAt, _now);
      expect(
        sameRow.lastUpdatedAt,
        _earlier,
        reason: 'its listing is the same',
      );
      expect(sameRow.enabled, isFalse);

      final goneRow = await r.row(gone);
      expect(await r.listing(gone), gone.manifestText, reason: 'kept');
      expect(goneRow.lastCheckedAt, _now);
      expect(goneRow.lastUpdatedAt, _earlier);
      expect(goneRow.lastError, report.failures.single.stored);
      expect(goneRow.lastError, contains('could not be reached'));

      // Each check is written as it is done (plan 6C-3; Ruling 2H-8 had one
      // commit for all), in one write.
      expect(emissions.length, inInclusiveRange(2, 4));
      expect(
        emissions.last.map((row) => row.lastCheckedAt),
        everyElement(_now),
      );
    },
  );

  // Plan 2J (Ruling 2J-18): the check keeps the error's text, its kind first,
  // so a screen can say the kind in the person's language.
  test('a failed check stores its kind with its message', () async {
    final r = _Rig();
    // The add-on's address holds a key, and it does not answer.
    final keyed = RigAddon(
      'https://keyed.test/k3y5ecret/manifest.json',
      rigAddonAt('keyed.test').manifest,
    );
    await r.seed(keyed);
    r.http.fail(Uri.parse(keyed.manifestUrl));

    final report = await r.catalog.update(_pass());

    final failure = report.failures.single;
    expect(failure, isA<CatalogUnreachable>());
    final stored = (await r.row(keyed)).lastError!;
    expect(stored, startsWith('unreachable: '));
    expect(stored, failure.stored);
    expect(catalogErrorKindOf(stored), 'unreachable');
    expect(stored, isNot(contains('k3y5ecret')));
  });

  // Plan 6C-3, R6 (Ruling 2H-10 held the lock for each fetch, so each waited
  // for the one under way).
  test("a person's switch and reorder wait for no host, and survive the "
      'pass', () async {
    final r = _Rig();
    final a = rigAddonAt('a.test', name: 'A');
    final b = rigAddonAt('b.test', name: 'B');
    final c = rigAddonAt('c.test', name: 'C');
    await r.seed(a);
    await r.seed(b, position: 1);
    await r.seed(c, position: 2);
    final aNow = rigAddonAt('a.test', name: 'A', version: '2.0.0');
    final bNow = rigAddonAt('b.test', name: 'B', version: '2.0.0');
    final cNow = rigAddonAt('c.test', name: 'C', version: '2.0.0');
    final heldA = _Held(r.http, a, aNow.manifest);
    final heldB = _Held(r.http, b, bNow.manifest);
    r.serve(cNow);

    final passing = r.catalog.update(_pass());
    await heldA.reached;
    await r.catalog.setEnabled(a.id, false);
    expect((await r.row(a)).enabled, isFalse, reason: 'A is still asked');
    heldA.release();

    await heldB.reached;
    await r.catalog.reorderRepositories([
      c.manifestUrl,
      a.manifestUrl,
      b.manifestUrl,
    ]);
    heldB.release();
    final report = await passing;

    expect(report.stopped, isFalse);
    expect(report.updated, ['A', 'B', 'C']);
    final views = await r.catalog.repositories();
    expect(
      [for (final v in views) v.url],
      [c.manifestUrl, a.manifestUrl, b.manifestUrl],
      reason: 'C still first',
    );
    expect((await r.row(a)).enabled, isFalse, reason: 'A still off');
    expect((await r.row(b)).enabled, isTrue);
    expect(await r.listing(a), aNow.manifestText);
    expect(await r.listing(b), bNow.manifestText);
    expect(await r.listing(c), cNow.manifestText);
  });

  // Plan 6C-3: a pass writes as it goes. Ruling 2H-8 had one commit at its end,
  // and a pass that stopped wrote nothing.
  test('a pass cancelled in a step keeps what it wrote, and writes nothing '
      'for it', () async {
    final r = _Rig();
    final a = rigAddonAt('a.test');
    final b = rigAddonAt('b.test');
    final c = rigAddonAt('c.test');
    await r.seed(a);
    await r.seed(b, position: 1);
    await r.seed(c, position: 2);
    r
      ..serve(rigAddonAt('a.test', version: '2.0.0'))
      ..serve(rigAddonAt('c.test', version: '2.0.0'));
    final heldB = _Held(
      r.http,
      b,
      rigAddonAt('b.test', version: '2.0.0').manifest,
    );
    final before = await r.snapshot();
    final scope = CallScope();

    final passing = r.catalog.update(_pass(scope: scope));
    await heldB.reached;
    scope.cancel();
    final report = await passing;

    expect(report.stopped, isTrue);
    expect(report.updated, ['a.test']);
    expect(report.failures, isEmpty);
    expect((await r.row(a)).lastCheckedAt, _now);
    expect((await r.snapshot()).skip(1), before.skip(1));
    expect(r.asked, [a.manifestUrl, b.manifestUrl]);
  });

  test('a pass that beforeStep stops keeps what it wrote, and writes nothing '
      'more', () async {
    final r = _Rig();
    final a = rigAddonAt('a.test');
    final b = rigAddonAt('b.test');
    await r.seed(a);
    await r.seed(b, position: 1);
    r
      ..serve(rigAddonAt('a.test', version: '2.0.0'))
      ..serve(rigAddonAt('b.test', version: '2.0.0'));
    final before = await r.snapshot();
    var asked = 0;

    final report = await r.catalog.update(
      _pass(beforeStep: () async => ++asked < 2),
    );

    expect(report.stopped, isTrue);
    expect(asked, 2);
    expect(r.asked, [a.manifestUrl]);
    expect(report.updated, ['a.test']);
    expect((await r.row(a)).lastCheckedAt, _now);
    expect((await r.snapshot()).skip(1), before.skip(1));
  });

  test('an add-on removed or added again during a pass keeps what the '
      'person did', () async {
    final r = _Rig(laneLimit: 2);
    final a = rigAddonAt('a.test', name: 'A');
    final b = rigAddonAt('b.test', name: 'B');
    final c = rigAddonAt('c.test', name: 'C');
    await r.seed(a);
    await r.seed(b, position: 1);
    await r.seed(c, position: 2);
    final aNow = rigAddonAt('a.test', name: 'A', version: '2.0.0');
    final heldA = _Held(r.http, a, aNow.manifest);
    r.serve(rigAddonAt('b.test', name: 'B', version: '2.0.0'));
    final cAdded = rigAddonAt('c.test', name: 'C', version: '2.0.0');
    final cLater = rigAddonAt('c.test', name: 'C', version: '3.0.0');
    final heldC = _Held(r.http, c, cLater.manifest);
    final passing = r.catalog.update(_pass());
    await heldA.reached;
    await r.catalog.removeRepository(b.manifestUrl);
    heldA.release();
    await heldC.reached;
    // C is removed, and added again, while the pass still asks it: the add is
    // answered first, and its check stands.
    r.serve(cAdded);
    await r.catalog.removeRepository(c.manifestUrl);
    await r.catalog.addRepository(c.manifestUrl, scope: CallScope());
    heldC.release();
    final report = await passing;

    expect(r.asked, [
      a.manifestUrl,
      c.manifestUrl,
      c.manifestUrl,
    ], reason: 'one removed is not asked');
    final bRow = await r.row(b);
    expect(bRow.state, _removed);
    expect(bRow.lastCheckedAt, _earlier, reason: 'its check is not written');
    expect(bRow.name, isNull);
    expect(await r.listing(b), b.manifestText);
    expect((await r.row(c)).state, _active);
    expect(await r.listing(c), cAdded.manifestText);
    expect(await r.listing(a), aNow.manifestText);
    expect(report.updated, ['A'], reason: "the pass's check of C was dropped");
  });

  test('the report counts only the checks that were written: a dropped one '
      'is neither an update nor a failure', () async {
    final r = _Rig();
    final a = rigAddonAt('a.test', name: 'A');
    final b = rigAddonAt('b.test', name: 'B');
    final c = rigAddonAt('c.test', name: 'C');
    await r.seed(a);
    await r.seed(b, position: 1);
    await r.seed(c, position: 2);
    r.serve(rigAddonAt('a.test', name: 'A', version: '2.0.0'));
    // B's version moves, and C fails: each would count, were it written.
    final heldB = _Held(
      r.http,
      b,
      rigAddonAt('b.test', name: 'B', version: '2.0.0').manifest,
    );
    final heldC = _Held(r.http, c, null);

    final passing = r.catalog.update(_pass());
    for (final (addon, held) in [(b, heldB), (c, heldC)]) {
      await held.reached;
      await r.catalog.removeRepository(addon.manifestUrl);
      held.release();
    }
    final report = await passing;

    expect(r.asked, [a.manifestUrl, b.manifestUrl, c.manifestUrl]);
    expect(report.updated, ['A'], reason: "B's moved version was dropped");
    expect(report.failures, isEmpty, reason: "C's failure was dropped");
    for (final dropped in [b, c]) {
      final row = await r.row(dropped);
      expect(row.lastCheckedAt, _earlier);
      expect(row.lastError, isNull);
      expect(await r.listing(dropped), dropped.manifestText);
    }
  });

  test("a person's add that takes an add-on's place while a pass asks it "
      'stands, and is not named', () async {
    final r = _Rig(laneLimit: 2);
    final english = _configured('lang=en');
    final french = _configured('lang=fr', name: 'Configured (fr)');
    await r.seed(english, position: 3, enabled: false);
    final heldEnglish = _Held(r.http, english, {
      ...english.manifest,
      'version': '2.0.0',
    });
    r.serve(french);
    final passing = r.catalog.update(_pass());

    await heldEnglish.reached;
    await r.catalog.addRepository(french.manifestUrl, scope: CallScope());
    heldEnglish.release();
    final report = await passing;

    expect(await r.has(english), isFalse, reason: "the pass's check");
    expect(report.updated, isEmpty);
    final added = await r.row(french);
    expect(added.state, _active);
    expect(added.position, 3);
    expect(added.enabled, isFalse);
  });

  test('reading the views fetches nothing', () async {
    final r = _Rig();
    final a = rigAddonAt('a.test', name: 'Alpha');
    final b = rigAddonAt('b.test', name: 'Bravo');
    await r.seed(a, position: 1);
    await r.seed(b, enabled: false, name: 'Bravo Row');
    await r.seed(rigAddonAt('c.test'), position: 2, state: _removed);

    final views = await r.catalog.repositories();

    expect([for (final v in views) v.url], [b.manifestUrl, a.manifestUrl]);
    expect(views.first.enabled, isFalse);
    expect(views.first.name, 'Bravo Row', reason: "the row's name");
    expect(views.last.name, 'Alpha', reason: "its listing's, with none");
    expect(views.last.position, 1);
    expect(views.last.lastCheckedAt, _earlier);
    expect(views.every((v) => v.packages.isEmpty), isTrue);
    expect(r.http.sent, isEmpty);
    expect(r.runtime.rig.scheduler.calls, isEmpty);
  });

  test('the views read a large listing off the UI isolate', () async {
    final r = _Rig();
    final large = rigAddonAt('large.test', name: 'Large');
    final listing = {...large.manifest, 'description': 'x' * (20 * 1024)};
    await r.seed(
      large,
      listing: RigAddon(large.manifestUrl, listing).manifestText,
    );

    final views = await r.catalog.repositories();

    expect(debugStremioListingsReadOn, 'stremio listings');
    expect(views.single.name, 'Large');
  });

  test('a manual pass waits on a person', () async {
    final r = _Rig();
    final a = rigAddonAt('a.test');
    final b = rigAddonAt('b.test');
    await r.seed(a);
    await r.seed(b, position: 1);
    r
      ..serve(a)
      ..serve(b);

    await r.catalog.update(_pass(priority: CallPriority.onScreen));

    expect(r.http.requests, hasLength(2));
    expect(r.http.requests.every((q) => q.personWaiting), isTrue);
    expect(
      r.runtime.rig.scheduler.calls.map((call) => call.priority),
      everyElement(CallPriority.onScreen),
    );

    // The background pass, for its part, waits on nobody.
    r.http.sent.clear();
    r.runtime.rig.scheduler.calls.clear();
    await r.catalog.update(_pass());

    expect(r.http.requests, hasLength(2));
    expect(r.http.requests.any((q) => q.personWaiting), isFalse);
    expect(
      r.runtime.rig.scheduler.calls.map((call) => call.priority),
      everyElement(CallPriority.background),
    );
  });

  test(
    "a key in an add-on's address reaches no log, lastError or error",
    () async {
      const key = 's3cr3t';
      final r = _Rig();
      const keyed = RigAddon('https://a.test/$key/manifest.json', {
        'id': 'invalid.rig.keyed',
        'name': 'Keyed',
        'version': '1.0.0',
        'resources': ['stream'],
      });
      await r.seed(keyed);
      r.http.fail(
        Uri.parse(keyed.manifestUrl),
        'connection refused at ${keyed.manifestUrl}',
      );

      final report = await r.catalog.update(_pass());

      final failure = report.failures.single;
      expect(failure.subject, 'stremio:a.test');
      expect(failure.message, isNot(contains(key)));
      expect('$failure', isNot(contains(key)));
      final lastError = (await r.row(keyed)).lastError;
      expect(lastError, isNotNull);
      expect(lastError, isNot(contains(key)));
      expect(r.http.requests.single.checkSource, 'stremio:a.test');

      // An add of a keyed address that fails says no more.
      const other = 'https://b.test/$key/manifest.json';
      r.http.answer(Uri.parse(other), FakeStremioAnswer(status: 500));
      final error = await _caught(
        r.catalog.addRepository(other, scope: CallScope()),
      );
      expect(
        error,
        isA<CatalogUnreachable>().having(
          (e) => e.subject,
          'subject',
          'stremio:b.test',
        ),
      );
      expect((error as CatalogError).message, isNot(contains(key)));
      expect('$error', isNot(contains(key)));

      final lines = r.runtime.rig.log.lines;
      expect(lines, isNotEmpty);
      expect(lines.where((entry) => entry.line.contains(key)), isEmpty);
    },
  );

  test("an add's failures are typed, and a cancel passes through", () async {
    final r = _Rig();

    final notAddress = await _caught(
      r.catalog.addRepository('localhost:11470', scope: CallScope()),
    );
    expect(notAddress, isA<CatalogNotARepository>());
    expect(r.http.sent, isEmpty, reason: 'nothing is sent');

    final missing = await _caught(
      r.catalog.addRepository(
        'https://missing.test/manifest.json',
        scope: CallScope(),
      ),
    );
    expect(
      missing,
      isA<CatalogNotARepository>().having(
        (e) => e.subject,
        'subject',
        'stremio:missing.test',
      ),
    );

    // A 200 that is a page and no manifest, or broken JSON: no add-on there.
    r.http.answer(
      Uri.parse('https://page.test/manifest.json'),
      FakeStremioAnswer.text(
        '<html><body>a site</body></html>',
        headers: const {
          'content-type': ['text/html; charset=utf-8'],
        },
      ),
    );
    final page = await _caught(
      r.catalog.addRepository('page.test', scope: CallScope()),
    );
    expect(
      page,
      isA<CatalogNotARepository>().having(
        (e) => e.message,
        'message',
        endsWith(kStremioNotJson),
      ),
    );
    r.http.answer(
      Uri.parse('https://broken.test/manifest.json'),
      FakeStremioAnswer.text(
        '{"id": "x", "resources": [',
        headers: const {
          'content-type': ['application/json'],
        },
      ),
    );
    final broken = await _caught(
      r.catalog.addRepository('broken.test', scope: CallScope()),
    );
    expect(
      broken,
      isA<CatalogNotARepository>().having(
        (e) => e.message,
        'message',
        endsWith(kStremioMalformedJson),
      ),
    );

    r.http.answer(
      Uri.parse('https://checked.test/manifest.json'),
      FakeStremioAnswer(
        status: 403,
        headers: const {
          'cf-mitigated': ['challenge'],
        },
      ),
    );
    final checked = await _caught(
      r.catalog.addRepository('checked.test', scope: CallScope()),
    );
    expect(
      checked,
      isA<CatalogNeedsPerson>().having(
        (e) => e.subject,
        'subject',
        'checked.test',
      ),
    );

    r.http.fail(Uri.parse('https://down.test/manifest.json'));
    final down = await _caught(
      r.catalog.addRepository('down.test', scope: CallScope()),
    );
    expect(down, isA<CatalogUnreachable>());

    final slow = rigAddonAt('slow.test');
    final held = _Held(r.http, slow, slow.manifest);
    final scope = CallScope();
    final adding = r.catalog.addRepository(slow.manifestUrl, scope: scope);
    await held.reached;
    scope.cancel();
    expect(await _caught(adding), isA<ExtensionCancelled>());

    expect(await r.stores.repositories.list(_stremio), isEmpty);
  });

  test("an add whose check page isn't cleared needs a person", () async {
    final r = _Rig();
    r.http.answer(
      Uri.parse('https://anubis.test/manifest.json'),
      FakeStremioAnswer.text(
        '<script src="/.within.website/x/a.mjs"></script>',
        headers: const {
          'content-type': ['text/html; charset=utf-8'],
        },
      ),
    );

    final checked = await _caught(
      r.catalog.addRepository('anubis.test', scope: CallScope()),
    );

    expect(
      checked,
      isA<CatalogNeedsPerson>().having(
        (e) => e.subject,
        'subject',
        'anubis.test',
      ),
    );
    expect(await r.stores.repositories.list(_stremio), isEmpty);
  });

  test('removing an add-on sets its row removed', () async {
    final r = _Rig();
    final a = rigAddonAt('a.test');
    final b = rigAddonAt('b.test');
    await r.seed(a);
    await r.seed(b, position: 1, enabled: false);

    await r.catalog.removeRepository(b.manifestUrl);

    final row = await r.row(b);
    expect(row.state, _removed);
    expect(row.position, 1);
    expect(row.enabled, isFalse);
    expect(await r.listing(b), b.manifestText);
    expect(
      [for (final v in await r.catalog.repositories()) v.url],
      [a.manifestUrl],
    );
    expect(r.http.sent, isEmpty);
  });

  test('install and uninstall are unsupported', () async {
    final r = _Rig();
    final addon = rigAddonAt('a.test');
    await r.seed(addon);
    final before = await r.snapshot();

    await expectLater(
      r.catalog.install(
        addon.id,
        repositoryUrl: addon.manifestUrl,
        scope: CallScope(),
      ),
      throwsUnsupportedError,
    );
    await expectLater(r.catalog.uninstall(addon.id), throwsUnsupportedError);

    expect(r.http.sent, isEmpty);
    expect(await r.snapshot(), before);
  });

  test('marking an add-on seen writes nothing', () async {
    final r = _Rig();
    final addon = rigAddonAt('a.test');
    await r.seed(addon);
    final before = await r.snapshot();

    await r.catalog.markSeen(addon.manifestUrl);

    expect(await r.snapshot(), before);
    expect(r.catalog.system, _stremio);
  });

  // Ruling 2H-57 M1: the commit reads the pass's cancel first, under the
  // lock, as CloudStream's does.
  test('a cancel that lands while the commit waits for the lock writes '
      'nothing', () async {
    final checked = _idless('one.test');
    final adding = _idless('two.test');
    final r = _Rig();
    await r.seed(checked);
    final heldStep = _Held(r.http, checked, {
      ...checked.manifest,
      'version': '2.0.0',
    });
    final scope = CallScope();

    final passing = r.catalog.update(_pass(scope: scope));
    await heldStep.reached;
    // A person's add asks for the lock while the step holds it, so it comes
    // before the commit, and holds it, waiting on its manifest.
    final heldAdd = _Held(r.http, adding, adding.manifest);
    final added = r.catalog.addRepository(
      adding.manifestUrl,
      scope: CallScope(),
    );
    heldStep.release();
    await heldAdd.reached;
    scope.cancel();
    heldAdd.release();
    await added;
    final report = await passing;

    expect(report.stopped, isTrue);
    expect(
      (await r.row(checked)).lastCheckedAt,
      _earlier,
      reason: "the step's check is lost",
    );
    expect(await r.listing(checked), checked.manifestText);
    expect((await r.row(adding)).state, _active);
  });

  // M2: Stremio's add ends as its write left it, and fails typed.
  group('an add that has landed', () {
    String described(CatalogRepositoryView view) => [
      view.url,
      view.kind,
      view.name,
      view.position,
      view.enabled,
      view.lastCheckedAt,
      view.lastError,
    ].join(' | ');

    // A catalog over [r]'s stores and runtime whose repositories' getter
    // [repositories] stands in for the rig's, and [clock] for its clock
    // when given.
    StremioAddonCatalog catalogOf(
      _Rig r, {
      required ExtensionRepositoryStore Function() repositories,
      Clock? clock,
    }) => StremioAddonCatalog(
      runtime: () => r.runtime.runtime,
      repositories: repositories,
      writes: () => r.stores.writes,
      places: addressPlaces(r.stores.db),
      log: r.runtime.rig.log.call,
      clock: clock ?? Clock.fixed(_now),
    );

    test("on the app's kind of clock, local time to the microsecond, the "
        "view an add's failed read-back falls back on gives the store's "
        'times, UTC to the millisecond (NR3-1)', () async {
      final adding = _idless('two.test');
      final r = _Rig();
      r.serve(adding);
      var reads = 0;
      final catalog = catalogOf(
        r,
        repositories: () {
          if (++reads >= 4) throw StateError('the rows cannot be read');
          return r.stores.repositories;
        },
        clock: Clock.fixed(DateTime(2026, 11, 18, 12, 0, 0, 0, 123)),
      );

      final view = await catalog.addRepository(
        adding.manifestUrl,
        scope: CallScope(),
      );

      expect(reads, 4);
      final read = (await r.catalog.repositories()).singleWhere(
        (one) => one.url == adding.manifestUrl,
      );
      expect(view.lastCheckedAt, read.lastCheckedAt);
      expect(view.lastCheckedAt!.isUtc, isTrue);
    });

    test('an add whose read-back fails after its commit returns the view its '
        'batch wrote, and its row stays written', () async {
      final seeded = _idless('one.test');
      final adding = _idless('two.test');
      final r = _Rig();
      await r.seed(seeded, position: 4);
      r.serve(adding);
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

      final view = await catalog.addRepository(
        adding.manifestUrl,
        scope: CallScope(),
      );

      expect(reads, 4);
      final read = (await r.catalog.repositories()).singleWhere(
        (one) => one.url == adding.manifestUrl,
      );
      expect(described(view), described(read));
      expect(view.position, 5);
      expect(
        r.runtime.rig.log.warnings,
        contains(
          'Stremio: ${adding.id.label} was added; its view could not be read '
          'back (StateError)',
        ),
      );
      expect((await r.row(adding)).state, _active);
    });

    // Ruling 2H-81 (1): a re-add that takes a replaced configuration's place
    // is numbered with the other add-ons, so with gaps between the positions
    // its place is its rank, not the replaced row's stored position.
    test("a re-add that takes a replaced configuration's place, with gaps "
        'between the positions, falls back on the position that step wrote, '
        'as the read-back gives it', () async {
      final kept = _idless('one.test');
      final replaced = _configured('k=1', name: 'Replaced');
      final adding = _configured('k=2', name: 'Again');
      final last = _idless('two.test');
      final r = _Rig();
      await r.seed(kept);
      await r.seed(replaced, position: 5);
      await r.seed(adding, position: 2, state: _removed);
      await r.seed(last, position: 9);
      r.serve(adding);
      var reads = 0;
      // Its rows are read before the fetch, for the add-ons to look up, and
      // for the commit, which is handed the store for the place it takes and
      // for its write; the replaced row is deleted; then they are read again for
      // the view: that fails.
      final catalog = catalogOf(
        r,
        repositories: () {
          if (++reads >= 7) throw StateError('the rows cannot be read');
          return r.stores.repositories;
        },
      );

      final view = await catalog.addRepository(
        adding.manifestUrl,
        scope: CallScope(),
      );

      expect(reads, 7);
      final read = (await r.catalog.repositories()).singleWhere(
        (one) => one.url == adding.manifestUrl,
      );
      expect(view.position, read.position);
      expect(view.position, 1, reason: "its rank, not the replaced row's 5");
      expect(described(view), described(read));
      expect(await r.has(replaced), isFalse);
    });

    test("an add fails typed: a throw that is no catalog error is "
        "CatalogUnexpected, named by the address's label", () async {
      final adding = _idless('two.test');
      final r = _Rig();
      final catalog = catalogOf(
        r,
        repositories: () => throw StateError('the store is closed'),
      );

      final error = await _caught(
        catalog.addRepository(adding.manifestUrl, scope: CallScope()),
      );

      expect(
        error,
        isA<CatalogUnexpected>()
            .having((e) => e.subject, 'subject', adding.id.label)
            .having((e) => e.cause, 'cause', isA<StateError>()),
      );
    });
  });

  // Ruling 2H-79, (b): every listing the catalog writes is at most the bound,
  // 8 MiB, at one choke point. A manifest is fetched at most 1 MiB, and its
  // re-encode writes at most about 4.8 times that, so no add-on reaches 8
  // MiB: these run under a bound of a few hundred bytes, given to the
  // catalog, to show the check.
  group('a listing as written is at most the bound', () {
    // Ruling 2H-80 (4): the production bound rests on this default.
    test("the catalog's own bound is kCatalogListingFetchMaxBytes, 8 MiB", () {
      final r = _Rig();
      final catalog = StremioAddonCatalog(
        runtime: () => r.runtime.runtime,
        repositories: () => r.stores.repositories,
        writes: () => r.stores.writes,
        places: addressPlaces(r.stores.db),
      );
      expect(catalog.listingMaxBytes, kCatalogListingFetchMaxBytes);
      expect(kCatalogListingFetchMaxBytes, 8 * 1024 * 1024);
    });

    test("an add whose listing is the bound exactly is added; one character "
        'more is too large, and the add writes no row', () async {
      final one = _idless('one.test');
      final four = _idless('four.test');
      expect(four.manifestText.length, one.manifestText.length + 1);
      final bound = one.manifestText.length;
      final r = _Rig(listingMaxBytes: bound)
        ..serve(one)
        ..serve(four);

      await r.catalog.addRepository(one.manifestUrl, scope: CallScope());

      expect(await r.listing(one), one.manifestText);

      final error = await _caught(
        r.catalog.addRepository(four.manifestUrl, scope: CallScope()),
      );

      expect(
        error,
        isA<CatalogTooLarge>()
            .having((e) => e.limitBytes, 'limit', bound)
            .having((e) => e.subject, 'subject', four.id.label),
      );
      expect(
        [for (final (row, _) in await r.snapshot()) row.url],
        [one.manifestUrl],
      );
    });

    test('at a pass, an add-on whose listing passes the bound fails its '
        'check, typed, and keeps the listing stored', () async {
      final four = _idless('four.test');
      final stored = _idless('one.test').manifestText;
      final r = _Rig(listingMaxBytes: four.manifestText.length - 1);
      await r.seed(four, listing: stored);
      r.serve(four);

      final report = await r.catalog.update(_pass());

      expect(
        report.failures.single,
        isA<CatalogTooLarge>().having(
          (e) => e.limitBytes,
          'limit',
          four.manifestText.length - 1,
        ),
      );
      expect(await r.listing(four), stored);
      expect((await r.row(four)).lastError, isNotNull);
    });
  });
}
