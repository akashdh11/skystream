// Plan 3D (Task 3D-8; Rulings 3D-18 and 3D-39(b); HOME-13, HOME-14 and
// HOME-22): a history row's stamp read back to the provider that wrote it, as
// the player's registry reads it, and the one label resolver Continue
// watching's cards take their provider's name from: an installed provider's
// name, by its stamp and then by its name, or an add-on row's own name; none
// for the player's placeholders, a removed provider, or a TMDB row's
// `Unknown`.
//
// - The stamps' parse is held equal to the player's `providerOriginOf`
//   (lib/features/player/data/registry/extension_manager.dart), which
//   lib/common/ may not import and a test may.
// - The labels are read off hand-made searchable views: the three providers
//   of the home fixtures, and, for the placeholders, entries named as each
//   placeholder is, so that only the placeholder rule keeps them unlabelled.
// - A stamp that is a provider's display name, as released v2 wrote some,
//   names the one SkyStream or CloudStream entry of that name: none when two
//   share it, and an add-on's entry is never one (Ruling 3D-39(b)). A stamp
//   that is a package id names its own entry first.
//
// Every package, plugin, provider and add-on is made up.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:skystream/common/extensions/provider_labels.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;
import 'package:skystream/features/player/data/registry/extension_manager.dart'
    show providerOriginOf;

import '../home/support/home_fakes.dart';

/// The view of the three home providers: `Alpha`, its sub-provider `Alpha
/// One`, and CloudStream's `Home Provider`.
final _view = SearchableProviders([
  searchableEntryOf(alphaBase),
  searchableEntryOf(alphaSub),
  searchableEntryOf(homeCs),
]);

/// A SkyStream plugin [packageName], ready, named [name].
SearchableProvider _named(String packageName, String name) =>
    SearchableProvider(
      id: 'skystream:$packageName',
      system: ExtensionSystem.skystream,
      plugin: ExtensionId(ExtensionSystem.skystream, packageName),
      name: name,
      state: SearchableState.ready,
    );

/// A SkyStream plugin [packageName]'s one plugin-wide entry at [state],
/// named [name]: the view lists one while the plugin loads, or once it
/// failed.
SearchableProvider _pluginWide(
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

/// The player's placeholders: what it stamps a title with no provider with,
/// its direct plays, and an add-on with no name.
const _placeholders = ['Unknown', 'Local', 'Torrent', 'Remote', 'Add-on'];

void main() {
  test("providerOriginOfStamp reads every stamp as the player's "
      'providerOriginOf does', () {
    const skyStream = ExtensionSystem.skystream;
    const cloudStream = ExtensionSystem.cloudstream;
    final expected = <String, ProviderOrigin?>{
      'dev.skystream.home.alpha': const ProviderOrigin(
        plugin: ExtensionId(skyStream, 'dev.skystream.home.alpha'),
      ),
      'dev.skystream.home.alpha::sub1': const ProviderOrigin(
        plugin: ExtensionId(skyStream, 'dev.skystream.home.alpha'),
        provider: 'sub1',
      ),
      'cs3:a1b2c3d4e5/HomePlugin/Home Provider': const ProviderOrigin(
        plugin: ExtensionId(cloudStream, 'a1b2c3d4e5/HomePlugin'),
        provider: 'Home Provider',
      ),
      // A CloudStream provider's name may hold a slash.
      'cs3:a1b2c3d4e5/HomePlugin/A/B': const ProviderOrigin(
        plugin: ExtensionId(cloudStream, 'a1b2c3d4e5/HomePlugin'),
        provider: 'A/B',
      ),
      'cs3:bad': null,
      '::sub': null,
      '': null,
      // The parse takes a placeholder for a package name: its callers ask it
      // of none.
      'Unknown': const ProviderOrigin(
        plugin: ExtensionId(skyStream, 'Unknown'),
      ),
      // A blank sub-provider, which no location keeps: its callers refuse it.
      'pkg::': const ProviderOrigin(
        plugin: ExtensionId(skyStream, 'pkg'),
        provider: '',
      ),
      // Split at the first `::`, since a package name holds no `:`.
      'a::b::c': const ProviderOrigin(
        plugin: ExtensionId(skyStream, 'a'),
        provider: 'b::c',
      ),
    };
    for (final MapEntry(key: stamp, value: origin) in expected.entries) {
      expect(
        providerOriginOfStamp(stamp),
        providerOriginOf(stamp),
        reason: "the player's reading of '$stamp'",
      );
      expect(providerOriginOfStamp(stamp), origin, reason: "'$stamp'");
    }
  });

  test('stampOfProvider is the stamp that providerOriginOfStamp reads', () {
    for (final stamp in [
      'dev.skystream.home.alpha',
      'dev.skystream.home.alpha::sub1',
      'cs3:a1b2c3d4e5/HomePlugin/Home Provider',
      'cs3:a1b2c3d4e5/HomePlugin/A/B',
    ]) {
      expect(stampOfProvider(providerOriginOfStamp(stamp)!), stamp);
    }
  });

  test('providerLabelOf names an installed provider, by its stamp, then by '
      'its name', () {
    expect(
      providerLabelOf('dev.skystream.home.alpha', view: _view),
      'Alpha',
      reason: 'a SkyStream base provider, by skystream:<stamp>',
    );
    expect(
      providerLabelOf('dev.skystream.home.alpha::sub1', view: _view),
      'Alpha One',
      reason: 'a sub-provider, by skystream:<stamp>',
    );
    expect(
      providerLabelOf('cs3:a1b2c3d4e5/HomePlugin/Home Provider', view: _view),
      'Home Provider',
      reason: 'a CloudStream provider, by its id itself',
    );
    expect(
      providerLabelOf('Alpha One', view: _view),
      'Alpha One',
      reason: "a provider's name as the stamp: v2 wrote some",
    );
    // A renamed entry gives its new name: the label is the view's.
    final renamed = SearchableProviders([
      for (final entry in _view.providers)
        entry.id == alphaBase.id
            ? SearchableProvider(
                id: entry.id,
                system: entry.system,
                plugin: entry.plugin,
                name: 'Alpha Prime',
                state: entry.state,
              )
            : entry,
    ]);
    expect(
      providerLabelOf('dev.skystream.home.alpha', view: renamed),
      'Alpha Prime',
    );
  });

  test("a provider's display name names the one SkyStream or CloudStream "
      'entry of that name: two of that name name none, and an add-on of that '
      'name is no such entry', () {
    expect(
      providerLabelOf('Home Provider', view: _view),
      'Home Provider',
      reason: "a CloudStream provider's name",
    );
    // A second entry named `Alpha One`, another plugin's: the label doesn't
    // guess between them.
    final twice = SearchableProviders([
      ..._view.providers,
      _named('dev.skystream.home.beta', 'Alpha One'),
    ]);
    expect(providerLabelOf('Alpha One', view: twice), isNull);
    expect(
      providerEntryOfStamp('Alpha One', twice),
      isNull,
      reason: 'neither entry of the two',
    );
    // An add-on's entry of a stamp's name: no provider of that name.
    const shelf = SearchableProvider(
      id: 'stremio:0123456789abcdef',
      system: ExtensionSystem.stremio,
      plugin: ExtensionId(
        ExtensionSystem.stremio,
        'https://shelf.test/manifest.json',
      ),
      name: 'Night Shelf',
      state: SearchableState.ready,
    );
    final withShelf = SearchableProviders([..._view.providers, shelf]);
    expect(providerLabelOf('Night Shelf', view: withShelf), isNull);
    // Beside it, one SkyStream entry of that name: that one, the add-on's
    // not counted as a second.
    final skyShelf = _named('dev.skystream.home.shelf', 'Night Shelf');
    expect(
      providerLabelOf(
        'Night Shelf',
        view: SearchableProviders([...withShelf.providers, skyShelf]),
      ),
      'Night Shelf',
    );
    expect(
      providerEntryOfStamp(
        'Night Shelf',
        SearchableProviders([...withShelf.providers, skyShelf]),
      ),
      skyShelf,
    );
  });

  test("a provider's display name names a pending or a failed entry as it "
      "names a ready one, and a pending entry of a ready one's name makes two "
      'of that name', () {
    // A one-provider package's one plugin-wide entry while it loads at
    // start-up, and once its load failed: each carries the package's name,
    // which is its one provider's. The step counts entries in any state, as
    // the id step does (Ruling 3D-39(b)).
    final pending = _pluginWide(
      'dev.skystream.home.delta',
      'Delta',
      SearchableState.pending,
    );
    final failed = _pluginWide(
      'dev.skystream.home.epsilon',
      'Epsilon',
      SearchableState.failed,
    );
    final view = SearchableProviders([..._view.providers, pending, failed]);
    expect(providerLabelOf('Delta', view: view), 'Delta');
    expect(providerEntryOfStamp('Delta', view), pending);
    expect(providerLabelOf('Epsilon', view: view), 'Epsilon');
    expect(providerEntryOfStamp('Epsilon', view), failed);

    // A pending entry named `Alpha One`, as the ready sub-provider is: two
    // share the name, so neither is guessed.
    final shared = SearchableProviders([
      ..._view.providers,
      _pluginWide(
        'dev.skystream.home.zeta',
        'Alpha One',
        SearchableState.pending,
      ),
    ]);
    expect(providerLabelOf('Alpha One', view: shared), isNull);
    expect(providerEntryOfStamp('Alpha One', shared), isNull);
  });

  test('a stamp that is a package id names its own entry first, even when '
      'another entry is named as the stamp is', () {
    final named = SearchableProviders([
      _named('dev.skystream.home.gamma', 'dev.skystream.home.alpha'),
      ..._view.providers,
    ]);
    expect(
      providerLabelOf('dev.skystream.home.alpha', view: named),
      'Alpha',
      reason: 'by its id, though an earlier entry has its name',
    );
    expect(
      providerEntryOfStamp('dev.skystream.home.alpha', named),
      searchableEntryOf(alphaBase),
    );
  });

  test('none for a placeholder, a gone provider or a TMDB row; an add-on '
      "row's own name as it is", () {
    // Entries named as the placeholders are: only the placeholder rule keeps
    // each unlabelled.
    final view = SearchableProviders([
      ..._view.providers,
      for (final (index, placeholder) in _placeholders.indexed)
        _named('dev.skystream.named.p$index', placeholder),
    ]);
    for (final placeholder in _placeholders) {
      expect(
        providerLabelOf(placeholder, view: view),
        isNull,
        reason: "the placeholder '$placeholder'",
      );
    }
    expect(providerLabelOf('', view: view), isNull, reason: 'a blank stamp');
    expect(providerLabelOf('   ', view: view), isNull, reason: 'spaces');
    expect(providerLabelOf(null, view: view), isNull, reason: 'no stamp');
    expect(
      providerLabelOf('gone.plugin', view: view),
      isNull,
      reason: 'a removed or switched-off provider',
    );
    expect(
      providerLabelOf('Unknown', source: 'tmdb', view: view),
      isNull,
      reason: "a TMDB row's Unknown",
    );
    expect(
      providerLabelOf('Local Add-on', source: 'addon', view: view),
      'Local Add-on',
      reason: "an add-on row's stamp is the add-on's name, as it is",
    );
    expect(
      providerLabelOf('Add-on', source: 'addon', view: view),
      isNull,
      reason: 'an add-on with no name was stamped with the placeholder',
    );
  });
}
