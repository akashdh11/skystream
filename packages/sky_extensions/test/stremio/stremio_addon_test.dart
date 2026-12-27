// An add-on as the runtime registers it (plan 2G-5): its name, its readiness
// and its base; the rows read into add-ons, their listings parsed off the UI
// isolate once they come to 16 KiB (Ruling 2G-3); and the two built-ins, v2's
// hard-coded manifests (facts-v2 §4).
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/stremio/stremio_addon.dart'
    show debugStremioListingsReadOn, stremioResourceUrl;

import 'stremio_rig.dart';

/// A row as the join hands it over.
({String url, bool enabled, String? listing}) _row(
  String url, {
  bool enabled = true,
  String? listing,
}) => (url: url, enabled: enabled, listing: listing);

/// A manifest listing whose text is at least [bytes] long: its description
/// pads it.
String _bigListing(String id, {int bytes = 20 * 1024}) => jsonEncode({
  'id': id,
  'name': 'Big $id',
  'version': '2.0.0',
  'description': 'x' * bytes,
  'resources': ['stream'],
  'types': ['movie'],
});

void main() {
  group('an add-on', () {
    test('is named by its manifest, else by its host, else "Add-on"', () {
      final named = StremioAddon(
        id: rigAddon.id,
        manifestUrl: rigAddon.manifestUrl,
        manifest: const StremioManifest(id: 'x', name: 'Named'),
      );
      final blank = StremioAddon(
        id: rigAddon.id,
        manifestUrl: rigAddon.manifestUrl,
        manifest: const StremioManifest(id: 'x', name: '  '),
      );
      final bare = StremioAddon(
        id: rigKeyedAddon.id,
        manifestUrl: rigKeyedAddon.manifestUrl,
      );
      final nowhere = StremioAddon(
        id: ExtensionIds.stremio('https://:x/manifest.json'),
        manifestUrl: 'https://:x/manifest.json',
      );
      expect(named.name, 'Named');
      expect(blank.name, 'addon.invalid');
      // The host alone: never the key in the path.
      expect(bare.name, 'keyed.invalid');
      expect(nowhere.name, 'Add-on');
    });

    test('is active when it is switched on and has a manifest', () {
      const manifest = StremioManifest(id: 'x');
      StremioAddon addon({bool enabled = true, StremioManifest? manifest}) =>
          StremioAddon(
            id: rigAddon.id,
            manifestUrl: rigAddon.manifestUrl,
            manifest: manifest,
            enabled: enabled,
          );
      expect(addon(manifest: manifest).isActive, isTrue);
      expect(addon(manifest: manifest, enabled: false).isActive, isFalse);
      expect(addon().isActive, isFalse);
    });

    test('has its base: the address before its query, less /manifest.json', () {
      final addon = StremioAddon(
        id: ExtensionIds.stremio('https://addon.invalid/k/manifest.json?a=b'),
        manifestUrl: 'https://addon.invalid/k/manifest.json?a=b',
      );
      expect(addon.baseUrl, 'https://addon.invalid/k');
    });

    test('can be made constant', () {
      const addon = StremioAddon(
        id: ExtensionId(
          ExtensionSystem.stremio,
          'https://c.invalid/manifest.json',
        ),
        manifestUrl: 'https://c.invalid/manifest.json',
      );
      expect(addon.enabled, isTrue);
      expect(addon.builtIn, isFalse);
    });
  });

  group('reading the rows', () {
    test('keeps their order and switches, each under its normalised address '
        'and id', () async {
      final addons = await StremioAddon.readAll([
        _row('addon.invalid', listing: rigAddon.manifestText),
        _row(
          'stremio://keyed.invalid/c2VjcmV0/',
          enabled: false,
          listing: rigKeyedAddon.manifestText,
        ),
        _row(
          rigSubtitlesAddon.manifestUrl,
          listing: rigSubtitlesAddon.manifestText,
        ),
      ]);

      expect(addons.map((a) => a.manifestUrl), [
        'https://addon.invalid/manifest.json',
        'https://keyed.invalid/c2VjcmV0/manifest.json',
        'https://subs.invalid/manifest.json',
      ]);
      expect(addons.map((a) => a.id), [
        for (final addon in addons) ExtensionIds.stremio(addon.manifestUrl),
      ]);
      expect(addons.map((a) => a.enabled), [true, false, true]);
      expect(addons.map((a) => a.builtIn), [false, false, false]);
      expect(addons.map((a) => a.manifest?.id), [
        'invalid.rig.addon',
        'invalid.rig.keyed',
        'invalid.rig.subtitles',
      ]);
      expect(addons.map((a) => a.name), [
        'Rig Add-on',
        'Keyed Add-on',
        'Rig Subtitles',
      ]);
    });

    test('a row with no listing is registered, with no manifest, and warns '
        'of nothing', () async {
      final log = RigLog();
      final addons = await StremioAddon.readAll([
        _row(rigAddon.manifestUrl),
      ], log: log.call);
      expect(addons.single.manifest, isNull);
      expect(addons.single.isActive, isFalse);
      expect(log.lines, isEmpty);
    });

    test("a listing that won't read gives no manifest, and a warning by "
        'label', () async {
      final log = RigLog();
      final addons = await StremioAddon.readAll([
        _row(rigKeyedAddon.manifestUrl, listing: '{"id": '),
        _row('https://empty.invalid/manifest.json', listing: '{}'),
        _row('https://list.invalid/manifest.json', listing: '[]'),
        _row('https://blank.invalid/manifest.json', listing: ''),
        _row(rigAddon.manifestUrl, listing: rigAddon.manifestText),
      ], log: log.call);

      expect(addons.map((a) => a.manifest == null), [
        true,
        true,
        true,
        true,
        false,
      ]);
      expect(log.warnings, [
        'stremio:keyed.invalid: its stored manifest could not be read',
        'stremio:empty.invalid: its stored manifest could not be read',
        'stremio:list.invalid: its stored manifest could not be read',
        'stremio:blank.invalid: its stored manifest could not be read',
      ]);
    });

    test("reads v2's re-encoded manifest, as plan 2C imported it", () async {
      // AddonManifest.toJson's shape (facts-v2 §3.2): object resources with
      // their lists filled in, catalogs with extras, and every behaviour hint.
      const listing = '''
{"id":"org.example.v2","name":"V2 Add-on","version":"1.4.0",
 "description":"","logo":null,"types":["movie","series"],"idPrefixes":["tt"],
 "resources":[{"name":"stream","types":["movie","series"],"idPrefixes":["tt"]}],
 "catalogs":[{"type":"movie","id":"top","name":"Top",
   "extra":[{"name":"search","isRequired":false,"options":[]}]}],
 "behaviorHints":{"configurable":false,"configurationRequired":false,
   "adult":false,"p2p":false}}''';
      final addons = await StremioAddon.readAll([
        _row('https://v2.invalid/manifest.json', listing: listing),
      ]);
      final manifest = addons.single.manifest!;
      expect(manifest.version, '1.4.0');
      expect(manifest.hasResource('stream'), isTrue);
      expect(manifest.catalogs.single.supportsSearch, isTrue);
      expect(addons.single.isActive, isTrue);
    });

    test('listings that come to less than 16 KiB are read in place', () async {
      final addons = await StremioAddon.readAll([
        _row(rigAddon.manifestUrl, listing: rigAddon.manifestText),
        _row(rigKeyedAddon.manifestUrl, listing: rigKeyedAddon.manifestText),
      ]);
      expect(debugStremioListingsReadOn, Isolate.current.debugName);
      expect(addons.map((a) => a.manifest?.id), [
        'invalid.rig.addon',
        'invalid.rig.keyed',
      ]);
    });

    test('listings that come to 16 KiB or more are all read in one worker, '
        'off the UI isolate', () async {
      // Each alone is under the line; together they reach it.
      final first = _bigListing('first.big', bytes: 9 * 1024);
      final second = _bigListing('second.big', bytes: 9 * 1024);
      expect(first.length, lessThan(16 * 1024));
      expect(first.length + second.length, greaterThanOrEqualTo(16 * 1024));
      final log = RigLog();

      final addons = await StremioAddon.readAll([
        _row('https://first.invalid/manifest.json', listing: first),
        _row('https://broken.invalid/manifest.json', listing: 'not json'),
        _row('https://second.invalid/manifest.json', listing: second),
        _row('https://none.invalid/manifest.json'),
      ], log: log.call);

      expect(debugStremioListingsReadOn, 'stremio listings');
      expect(addons.map((a) => a.manifest?.id), [
        'first.big',
        null,
        'second.big',
        null,
      ]);
      expect(addons.first.manifest!.description, hasLength(9 * 1024));
      expect(log.warnings, [
        'stremio:broken.invalid: its stored manifest could not be read',
      ]);
    });

    test('the line is 16 KiB: 16,383 characters are read in place, 16,384 in '
        'the worker', () async {
      String listingOf(int length) {
        final base = jsonEncode({'id': 'line', 'description': ''});
        final pad = length - base.length;
        return jsonEncode({'id': 'line', 'description': 'x' * pad});
      }

      final under = listingOf(16 * 1024 - 1);
      final at = listingOf(16 * 1024);
      expect(under.length, 16 * 1024 - 1);
      expect(at.length, 16 * 1024);

      await StremioAddon.readAll([_row(rigAddon.manifestUrl, listing: under)]);
      expect(debugStremioListingsReadOn, Isolate.current.debugName);
      final addons = await StremioAddon.readAll([
        _row(rigAddon.manifestUrl, listing: at),
      ]);
      expect(debugStremioListingsReadOn, 'stremio listings');
      expect(addons.single.manifest?.id, 'line');
    });

    test('a log that throws does no harm', () async {
      final addons = await StremioAddon.readAll(
        [_row(rigAddon.manifestUrl, listing: '{')],
        log: (line, {warning = false}) => throw StateError('a log that throws'),
      );
      expect(addons.single.manifest, isNull);
    });
  });

  group('the built-ins', () {
    test("are Cinemeta and OpenSubtitles v3, at Stremio's own addresses", () {
      expect(
        StremioBuiltIns.cinemetaUrl,
        'https://v3-cinemeta.strem.io/manifest.json',
      );
      expect(
        StremioBuiltIns.openSubtitlesUrl,
        'https://opensubtitles-v3.strem.io/manifest.json',
      );
      for (final (addon, url) in [
        (StremioBuiltIns.cinemeta, StremioBuiltIns.cinemetaUrl),
        (StremioBuiltIns.openSubtitles, StremioBuiltIns.openSubtitlesUrl),
      ]) {
        expect(addon.manifestUrl, url);
        expect(addon.id, ExtensionIds.stremio(url));
        expect(addon.builtIn, isTrue);
        expect(addon.enabled, isTrue);
        expect(addon.isActive, isTrue);
      }
    });

    test('are parsed once', () {
      expect(
        identical(StremioBuiltIns.cinemeta, StremioBuiltIns.cinemeta),
        isTrue,
      );
      expect(
        identical(
          StremioBuiltIns.openSubtitles.manifest,
          StremioBuiltIns.openSubtitles.manifest,
        ),
        isTrue,
      );
    });

    test("Cinemeta is v2's manifest: films and shows by tt id, two searchable "
        'catalogs and meta', () {
      final manifest = StremioBuiltIns.cinemeta.manifest!;
      expect(manifest.id, 'com.linvo.cinemeta');
      expect(manifest.name, 'Cinemeta');
      expect(manifest.version, '3.0.14');
      expect(manifest.types, ['movie', 'series']);
      expect(manifest.idPrefixes, ['tt']);
      expect(manifest.resources.map((r) => r.name), ['catalog', 'meta']);
      expect(manifest.hasResource('stream'), isFalse);
      expect(manifest.catalogs.map((c) => (c.key, c.name)), [
        ('movie/top', 'Popular movies'),
        ('series/top', 'Popular series'),
      ]);
      for (final catalog in manifest.catalogs) {
        expect(catalog.extras.map((e) => e.name), ['genre', 'search', 'skip']);
        expect(catalog.extras.any((e) => e.isRequired), isFalse);
        expect(catalog.genres, isEmpty);
        expect(catalog.supportsSearch && !catalog.requiresOtherExtra, isTrue);
      }
      expect(manifest.requestTypesFor('meta', 'series'), ['series']);
      expect(manifest.supportsId('meta', 'tt0944947'), isTrue);
      expect(manifest.supportsId('meta', 'kitsu:1'), isFalse);
    });

    test("OpenSubtitles v3 is v2's manifest: subtitles for films and shows by "
        'tt id', () {
      final manifest = StremioBuiltIns.openSubtitles.manifest!;
      expect(manifest.id, 'org.stremio.opensubtitlesv3');
      expect(manifest.name, 'OpenSubtitles v3');
      expect(manifest.version, '1.0.0');
      expect(manifest.types, ['movie', 'series']);
      expect(manifest.idPrefixes, ['tt']);
      expect(manifest.resources.map((r) => r.name), ['subtitles']);
      expect(manifest.catalogs, isEmpty);
      expect(manifest.requestTypesFor('subtitles', 'movie'), ['movie']);
      expect(manifest.requestTypesFor('subtitles', 'tv'), ['series']);
      expect(manifest.supportsId('subtitles', 'tt0133093'), isTrue);
      expect(manifest.supportsId('subtitles', 'kitsu:1376'), isFalse);
      expect(StremioBuiltIns.openSubtitles.name, 'OpenSubtitles v3');
    });
  });

  // The final review's M7: Ruling 2G-19's rule for an address that won't
  // parse, its failure and its log line, lives in one helper, which the
  // runtime's calls and a streams walk both use.
  group('a resource address', () {
    test('is built from the manifest address, its query kept', () {
      const url = 'https://keyed.invalid/c2VjcmV0/manifest.json?k=v';
      final addon = StremioAddon(
        id: ExtensionIds.stremio(url),
        manifestUrl: url,
      );
      expect(
        stremioResourceUrl(
          addon,
          resource: 'catalog',
          type: 'movie',
          id: 'top',
          extra: const {'search': 'x'},
        ),
        StremioAddress.resourceUrl(
          url,
          resource: 'catalog',
          type: 'movie',
          id: 'top',
          extra: const {'search': 'x'},
        ),
      );
    });

    const brokenUrl = 'https://broken.invalid:port/c2VjcmV0/manifest.json';
    final broken = StremioAddon(
      id: ExtensionIds.stremio(brokenUrl),
      manifestUrl: brokenUrl,
    );
    final unread = isA<ExtensionFailed>()
        .having(
          (failure) => failure.message,
          'message',
          "the add-on's address could not be read",
        )
        .having((failure) => failure.extension, 'extension', broken.id);

    test("one that won't parse fails as the add-on's, typed, warning its "
        'label and resource to the log first; neither holds the address', () {
      final lines = <(String, bool)>[];
      expect(
        () => stremioResourceUrl(
          broken,
          resource: 'subtitles',
          type: 'movie',
          id: 'tt1',
          log: (line, {warning = false}) => lines.add((line, warning)),
        ),
        throwsA(unread),
      );
      expect(lines, [
        (
          '${broken.id.label}: subtitles failed (its address could not be '
              'read)',
          true,
        ),
      ]);
      expect(lines.single.$1, isNot(contains('c2VjcmV0')));
    });

    test('with no log, or a log that throws, it fails all the same', () {
      expect(
        () => stremioResourceUrl(
          broken,
          resource: 'stream',
          type: 'movie',
          id: 'tt1',
        ),
        throwsA(unread),
      );
      expect(
        () => stremioResourceUrl(
          broken,
          resource: 'stream',
          type: 'movie',
          id: 'tt1',
          log: (line, {warning = false}) => throw StateError('a log'),
        ),
        throwsA(unread),
      );
    });
  });
}
