// Stremio's shelf over real stores (plan 6G-3b). What every shelf does with its
// lists is SkyStream's test to show (skystream_shelf_test.dart); here is what is
// Stremio's own: an add-on is a repository with itself as the one item, in the
// order the person gave, and one that is off is still told whole.
//
// An address can hold a person's key: no matcher gets one.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import '../catalog/catalog_rig.dart';
import '../stremio/stremio_rig.dart' show RigAddon;

const _stremio = ExtensionSystem.stremio;
const _key = 'made-up-key';
const _a = 'https://a.invalid/$_key/manifest.json';
const _b = 'https://b.invalid/manifest.json';
const _c = 'https://c.invalid/manifest.json';

RigAddon _addon(
  String url,
  String name, {
  String version = '1.0.0',
  bool setup = false,
}) => RigAddon(url, {
  'id': 'invalid.${name.toLowerCase()}',
  'name': name,
  'version': version,
  'resources': ['stream'],
  'types': ['movie'],
  if (setup) 'behaviorHints': {'configurationRequired': true},
});

final class _Rig {
  final CatalogRig stores = catalogRig();
  var _minute = 0;

  late StremioShelf shelf = newShelf();

  StremioShelf newShelf() => StremioShelf(
    repositories: () => stores.repositories,
    plugins: () => stores.plugins,
    failures: () => stores.failures,
  );

  ExtensionRepositoryStore get repositories => stores.repositories;

  /// The row of the add-on at [url], as before its first check.
  Future<void> row(String url, {int position = 0, bool enabled = true}) =>
      repositories.upsert(
        ExtensionRepository(
          system: _stremio,
          url: url,
          kind: ExtensionRepository.addonKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.utc(2025),
          position: position,
          enabled: enabled,
        ),
      );

  Future<void> add(
    RigAddon addon, {
    int position = 0,
    bool enabled = true,
  }) async {
    await row(addon.manifestUrl, position: position, enabled: enabled);
    await check(addon);
  }

  /// A check that brought [addon] as it is now.
  Future<void> check(RigAddon addon) {
    final at = _next();
    return repositories.recordCheck(
      _stremio,
      addon.manifestUrl,
      at: at,
      updatedAt: at,
      listingJson: addon.manifestText,
    );
  }

  /// A check that brought nothing new, or that failed, the host answering with
  /// [status].
  Future<void> checkInVain(String url, {int? status}) =>
      repositories.recordCheck(
        _stremio,
        url,
        at: _next(),
        error: status == null
            ? null
            : CatalogFault(
                kind: CatalogErrorKind.unreachable,
                code: CatalogFaultCode.serverError,
                number: status,
              ).stored('it could not be reached'),
      );

  DateTime _next() => DateTime.utc(2026, 1, 1, 0, ++_minute);

  /// Three add-ons, the second of them off.
  Future<void> three() async {
    await add(_addon(_a, 'Zulu'));
    await add(_addon(_b, 'Mike'), position: 1, enabled: false);
    await add(_addon(_c, 'Alpha'), position: 2);
  }

  Future<ShelfView> view({ShelfView? last}) => shelf.read(last: last).last;
}

List<String?> _names(ShelfView view) => [
  for (final one in view.repositories!) one.name,
];

List<String> _on(ShelfView view) => [
  for (final one in view.installed) one.item.name,
];

void main() {
  test("the person's add-ons stand in their order, one that is off "
      'whole', () async {
    final r = _Rig();
    await r.three();

    final steps = await r.shelf.read().toList();

    expect(steps, hasLength(1), reason: 'a row that came later would be new');
    final view = steps.single;
    expect(_names(view), ['Zulu', 'Mike', 'Alpha']);
    expect(
      [for (final one in view.repositories!) one.enabled],
      [true, false, true],
    );
    final off = view.repositories![1];
    expect((off.host, off.kind), ('b.invalid', ExtensionRepository.addonKind));
    expect((off.isRead, off.fault, off.from), (true, null, null));
    final item = off.items!.single;
    expect((item.name, item.version), ('Mike', '1.0.0'));
    expect(item.offers, {StremioOffer.links});
    expect(item.types, ['movie']);
    expect(r.shelf.debugListsRead, 3);
  });

  test('what is on counts as installed, by name', () async {
    final r = _Rig();
    await r.three();
    final view = await r.view();
    expect(_on(view), ['Alpha', 'Zulu']);
    final alpha = view.installed.first;
    final own = view.repositories!.last;
    expect(identical(alpha.item, own.items!.single), isTrue);
    expect((alpha.repository, alpha.fromOwn), (own.token, true));
    expect((alpha.version, alpha.enabled), ('1.0.0', true));
    expect((alpha.listedNowhere, alpha.filesMissing), (false, false));
    expect((alpha.offered, alpha.failure), (null, null));
  });

  test('a switch reads no manifest again, off or on', () async {
    final r = _Rig();
    await r.three();
    var view = await r.view();
    final before = view.repositories!.first.items;

    await r.repositories.setEnabled(_stremio, _a, false);
    view = await r.view(last: view);
    expect(_names(view), ['Zulu', 'Mike', 'Alpha']);
    expect(_on(view), ['Alpha']);
    expect(identical(view.repositories!.first.items, before), isTrue);

    await r.repositories.setEnabled(_stremio, _a, true);
    await r.repositories.setEnabled(_stremio, _b, true);
    view = await r.view(last: view);
    expect(_on(view), ['Alpha', 'Mike', 'Zulu']);
    expect(r.shelf.debugListsRead, 3);
  });

  test('one switched off while it is read keeps what was read', () async {
    final r = _Rig();
    await r.add(_addon(_a, 'Zulu'));
    await r.add(_addon(_b, 'Mike'), position: 1);
    // The switch goes while the first manifest is on its worker.
    final reading = r.shelf.read().last;
    await r.repositories.setEnabled(_stremio, _a, false);
    final view = await reading;
    expect(_names(view), ['Zulu', 'Mike']);
    expect(view.repositories!.first.isRead, isTrue);
    expect(r.shelf.debugListsRead, 2);
  });

  test('a check reads the one manifest that changed', () async {
    final r = _Rig();
    await r.three();
    var view = await r.view();

    for (final url in [_a, _b, _c]) {
      await r.checkInVain(url);
    }
    view = await r.view(last: view);
    expect(r.shelf.debugListsRead, 3, reason: 'nothing changed');

    // Of one that is off too.
    await r.check(_addon(_b, 'Mike', version: '1.1.0'));
    view = await r.view(last: view);
    expect(r.shelf.debugListsRead, 4);
    expect(view.repositories![1].items!.single.version, '1.1.0');
    expect(view.repositories![1].items!.single.isNew, isFalse);
  });

  test('a move changes the order alone', () async {
    final r = _Rig();
    await r.three();
    var view = await r.view();
    await r.repositories.reorder(_stremio, [_c, _a, _b]);
    view = await r.view(last: view);
    expect(_names(view), ['Alpha', 'Zulu', 'Mike']);
    expect([for (final one in view.repositories!) one.position], [0, 1, 2]);
    expect(r.shelf.debugListsRead, 3);
  });

  test('one that is removed or forgotten is gone', () async {
    final r = _Rig();
    await r.three();
    var view = await r.view();
    await r.repositories.remove(_stremio, _a);
    await r.repositories.setState(
      _stremio,
      _b,
      ExtensionRepository.removedState,
    );
    view = await r.view(last: view);
    expect(_names(view), ['Alpha']);
    expect(_on(view), ['Alpha']);
  });

  test('one that was never reached stands there with what it is known '
      'by', () async {
    final r = _Rig();
    await r.row(_a);
    await r.checkInVain(_a, status: 502);
    final view = await r.view();
    final only = view.repositories!.single;
    expect((only.name, only.host), (null, 'a.invalid'));
    expect((only.items, only.isRead), (null, false));
    expect(only.fault?.code, CatalogFaultCode.serverError);
    expect(view.installed, isEmpty);
  });

  test('a check that failed leaves what was there', () async {
    final r = _Rig();
    await r.add(_addon(_a, 'Zulu'));
    await r.checkInVain(_a, status: 503);
    final only = (await r.view()).repositories!.single;
    expect((only.name, only.items!.single.version), ('Zulu', '1.0.0'));
    expect(only.fault?.code, CatalogFaultCode.serverError);
  });

  test('it says which one needs its website first, and why one failed '
      'last', () async {
    final r = _Rig();
    await r.add(_addon(_a, 'Zulu', setup: true));
    await r.add(_addon(_b, 'Mike'), position: 1);
    await r.stores.failures.record(
      ExtensionIds.stremio(_b),
      ExtensionFailureKinds.load,
      'it broke',
    );
    final view = await r.view();
    expect(
      [for (final one in view.repositories!) one.items!.single.needsSetup],
      [true, false],
    );
    final failure = view.installed.first.failure!;
    expect((failure.kind, failure.attempts), (ExtensionFailureKinds.load, 1));
    expect(view.installed.last.failure, null);
  });

  test('nothing but the address itself says the address', () async {
    final r = _Rig();
    await r.add(_addon(_a, 'Zulu'));
    await r.row('https://d.invalid/$_key/manifest.json', position: 1);
    final view = await r.view();
    final texts = {
      'the view': '$view',
      for (final one in view.repositories!) ...{
        '${one.host}': '$one',
        '${one.host} name': one.name,
        '${one.host} description': one.description,
        '${one.host} token': one.token,
        '${one.host} host': one.host,
        for (final item in one.items ?? const <ShelfItem>[]) ...{
          '${one.host} item': '$item',
          '${one.host} search': item.searchText,
        },
      },
      for (final one in view.installed) 'installed ${one.item.name}': '$one',
    };
    for (final MapEntry(key: place, value: text) in texts.entries) {
      expect(text?.contains(_key) ?? false, isFalse, reason: place);
    }
  });
}
