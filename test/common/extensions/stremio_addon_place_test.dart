// Plan 3S (Task 3S-8): the way back from a ref to the Stremio add-on it
// names, for a page that holds the ref alone: the add-on while it is
// registered and switched on, a wait while it registers, gone otherwise. Its
// value changes only with its own add-on.
//
// The add-ons, their addresses and the key in each are made up
// (stremio_catalog_fakes.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:sky_extensions/sky_extensions.dart' show StremioAddon;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_addon_place.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import '../../support/stremio_catalog_fakes.dart';

StremioAddon _films({
  String version = '1.0.0',
  bool enabled = true,
  List<Object?> resources = const ['catalog'],
  List<String> genres = const ['Drama'],
}) => addonAt(
  'films.test',
  version: version,
  enabled: enabled,
  resources: resources,
  catalogs: [catalogOf('movie', 'top', genres: genres)],
);

final _other = addonAt('other.test', catalogs: [catalogOf('movie', 'top')]);

final _place = stremioAddonPlaceProvider(addonRefAt('films.test'));

/// Every value of the add-on's place in [rig], the first at once.
List<StremioAddonPlace> _follow(CatalogRig rig) {
  final values = <StremioAddonPlace>[];
  rig.container.listen(
    _place,
    (_, next) => values.add(next),
    fireImmediately: true,
  );
  return values;
}

void main() {
  test('an add-on is found by its ref while it is registered and on', () async {
    final films = _films();
    final rig = CatalogRig(addons: [_other, films]);
    final values = _follow(rig);
    expect((values.last as StremioAddonListed).addon, same(films));

    rig.register([_other, _films(enabled: false)]);
    await pumpEventQueue();
    expect(values.last, const StremioAddonGone());
    rig.register([_films()]);
    await pumpEventQueue();
    expect(values.last, isA<StremioAddonListed>());
    rig.register([_other]);
    await pumpEventQueue();
    expect(values.last, const StremioAddonGone());
  });

  test('it registers while the rows are not read, or say that it does, and '
      'not while another does', () async {
    final rig = CatalogRig(viewKnown: false);
    final values = _follow(rig);
    expect(values, [const StremioAddonRegistering()]);
    rig.view(pending: ['films.test']);
    await pumpEventQueue();
    expect(values, [const StremioAddonRegistering()]);

    rig.view(pending: ['other.test']);
    await pumpEventQueue();
    expect(values.last, const StremioAddonGone());

    rig.view(pending: ['films.test', 'other.test']);
    await pumpEventQueue();
    expect(values.last, const StremioAddonRegistering());
    rig.register([_films()]);
    await pumpEventQueue();
    expect(values.last, isA<StremioAddonListed>());
  });

  test("its value is new when its own add-on's manifest is, and not for "
      "another add-on's change", () async {
    final rig = CatalogRig(addons: [_films(), _other]);
    final values = _follow(rig);
    await pumpEventQueue();
    expect(values, hasLength(1));

    // Handed over again, each a new add-on: what start-up's join does at any
    // row's change.
    rig.register([_films()]);
    rig.view(pending: ['other.test']);
    await pumpEventQueue();
    rig.register([_other, _films()]);
    await pumpEventQueue();
    expect(values, hasLength(1));

    var given = 1;
    for (final changed in [
      _films(genres: ['Drama', 'Comedy']),
      _films(version: '2.0.0'),
      _films(resources: ['catalog', 'meta']),
    ]) {
      rig.register([changed]);
      await pumpEventQueue();
      expect(values, hasLength(++given));
      expect((values.last as StremioAddonListed).addon, same(changed));
    }
  });

  test(
    'it waits over a runtime that is built again, until it is back',
    () async {
      final rig = CatalogRig(addons: [_films()]);
      final values = _follow(rig);
      await pumpEventQueue();
      rig.container.invalidate(stremioRuntimeProvider);
      rig.view(pending: ['films.test']);
      await pumpEventQueue();
      expect(values.last, const StremioAddonRegistering());
      rig.register([_films()]);
      await pumpEventQueue();
      expect(values.last, values.first);
    },
  );

  test('it is gone on a launch that leaves extensions out, which builds no '
      "runtime for it, and when Stremio's runtime can't be built", () {
    var built = false;
    final safeStart = ProviderContainer(
      overrides: [
        safeStartDecisionProvider.overrideWithValue(
          const SafeStartDecision(skipExtensions: true, failedStarts: 2),
        ),
        stremioRuntimeProvider.overrideWith((ref) {
          built = true;
          throw StateError('no runtime');
        }),
      ],
    );
    addTearDown(safeStart.dispose);
    expect(safeStart.read(_place), const StremioAddonGone());
    expect(built, isFalse);

    final broken = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        stremioRuntimeProvider.overrideWith(
          (ref) => throw StateError('no runtime'),
        ),
        searchableProvidersProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
    addTearDown(broken.dispose);
    expect(broken.read(_place), const StremioAddonGone());
  });

  test('nothing it prints holds the address', () async {
    final rig = CatalogRig(addons: [_films()]);
    final place = rig.container.read(_place);
    expect(place, isA<StremioAddonListed>());
    expect('$place'.contains(kMadeUpAddonKey), isFalse);
  });
}
