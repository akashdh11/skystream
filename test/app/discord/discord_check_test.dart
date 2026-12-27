// The app's own answer, with nothing put in its place: which titles friends on
// Discord may see, over the stored extensions and the add-ons that are here. The titles
// are as their pages hand them to the player.
import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        MultimediaItem,
        SafeStartDecision,
        TmdbKind;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, DownloadTitle, ExtensionIds, TmdbTitleDetails;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamProviderId,
        StremioAddon,
        StremioBuiltIns,
        StremioManifest,
        StremioMeta,
        StremioRuntime;
import 'package:skystream/app/discord/discord_titles.dart'
    show DiscordTitleCheck, discordTitleCheckProvider;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, extensionPluginStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show tmdbItemOf;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import '../../support/fake_extension_http.dart' show FakeExtensionHttp;
import '../../support/recording_scheduler.dart' show RecordingScheduler;
import '../support/test_cloudstream.dart' show testCloudStreamRuntime;

const _computer = DeviceFacts(
  isTv: false,
  isDesktopOs: true,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 8192,
);

const _own = 'https://addon.test/manifest.json';
const _skyStream = ExtensionId(ExtensionSystem.skystream, 'dev.example.foo');
final _cloudStream = ExtensionIds.cloudStream(
  'https://repo.test/repo.json',
  'FooProvider',
);
const _forAdults = ExtensionId(ExtensionSystem.skystream, 'dev.example.late');

StremioAddon _addon(StremioManifest manifest) => StremioAddon(
  id: ExtensionIds.stremio(_own),
  manifestUrl: _own,
  manifest: manifest,
);

/// The app's answer, and how to change which add-ons are here beside the built-in ones.
Future<(DiscordTitleCheck, void Function(List<StremioAddon>))> _app() async {
  final db = AppDatabase.memory();
  final scheduler = RecordingScheduler.sizedFor(_computer);
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      deviceFactsProvider.overrideWithValue(_computer),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      cloudStreamRuntimeProvider.overrideWith(testCloudStreamRuntime),
      stremioRuntimeProvider.overrideWith((ref) {
        final runtime = StremioRuntime(
          scheduler: scheduler,
          http: FakeExtensionHttp(),
          clearance: const AppClearanceAccess(),
          ramClass: _computer.ramClass,
        );
        ref.onDispose(() => unawaited(runtime.close()));
        return runtime;
      }),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await scheduler.close();
    await db.close();
  });
  void setAddons(List<StremioAddon> addons) =>
      container.read(stremioRuntimeProvider).setAddons([
        StremioBuiltIns.cinemeta,
        StremioBuiltIns.openSubtitles,
        ...addons,
      ]);
  setAddons(const []);
  // As their installs write them.
  final store = container.read(extensionPluginStoreProvider);
  for (final (id, types) in [
    (_skyStream, ['Movies', 'Series']),
    (_cloudStream, ['Movie', 'TvSeries']),
    (_forAdults, ['Movies', 'NSFW']),
  ]) {
    await store.setInstalled(
      id,
      version: '1',
      name: 'FooStream',
      detailsJson: jsonEncode({'types': types}),
    );
  }
  return (container.read(discordTitleCheckProvider), setAddons);
}

MultimediaItem _tmdb({bool isAdult = false}) => tmdbItemOf(
  TmdbTitleDetails(
    kind: TmdbKind.movie,
    id: 42,
    title: 'Harbour Lights',
    isAdult: isAdult,
  ),
);

MultimediaItem _provided(String stamp) => MultimediaItem(
  title: 'Harbour Lights',
  url: 'https://made.up/films/1',
  posterUrl: '',
  provider: stamp,
);

/// [title] as a download keeps it and gives it back.
MultimediaItem _downloaded(MultimediaItem title) =>
    DownloadTitle.fromItem(title).toItem();

MultimediaItem _described(StremioAddon by, {String id = 'tt0000001'}) =>
    StremioMeta.fromJson({'id': id, 'type': 'movie', 'name': 'Harbour Lights'})
        .toMultimediaItem(addonUrl: by.manifestUrl, addonName: by.name);

void main() {
  test("TMDB's titles, also by an add-on's link and as a download", () async {
    final (may, _) = await _app();
    expect(await may(_tmdb()), isTrue);
    expect(await may(_tmdb().copyWith(streamAddonUrl: _own)), isTrue);
    expect(await may(_downloaded(_tmdb())), isTrue);
    expect(await may(_tmdb(isAdult: true)), isFalse);
    expect(await may(_downloaded(_tmdb(isAdult: true))), isFalse);
  });

  test("an extension's titles", () async {
    final (may, _) = await _app();
    final cloudStream = CloudStreamProviderId.format(_cloudStream, 'Foo Films');
    for (final stamp in [
      _skyStream.id,
      '${_skyStream.id}::films',
      cloudStream,
    ]) {
      expect(await may(_provided(stamp)), isTrue, reason: stamp);
      expect(await may(_downloaded(_provided(stamp))), isTrue, reason: stamp);
    }
    expect(await may(_provided(_forAdults.id)), isFalse);
    expect(await may(_provided('dev.example.gone')), isFalse);
  });

  test('titles that an add-on describes', () async {
    final own = _addon(
      const StremioManifest(id: 'made.up', name: 'Bridge', types: ['movie']),
    );
    final late = _addon(
      const StremioManifest(id: 'late', name: 'Late', types: ['adult']),
    );
    final cinemeta = _described(StremioBuiltIns.cinemeta);
    final (may, setAddons) = await _app();
    expect(await may(cinemeta), isTrue);
    expect(await may(_downloaded(cinemeta)), isTrue);
    setAddons([own]);
    expect(await may(_described(own)), isTrue);
    expect(await may(_described(own, id: 'made-up:1')), isFalse);
    setAddons([late]);
    expect(await may(cinemeta), isFalse);
  });
}
