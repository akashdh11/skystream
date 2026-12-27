// The app's side of one Stremio runtime (plan 2G-7): what a StremioJoin
// registers on its runtime as the person's add-on rows change, over a real
// store on an in-memory database and a real runtime over a fake HTTP port.
@Timeout(Duration(seconds: 30))
library;

import 'dart:async' show Completer;
import 'dart:convert' show jsonEncode;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/app/extensions/stremio_join.dart';

import '../../../packages/sky_extensions/test/catalog/stremio_address_places.dart';
import '../../support/fake_extension_http.dart';
import '../../support/memory_preferences.dart';

const _a = 'https://a.invalid/manifest.json';
const _b = 'https://b.invalid/manifest.json';
const _c = 'https://c.invalid/manifest.json';

/// Cinemeta's and OpenSubtitles v3's own addresses, and one a person can have
/// a copy of either at.
const _cinemeta = StremioBuiltIns.cinemetaUrl;
const _subtitles = StremioBuiltIns.openSubtitlesUrl;
const _copy = 'https://copy.invalid/manifest.json';

/// The manifest Cinemeta serves, wherever it stands.
final String _cinemetaListing = jsonEncode({
  'id': 'com.linvo.cinemeta',
  'name': 'Cinemeta',
  'version': '3.0.14',
  'resources': ['catalog', 'meta'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
  'catalogs': <Object?>[],
});

/// The manifest OpenSubtitles v3 serves, wherever it stands.
final String _subtitlesListing = jsonEncode({
  'id': 'org.stremio.opensubtitlesv3',
  'name': 'OpenSubtitles v3',
  'version': '1.0.0',
  'resources': ['subtitles'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
});

String _manifest(String name, {String version = '1.0.0'}) => jsonEncode({
  'id': 'invalid.$name',
  'name': name,
  'version': version,
  'resources': ['catalog', 'meta'],
  'types': ['movie'],
  'catalogs': <Object?>[],
});

ExtensionRepository _row(
  String url, {
  int position = 0,
  bool enabled = true,
  String kind = ExtensionRepository.addonKind,
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: ExtensionSystem.stremio,
  url: url,
  kind: kind,
  state: state,
  position: position,
  enabled: enabled,
  addedAt: DateTime.fromMillisecondsSinceEpoch(1000 + position, isUtc: true),
);

/// A store whose bulk read a test can hold, or fail.
final class _GatedStore extends ExtensionRepositoryStore {
  _GatedStore(super.db);

  /// The reads begun, each held until its completer completes, when [holding].
  final held = <Completer<void>>[];
  bool holding = false;
  Object? failWith;

  /// How many bulk reads were begun.
  int reads = 0;

  @override
  Future<List<({ExtensionRepository row, String? listingJson})>> withListings(
    ExtensionSystem system,
  ) async {
    reads++;
    final rows = await super.withListings(system);
    final failure = failWith;
    if (failure != null) throw failure;
    if (holding) {
      final gate = Completer<void>();
      held.add(gate);
      await gate.future;
    }
    return rows;
  }
}

/// Preferences that say how many follow them now.
final class _HeardPreferences extends Fake implements Preferences {
  final _values = MemoryPreferences();

  /// The followers there now.
  int heard = 0;

  @override
  T peek<T>(PrefKey<T> key) => _values.peek(key);

  @override
  Future<void> set<T>(PrefKey<T> key, T value) => _values.set(key, value);

  @override
  Stream<T> watch<T>(PrefKey<T> key) => Stream<T>.multi((listener) {
    heard++;
    final changes = _values.watch(key).listen(listener.add);
    listener.onCancel = () {
      heard--;
      return changes.cancel();
    };
  });
}

final class _Rig {
  _Rig(this.db, this.store, this.runtime, this.http);

  final AppDatabase db;
  final _GatedStore store;
  final StremioRuntime runtime;
  final FakeExtensionHttp http;
  final preferences = _HeardPreferences();
  final lines = <(String, bool)>[];
  StremioJoin? join;

  /// Says whether Cinemeta helps other add-ons, as the switch in its detail
  /// does.
  Future<void> cinemetaHelps(bool on) =>
      preferences.set(PrefKeys.stremioCinemetaHelps, on);

  /// The hosts asked for the details of a title, in order.
  Future<List<String>> detailsFrom() async {
    http.requests.clear();
    runtime.clearCache();
    try {
      await runtime.meta('movie', 'tt1', scope: CallScope());
    } on ExtensionFailure {
      // Nobody answers here: who was asked is what counts.
    }
    return [for (final request in http.requests) request.url.host];
  }

  /// Where subtitles are asked for, in order.
  List<String> get subtitlesFrom => [
    for (final addon in runtime.subtitleSources) addon.manifestUrl,
  ];

  StremioJoin attach() => join = StremioJoin.attach(
    runtime,
    store: () => store,
    preferences: () => preferences,
    log: (line, {bool warning = false}) => lines.add((line, warning)),
  );

  /// Takes from [url]'s row when its listing last changed, which v2 didn't keep.
  Future<void> leaveUndated(String url) => db.customStatement(
    'UPDATE extension_repositories SET last_updated_at_ms = NULL '
    'WHERE url = ?',
    [url],
  );

  /// Installs [url] as an active add-on row, with a listing named [name] unless
  /// [listing] is false, or with the listing [serving].
  Future<void> install(
    String url,
    String name, {
    int position = 0,
    bool enabled = true,
    bool listing = true,
    String? serving,
    String kind = ExtensionRepository.addonKind,
    String state = ExtensionRepository.activeState,
  }) async {
    await store.upsert(
      _row(url, position: position, enabled: enabled, kind: kind, state: state),
    );
    if (listing) {
      await store.recordCheck(
        ExtensionSystem.stremio,
        url,
        at: DateTime.fromMillisecondsSinceEpoch(5, isUtc: true),
        listingJson: serving ?? _manifest(name),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(5, isUtc: true),
      );
    }
  }

  List<String> get urls => [for (final a in runtime.addons) a.manifestUrl];

  /// Waits, in real time, until [test] holds.
  Future<void> until(bool Function() test) async {
    for (var i = 0; i < 400 && !test(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(test(), isTrue, reason: 'it did not come to hold');
  }

  /// Gives what is in flight the time to finish.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 150));
}

_Rig _rig() {
  final db = AppDatabase.memory();
  final http = FakeExtensionHttp();
  final scheduler = LaneScheduler(
    limits: const LaneLimits(js: 1, cloudstream: 1, http: 2),
  );
  final runtime = StremioRuntime(
    scheduler: scheduler,
    http: http,
    clearance: _NoClearance(),
    ramClass: RamClass.high,
  );
  final rig = _Rig(db, _GatedStore(db), runtime, http);
  addTearDown(() async {
    await rig.join?.dispose();
    await runtime.close();
    await scheduler.close();
    await db.close();
  });
  return rig;
}

final class _NoClearance implements ClearanceAccess {
  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => false;

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;
}

void main() {
  test('registers the active add-on rows in position order, with their '
      'manifests, and asks nothing', () async {
    final rig = _rig();
    await rig.install(_c, 'C', position: 2);
    await rig.install(_a, 'A');
    await rig.install(_b, 'B', position: 1);
    rig.attach();
    await rig.until(() => rig.runtime.addons.length == 3);
    expect(rig.urls, [_a, _b, _c]);
    expect(
      [for (final a in rig.runtime.addons) a.manifest?.name],
      ['A', 'B', 'C'],
    );
    expect(rig.runtime.addons.every((a) => a.isActive), isTrue);
    expect(rig.http.requests, isEmpty);
  });

  // What a list of links opened just after a start waits for (4A-5).
  test('its first read tells the runtime what is installed, that nobody is '
      'included', () async {
    final rig = _rig()..attach();
    expect(rig.runtime.isRegistryReady, isFalse);
    await rig.runtime.whenRegistryReady;
    expect(rig.runtime.addons, isEmpty);
    expect(rig.store.reads, 1);
  });

  test('a disabled row is registered disabled', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    await rig.install(_b, 'B', position: 1, enabled: false);
    rig.attach();
    await rig.until(() => rig.runtime.addons.length == 2);
    expect([for (final a in rig.runtime.addons) a.enabled], [true, false]);
    expect(rig.runtime.enabledAddons.map((a) => a.manifestUrl), [_a]);
  });

  test('a removed row and a repository row are left out', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    await rig.install(
      _b,
      'B',
      position: 1,
      state: ExtensionRepository.removedState,
    );
    await rig.install(
      _c,
      'C',
      position: 2,
      kind: ExtensionRepository.repositoryKind,
    );
    rig.attach();
    await rig.until(() => rig.runtime.addons.isNotEmpty);
    await rig.settle();
    expect(rig.urls, [_a]);
  });

  test('a row with no listing is registered inactive', () async {
    final rig = _rig();
    await rig.install(_a, 'A', listing: false);
    rig.attach();
    await rig.until(() => rig.runtime.addons.isNotEmpty);
    final addon = rig.runtime.addons.single;
    expect(addon.manifest, isNull);
    expect(addon.isActive, isFalse);
  });

  test(
    'a switch, a reorder, an install and a removal reach the runtime',
    () async {
      final rig = _rig();
      await rig.install(_a, 'A');
      await rig.install(_b, 'B', position: 1);
      rig.attach();
      await rig.until(() => rig.runtime.addons.length == 2);

      await rig.store.setEnabled(ExtensionSystem.stremio, _a, false);
      await rig.until(() => !rig.runtime.addons.first.enabled);

      await rig.store.reorder(ExtensionSystem.stremio, [_b, _a]);
      await rig.until(() => rig.urls.first == _b);
      expect(rig.urls, [_b, _a]);

      await rig.install(_c, 'C', position: 2);
      await rig.until(() => rig.runtime.addons.length == 3);
      expect(rig.urls, [_b, _a, _c]);

      await rig.store.setState(
        ExtensionSystem.stremio,
        _b,
        ExtensionRepository.removedState,
      );
      await rig.until(() => rig.runtime.addons.length == 2);
      expect(rig.urls, [_a, _c]);
    },
  );

  test('an older read that finishes after a newer one does not win', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    rig.store.holding = true;
    rig.attach();
    await rig.until(() => rig.store.held.length == 1);
    // The first read holds a list of one. A newer change reads a list of two.
    await rig.install(_b, 'B', position: 1, listing: false);
    await rig.until(() => rig.store.held.length == 2);
    // The newer read finishes first, then the older.
    rig.store.held[1].complete();
    await rig.until(() => rig.runtime.addons.length == 2);
    rig.store.held[0].complete();
    await rig.settle();
    expect(rig.urls, [_a, _b], reason: 'the older read was dropped');
    rig.store.holding = false;
    for (final gate in rig.store.held) {
      if (!gate.isCompleted) gate.complete();
    }
  });

  test(
    'a failing read keeps the add-ons, and warns by the error type alone',
    () async {
      final rig = _rig();
      await rig.install(_a, 'A');
      rig.attach();
      await rig.until(() => rig.runtime.addons.length == 1);

      rig.store.failWith = StateError('secret https://k.invalid/KEY');
      await rig.install(_b, 'B', position: 1);
      await rig.until(() => rig.lines.isNotEmpty);
      await rig.settle();
      expect(rig.urls, [_a]);
      // The install is two writes, so two changes: each one's read fails.
      expect(rig.lines.toSet(), {
        ('Stremio add-ons could not be read (StateError)', true),
      });

      rig.store.failWith = null;
      await rig.install(_c, 'C', position: 2);
      await rig.until(() => rig.runtime.addons.length == 3);
      expect(rig.urls, [
        _a,
        _b,
        _c,
      ], reason: 'it reads again at the next change');
    },
  );

  test(
    'dispose stops following, and a read already running registers nothing',
    () async {
      final rig = _rig();
      await rig.install(_a, 'A');
      rig.store.holding = true;
      final join = rig.attach();
      await rig.until(() => rig.store.held.length == 1);
      await join.dispose();
      rig.store.held.single.complete();
      await rig.settle();
      expect(
        rig.runtime.addons,
        isEmpty,
        reason: 'the read was already running',
      );

      rig.store.holding = false;
      await rig.install(_b, 'B', position: 1);
      await rig.settle();
      expect(rig.runtime.addons, isEmpty, reason: 'it no longer follows');
      expect(rig.store.held, hasLength(1));
      await join.dispose();
    },
  );

  test('a write to another system\'s rows, or one that changes nothing, '
      'reads nothing', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    rig.attach();
    await rig.until(() => rig.runtime.addons.length == 1);
    final reads = rig.store.reads;

    await rig.store.upsert(
      ExtensionRepository(
        system: ExtensionSystem.cloudstream,
        url: 'https://repo.invalid/plugins.json',
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        position: 0,
        enabled: true,
        addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      ),
    );
    await rig.store.setEnabled(ExtensionSystem.stremio, _a, true);
    await rig.settle();
    expect(rig.store.reads, reads, reason: 'no Stremio row changed');

    await rig.store.setEnabled(ExtensionSystem.stremio, _a, false);
    await rig.until(() => !rig.runtime.addons.single.enabled);
    expect(rig.store.reads, reads + 1, reason: 'a real change reads again');
  });

  // Ruling 2G-32 (the 2G-7 re-review's probes): the rules the join's skip of
  // an unchanged emission rests on. The listing is not in what it compares,
  // so a writer that changes one must change lastUpdatedAt beside it.
  test('a listing written with a new lastUpdatedAt alone reaches the '
      'runtime', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    rig.attach();
    await rig.until(
      () =>
          rig.runtime.addons.length == 1 &&
          rig.runtime.addons.single.manifest?.name == 'A',
    );
    final reads = rig.store.reads;
    // The check time the row holds already: only lastUpdatedAt changes.
    await rig.store.recordCheck(
      ExtensionSystem.stremio,
      _a,
      at: DateTime.fromMillisecondsSinceEpoch(5, isUtc: true),
      listingJson: _manifest('A2', version: '2.0.0'),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(9, isUtc: true),
    );
    await rig.until(() => rig.runtime.addons.single.manifest?.name == 'A2');
    expect(rig.runtime.addons.single.manifest?.version, '2.0.0');
    expect(rig.store.reads, reads + 1);
  });

  // Plan 6C-3: a pass writes each add-on's check by itself.
  test('a check that found nothing new, or failed, reads nothing', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    await rig.store.recordCheck(
      ExtensionSystem.stremio,
      _a,
      at: at(9),
      listingJson: _manifest('A2'),
      updatedAt: at(9),
    );
    rig.attach();
    await rig.until(() => rig.runtime.addons.length == 1);
    final reads = rig.store.reads;
    await rig.store.recordCheck(ExtensionSystem.stremio, _a, at: at(11));
    await rig.store.recordCheck(
      ExtensionSystem.stremio,
      _a,
      at: at(12),
      error: 'unreachable: stremio:a.invalid could not be reached',
    );
    await rig.settle();
    expect(rig.store.reads, reads);

    await rig.store.recordCheck(
      ExtensionSystem.stremio,
      _a,
      at: at(13),
      listingJson: _manifest('A3'),
      updatedAt: at(13),
    );
    await rig.until(() => rig.runtime.addons.single.manifest?.name == 'A3');
    expect(rig.store.reads, reads + 1);
  });

  // A row with no lastUpdatedAt, as v2's may be (plan 6C-3): when it was
  // checked says nothing of its listing.
  test('a check of a row that v2 left reads nothing, and its first new '
      'listing reaches the runtime', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    await rig.leaveUndated(_a);
    rig.attach();
    await rig.until(
      () =>
          rig.runtime.addons.length == 1 &&
          rig.runtime.addons.single.manifest?.name == 'A',
    );
    final reads = rig.store.reads;
    var told = 0;
    rig.runtime.registryChanged.listen((_) => told++);
    DateTime at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    await rig.store.recordCheck(ExtensionSystem.stremio, _a, at: at(11));
    await rig.store.recordCheck(
      ExtensionSystem.stremio,
      _a,
      at: at(12),
      error: 'unreachable: stremio:a.invalid could not be reached',
    );
    await rig.settle();
    expect(rig.store.reads, reads);
    expect(told, 0);

    await rig.store.recordCheck(
      ExtensionSystem.stremio,
      _a,
      at: at(13),
      listingJson: _manifest('A3', version: '3.0.0'),
      updatedAt: at(13),
    );
    await rig.until(() => rig.runtime.addons.single.manifest?.name == 'A3');
    await rig.settle();
    expect(rig.store.reads, reads + 1);
    expect(told, 1);
  });

  test(
    'after a failed read, a check that changed nothing reads again',
    () async {
      final rig = _rig();
      await rig.install(_a, 'A');
      rig.attach();
      await rig.until(() => rig.runtime.addons.length == 1);
      rig.store.failWith = StateError('gone');
      await rig.store.setEnabled(ExtensionSystem.stremio, _a, false);
      await rig.until(() => rig.lines.isNotEmpty);
      rig.store.failWith = null;
      await rig.store.recordCheck(
        ExtensionSystem.stremio,
        _a,
        at: DateTime.fromMillisecondsSinceEpoch(11, isUtc: true),
      );
      await rig.until(() => !rig.runtime.addons.single.enabled);
    },
  );

  test('after a failed read, an emission like the one that failed reads '
      'again', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    rig.attach();
    await rig.until(() => rig.runtime.addons.length == 1);
    rig.store.failWith = StateError('gone');
    await rig.store.setEnabled(ExtensionSystem.stremio, _a, false);
    await rig.until(() => rig.lines.isNotEmpty);
    await rig.settle();
    expect(rig.runtime.addons.single.enabled, isTrue, reason: 'kept');
    rig.store.failWith = null;
    final reads = rig.store.reads;
    // Another system's write: the Stremio rows come again, as they were.
    await rig.store.upsert(
      ExtensionRepository(
        system: ExtensionSystem.cloudstream,
        url: 'https://repo.invalid/plugins.json',
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        position: 0,
        enabled: true,
        addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
      ),
    );
    await rig.until(() => rig.store.reads == reads + 1);
    await rig.until(() => !rig.runtime.addons.single.enabled);
  });

  // 6G-R7: whom the two built-in add-ons help, from Stremio's rows of every
  // state and from the setting.
  group('OpenSubtitles v3 is asked for subtitles', () {
    const active = ExtensionRepository.activeState;
    const removed = ExtensionRepository.removedState;
    for (final (name, rows, asked) in [
      (
        'while nobody ever had a row of it',
        <(String, String, bool)>[],
        [_subtitles],
      ),
      (
        'once, as an installed one, while its row is on',
        [(_subtitles, active, true)],
        [_subtitles],
      ),
      ('not while its row is off', [(_subtitles, active, false)], <String>[]),
      ('not once it was removed', [(_subtitles, removed, true)], <String>[]),
      ('at a copy alone, while that is on', [(_copy, active, true)], [_copy]),
      ('not while a copy is off', [(_copy, active, false)], <String>[]),
      ('not once a copy was removed', [(_copy, removed, true)], <String>[]),
      (
        'at an active copy, though its own row is removed',
        [(_subtitles, removed, true), (_copy, active, true)],
        [_copy],
      ),
      (
        'not while the active copy is off, whatever its own removed row says',
        [(_subtitles, removed, true), (_copy, active, false)],
        <String>[],
      ),
    ]) {
      test(name, () async {
        final rig = _rig();
        await rig.install(_a, 'A');
        for (final (i, (url, state, enabled)) in rows.indexed) {
          await rig.install(
            url,
            'OpenSubtitles v3',
            serving: _subtitlesListing,
            position: i + 1,
            state: state,
            enabled: enabled,
          );
        }
        rig.attach();
        await rig.runtime.whenRegistryReady;
        expect(rig.subtitlesFrom, asked);
        expect(
          rig.runtime.help.details,
          isTrue,
          reason: "Cinemeta's help is its own",
        );
      });
    }

    test('though its row on has no manifest to ask it by', () async {
      final rig = _rig();
      await rig.install(_subtitles, 'OpenSubtitles v3', listing: false);
      rig.attach();
      await rig.runtime.whenRegistryReady;
      expect(rig.subtitlesFrom, [_subtitles]);
    });
  });

  group('Cinemeta gives details to other add-ons', () {
    const active = ExtensionRepository.activeState;
    const removed = ExtensionRepository.removedState;
    for (final (name, rows) in [
      ('while nobody ever had a row of it', <(String, String, bool)>[]),
      ('while its row is on', [(_cinemeta, active, true)]),
      ('while its row is off', [(_cinemeta, active, false)]),
      ('once it was removed', [(_cinemeta, removed, true)]),
      ('while a copy is off', [(_copy, active, false)]),
    ]) {
      test('$name, once, and not when its help is off', () async {
        final rig = _rig();
        for (final (url, state, enabled) in rows) {
          await rig.install(
            url,
            'Cinemeta',
            serving: _cinemetaListing,
            state: state,
            enabled: enabled,
          );
        }
        rig.attach();
        await rig.runtime.whenRegistryReady;
        final host = Uri.parse(_cinemeta).host;
        expect(await rig.detailsFrom(), [host]);

        await rig.cinemetaHelps(false);
        await rig.until(() => !rig.runtime.help.details);
        final installed = rows.any((row) => row.$2 == active && row.$3);
        expect(
          await rig.detailsFrom(),
          installed ? [host] : isEmpty,
          reason: 'one installed and on is asked as any add-on',
        );
        expect(rig.runtime.help.subtitles, isTrue);
      });
    }

    test('at a copy in its place, while that is on', () async {
      final rig = _rig();
      await rig.install(_copy, 'Cinemeta', serving: _cinemetaListing);
      rig.attach();
      await rig.runtime.whenRegistryReady;
      expect(await rig.detailsFrom(), [Uri.parse(_copy).host]);
    });
  });

  test('after an import from v2 with both switched off, Cinemeta still helps '
      'and OpenSubtitles v3 does not', () async {
    final rig = _rig();
    // As the import writes them: with their listings, and no time of a check.
    for (final (url, listing) in [
      (_cinemeta, _cinemetaListing),
      (_subtitles, _subtitlesListing),
    ]) {
      await rig.store.upsert(_row(url, enabled: false));
      await rig.db.customStatement(
        'UPDATE extension_repositories SET listing_json = ? WHERE url = ?',
        [listing, url],
      );
    }
    rig.attach();
    await rig.runtime.whenRegistryReady;
    expect(rig.runtime.help, const StremioHelp(subtitles: false));
    expect(rig.subtitlesFrom, isEmpty);
    expect(await rig.detailsFrom(), [Uri.parse(_cinemeta).host]);
  });

  group("the setting of Cinemeta's help", () {
    test(
      'switched off before the start, is there with the first add-ons',
      () async {
        final rig = _rig();
        await rig.cinemetaHelps(false);
        final helps = <bool>[];
        rig.runtime.registryChanged.listen(
          (_) => helps.add(rig.runtime.help.details),
        );
        rig.attach();
        await rig.runtime.whenRegistryReady;
        await rig.settle();
        expect(helps, [false]);
      },
    );

    test('takes effect without a restart, with the add-ons the runtime has '
        'and without a read', () async {
      final rig = _rig();
      await rig.install(_a, 'A');
      rig.attach();
      await rig.until(() => rig.runtime.addons.length == 1);
      final reads = rig.store.reads;
      final cinemeta = Uri.parse(_cinemeta).host;
      expect(await rig.detailsFrom(), ['a.invalid', cinemeta]);

      await rig.cinemetaHelps(false);
      await rig.settle();
      expect(rig.urls, [_a]);
      expect(await rig.detailsFrom(), ['a.invalid']);

      await rig.cinemetaHelps(true);
      await rig.settle();
      expect(await rig.detailsFrom(), ['a.invalid', cinemeta]);
      expect(rig.store.reads, reads);
    });

    test('changed before the first read has landed, registers nothing yet: '
        'an empty list would say that nobody is installed', () async {
      final rig = _rig();
      await rig.install(_a, 'A');
      rig.store.holding = true;
      rig.attach();
      await rig.until(() => rig.store.held.length == 1);
      await rig.cinemetaHelps(false);
      await rig.settle();
      expect(rig.runtime.isRegistryReady, isFalse);
      rig.store.held.single.complete();
      await rig.runtime.whenRegistryReady;
      expect(rig.urls, [_a]);
      expect(rig.runtime.help.details, isFalse);
    });

    test('is let go with the join: nobody follows it, and a change reaches '
        'nothing', () async {
      final rig = _rig();
      final join = rig.attach();
      await rig.runtime.whenRegistryReady;
      expect(rig.preferences.heard, 1);
      await join.dispose();
      expect(rig.preferences.heard, 0);
      await rig.cinemetaHelps(false);
      await rig.settle();
      expect(rig.runtime.help.details, isTrue);
    });
  });

  // Home, Search, Explore's Stremio rows and an open title page each follow
  // the runtime's registryChanged, and look again at every event of it.
  test('those who follow the add-ons hear nothing of a check that changed '
      'nothing, and once each of a changed manifest, a move and a change of '
      'the help', () async {
    final rig = _rig();
    await rig.install(_a, 'A');
    await rig.install(_b, 'B', position: 1);
    await rig.install(
      _subtitles,
      'OpenSubtitles v3',
      serving: _subtitlesListing,
      position: 2,
    );
    rig.attach();
    await rig.until(() => rig.runtime.addons.length == 3);
    await rig.settle();
    var told = 0;
    rig.runtime.registryChanged.listen((_) => told++);
    Future<int> toldBy(Future<void> Function() change) async {
      told = 0;
      await change();
      await rig.settle();
      return told;
    }

    // As the update pass writes it: every add-on's check in one write.
    ExtensionCatalogWrite pass(int ms, {String? changed}) {
      final at = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      return ExtensionCatalogWrite(
        system: ExtensionSystem.stremio,
        at: at,
        checks: [
          for (final url in [_a, _b, _subtitles])
            ExtensionRepositoryCheck(
              url: url,
              at: at,
              listingJson: url == _a ? changed : null,
              updatedAt: url == _a && changed != null ? at : null,
            ),
        ],
      );
    }

    final writes = ExtensionCatalogStore(rig.db);
    expect(await toldBy(() => writes.apply(pass(20))), 0);
    expect(
      await toldBy(
        () =>
            writes.apply(pass(30, changed: _manifest('A2', version: '2.0.0'))),
      ),
      1,
    );
    expect(rig.runtime.addons.first.manifest?.version, '2.0.0');
    expect(
      await toldBy(
        () => rig.store.reorder(ExtensionSystem.stremio, [_b, _a, _subtitles]),
      ),
      1,
    );
    expect(await toldBy(() => rig.cinemetaHelps(false)), 1);
    expect(
      await toldBy(() => rig.cinemetaHelps(false)),
      0,
      reason: 'it said so already',
    );
    expect(
      await toldBy(
        () => rig.store.setEnabled(ExtensionSystem.stremio, _subtitles, false),
      ),
      1,
    );
    expect(
      rig.runtime.help,
      const StremioHelp(details: false, subtitles: false),
    );
  });

  test('a built-in removed at a copy, then added again, is asked no more and '
      'then once: the catalog, the join and the runtime together', () async {
    final rig = _rig();
    await rig.install(
      _copy,
      'OpenSubtitles v3',
      serving: _subtitlesListing,
      enabled: false,
    );
    rig.attach();
    final catalog = StremioAddonCatalog(
      runtime: () => rig.runtime,
      repositories: () => rig.store,
      writes: () => ExtensionCatalogStore(rig.db),
      places: addressPlaces(rig.db),
    );
    await rig.runtime.whenRegistryReady;
    expect(rig.subtitlesFrom, isEmpty);
    await catalog.removeRepository(_copy);
    await rig.until(() => rig.runtime.addons.isEmpty);
    expect(rig.subtitlesFrom, isEmpty);

    rig.http.answer(Uri.parse(_subtitles), _subtitlesListing);
    await catalog.addRepository(_subtitles, scope: CallScope());
    await rig.until(() => rig.runtime.enabledAddons.length == 1);
    expect(rig.subtitlesFrom, [_subtitles]);
  });

  test('one that a person moves is asked at its new place: the catalog, the '
      'join and the runtime together', () async {
    final rig = _rig();
    const second = 'https://second.invalid/manifest.json';
    await rig.install('https://first.invalid/manifest.json', 'First');
    await rig.install(second, 'Second', position: 1);
    rig.attach();
    final catalog = StremioAddonCatalog(
      runtime: () => rig.runtime,
      repositories: () => rig.store,
      writes: () => ExtensionCatalogStore(rig.db),
      places: addressPlaces(rig.db),
    );
    await rig.runtime.whenRegistryReady;
    await rig.cinemetaHelps(false);
    await rig.until(() => !rig.runtime.help.details);
    expect(await rig.detailsFrom(), ['first.invalid', 'second.invalid']);

    expect(await catalog.move(second, by: -1), (place: 1, of: 2));
    await rig.until(() => rig.urls.first == second);
    expect(await rig.detailsFrom(), ['second.invalid', 'first.invalid']);
  });
}
