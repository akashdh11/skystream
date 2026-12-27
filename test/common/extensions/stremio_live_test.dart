@Tags(['compat-live'])
@Timeout(Duration(seconds: 90))
library;

import 'package:dio/dio.dart' show Dio;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show RamClass;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';

/// Live end-to-end check of the Stremio runtime over the app's real network
/// stack, against Stremio's own hosts alone:
/// - its built-in add-ons: Cinemeta (`v3-cinemeta.strem.io`) for catalogs and
///   meta, and OpenSubtitles v3 (`opensubtitles-v3.strem.io`) for subtitles;
/// - its community add-on directory (`api.strem.io`). The add-ons it lists
///   are read from its answer, never asked themselves.
///
/// It runs `StremioRuntime` over `createSkyDio`, `AppExtensionHttp`,
/// `AppClearanceAccess` and a real `LaneScheduler`, which makes it the best
/// real-world probe for the whole path: address normalising, the fetcher,
/// the parsers. It asserts shapes, never counts: real catalogs change.
///
/// Run with:
/// flutter test --run-skipped --tags compat-live test/common/extensions/stremio_live_test.dart
void main() {
  const host = 'v3-cinemeta.strem.io';

  late Dio dio;
  late LaneScheduler scheduler;
  late StremioRuntime runtime;

  setUpAll(() {
    dio = createSkyDio(const SkyHttpConfig());
    scheduler = LaneScheduler(
      limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
    );
    runtime = StremioRuntime(
      scheduler: scheduler,
      http: AppExtensionHttp(() => dio),
      clearance: const AppClearanceAccess(),
      ramClass: RamClass.high,
    );
    // As the app starts it with no add-on installed: until it hears so, neither
    // built-in helps.
    runtime.setAddons(const []);
  });

  tearDownAll(() async {
    await runtime.close();
    await scheduler.close();
    dio.close(force: true);
  });

  /// Cinemeta, as an installed add-on: the manifest fetched from the bare
  /// host, as the install flow does.
  Future<StremioAddon> cinemeta() async {
    final answer = await runtime.fetchManifest(host, scope: CallScope());
    final addons = await StremioAddon.readAll([
      (url: answer.manifestUrl, enabled: true, listing: answer.listingJson),
    ]);
    return addons.single;
  }

  test('fetches the manifest from the bare host', () async {
    final answer = await runtime.fetchManifest(host, scope: CallScope());
    expect(answer.manifestUrl, 'https://$host/manifest.json');
    expect(answer.manifest.id, isNotEmpty);
    expect(answer.manifest.hasResource('catalog'), isTrue);
    expect(answer.manifest.catalogs, isNotEmpty);
    expect(answer.listingJson, isNotEmpty);
  });

  test('catalog rows return usable posters with IMDb ids', () async {
    final addon = await cinemeta();
    expect(addon.isActive, isTrue);
    final catalog = addon.manifest!.catalogs.firstWhere(
      (c) => c.type == 'movie' && c.id == 'top',
    );
    final items = await runtime.catalog(addon, catalog, scope: CallScope());
    expect(items, isNotEmpty);
    final first = items.first;
    expect(first.name, isNotEmpty);
    expect(first.poster, isNotNull);
    // This add-on hands out IMDb ids, which is what stream add-ons need.
    expect(first.id.startsWith('tt'), isTrue);
  });

  test('meta resolves for an item a catalog lists', () async {
    final addon = await cinemeta();
    final catalog = addon.manifest!.catalogs.firstWhere(
      (c) => c.type == 'movie' && c.id == 'top',
    );
    final items = await runtime.catalog(addon, catalog, scope: CallScope());
    expect(items, isNotEmpty);
    final meta = await runtime.meta(
      'movie',
      items.first.id,
      scope: CallScope(),
    );
    expect(meta, isNotNull);
    expect(meta!.meta.name, isNotEmpty);
    expect(meta.meta.id, items.first.id);
    expect(meta.addon, same(StremioBuiltIns.cinemeta));
  });

  test('it serves no streaming links: a stream add-on does', () async {
    final answer = await runtime.fetchManifest(host, scope: CallScope());
    expect(answer.manifest.hasResource('catalog'), isTrue);
    expect(
      answer.manifest.hasResource('stream'),
      isFalse,
      reason:
          'Cinemeta lists titles and describes them but serves no playable '
          'links. Pair it with a stream add-on for those.',
    );
  });

  test('OpenSubtitles v3 answers a list of subtitles for tt0111161', () async {
    final subtitles = await runtime.subtitles(
      StremioBuiltIns.openSubtitles,
      'movie',
      'tt0111161',
      scope: CallScope(),
    );
    expect(
      subtitles,
      isNotEmpty,
      reason: 'a failure or a host that is down answers an empty list',
    );
    for (final subtitle in subtitles) {
      expect(subtitle.url, startsWith('http'));
      expect(subtitle.lang, isNotEmpty);
    }
  });

  test('the community add-on directory lists add-ons, each with a transport '
      'address and a manifest, and none a p2p add-on', () async {
    final directory = await runtime.communityAddons(scope: CallScope());
    expect(directory, isA<StremioDirectoryList>());
    final addons = (directory as StremioDirectoryList).addons;
    expect(addons, isNotEmpty);
    for (final addon in addons) {
      final manifest = addon.manifest;
      expect(manifest.id, isNotEmpty);
      // A failure names the add-on by its id, never by its address, which can
      // hold a key. The parser drops an entry with no transport address, so
      // what can fail here is one that is there but no web address.
      final address = Uri.tryParse(addon.transportUrl);
      expect(
        address != null &&
            (address.isScheme('http') || address.isScheme('https')) &&
            address.host.isNotEmpty,
        isTrue,
        reason:
            '${manifest.id}: its transport address is not an http(s) URL '
            'with a host',
      );
      expect(manifest.name, isNotEmpty, reason: manifest.id);
      expect(manifest.behaviorHints.p2p, isFalse, reason: manifest.id);
    }
  });
}
