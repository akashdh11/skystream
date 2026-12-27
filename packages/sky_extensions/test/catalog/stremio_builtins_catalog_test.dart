// Removing and adding again the two built-in add-ons (6G-R7): a copy counts as
// the built-in by its manifest's id, what is noted as removed stands at the
// built-in's own address, and one added again is on.
library;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import '../stremio/stremio_rig.dart' show RigAddon;
import '../stremio/stremio_runtime_rig.dart';
import 'catalog_rig.dart' show CatalogRig, catalogRig;
import 'stremio_address_places.dart';

const _stremio = ExtensionSystem.stremio;
const _active = ExtensionRepository.activeState;
const _removed = ExtensionRepository.removedState;

final _earlier = DateTime.utc(2026, 11, 1, 8);
final _now = DateTime.utc(2026, 11, 2, 8);

/// A built-in's name, its own address, and it as a person installs it at an
/// address.
typedef _BuiltIn = (String name, String url, RigAddon Function(String url) at);

final List<_BuiltIn> _builtIns = [
  (
    'Cinemeta',
    StremioBuiltIns.cinemetaUrl,
    (url) => RigAddon(url, const {
      'id': 'com.linvo.cinemeta',
      'name': 'Cinemeta',
      'version': '3.0.14',
      'resources': ['catalog', 'meta'],
      'types': ['movie', 'series'],
      'idPrefixes': ['tt'],
    }),
  ),
  (
    'OpenSubtitles v3',
    StremioBuiltIns.openSubtitlesUrl,
    (url) => RigAddon(url, const {
      'id': 'org.stremio.opensubtitlesv3',
      'name': 'OpenSubtitles v3',
      'version': '1.0.0',
      'resources': ['subtitles'],
      'types': ['movie', 'series'],
      'idPrefixes': ['tt'],
    }),
  ),
];

/// The address of a copy.
const _copy = 'https://copy.invalid/manifest.json';

final class _Rig {
  _Rig() : stores = catalogRig(), runtime = runtimeRig();

  final CatalogRig stores;
  final RuntimeRig runtime;

  late final catalog = StremioAddonCatalog(
    runtime: () => runtime.runtime,
    repositories: () => stores.repositories,
    writes: () => stores.writes,
    places: addressPlaces(stores.db),
    clock: Clock.fixed(_now),
  );

  /// [addon]'s row, as an earlier add left it.
  Future<void> seed(
    RigAddon addon, {
    int position = 0,
    bool enabled = true,
    String state = _active,
  }) async {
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

  /// Serves [addon]'s manifest at its address, and adds it.
  Future<CatalogRepositoryView> add(RigAddon addon) {
    runtime.http.json(Uri.parse(addon.manifestUrl), addon.manifest);
    return catalog.addRepository(addon.manifestUrl, scope: CallScope());
  }

  /// Every Stremio row's state and switch, by address.
  Future<Map<String, (String, bool)>> rows() async => {
    for (final row in await stores.repositories.list(_stremio))
      row.url: (row.state, row.enabled),
  };
}

void main() {
  for (final (name, own, at) in _builtIns) {
    group(name, () {
      test("removed at another address, its own is noted as removed in the "
          'same write', () async {
        final r = _Rig();
        await r.seed(at(_copy), position: 3, enabled: false);
        // Every emission in which the copy is gone and nothing says so.
        var unsaid = 0;
        final watching = r.stores.repositories.watch(_stremio).listen((rows) {
          final states = {for (final row in rows) row.url: row.state};
          if (states[_copy] == _removed && states[own] != _removed) unsaid++;
        });
        addTearDown(watching.cancel);
        await pumpEventQueue();

        await r.catalog.removeRepository(_copy);
        await pumpEventQueue();

        expect(await r.rows(), {
          _copy: (_removed, false),
          own: (_removed, true),
        });
        expect(unsaid, 0);
        final noted = (await r.stores.repositories.list(_stremio))
            .singleWhere((row) => row.url == own);
        expect(noted.kind, ExtensionRepository.addonKind);
        expect(noted.position, 3, reason: 'added again, it takes that place');
        expect(noted.name, name);
        expect(await r.catalog.repositories(), isEmpty);
      });

      test('removed at its own address, only its own row says so', () async {
        final r = _Rig();
        await r.seed(at(own));
        await r.catalog.removeRepository(own);
        expect(await r.rows(), {own: (_removed, true)});
      });

      test(
        'a copy removed beside it leaves its own active row as it is',
        () async {
          final r = _Rig();
          await r.seed(at(own));
          await r.seed(at(_copy), position: 1);
          await r.catalog.removeRepository(_copy);
          expect(await r.rows(), {
            own: (_active, true),
            _copy: (_removed, true),
          });
        },
      );

      test(
        'added again it is on, though it was off when it was removed',
        () async {
          for (final url in [own, _copy]) {
            final r = _Rig();
            await r.seed(at(url), enabled: false);
            await r.catalog.removeRepository(url);
            final view = await r.add(at(url));
            expect(view.enabled, isTrue, reason: 'copy: ${url == _copy}');
            expect((await r.rows())[url], (
              _active,
              true,
            ), reason: 'copy: ${url == _copy}');
          }
        },
      );

      test("added again in place of a copy that is off, it is on, also when its "
          'row can\'t be read back', () async {
        // The last read of the rows is the view's: the second add fails there.
        int? last;
        for (final readBack in [true, false]) {
          final r = _Rig();
          await r.seed(at(_copy), position: 3, enabled: false);
          await r.seed(at(own), enabled: false, state: _removed);
          r.runtime.http.json(Uri.parse(own), at(own).manifest);
          var reads = 0;
          final catalog = StremioAddonCatalog(
            runtime: () => r.runtime.runtime,
            repositories: () => ++reads == last
                ? throw StateError('the rows cannot be read')
                : r.stores.repositories,
            writes: () => r.stores.writes,
            places: addressPlaces(r.stores.db),
            clock: Clock.fixed(_now),
          );
          final view = await catalog.addRepository(own, scope: CallScope());
          final why = 'read back: $readBack';
          expect(reads, last ?? reads, reason: why);
          last = reads;
          expect(view.enabled, isTrue, reason: why);
          expect((await r.rows())[own], (_active, true), reason: why);
        }
      });

      test('noted as removed and then added at its own address, it is an '
          'add-on as any other', () async {
        final r = _Rig();
        await r.seed(at(_copy), position: 3);
        await r.catalog.removeRepository(_copy);
        await r.add(at(own));
        expect(await r.rows(), {_copy: (_removed, true), own: (_active, true)});
        expect(
          await r.stores.repositories.listing(_stremio, own) ==
              at(own).manifestText,
          isTrue,
        );
      });
    });
  }

  test('any other add-on is removed alone, and keeps its switch when it is '
      'added again', () async {
    final r = _Rig();
    final other = rigAddonAt('other.invalid');
    await r.seed(other, enabled: false);
    await r.catalog.removeRepository(other.manifestUrl);
    expect(await r.rows(), {other.manifestUrl: (_removed, false)});
    final view = await r.add(other);
    expect(view.enabled, isFalse);
    expect(await r.rows(), {other.manifestUrl: (_active, false)});
  });

  test('a removal of an address with no row writes nothing', () async {
    final r = _Rig();
    await r.catalog.removeRepository(_copy);
    expect(await r.rows(), isEmpty);
  });
}
